"""Summarises a recorded Slampipe play session (log.jsonl, written by scripts/play_log.gd while people play).

    python tools/session_report.py              the latest session
    python tools/session_report.py <folder>     a session folder name, a path to a session folder or its log.jsonl,
                                                or a folder of sessions (its latest one, e.g. a --log-dir)
    python tools/session_report.py --list       every recorded session, newest first

Sessions live in %APPDATA%/Godot/app_userdata/Slampipe/sessions/<start time>/log.jsonl. A game launched with
--log-dir=PATH writes to PATH/<start time>/log.jsonl instead (every match, bots only and headless too).

For each match: the score; per person (and the bots' totals, with a per-bot average, to compare) time on the ball,
carries, passes, throws at the hole (and what the run-up added to them), fakes, dunks, hits, the melee button (tackles,
shoulders: strips and bumps, steals and whiffs; with the ball spins, dashes, trucks), ball-hand switches, sprinting and
speed, abilities and inputs; the robot types
side by side; every score with the possession chain that led to it; the set plays people called (1-4 / the d-pad:
how often each, whether the bots ran it, did its job and scored); possessions and how passing paid off; and how the
field was used (thirds along the length, five lanes across, x-spread, which way passes go).
"""
import bisect, json, math, os, sys

APP = "Slampipe"
if os.name == "nt":
    BASE = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", APP, "sessions")
else:
    BASE = os.path.join(os.path.expanduser("~"), ".local", "share", "godot", "app_userdata", APP, "sessions")

TEAM = ["ORANGE", "TEAL"]
GAIN = ("catch", "intercept", "pickup", "block", "steal")
# Fallbacks when a log has no session line (they are read from it otherwise).
ARENA = {"HALF_LEN": 26.0, "HALF_WID": 15.5, "LIP_Z": 32.928, "BACK_Z": 38.428, "HOLE_IN": 2.8}


# --- reading ---

def load(path):
    out = []
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line:
                    try:
                        out.append(json.loads(line))
                    except ValueError:
                        pass   # a line cut short by a crash
    return out


def is_session(d):
    return os.path.isfile(os.path.join(d, "log.jsonl"))


def sessions(base=BASE):
    if not os.path.isdir(base):
        return []
    return sorted((d for d in os.listdir(base) if d[:1].isdigit() and is_session(os.path.join(base, d))), reverse=True)


def split_matches(lines):
    """[session line or {}], [{"info": match line, "lines": every line until the next match line}]"""
    head = next((d for d in lines if d.get("log") == "session"), {})
    matches = []
    for d in lines:
        if d.get("log") == "match":
            matches.append({"info": d, "lines": []})
        elif matches:
            matches[-1]["lines"].append(d)
    return head, matches


# --- small helpers ---

def side(team):
    return 1 if team == 0 else -1


def flat(a, b):
    if a is None or b is None or None in a[:3] or None in b[:3]:
        return 0.0
    return math.hypot(b[0] - a[0], b[2] - a[2])


def mean(v):
    return sum(v) / len(v) if v else 0.0


def std(v):
    if len(v) < 2:
        return 0.0
    m = mean(v)
    return math.sqrt(sum((x - m) ** 2 for x in v) / len(v))


def pct(a, b):
    return "%d%%" % round(100.0 * a / b) if b else "-"


def mmss(t):
    return "%d:%02d" % (int(t) // 60, int(t) % 60)


def num(v, digits=1):
    """A number for the tables: '-' when there's nothing to average, never '-0'."""
    if v is None:
        return "-"
    s = ("%." + str(digits) + "f") % v
    return s[1:] if s.startswith("-") and float(s) == 0 else s


def avg(v, digits=1):
    return num(mean(v), digits) if v else "-"


def speed(v):
    """The length of a logged vector ([x, y, z]), None when there's none."""
    if not v or len(v) < 3:
        return None
    return math.sqrt(v[0] ** 2 + v[1] ** 2 + v[2] ** 2)


# --- one match ---

class Robot:
    def __init__(self, info):
        self.id = info["id"]
        self.team = info["team"]
        self.role = info.get("role", "?")
        self.tag = info.get("tag", "")
        self.ctrl = info.get("ctrl", "bot")
        self.cam = info.get("cam", False)
        self.person = info.get("person", False)
        self.carries = []
        self.passes = []      # {dist, outcome, dir, real}
        self.shots = []       # {dist, outcome, how, power, inherit (m/s the ball took from the thrower's motion)}
        self.fakes = 0        # throws held to the bottom of the meter and called off
        self.dunks = []       # outcome
        self.hits_given = []  # event dicts
        self.hits_taken = []
        self.tackles = []     # outcome of each melee press without the ball
        self.moves = {}       # melee presses with the ball: spin / dash / truck -> count
        self.melee = {}       # what came of them: strips, bumps, steals, whiffs (given), stolen, stripped (taken),
                              # truck_hits, hand (ball-hand switches: run / spin)
        self.jumps = 0
        self.abilities = 0
        self.fumbles = 0
        self.speeds = []
        self.top = 0.0
        self.sprint_t = 0.0
        self.winded_t = 0.0
        self.play_t = 0.0
        self.inputs = []
        self.sprint_button_t = 0.0

    def name(self):
        who = self.tag if self.tag else "bot"
        how = {"keyboard": "keyboard + mouse", "pad": "gamepad"}.get(self.ctrl, "bot-driven" if self.cam else "bot")
        return "%s %s (%s, %s)" % (who, self.role, TEAM[self.team].lower(), how)

    def short(self):
        return "%s %s" % (self.tag if self.tag else TEAM[self.team][0].lower() + "-bot", self.role)


class Match:
    def __init__(self, head, m):
        self.info = m["info"]
        lines = m["lines"]
        arena = dict(ARENA)
        arena.update(head.get("arena", {}))
        self.hw = float(arena["HALF_WID"])
        self.back = float(arena["BACK_Z"])
        self.half_len = float(arena["HALF_LEN"])
        self.hole_z = float(arena["LIP_Z"]) + float(arena["HOLE_IN"])
        self.snap_every = float(head.get("snap_every", 0.25))
        self.robots = {r["id"]: Robot(r) for r in self.info.get("robots", [])}
        self.ev = [d for d in lines if d.get("log") == "ev"]
        self.snaps = [d for d in lines if d.get("log") == "snap"]
        self.inputs = [d for d in lines if d.get("log") == "in"]
        self.other = [d for d in lines if d.get("log") in ("menu", "mode", "focus", "pad", "quit")]
        self.end = next((d for d in lines if d.get("log") == "end"), None)
        self.sandbox = [d for d in lines if d.get("log") == "sandbox"]
        self.snap_t = [s["t"] for s in self.snaps]
        self.carries = []
        self.chains = []
        self.goals = []
        self._possession()
        self._throws()
        self._contact()
        self._movement()
        self._inputs()
        self._chains()

    def team_of(self, i):
        r = self.robots.get(i)
        return r.team if r else -1

    def pos(self, e, i):
        p = e.get("@p")
        if p and 0 <= i < len(p):
            return p[i]
        return None

    # Who had the ball when: carries from gaining it (catch, interception, pickup, block, steal) to letting go of it
    # (pass, shot, dunk, fumble: a hard hit or a shoulder's strip, stolen: a light's swipe) or the ball going dead.
    def _possession(self):
        holder = None
        cur = None
        for e in self.ev:
            t, ty = e["t"], e.get("type")
            end_how = None
            if ty in ("pass", "shot", "dunk_start") and e.get("who") == holder:
                end_how = {"pass": "pass", "shot": "shot", "dunk_start": "dunk"}[ty]
            elif ty == "hit" and e.get("fumble") and e.get("on") == holder:
                end_how = "fumble"
            elif ty == "strip" and e.get("on") == holder:
                end_how = "fumble"
            elif ty == "steal" and e.get("on") == holder:
                end_how = "stolen"
            elif ty in ("kickoff", "over", "goal", "give") and holder is not None:
                end_how = "dead"   # (give: the sandbox handed the ball back)
            if end_how and cur is not None:
                cur["t1"] = t
                cur["p1"] = self.pos(e, holder)
                cur["end"] = end_how
                cur["end_e"] = e
                self._finish_carry(cur)
                holder, cur = None, None
            if ty in GAIN or ty == "give":
                who = e.get("who")
                if cur is not None:   # shouldn't happen: a gain while someone holds it
                    cur["t1"], cur["p1"], cur["end"], cur["end_e"] = t, self.pos(e, holder), "lost", e
                    self._finish_carry(cur)
                holder = who
                cur = {"who": who, "team": self.team_of(who), "t0": t, "p0": self.pos(e, who), "start": ty, "start_e": e}
        if cur is not None:
            last = self.ev[-1] if self.ev else {"t": cur["t0"]}
            cur["t1"] = (self.end or last)["t"]
            cur["p1"] = None
            cur["end"] = "end"
            cur["end_e"] = None
            self._finish_carry(cur)

    def _finish_carry(self, c):
        who = c["who"]
        path = [c["p0"]]
        i = bisect.bisect_right(self.snap_t, c["t0"])
        while i < len(self.snaps) and self.snaps[i]["t"] < c["t1"]:
            r = self.snaps[i]["r"]
            if 0 <= who < len(r):
                path.append(r[who]["p"])
            i += 1
        if c["p1"] is not None:
            path.append(c["p1"])
        path = [p for p in path if p is not None]
        c["path"] = sum(flat(path[k], path[k + 1]) for k in range(len(path) - 1))
        c["across"] = sum(abs(path[k + 1][0] - path[k][0]) for k in range(len(path) - 1))
        c["along"] = sum(abs(path[k + 1][2] - path[k][2]) for k in range(len(path) - 1))
        c["fwd"] = (path[-1][2] - path[0][2]) * side(c["team"]) if len(path) >= 2 else 0.0
        c["dur"] = c["t1"] - c["t0"]
        self.carries.append(c)
        if who in self.robots:
            self.robots[who].carries.append(c)

    def _next_gain(self, k):
        """The event that settles a throw at self.ev[k]: the next gain, goal, kickoff or end."""
        for e in self.ev[k + 1:]:
            if e.get("type") in GAIN + ("goal", "kickoff", "over", "give"):
                return e
        return None

    def _throws(self):
        for k, e in enumerate(self.ev):
            ty = e.get("type")
            who = e.get("who", -1)
            r = self.robots.get(who)
            if r is None:
                continue
            if ty == "pass":
                o = self._next_gain(k)
                p0 = self.pos(e, who)
                d = {"t": e["t"], "real": e.get("real"), "outcome": "dead", "dist": None, "dir": None, "to": None}
                if o is not None:
                    oty = o.get("type")
                    if oty in GAIN:
                        rec = o.get("who")
                        p1 = self.pos(o, rec)
                        d["to"] = rec
                        d["dist"] = flat(p0, p1)
                        if p0 and p1:
                            dx, dz = p1[0] - p0[0], (p1[2] - p0[2]) * side(r.team)
                            d["dir"] = "forward" if dz > abs(dx) else ("back" if -dz > abs(dx) else "sideways")
                        if oty == "catch":
                            d["outcome"] = "complete"
                        elif oty == "intercept":
                            d["outcome"] = "intercepted"
                        else:
                            d["outcome"] = "loose, kept" if self.team_of(rec) == r.team else "loose, lost"
                    elif oty == "goal":
                        d["outcome"] = "scored"
                r.passes.append(d)
            elif ty == "shot":
                o = self._next_gain(k)
                how = "bot arc" if e.get("real") is None else ("held" if e.get("real") else "exact")
                d = {"t": e["t"], "dist": e.get("dist", 0.0), "how": how, "outcome": "missed", "power": e.get("power"),
                     "inherit": speed(e.get("inherit")), "falling": e.get("falling")}
                if o is not None:
                    if o.get("type") == "goal" and o.get("by") == who:
                        d["outcome"] = "made"
                    elif o.get("type") in ("block", "intercept"):
                        d["outcome"] = "blocked"
                r.shots.append(d)
            elif ty == "dunk_start":
                out = "other"
                for f in self.ev[k + 1:]:
                    if f.get("type") == "goal":
                        out = "made" if f.get("by") == who and f.get("kind") == "dunk" else out
                        break
                    if f.get("type") in ("hit", "strip", "steal") and f.get("on") == who and f.get("stuffed"):
                        out = "stuffed"
                        break
                    if f.get("type") in ("kickoff", "over"):
                        break
                r.dunks.append(out)
            elif ty == "fake":
                r.fakes += 1
            elif ty == "goal":
                pass

    def _contact(self):
        hits = [e for e in self.ev if e.get("type") == "hit"]
        for e in self.ev:
            ty = e.get("type")
            if ty == "hit":
                a, b = self.robots.get(e.get("by")), self.robots.get(e.get("on"))
                if a:
                    a.hits_given.append(e)
                    if e.get("truck"):
                        a.melee["truck_hits"] = a.melee.get("truck_hits", 0) + 1
                if b:
                    b.hits_taken.append(e)
                    if e.get("fumble"):
                        b.fumbles += 1
            elif ty == "tackle" and e.get("who") in self.robots:
                t, who = e["t"], e["who"]
                out = "missed"
                for f in self.ev:
                    if f["t"] < t:
                        continue
                    if f["t"] > t + 0.4:
                        break
                    fty = f.get("type")
                    if fty == "hit" and f.get("by") == who and not f.get("slam") and not f.get("truck"):
                        out = "blew apart" if f.get("hard") else "bump"
                        break
                    if fty in ("strip", "bump") and f.get("by") == who:
                        out = "strip" if fty == "strip" else "bump"
                        break
                    if fty in ("steal", "whiff") and f.get("who") == who:
                        out = "steal" if fty == "steal" else "missed"
                        break
                    if fty == "clash" and who in (f.get("a"), f.get("b")):
                        out = "clash"
                        break
                self.robots[who].tackles.append(out)
            elif ty in ("spin", "dash", "truck") and e.get("who") in self.robots:
                mv = self.robots[e["who"]].moves
                mv[ty] = mv.get(ty, 0) + 1
            elif ty in ("strip", "bump"):
                a, b = self.robots.get(e.get("by")), self.robots.get(e.get("on"))
                if a:
                    a.melee[ty + "s"] = a.melee.get(ty + "s", 0) + 1
                if b and ty == "strip":
                    b.melee["stripped"] = b.melee.get("stripped", 0) + 1
                    b.fumbles += 1
            elif ty in ("steal", "whiff"):
                a, b = self.robots.get(e.get("who")), self.robots.get(e.get("on"))
                if a:
                    a.melee[ty + "s"] = a.melee.get(ty + "s", 0) + 1
                if b and ty == "steal":
                    b.melee["stolen"] = b.melee.get("stolen", 0) + 1
            elif ty == "hand" and e.get("who") in self.robots:
                ml = self.robots[e["who"]].melee
                ml["hand_" + e.get("why", "run")] = ml.get("hand_" + e.get("why", "run"), 0) + 1
            elif ty == "jump" and e.get("who") in self.robots:
                self.robots[e["who"]].jumps += 1
            elif ty == "ability" and e.get("who") in self.robots:
                self.robots[e["who"]].abilities += 1
        self.hits = hits

    def _movement(self):
        dt = self.snap_every
        for s in self.snaps:
            if s.get("ph") != "play":
                continue
            for r in s["r"]:
                rb = self.robots.get(r["i"])
                if rb is None:
                    continue
                rb.play_t += dt
                rb.speeds.append(r.get("v", 0.0))
                rb.top = max(rb.top, r.get("v", 0.0))
                rb.sprint_t += dt if r.get("spr") else 0.0
                rb.winded_t += dt if r.get("w") else 0.0

    def _inputs(self):
        end_t = self.end["t"] if self.end else (self.snaps[-1]["t"] if self.snaps else 0.0)
        on_since = {}
        for d in self.inputs:
            rb = self.robots.get(d.get("who"))
            if rb is None:
                continue
            rb.inputs.append(d)
            if d.get("k") == "sprint":
                if d.get("on"):
                    on_since[rb.id] = d["t"]
                elif rb.id in on_since:
                    rb.sprint_button_t += d["t"] - on_since.pop(rb.id)
        for i, t0 in on_since.items():
            self.robots[i].sprint_button_t += end_t - t0

    # A possession: one team's carries in a row (passes and their own pickups between), until the other team gets
    # the ball, a score, or the ball goes dead.
    def _chains(self):
        cur = None
        goals = [e for e in self.ev if e.get("type") == "goal"]
        kicks = [e["t"] for e in self.ev if e.get("type") in ("kickoff", "give")]
        for c in self.carries:
            new = cur is None or c["team"] != cur["team"] or any(cur["carries"][-1]["t1"] <= k <= c["t0"] for k in kicks)
            if new:
                if cur is not None:
                    self.chains.append(cur)
                cur = {"team": c["team"], "carries": [], "goal": None}
            cur["carries"].append(c)
        if cur is not None:
            self.chains.append(cur)
        for g in goals:
            best = None
            for ch in self.chains:
                if ch["carries"][0]["t0"] <= g["t"]:
                    best = ch
            if best is None or best["team"] != g.get("team") or g.get("kind") == "own" or best["goal"] is not None \
                    or best["carries"][-1]["t1"] > g["t"] + 0.01:
                best = None
            else:
                best["goal"] = g
            self.goals.append((g, best))
        for ch in self.chains:
            cs = ch["carries"]
            # Passes that kept the ball in the team: caught, or picked up by a teammate after a bounce.
            ch["passes"] = sum(1 for k in range(len(cs) - 1) if cs[k]["end"] == "pass" and cs[k + 1]["who"] != cs[k]["who"])
            ch["path"] = sum(c["path"] for c in cs)
            ch["fwd"] = sum(c["fwd"] for c in cs)
            ch["t0"] = cs[0]["t0"]
            ch["t1"] = cs[-1]["t1"]
            ch["who"] = sorted(set(c["who"] for c in cs))
            p0 = cs[0]["p0"]
            ch["from"] = math.hypot(p0[0], self.hole_z - p0[2] * side(ch["team"])) if p0 else None
            ch["start"] = cs[0]["start"]
            last = cs[-1]
            if ch["goal"] is not None:
                ch["end"] = "score"
            else:
                ch["end"] = {"pass": "pass lost", "shot": "missed shot", "dunk": "dunk stopped", "fumble": "fumble",
                             "stolen": "stolen", "dead": "dead ball", "end": "time", "lost": "lost"}.get(last["end"], last["end"])

    # --- printing ---

    def report(self):
        info = self.info
        end = self.end or {}
        sc = end.get("score") or (self.snaps[-1]["sc"] if self.snaps else [0, 0])
        how = end.get("how", "no end line")
        dur = end.get("dur", self.snaps[-1]["t"] if self.snaps else 0.0)
        print()
        print("Match %s   %s   ORANGE %d - %d TEAL   %s of match time%s, %s real   (%s)" % (
            info.get("n"), info.get("date", ""), sc[0], sc[1], mmss(dur),
            ", overtime" if end.get("overtime") else "", mmss(end.get("real", 0.0)),
            {"over": "played to the end", "left": "left from the pause menu", "quit": "game closed mid-match",
             "rematch": "restarted"}.get(how, how)))
        people = [r for r in self.robots.values() if r.cam]
        bots = [r for r in self.robots.values() if not r.cam]
        print("  people: " + (", ".join(r.name() for r in people) if people else "none (bots only)"))
        print("  bots: %d at skill %s" % (len(bots), info.get("bot_skill")))
        pads = info.get("pads") or []
        if pads:
            print("  gamepads: " + ", ".join("%s %s" % (p.get("dev"), p.get("name")) for p in pads))
        pauses = [d for d in self.other if d.get("log") == "mode" and d.get("to") == "pause"]
        focus = [d for d in self.other if d.get("log") == "focus" and not d.get("in")]
        if pauses or focus:
            print("  paused %d times, window lost focus %d times" % (len(pauses), len(focus)))
        if info.get("mode") == "sandbox":
            self.sandbox_summary()
        self.player_table(people, bots)
        self.type_table()
        self.input_table(people)
        self.score_list()
        self.play_calls()
        self.possessions()
        self.field()

    def sandbox_summary(self):
        """Practice mode (scripts/sandbox.gd): how the throws and dunks went, by robot, spot and opponents."""
        res = [d for d in self.sandbox if d.get("do") == "result"]
        throws = [d for d in res if d.get("what") == "throw" and d.get("word") != "PASS"]
        dunks = [d for d in res if d.get("what") == "dunk"]
        made = lambda ds: sum(1 for d in ds if d.get("word") == "IN")
        print("  SANDBOX: throws in %d / %d%s, dunks %d / %d; %d hand-backs (%s)" % (
            made(throws), len(throws), (" (%s)" % pct(made(throws), len(throws))) if throws else "", made(dunks), len(dunks),
            sum(1 for d in self.sandbox if d.get("do") == "ball"),
            ", ".join("%s %d" % (w, sum(1 for d in self.sandbox if d.get("do") == "ball" and d.get("why") == w))
                      for w in ("key", "goal", "dead", "spot", "class", "foes")
                      if any(d.get("do") == "ball" and d.get("why") == w for d in self.sandbox)) or "-"))
        if throws:
            words = {}
            for d in throws:
                words[d.get("word")] = words.get(d.get("word"), 0) + 1
            print("    throws: " + ", ".join("%s %d" % (w, n) for w, n in sorted(words.items(), key=lambda x: -x[1])))
            for key, label in (("role", "robot"), ("spot", "spot"), ("foes", "opponents")):
                groups = {}
                for d in throws:
                    groups.setdefault(d.get(key, "?"), []).append(d)
                print("    by %s: " % label + ", ".join("%s %d/%d" % (k, made(v), len(v)) for k, v in groups.items()))
            misses = [d for d in throws if d.get("word") in ("SHORT", "LONG", "WIDE")]
            if misses:
                print("    misses came down on average %s m long (- short), %s m to the side; held throws %d, aimed %d, "
                      "past the arm's reach %d" % (num(mean([d.get("along", 0.0) for d in misses])),
                      num(mean([abs(d.get("side", 0.0)) for d in misses])), sum(1 for d in throws if d.get("real")),
                      sum(1 for d in throws if d.get("real") is False), sum(1 for d in throws if d.get("reach"))))
        passes = sum(1 for d in res if d.get("word") == "PASS")
        changes = [d for d in self.sandbox if d.get("do") in ("class", "foes", "spot")]
        print("    %d throws away from the hole; %d changes of robot / opponents / spot" % (passes, len(changes)))

    def stat_rows(self, rs):
        """Rows of (label, value) for a group of robots: one robot, or totals over several (per robot in brackets)."""
        n = len(rs)

        def tot(f):
            return sum(f(r) for r in rs)

        def cnt(f, digits=0):
            v = tot(f)
            if n <= 1:
                return ("%." + str(digits) + "f") % v
            return ("%." + str(digits) + "f (%." + str(max(digits, 1)) + "f)") % (v, v / n)

        carries = [c for r in rs for c in r.carries]
        passes = [p for r in rs for p in r.passes]
        comp = [p for p in passes if p["outcome"] == "complete"]
        shots = [s for r in rs for s in r.shots]
        dunks = [d for r in rs for d in r.dunks]
        given = [h for r in rs for h in r.hits_given]
        taken = [h for r in rs for h in r.hits_taken]
        tackles = [t for r in rs for t in r.tackles]
        speeds = [v for r in rs for v in r.speeds]

        def shots_by(how):
            s = [x for x in shots if x["how"] == how]
            if not s:
                return None
            return "%d/%d at %.0f m" % (sum(1 for x in s if x["outcome"] == "made"), len(s), mean([x["dist"] for x in s]))

        rows = [
            ("time on the ball", cnt(lambda r: sum(c["dur"] for c in r.carries), 1) + " s"),
            ("carries", cnt(lambda r: len(r.carries))),
            ("  got it: catch/intercept/pickup/block/steal", " / ".join(
                "%d" % sum(1 for c in carries if c["start"] == k) for k in ("catch", "intercept", "pickup", "block", "steal"))),
            ("  carried, avg / longest", "%s / %s m" % (avg([c["path"] for c in carries]),
                                                        num(max([c["path"] for c in carries])) if carries else "-")),
            ("  gained toward goal, avg", "%s m" % avg([c["fwd"] for c in carries])),
            ("  ended: pass/shot/dunk/fumble/stolen/dead", " / ".join(
                "%d" % sum(1 for c in carries if c["end"] == k) for k in ("pass", "shot", "dunk", "fumble", "stolen", "dead"))),
            ("passes thrown", cnt(lambda r: len(r.passes))),
            ("  completed", "%d (%s)" % (len(comp), pct(len(comp), len(passes)))),
            ("  intercepted", "%d" % sum(1 for p in passes if p["outcome"] == "intercepted")),
            ("  loose (kept / lost)", "%d / %d" % (sum(1 for p in passes if p["outcome"] == "loose, kept"),
                                                   sum(1 for p in passes if p["outcome"] == "loose, lost"))),
            ("  completed dist, avg / max", "%s / %s m" % (avg([p["dist"] for p in comp]),
                                                           num(max([p["dist"] for p in comp])) if comp else "-")),
            ("throws at the hole", cnt(lambda r: len(r.shots))),
            ("  made / missed / blocked", "%d / %d / %d" % tuple(sum(1 for s in shots if s["outcome"] == o) for o in ("made", "missed", "blocked"))),
            ("  dist made / missed", "%s / %s m" % (avg([s["dist"] for s in shots if s["outcome"] == "made"]),
                                                   avg([s["dist"] for s in shots if s["outcome"] != "made"]))),
        ]
        for how in ("exact", "held", "bot arc"):
            v = shots_by(how)
            if v:
                rows.append(("  %s throws made" % how, v))
        inh = [x["inherit"] for x in shots if x.get("inherit") is not None]
        if inh:
            rows.append(("  run-up added, avg / max", "%s / %s m/s" % (avg(inh), num(max(inh)))))
        if any(x.get("falling") for x in shots):
            rows.append(("  let go on the way down", "%d" % sum(1 for x in shots if x.get("falling"))))
        rows += [
            ("fakes", cnt(lambda r: r.fakes)),
            ("dunks made / tried", "%d / %d%s" % (sum(1 for d in dunks if d == "made"), len(dunks),
                                                  " (%d stuffed)" % dunks.count("stuffed") if "stuffed" in dunks else "")),
            ("hits given: blew apart", cnt(lambda r: sum(1 for h in r.hits_given if h.get("hard")))),
            ("  bumps", cnt(lambda r: sum(1 for h in r.hits_given if not h.get("hard")))),
            ("  impact apart / bump", "%s / %s" % (avg([h.get("impact", 0) for h in given if h.get("hard")]),
                                                   avg([h.get("impact", 0) for h in given if not h.get("hard")]))),
            ("  of them slams", "%d" % sum(1 for h in given if h.get("slam"))),
            ("hits taken: blown apart", cnt(lambda r: sum(1 for h in r.hits_taken if h.get("hard")))),
            ("  bumped", cnt(lambda r: sum(1 for h in r.hits_taken if not h.get("hard")))),
            ("  fumbles", cnt(lambda r: r.fumbles)),
            ("tackles", cnt(lambda r: len(r.tackles))),
            ("  apart / bump / strip / steal / clash / miss", " / ".join("%d" % tackles.count(o) for o in (
                "blew apart", "bump", "strip", "steal", "clash", "missed"))),
            ("  lost the ball: stripped / stolen", "%d / %d" % (tot(lambda r: r.melee.get("stripped", 0)),
                                                                tot(lambda r: r.melee.get("stolen", 0)))),
            ("with the ball: spin / dash / truck", " / ".join("%d" % tot(lambda r, k=k: r.moves.get(k, 0))
                                                              for k in ("spin", "dash", "truck"))),
            ("  truck hits", cnt(lambda r: r.melee.get("truck_hits", 0))),
            ("ball-hand switches: run / spin", "%d / %d" % (tot(lambda r: r.melee.get("hand_run", 0)),
                                                            tot(lambda r: r.melee.get("hand_spin", 0)))),
            ("jumps", cnt(lambda r: r.jumps)),
            ("abilities used", cnt(lambda r: r.abilities)),
            ("sprinting", cnt(lambda r: r.sprint_t, 0) + " s  " + pct(tot(lambda r: r.sprint_t), tot(lambda r: r.play_t))),
            ("winded", cnt(lambda r: r.winded_t, 0) + " s"),
            ("speed avg / top", "%s / %s m/s" % (avg(speeds), num(max([r.top for r in rs] or [0])))),
        ]
        return rows

    def player_table(self, people, bots):
        cols = [(r.short(), [r]) for r in sorted(people, key=lambda r: r.id)]
        if bots:
            cols.append(("bots: total (each)", bots))
        if not cols:
            return
        print()
        print("  " + ("Per person, and the bots" if people and bots else ("Per person" if people else "The bots")))
        self.table(cols, self.stat_rows)

    def type_table(self):
        cols = []
        for role in ("crusher", "dasher", "hopper"):
            rs = [r for r in self.robots.values() if r.role == role]
            if rs:
                cols.append(("%s x%d: total (each)" % (role, len(rs)), rs))
        if not cols:
            return
        print()
        print("  Robot types (everyone playing each type)")

        def rows(rs):
            keep = ("time on the ball", "carries", "  carried, avg / longest", "passes thrown", "  completed",
                    "throws at the hole", "  run-up added, avg / max", "fakes",
                    "  made / missed / blocked", "dunks made / tried", "hits given: blew apart", "  bumps",
                    "  impact apart / bump", "  of them slams", "hits taken: blown apart", "  bumped", "  fumbles", "tackles",
                    "  apart / bump / strip / steal / clash / miss", "  lost the ball: stripped / stolen",
                    "with the ball: spin / dash / truck", "  truck hits", "abilities used", "sprinting", "speed avg / top")
            return [x for x in self.stat_rows(rs) if x[0] in keep]

        self.table(cols, rows)

    def table(self, cols, rowf):
        rows = [rowf(rs) for _, rs in cols]
        labels = []
        for r in rows:    # every row any column has, in order (some only show up where there's something to say)
            for k, (lab, _) in enumerate(r):
                if lab not in labels:
                    before = r[k - 1][0] if k > 0 else None
                    labels.insert(labels.index(before) + 1 if before in labels else len(labels), lab)
        data = [dict(r) for r in rows]
        w0 = max(len(l) for l in labels) + 2
        ws = [max([len(h)] + [len(d.get(l, "-")) for l in labels]) + 2 for (h, _), d in zip(cols, data)]
        print("    " + "".ljust(w0) + "".join(h.rjust(w) for (h, _), w in zip(cols, ws)))
        for lab in labels:
            print("    " + lab.ljust(w0) + "".join(d.get(lab, "-").rjust(w) for d, w in zip(data, ws)))

    def event_at(self, t, who, types):
        return next((e for e in self.ev if abs(e["t"] - t) < 0.002 and e.get("who") == who and e.get("type") in types), None)

    def input_table(self, people):
        if not any(r.inputs for r in people):
            return
        print()
        print("  Inputs (people)")
        for r in sorted(people, key=lambda r: r.id):
            ins = r.inputs
            throws = [d for d in ins if d.get("k") == "throw"]
            downs = [d for d in throws if d.get("down")]
            thrown = []
            lost = 0
            faked = 0
            dunked = 0
            for k, d in enumerate(throws):
                if not d.get("down") or not d.get("ball"):
                    continue
                if self.event_at(d["t"], r.id, ("dunk_start",)):
                    dunked += 1   # pressed in the air by the hole
                    continue
                up = next((u for u in throws[k + 1:] if not u.get("down")), None)
                hit = self.event_at(up["t"], r.id, ("pass", "shot")) if up else None
                t1 = up["t"] if up else float("inf")
                if hit is None and any(e.get("type") == "fake" and e.get("who") == r.id and d["t"] <= e["t"] <= t1
                                       for e in self.ev):
                    faked += 1    # held to the bottom of the meter: called off, ball kept
                elif hit is None:
                    lost += 1     # bumped or blown apart mid wind-up, or the ball went dead
                else:
                    thrown.append((up, hit))
            on = {}
            for d, _ in thrown:
                a = d.get("aim") or {}
                k = "hole" if a.get("hole") else ("mate" if a.get("mate", -1) >= 0 else
                                                  ("foe" if a.get("who", -1) >= 0 else ("surface" if a.get("surface") else "air")))
                on[k] = on.get(k, 0) + 1
            held = [h.get("power", 0) for d, h in thrown if h.get("real")]
            tk = [d for d in ins if d.get("k") == "tackle"]
            print("    %s" % r.name())
            print("      throw presses %d (%d without the ball): %d throws, %d dunks, %d fakes, %d wind-ups lost (bumped or "
                  "hit before letting go)" % (len(downs), sum(1 for d in downs if not d.get("ball")), len(thrown), dunked,
                                              faked, lost))
            if thrown:
                print("      crosshair at release: " + ", ".join("%s %d" % (k, v) for k, v in sorted(on.items(), key=lambda x: -x[1]))
                      + ("   held-power throws %d, avg power %.2f (%d let go on the way down)" % (
                          len(held), mean(held), sum(1 for d, h in thrown if h.get("real") and d.get("falling")))
                         if held else ""))
            print("      melee presses %d (%d with the ball: spin / dash / truck), ability %d, jump %d" % (
                len(tk), sum(1 for d in tk if d.get("ball")), sum(1 for d in ins if d.get("k") == "ability"),
                sum(1 for d in ins if d.get("k") == "jump")))
            if r.person:
                print("      sprint held %.0f s of %.0f s in play" % (r.sprint_button_t, r.play_t))

    def score_list(self):
        print()
        if not self.goals:
            print("  Scores: none")
            return
        print("  Scores")
        for g, ch in self.goals:
            by = self.robots.get(g.get("by"))
            head = "    %s  %s +%d %s by %s" % (mmss(g["t"]), TEAM[g.get("team", 0)], g.get("points", 0),
                                               {"dunk": "DUNK", "throw": "throw", "own": "OWN GOAL"}.get(g.get("kind"), g.get("kind")),
                                               by.short() if by else "?")
            if ch is None:
                print(head)
                continue
            last = ch["carries"][-1]
            shot = ""
            if g.get("kind") == "dunk":
                shot = "dunked"
            else:
                se = last.get("end_e")
                if se is not None and se.get("type") == "shot":
                    shot = "shot from %.1f m (%s)" % (se.get("dist", 0), "bot arc" if se.get("real") is None
                                                       else ("held power" if se.get("real") else "exact"))
                elif se is not None and se.get("type") == "pass":
                    shot = "a pass that went in"
            print(head + ": %d pass%s, %d robot%s, carried %s m (%s m toward goal), %.1f s from %s %s%s" % (
                ch["passes"], "" if ch["passes"] == 1 else "es", len(ch["who"]), "" if len(ch["who"]) == 1 else "s",
                num(ch["path"], 0), num(ch["fwd"], 0), g["t"] - ch["t0"],
                {"pickup": "a pickup", "intercept": "an interception", "block": "a block", "catch": "a catch"}.get(ch["start"], ch["start"]),
                "%s m from the hole" % num(ch["from"], 0) if ch["from"] is not None else "", ", " + shot if shot else ""))
            print("          " + self.chain_text(ch))
        solo = sum(1 for g, ch in self.goals if ch is not None and ch["passes"] == 0)
        print("    %d of %d scores had no pass in the possession before them" % (solo, len(self.goals)))

    def play_calls(self):
        """The set plays people called (scripts/play_log.gd: play_call, call_start, call_end, call_scored)."""
        calls = [e for e in self.ev if e.get("type") == "play_call"]
        if not calls:
            return
        print()
        print("  Set plays called (1-4 / the d-pad)")
        ends = [e for e in self.ev if e.get("type") == "call_end"]
        for c in ("lob", "screen", "spread", "long"):
            n = sum(1 for e in calls if e.get("call") == c)
            if n == 0:
                continue
            ran = sum(1 for e in self.ev if e.get("type") == "call_start" and e.get("call") == c)
            ce = [e for e in ends if e.get("call") == c]
            done = sum(1 for e in ce if e.get("done"))
            pts = sum(e.get("points", 0) for e in self.ev if e.get("type") == "call_scored" and e.get("call") == c)
            scored = sum(1 for e in self.ev if e.get("type") == "call_scored" and e.get("call") == c)
            why = {}
            for e in ce:
                if not e.get("done"):
                    why[e.get("why") or "-"] = why.get(e.get("why") or "-", 0) + 1
            who = sorted(set(e.get("who") for e in calls if e.get("call") == c))
            print("    %-8s called %d (%s), run by the bots %d, did its job %d, scored %d (%d points), %.1f s each%s"
                  % (
                {"long": "GO LONG"}.get(c, c.upper()), n,
                ", ".join(self.robots[i].short() if i in self.robots else str(i) for i in who), ran, done, scored, pts,
                mean([e.get("secs", 0.0) for e in ce]) if ce else 0.0,
                "; fell through: " + ", ".join("%s %d" % (k, v) for k, v in sorted(why.items())) if why else ""))

    def chain_text(self, ch):
        """A possession step by step: who had the ball, how far they carried it, and how it got to the next one."""
        parts = []
        cs = ch["carries"]
        for k, c in enumerate(cs):
            rb = self.robots.get(c["who"])
            who = rb.short() if rb else "?"
            if k == 0:
                lead = {"pickup": "picked up by", "intercept": "intercepted by", "block": "blocked by", "steal": "stolen by",
                        "catch": "caught by"}.get(c["start"], c["start"])
            else:
                prev = cs[k - 1]
                if prev["end"] == "pass":
                    d = num(flat(prev["p1"], c["p0"]), 0)
                    lead = ("pass %s m to" % d) if c["start"] == "catch" else ("loose pass %s m, picked up by" % d)
                elif prev["end"] == "shot":
                    lead = "missed shot, rebound to"
                elif prev["end"] == "fumble":
                    lead = "fumble, recovered by"
                elif prev["end"] == "stolen":
                    lead = "stolen by"
                elif prev["end"] == "dunk":
                    lead = "dunk stopped, recovered by"
                else:
                    lead = prev["end"] + ", then"
            parts.append("%s %s %s m" % (lead, who, num(c["path"], 0)))
        last = cs[-1]
        e = last.get("end_e") or {}
        if last["end"] == "shot":
            parts.append("shot %s m" % num(e.get("dist"), 1))
        elif last["end"] in ("dunk", "pass"):
            parts.append(last["end"])
        return " > ".join(parts)

    def possessions(self):
        if not self.chains:
            return
        print()
        print("  Possessions (one team's carries in a row)")
        ch = self.chains
        print("    %d possessions, %.1f s and %.1f passes each on average; ended: %s" % (
            len(ch), mean([c["t1"] - c["t0"] for c in ch]), mean([c["passes"] for c in ch]),
            ", ".join("%s %d" % (k, sum(1 for c in ch if c["end"] == k))
                      for k in ("score", "missed shot", "dunk stopped", "fumble", "stolen", "pass lost", "dead ball", "time", "lost")
                      if any(c["end"] == k for c in ch))))
        for label, f in (("no pass", lambda c: c["passes"] == 0), ("1 pass", lambda c: c["passes"] == 1),
                         ("2+ passes", lambda c: c["passes"] >= 2)):
            part = [c for c in ch if f(c)]
            if part:
                sc = sum(1 for c in part if c["end"] == "score")
                print("    %-10s %3d possessions, %2d scored (%s), %.1f m carried each" % (
                    label, len(part), sc, pct(sc, len(part)), mean([c["path"] for c in part])))
        for team in (0, 1):
            part = [c for c in ch if c["team"] == team]
            if part:
                print("    %-6s %d possessions, %d scored, %.1f passes each" % (
                    TEAM[team], len(part), sum(1 for c in part if c["end"] == "score"), mean([c["passes"] for c in part])))

    def field(self):
        snaps = [s for s in self.snaps if s.get("ph") == "play"]
        if not snaps:
            return
        print()
        print("  Field use (play time only; the field is %.0f m long incl. ramps and decks, %.0f m wide)" % (2 * self.back, 2 * self.hw))
        third = 2 * self.back / 3
        lane_w = 2 * self.hw / 5

        def zone(p, team):
            z = p[2] * side(team)
            return 0 if z < -third / 2 else (2 if z > third / 2 else 1)

        def lane(p):
            return min(4, max(0, int((p[0] + self.hw) / lane_w)))

        groups = {"people": [], "bots": [], "everyone": [], "carrier": [], "ball": []}
        ramp = {"everyone": 0, "carrier": 0}
        width = {0: [], 1: []}
        length = {0: [], 1: []}
        near = []
        for s in snaps:
            r = s["r"]
            for x in r:
                rb = self.robots.get(x["i"])
                if rb is None or x["p"] is None:
                    continue
                item = (x["p"], rb.team)
                groups["everyone"].append(item)
                groups["people" if rb.cam else "bots"].append(item)
                if abs(x["p"][2]) > self.half_len:
                    ramp["everyone"] += 1
                if x.get("b"):
                    groups["carrier"].append(item)
                    if abs(x["p"][2]) > self.half_len:
                        ramp["carrier"] += 1
                    opp = [y for y in r if self.team_of(y["i"]) != rb.team and y.get("s") not in ("down", "getup")]
                    if opp:
                        near.append(min(flat(x["p"], y["p"]) for y in opp))
            h = s["ball"].get("h", -1)
            if h is not None and h >= 0:
                groups["ball"].append((s["ball"]["p"], self.team_of(h)))
            for team in (0, 1):
                xs = [x["p"][0] for x in r if self.team_of(x["i"]) == team]
                zs = [x["p"][2] for x in r if self.team_of(x["i"]) == team]
                if xs:
                    width[team].append(max(xs) - min(xs))
                    length[team].append(max(zs) - min(zs))
        names = ["own", "middle", "attack"]
        print("    thirds along the length, by each robot's own attack direction (own end / middle / attacking end):")
        for g in ("everyone", "people", "bots", "carrier"):
            v = groups[g]
            if not v:
                continue
            c = [0, 0, 0]
            for p, team in v:
                c[zone(p, team)] += 1
            print("      %-9s %s" % (g, "   ".join("%s %s" % (names[i], pct(c[i], len(v))) for i in range(3))))
        print("    five lanes across (each %.1f m wide, x from -%.1f to %.1f):" % (lane_w, self.hw, self.hw))
        for g in ("everyone", "people", "bots", "carrier"):
            v = groups[g]
            if not v:
                continue
            c = [0] * 5
            for p, _ in v:
                c[lane(p)] += 1
            print("      %-9s %s" % (g, "  ".join("%4s" % pct(c[i], len(v)) for i in range(5))))
        uni = 2 * self.hw / math.sqrt(12)
        print("    x-spread (std of x): everyone %.1f m, carriers %.1f m   (spread evenly over the width: %.1f m)" % (
            std([p[0] for p, _ in groups["everyone"]]), std([p[0] for p, _ in groups["carrier"]]), uni))
        print("    z-spread (std of z): everyone %.1f m, carriers %.1f m" % (
            std([p[2] for p, _ in groups["everyone"]]), std([p[2] for p, _ in groups["carrier"]])))
        print("    a team spans %.1f m across and %.1f m along on average; on a ramp or deck: everyone %s, carriers %s" % (
            mean(width[0] + width[1]), mean(length[0] + length[1]), pct(ramp["everyone"], len(groups["everyone"])),
            pct(ramp["carrier"], len(groups["carrier"]))))
        carries = [c for c in self.carries if c["path"] > 0]
        across, along = sum(c["across"] for c in carries), sum(c["along"] for c in carries)
        mx = mz = 0.0
        prev = None
        for s in snaps:
            if prev is not None and s["t"] - prev["t"] < 2 * self.snap_every:
                for a, b in zip(prev["r"], s["r"]):
                    if a["p"] and b["p"]:
                        mx += abs(b["p"][0] - a["p"][0])
                        mz += abs(b["p"][2] - a["p"][2])
            prev = s
        print("    movement across / along the length: everyone %s / %s, carriers %s / %s   (of the metres covered)" % (
            pct(mx, mx + mz), pct(mz, mx + mz), pct(across, across + along), pct(along, across + along)))
        if near:
            print("    nearest standing opponent to the carrier: %.1f m on average, under 3 m %s of the time" % (
                mean(near), pct(sum(1 for d in near if d < 3.0), len(near))))
        passes = [p for r in self.robots.values() for p in r.passes if p["dir"] is not None and p["outcome"] in ("complete", "intercepted")]
        if passes:
            print("    passes that reached someone (%d): forward %s, sideways %s, back %s   (by the bigger of the "
                  "move across and the move toward goal)" % (
                      len(passes), pct(sum(1 for p in passes if p["dir"] == "forward"), len(passes)),
                      pct(sum(1 for p in passes if p["dir"] == "sideways"), len(passes)),
                      pct(sum(1 for p in passes if p["dir"] == "back"), len(passes))))


# --- the session ---

def report(path):
    lines = load(path)
    head, matches = split_matches(lines)
    folder = os.path.dirname(path)
    print("Session", os.path.basename(folder), "  ", path)
    if head:
        git = head.get("git") or {}
        print("  started %s, Godot %s, %s%s, window %s" % (
            head.get("date", "?"), head.get("godot", "?"),
            ("commit %s on %s" % (str(git.get("commit", "?"))[:9], git.get("branch", "?"))) if git else "no git",
            "", "x".join(str(int(v)) for v in head.get("window", [])) or "?"))
        if head.get("args"):
            print("  args: " + " ".join(head["args"]))
        a = head.get("arena", {})
        if a:
            print("  arena: flat %.0f m long, %.0f m wide, ramps to a deck %.1f m up, %.0f m between the holes" % (
                2 * a.get("HALF_LEN", 0), 2 * a.get("HALF_WID", 0), a.get("RAMP_H", 0),
                2 * (a.get("LIP_Z", 0) + a.get("HOLE_IN", 0))))
    if not matches:
        print("  no matches recorded")
        return
    for m in matches:
        Match(head, m).report()
    quit_line = next((d for d in lines if d.get("log") == "quit"), None)
    print()
    print("  closed: %s" % (quit_line.get("how") if quit_line else "no quit line (the game crashed, or is still running)"))


def resolve(arg):
    """A log.jsonl path for a session name, a session folder, its log.jsonl, or a folder of sessions."""
    for cand in (arg, os.path.join(BASE, arg)):
        if os.path.isfile(cand):
            return cand
        if os.path.isdir(cand):
            if is_session(cand):
                return os.path.join(cand, "log.jsonl")
            inner = sessions(cand)
            if inner:
                return os.path.join(cand, inner[0], "log.jsonl")
    return None


def main():
    args = sys.argv[1:]
    if args and args[0] == "--list":
        base = args[1] if len(args) > 1 else BASE
        for s in sessions(base):
            lines = load(os.path.join(base, s, "log.jsonl"))
            ms = [d for d in lines if d.get("log") == "match"]
            ends = [d for d in lines if d.get("log") == "end"]
            people = sorted(set("%s %s" % (r.get("tag"), r.get("role")) for d in ms for r in d.get("robots", []) if r.get("person")))
            print("%s   %d match%s   %s   %s" % (s, len(ms), "" if len(ms) == 1 else "es",
                                              ", ".join("%d-%d" % tuple(e.get("score", [0, 0])) for e in ends) or "-",
                                              ", ".join(people) or "bots only"))
        return
    if args:
        path = resolve(args[0])
        if path is None:
            sys.exit("No such session: %s" % args[0])
    else:
        all_s = sessions()
        if not all_s:
            sys.exit("No sessions recorded yet under %s. They are written while people play in a window." % BASE)
        path = os.path.join(BASE, all_s[0], "log.jsonl")
    report(path)


if __name__ == "__main__":
    main()

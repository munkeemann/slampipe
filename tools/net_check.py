"""Online play, end to end on this PC: a host and a client, two headless games talking over 127.0.0.1, and a third
game of a different build that must be turned away. Prints PASS or FAIL for each thing online play has to do and
exits 1 when anything failed.

    python tools/net_check.py [--godot=PATH] [--port=N] [--keep=DIR]     (or set GODOT to the Godot console exe)

What runs (under a minute):
  host     --host --humans=2 --start-when=2 --net-test --net-goal-at=20 --shot-power=150 --pass-speed=170
           --speed-scale=130 --accel-ramp=1.5 --restart=inbound --inv-time=1.5 --chute-wait=4 --kick-time=4
           --kick-onside=12 --sacks=0 --burst=0 --jump-balls=off
                                                            two people on the host's couch (bots play them); 20 s
                                                            in, the ball is dropped into a hole (so there's a goal);
                                                            the host's own shot power, pass speed, pace, restart
                                                            (the inbound chute, its own numbers) and contact rules
                                                            (sacks and the pick-six burst off, lead blocks on), jump
                                                            balls off
  client   --join=127.0.0.1 --humans=2 --net-test --leave-after=goal --net-pick=crusher --shot-power=110
           --pass-speed=190 --speed-scale=160 --accel-ramp=2.5 --restart=classic --inv-time=0.5 --chute-wait=2
           --kick-time=7 --sacks=1 --blocks=0 --burst=1 --jump-balls=on
                                                            two people on the client's couch; the first one joins,
                                                            picks the heavy through the host, then the second joins;
                                                            the first one's robot sprints to its own end for 1.5 s
                                                            once play starts (sending the try-out modes on, with
                                                            its own numbers), then calls SPREAD (up to 3 times)
                                                            while its team has the ball, and BLITZ once while the
                                                            other team has it (a defence: the same key as LOB)
  stranger --join=127.0.0.1 --net-build=0000000             a game of another build, a few seconds in
  host2, client2 (the next port)                            a rematch 5 s into the match, then the host quits
The host starts once the client's two spots are taken; the client leaves 12 s after the first goal (up to 15 s later
if it hasn't made its calls yet: its team restarts with the ball after a goal against it), stops 2 s after leaving, and
the host stops 6 s after that (--net-test). They log "net: H ..." / "net: C ..." lines (positions every
10 host ticks, goals, who plays which robot), which this reads. --keep=DIR keeps the logs there.

Checks:
  connects          the client gets in (welcome) and the host lets it in (ok)
  robots            the client's two people play two robots on the host (athlete N <- net<id>:fake0 / fake1)
  pick              the client's first person picked the heavy on the host's join screen and plays it in the host's
                    match (the bots filled round it), and the client's match has the host's line-ups
  ball              the host's Shot power and Pass speed rule: the client's match (its mirror, its own bots) has the
                    host's numbers, not its own settings
  pace              the same for the host's Developer pace (Speed and acceleration ramp)
  restart           the host's restart after a score (Settings > Developer, RESTART: Inbound, its invincible time
                    and chute wait, the kickoff's time and onside distance) is the client's match's too, not its own
                    settings (Classic, 0.5 s, 2 s, 7 s); and the goal's restart there is the inbound chute: the
                    client's match opens it ("chute_open") and its ball comes up out of it
  rules             the host's contact rules (Settings > Developer: sacks, lead blocks, pick-six burst and their
                    numbers) are the client's match's too, not its own settings
  jump              so is the host's jump-ball rule (Settings > Developer, DEFENCE: Jump balls, tip margin, timing;
                    the client's own setting is on, the host's off)
  input             the client's sprint moves its robot on the host (more than 3 m toward its own end)
  modes             a person's own try-out modes (Settings > Developer: directional passing and tackles, and their
                    hoop wedge, teammate cone and contact arc) reach the host in their input
  call              the client's set play call reaches the host: it counts there (a "play_call" event from the
                    client's robot) and the host's bots take it up ("call_start", with the bots in it); back on the
                    client, the host's play_call events play its chirp, once each (call_spread), and so do the
                    formations called while lined up for a kickoff ("kick_call": the client has a robot on each team,
                    so every one is a team of its own)
  defence           the client's defensive call (BLITZ, without the ball) reaches the host: it counts there (a
                    "def_call" event from the client's robot, call blitz); back on the client, the host's def_call
                    event plays LOB's chirp (call_lob), once
  mirror            the client's robots, ball and score match the host's at the same host tick (within 2 cm)
  goal              the host's goals reach the client (the same tick and kind), with their sounds and a replay
  leave             the client leaving hands its robots to bots on the host, and they play on (still moving)
  version           the other build is turned away with "update your game", and never gets a robot
  rematch           (a second host and client on the next port) the host's rematch starts on the client too, with
                    its robot, and its picture matches the host's
  host quit         then the host quitting mid-match sends the client back to its menu, told "The host closed the
                    game."
  errors            no engine or script errors in any of the games
  bandwidth         what the host sends one client, on average, in kB/s (must stay under 100)
"""
import os
import re
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", os.path.expanduser(r"~\OneDrive\Documents\Godot\Godot_v4.7.1-stable_win64_console.exe"))
TOL = 0.02          # m: the mirror's positions against the host's (snapshots round to 1 mm)
SPRINT_MIN = 3.0    # m: how far the client's sprint must move its robot on the host
LIMIT = 240         # s: the longest a game may run before it's stopped


def arg(name, default):
    for a in sys.argv[1:]:
        if a.startswith("--%s=" % name):
            return a.split("=", 1)[1]
    return default


def launch(godot, args, log_path):
    """Starts a headless game with these user args, its output going to log_path."""
    f = open(log_path, "w", encoding="utf-8", errors="replace")
    p = subprocess.Popen([godot, "--headless", "--path", ROOT, "--"] + args, stdout=f, stderr=subprocess.STDOUT,
                         cwd=ROOT)
    p._log = f
    p._path = log_path
    return p


def broken(path):
    """The game couldn't load its scripts (it would never quit by itself)."""
    with open(path, encoding="utf-8", errors="replace") as f:
        return "Failed to load script" in f.read()


def finish(p, limit):
    """Waits for a game to quit by itself; stops it after limit seconds, or once its scripts failed to load (it's one
    this script started)."""
    end = time.time() + limit
    while p.poll() is None:
        if time.time() > end or broken(p._path):
            p.kill()
            p.wait()
            break
        time.sleep(0.5)
    p._log.close()
    return p.returncode


def lines(path, tag):
    with open(path, encoding="utf-8", errors="replace") as f:
        return [l.rstrip("\n") for l in f if l.startswith("net: %s " % tag) or l.startswith("smoke:")]


POS = re.compile(r"net: [HC] pos t=(\d+) ph=(\d+) s=(\d+)-(\d+) a=(\S+) b=(\S+)")


def positions(ls):
    """host tick -> (phase, [athlete positions], ball position, score)."""
    out = {}
    for l in ls:
        m = POS.match(l)
        if m:
            athletes = [tuple(map(float, x.split(","))) for x in m.group(5).split(";")]
            out[int(m.group(1))] = (int(m.group(2)), athletes, tuple(map(float, m.group(6).split(","))),
                                   (int(m.group(3)), int(m.group(4))))
    return out


def find(ls, pattern):
    r = re.compile(pattern)
    for l in ls:
        m = r.search(l)
        if m:
            return m
    return None


def since(ls, text):
    """The lines after the first one containing text (none when no line does)."""
    for i, l in enumerate(ls):
        if text in l:
            return ls[i + 1:]
    return []


def find_all(ls, pattern):
    r = re.compile(pattern)
    return [m for m in (r.search(l) for l in ls) if m]


def main():
    godot = arg("godot", GODOT)
    port = int(arg("port", "7791"))
    keep = arg("keep", "")
    out = keep or tempfile.mkdtemp(prefix="net_check_")
    os.makedirs(out, exist_ok=True)
    host_log, client_log, stranger_log, host2_log, client2_log = (os.path.join(out, n) for n in (
        "host.log", "client.log", "stranger.log", "host2.log", "client2.log"))
    t0 = time.time()
    host = launch(godot, ["--host", "--humans=2", "--start-when=2", "--net-test", "--net-goal-at=20", "--port=%d" % port,
                          "--shot-power=150", "--pass-speed=170", "--speed-scale=130", "--accel-ramp=1.5",
                          "--restart=inbound", "--inv-time=1.5", "--chute-wait=4", "--kick-time=4", "--kick-onside=12",
                          "--sacks=0", "--burst=0", "--jump-balls=off", "--quit-after=%d" % (LIMIT - 20)], host_log)
    time.sleep(2.0)
    client = launch(godot, ["--join=127.0.0.1", "--port=%d" % port, "--humans=2", "--net-test", "--leave-after=goal",
                            "--net-pick=crusher", "--shot-power=110", "--pass-speed=190", "--speed-scale=160",
                            "--accel-ramp=2.5", "--restart=classic", "--inv-time=0.5", "--chute-wait=2", "--kick-time=7",
                            "--sacks=1", "--blocks=0", "--burst=1", "--jump-balls=on",
                            "--quit-after=%d" % (LIMIT - 30)], client_log)
    time.sleep(6.0)
    stranger = launch(godot, ["--join=127.0.0.1", "--port=%d" % port, "--net-build=0000000", "--quit-after=8"],
                      stranger_log)
    finish(stranger, 60)
    # Meanwhile on the next port: a host that starts a rematch 5 s into the match, then quits while a client plays on.
    host2 = launch(godot, ["--host", "--start-when=1", "--net-test", "--net-rematch-at=5", "--port=%d" % (port + 1),
                           "--quit-after=16"], host2_log)
    time.sleep(2.0)
    client2 = launch(godot, ["--join=127.0.0.1", "--port=%d" % (port + 1), "--humans=1", "--net-test",
                             "--quit-after=20"], client2_log)
    finish(client2, 60)
    finish(host2, 60)
    finish(client, LIMIT)
    finish(host, LIMIT)
    secs = time.time() - t0
    H, C, S = lines(host_log, "H"), lines(client_log, "C"), lines(stranger_log, "C")
    hp, cp = positions(H), positions(C)
    results = []

    def check(name, ok, detail):
        results.append(ok)
        print("%s  %-10s %s" % ("PASS" if ok else "FAIL", name, detail))

    # connects
    welcome = find(C, r"welcome, id (\d+)")
    my_id = welcome.group(1) if welcome else "?"
    host_ok = find(H, r"peer %s ok" % my_id)
    check("connects", welcome is not None and host_ok is not None,
          "client got in as peer %s" % my_id if welcome else "no welcome on the client")

    # robots
    start = find(H, r"match 1 start.*")
    mine = [int(x) for l in H for x in re.findall(r"athlete (\d+) <- net%s:fake\d" % my_id, l)]
    cmine = find(C, r"match 1 start at tick \d+, my athletes \[([\d, ]*)\]")
    cl = [int(x) for x in cmine.group(1).split(",")] if cmine and cmine.group(1).strip() else []
    check("robots", len(mine) == 2 and sorted(mine) == sorted(cl),
          "host: athletes %s play for the client; client: its athletes %s" % (mine, cl))

    # pick
    lineup = r"line-ups orange ([a-z]+,[a-z]+,[a-z]+) teal ([a-z]+,[a-z]+,[a-z]+)"
    picked = find(C, r"test: fake0 plays (\w+) on the host's join screen")
    hpick = find(H, r"athlete (\d+) <- net%s:fake0 \(P\d, (\w+)\)" % my_id)
    hl = find(H, r"match 1 start, seed \d+, shot power [\d.]+, pass speed [\d.]+, " + lineup)
    cline = find(C, r"match 1 start at tick \d+, my athletes \[[\d, ]*\], shot power [\d.]+, pass speed [\d.]+, " + lineup)
    hteams = (hl.group(1), hl.group(2)) if hl else None
    cteams = (cline.group(1), cline.group(2)) if cline else None
    filled = hteams is not None and hpick is not None and \
        hteams[int(hpick.group(1)) // 3].split(",").count("crusher") == 1
    check("pick", picked is not None and hpick is not None and hpick.group(2) == "crusher" and filled
          and cteams == hteams,
          "the client's fake0 picked %s on the host's join screen; on the host athlete %s plays %s; line-ups host %s, "
          "client %s" % (picked.group(1) if picked else "nothing", hpick.group(1) if hpick else "-",
                         hpick.group(2) if hpick else "-", hteams, cteams))
    # ball settings
    hb = find(H, r"match 1 start, seed \d+, shot power ([\d.]+), pass speed ([\d.]+)")
    cb = find(C, r"match 1 start at tick \d+, my athletes \[[\d, ]*\], shot power ([\d.]+), pass speed ([\d.]+)")
    hv = (float(hb.group(1)), float(hb.group(2))) if hb else None
    cv = (float(cb.group(1)), float(cb.group(2))) if cb else None
    check("ball", hv == (1.5, 1.7) and cv == hv,
          "host's match: shot power %s, pass speed %s; the client's (its own settings 1.1, 1.9): %s, %s"
          % (hv[0] if hv else "?", hv[1] if hv else "?", cv[0] if cv else "?", cv[1] if cv else "?"))
    # pace (the Developer settings)
    hp_ = find(H, r"match 1 start, seed \d+, .*, pace ([\d.]+) \(ramp ([\d.]+) s")
    cp_ = find(C, r"match 1 start at tick \d+, .*, pace ([\d.]+) \(ramp ([\d.]+) s")
    hpv = (float(hp_.group(1)), float(hp_.group(2))) if hp_ else None
    cpv = (float(cp_.group(1)), float(cp_.group(2))) if cp_ else None
    check("pace", hpv == (1.3, 1.5) and cpv == hpv,
          "host's match: pace %s, ramp %s s; the client's (its own settings 1.6, 2.5 s): %s, %s"
          % (hpv[0] if hpv else "?", hpv[1] if hpv else "?", cpv[0] if cpv else "?", cpv[1] if cpv else "?"))
    # restart rules (the restart after a score: the host's inbound chute and its numbers, the kickoff's)
    kre = (r"match 1 restart rules: restart (\w+), invincible ([\d.]+) s \(a pass ends it: (on|off)\), chute wait "
           r"([\d.]+) s, rise ([\d.]+) s, out (\d+) m; kick time ([\d.]+), onside ([\d.]+)")
    hk = find(H, kre)
    ck = find(C, kre)
    hkv = (hk.group(1), float(hk.group(2)), float(hk.group(4)), float(hk.group(7)), float(hk.group(8))) if hk else None
    ckv = (ck.group(1), float(ck.group(2)), float(ck.group(4)), float(ck.group(7)), float(ck.group(8))) if ck else None
    # ... and the goal's restart on the client is the host's: its match opens the chute (the client's own: classic)
    chute_c = find(C, r"event chute_open at host tick (\d+)")
    chute_h = find(H, r"event chute_open at host tick (\d+)")
    check("restart", hkv == ("inbound", 1.5, 4.0, 4.0, 12.0) and ckv == hkv and chute_h is not None
          and chute_c is not None and chute_c.group(1) == chute_h.group(1),
          "host's match: %s; the client's (its own settings classic, 0.5 s, 2 s, 7 s): %s; the chute opened at host "
          "tick %s on the host, %s on the client" % (hkv, ckv, chute_h.group(1) if chute_h else "never",
                                                     chute_c.group(1) if chute_c else "never"))

    # contact rules: the host's, on the client too (its own settings the other way round)
    hr = find(H, r"match 1 contact rules: (.*)$")
    cr = find(C, r"match 1 contact rules: (.*)$")
    want = "sacks off, lead blocks on, pick-six burst off"
    check("rules", hr is not None and cr is not None and hr.group(1).startswith(want) and cr.group(1) == hr.group(1),
          "host's match: %s; the client's (its own: sacks on, lead blocks off, pick-six burst on): %s"
          % (hr.group(1) if hr else "?", cr.group(1) if cr else "?"))

    # the host's jump-ball rule (in the contact rules' line: Match.rules() carries it)
    jre = r"match 1 contact rules: .*jump balls (\w+) \(margin ([\d.]+), window ([\d.]+)\)"
    hr = find(H, jre)
    cr = find(C, jre)
    hrv = hr.groups() if hr else None
    crv = cr.groups() if cr else None
    check("jump", hrv is not None and hrv[0] == "off" and crv == hrv,
          "host's match: jump balls %s; the client's (its own setting on): %s"
          % (" ".join(hrv) if hrv else "?", " ".join(crv) if crv else "?"))

    # input
    test = find(C, r"test: athlete (\d+) sprints to its own end \(z ([+-]\d)\), host ticks (\d+) to (\d+)")
    if test:
        aid, zdir, t_from, t_to = int(test.group(1)), int(test.group(2)), int(test.group(3)), int(test.group(4))
        before = [k for k in sorted(hp) if k <= t_from]
        after = [k for k in sorted(hp) if t_to <= k <= t_to + 30]
        if before and after:
            z0 = hp[before[-1]][1][aid][2]
            z1 = hp[after[-1]][1][aid][2]
            moved = (z1 - z0) * zdir
            check("input", moved > SPRINT_MIN, "athlete %d went %.1f m toward its own end on the host (host ticks "
                  "%d to %d, z %.2f -> %.2f)" % (aid, moved, before[-1], after[-1], z0, z1))
        else:
            check("input", False, "no host positions around ticks %d to %d" % (t_from, t_to))
    else:
        check("input", False, "the client never started its test sprint")
    # the try-out modes
    md = find(H, r"test: athlete (\d+)'s try-out modes on the host: pass (\w+), tackle (\w+), wedge (\d+), cone (\d+), "
                 r"arc (\d+)")
    check("modes", md is not None and int(md.group(1)) in mine and md.group(2) == "true" and md.group(3) == "true"
          and (md.group(4), md.group(5), md.group(6)) == ("23", "37", "61"),
          "on the host athlete %s plays with directional passing %s, tackles %s, wedge %s, cone %s, arc %s (sent: on, "
          "on, 23, 37, 61)" % tuple(md.groups()) if md else "the client's try-out modes never reached the host")

    # call
    sent_calls = find_all(C, r"test: athlete (\d+) calls (\w+) at host tick (\d+)")
    counted = [m for m in find_all(H, r"event play_call at host tick (\d+): .*\"who\": (\d+)")
               if int(m.group(2)) in mine]
    started = []
    for m in find_all(H, r"event call_start at host tick (\d+): (.*)"):
        who = re.search(r"\"who\": (\d+)", m.group(2))
        bots = re.search(r"\"bots\": \[([\d, ]*)\]", m.group(2))
        if who and int(who.group(1)) in mine and bots and bots.group(1).strip():
            started.append((int(m.group(1)), bots.group(1)))
    # ... and its chirp plays on the client from the host's event, once a call (the client's leave line: the events and
    # sounds it had by then; every call in this match is the client's, so its own team's)
    left_line = find(C, r"leaving \(--leave-after\)(.*)")
    left_stats = left_line.group(1) if left_line else ""
    cev = re.search(r'"play_call": (\d+)', left_stats)
    call_events = int(cev.group(1)) if cev else 0
    kev = re.search(r'"kick_call": (\d+)', left_stats)
    kick_events = int(kev.group(1)) if kev else 0
    csnd = dict((k, int(v)) for k, v in re.findall(r"(call_\w+) (\d+)(?:,|$)", left_stats.split("sounds", 1)[1])) \
        if "sounds" in left_stats else {}
    dev = re.search(r'"def_call": (\d+)', left_stats)
    def_events = int(dev.group(1)) if dev else 0
    chirps = sum(csnd.values())
    check("call", len(sent_calls) >= 1 and len(counted) >= 1 and len(started) >= 1 and call_events >= 1
          and chirps == call_events + kick_events + def_events and csnd.get("call_spread", 0) >= call_events,
          "client pressed %d call%s; the host counted %d from its robots, its bots ran %s; the client got %d play_call "
          "event%s (and %d kickoff formation%s) and played %d chirp%s (%s)"
          % (len(sent_calls), "" if len(sent_calls) == 1 else "s", len(counted),
             ", ".join("one at host tick %d (bots %s)" % s for s in started) or "none", call_events,
             "" if call_events == 1 else "s", kick_events, "" if kick_events == 1 else "s", chirps,
             "" if chirps == 1 else "s",
             ", ".join("%s %d" % kv for kv in csnd.items() if kv[1]) or "none"))

    # defence
    sent_defs = find_all(C, r"test: athlete (\d+) calls BLITZ \(defence\) at host tick (\d+)")
    host_defs = [m for m in find_all(H, r"event def_call at host tick (\d+): .*\"who\": (\d+).*\"call\": \"(\w+)\"")
                 if int(m.group(2)) in mine and m.group(3) == "blitz"]
    # (its chirp is the LOB key's: every chirp is one event's (the call check), and the client's play calls are SPREADs,
    # so a call_lob is the defence's or a kickoff formation's)
    check("defence", len(sent_defs) == 1 and len(host_defs) == 1 and def_events == 1 and csnd.get("call_lob", 0) >= 1
          and chirps == call_events + kick_events + def_events,
          "client pressed %d defensive call%s; the host counted %s; the client got %d def_call event%s and played "
          "call_lob %d time%s (with the kickoff formations')"
          % (len(sent_defs), "" if len(sent_defs) == 1 else "s",
             ", ".join("BLITZ from athlete %s at host tick %s" % (m.group(2), m.group(1)) for m in host_defs) or "none",
             def_events, "" if def_events == 1 else "s", csnd.get("call_lob", 0),
             "" if csnd.get("call_lob", 0) == 1 else "s"))

    # mirror
    common = sorted(set(hp) & set(cp))
    worst, where, score_bad = 0.0, None, 0
    for k in common:
        for i in range(6):
            d = max(abs(a - b) for a, b in zip(hp[k][1][i], cp[k][1][i]))
            if d > worst:
                worst, where = d, "athlete %d at host tick %d" % (i, k)
        d = max(abs(a - b) for a, b in zip(hp[k][2], cp[k][2]))
        if d > worst:
            worst, where = d, "the ball at host tick %d" % k
        if hp[k][3] != cp[k][3] or hp[k][0] != cp[k][0]:
            score_bad += 1
    check("mirror", len(common) >= 60 and worst <= TOL and score_bad == 0,
          "%d host ticks compared, furthest apart %.3f m (%s), %d with another score or phase"
          % (len(common), worst, where or "-", score_bad))

    # goal
    hg = [(int(m.group(1)), m.group(2)) for m in find_all(H, r"event goal at host tick (\d+): .*\"kind\": \"(\w+)\"")]
    cg = [(int(m.group(1)), m.group(2)) for m in find_all(C, r"event goal at host tick (\d+): .*\"kind\": \"(\w+)\"")]
    left = find(C, r"leaving \(--leave-after\)(.*)")
    stats = left.group(1) if left else ""
    sounds = dict((k, int(v)) for k, v in re.findall(r"(\w+) (\d+)(?:,|$)", stats.split("sounds", 1)[1])) \
        if "sounds" in stats else {}
    csmoke = find(C, r"smoke: .*replays (\d+)")
    replays = int(csmoke.group(1)) if csmoke else 0
    sent = [g for g in hg if g[0] <= (cg[-1][0] if cg else -1)]
    goal_sound = sounds.get("goal", 0) + sounds.get("swish", 0) + sounds.get("dunk", 0)
    check("goal", len(cg) >= 1 and cg == sent and goal_sound >= 1 and replays >= 1,
          "host goals %s, client goals %s, client sounds %s, client replays %d"
          % (hg, cg, ", ".join("%s %d" % (k, v) for k, v in sounds.items() if v), replays))

    # leave
    gone = find(H, r"peer %s left: athletes \[([\d, ]*)\] -> bot" % my_id)
    botted = [int(m.group(1)) for m in find_all(H, r"athlete (\d+) -> bot \(left\)")]
    moving = []
    if gone:
        at = max(hp) if hp else 0
        after = sorted(k for k in hp if k >= at - 300)   # the host's last 5 s: the bots alone
        for aid in botted:
            path = [hp[k][1][aid] for k in after]
            dist = sum(sum((a - b) ** 2 for a, b in zip(p, q)) ** 0.5 for p, q in zip(path, path[1:]))
            moving.append("athlete %d %.1f m" % (aid, dist))
        moved_all = all(float(x.split()[-2]) > 1.0 for x in moving)
    else:
        moved_all = False
    check("leave", gone is not None and sorted(botted) == sorted(mine) and moved_all,
          "host: client's athletes %s -> bot; in the host's last 5 s they moved %s" % (botted, ", ".join(moving) or "-"))

    # version
    refused = find(S, r"failed: (Update your game: .*)")
    h_refused = find(H, r"refused peer (\d+): Update your game")
    stranger_robot = h_refused and find(H, r"athlete \d+ <- net%s:" % h_refused.group(1))
    check("version", refused is not None and h_refused is not None and not stranger_robot,
          '"%s"' % refused.group(1) if refused else "the other build was not turned away")

    # rematch
    H2, C2 = lines(host2_log, "H"), lines(client2_log, "C")
    m2 = find(C2, r"match 2 start at tick (\d+), my athletes \[([\d, ]*)\]")
    # Only match 2's positions: host ticks count from 0 again in each match, so match 1's would share their numbers.
    hp2, cp2 = positions(since(H2, "match 2 start")), positions(since(C2, "match 2 start"))
    after = sorted(k for k in set(hp2) & set(cp2) if m2 and k > int(m2.group(1)))
    worst2 = 0.0
    for k in after:
        for i in range(6):
            worst2 = max(worst2, max(abs(a - b) for a, b in zip(hp2[k][1][i], cp2[k][1][i])))
    check("rematch", find(H2, r"test: rematch") is not None and m2 is not None and m2.group(2).strip() != ""
          and len(after) >= 20 and worst2 <= TOL,
          "the host's rematch reached the client (%s), %d host ticks of it compared, furthest apart %.3f m"
          % ("match 2 at host tick %s, its athletes [%s]" % (m2.group(1), m2.group(2)) if m2 else "no match 2",
             len(after), worst2))

    # host quits
    told = find(C2, r"lost: (.*)")
    menu = find(C2, r"smoke: .*mode MENU")
    played = find(C2, r"match 1 start")
    check("host quit", played is not None and told is not None and "host closed" in told.group(1) and menu is not None,
          'a host quitting mid-match: the client is back on its menu, told "%s"' % (told.group(1) if told else "-"))

    # errors
    bad = []
    for name, path in (("host", host_log), ("client", client_log), ("stranger", stranger_log), ("host2", host2_log),
                       ("client2", client2_log)):
        with open(path, encoding="utf-8", errors="replace") as f:
            bad += ["%s: %s" % (name, l.strip()) for l in f if "SCRIPT ERROR" in l or l.startswith("ERROR")]
    check("errors", not bad, "no engine or script errors" if not bad else "%d, the first: %s" % (len(bad), bad[0]))

    # bandwidth
    hsum = find(H, r"(\d+) snapshots of (\d+) bytes on average, (\d+) bytes in (\d+) packets sent")
    if hsum and start:
        n, avg, total, packets = (int(hsum.group(i)) for i in range(1, 5))
        kbs = n * (avg + 6 + 40) / (n / 60.0) / 1000.0   # snapshot + its header + UDP/ENet's per packet
        check("bandwidth", kbs < 100.0, "%d snapshots at 60 a second, %d bytes on average: about %.1f kB/s to each "
              "client with UDP and ENet headers (%d bytes in %d packets in all)" % (n, avg, kbs, total, packets))
    else:
        check("bandwidth", False, "no host summary")

    print("net_check: %d of %d passed in %.0f s%s" % (sum(results), len(results), secs,
                                                     "" if keep else " (logs in %s)" % out))
    print("ALL PASS" if all(results) else "SOME FAILED")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())

"""Sums the per-game lines selfplay.gd writes with --out into class-v-class balance tables (markdown).

    python tools/balance_report.py data/*.jsonl > report.md

Each side is named by its class when all its robots are one class, else "mixed". Games of the same two sides at
the same skill are pooled with both directions (orange/teal swapped), so side bias cancels out; the mirror
matches (a class against itself) and the mixed control show the side and tip-off bias on their own.
"""
import glob
import json
import math
import sys
from collections import defaultdict

ORDER = ["crusher", "dasher", "hopper", "mixed"]
SHORT = {"crusher": "Crusher", "dasher": "Dasher", "hopper": "Hopper", "mixed": "Mixed"}
BUCKETS = [(0, 6), (6, 12), (12, 18), (18, 99)]


def side_name(roles):
    return roles[0] if len(set(roles)) == 1 else "mixed"


def load(paths):
    games = []
    for pattern in paths:
        for p in sorted(glob.glob(pattern)):
            with open(p, encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line:
                        games.append(json.loads(line))
    return games


def ci(p, n):
    return 1.96 * math.sqrt(max(p * (1 - p), 1e-9) / n) if n else 0.0


def team_sum(g, team):
    s = defaultdict(float)
    shots = []
    for a in g["ath"]:
        if a["team"] != team:
            continue
        for k, v in a["s"].items():
            if k == "shot_list":
                shots += v
            else:
                s[k] += v
    return s, shots


def pool(games):
    """games of the same two sides (any direction) -> {class: stats}, plus totals."""
    out = {"n": len(games), "dirs": defaultdict(int)}
    per = defaultdict(lambda: {"wins": 0, "ties": 0, "pf": 0, "pa": 0, "goals": defaultdict(float), "s": defaultdict(float),
                               "shots": [], "poss": 0.0, "tip": defaultdict(int), "tip_t": [], "first": 0,
                               "tip_then_first": 0, "tips": 0, "tip_side": [0, 0], "side_wins": [0, 0], "side_games": [0, 0]})
    tip_scored_first = 0
    tips = 0
    ot = 0
    for g in games:
        names = [side_name(g["roles"][0]), side_name(g["roles"][1])]
        out["dirs"]["%s v %s" % tuple(names)] += 1
        ot += 1 if g["ot"] else 0
        for t in (0, 1):
            c = per[names[t]] if names[0] != names[1] else per[names[0]]
            me, them = g["score"][t], g["score"][1 - t]
            c["side_games"][t] += 1
            if me > them:
                c["wins"] += 1
                c["side_wins"][t] += 1
            elif me == them:
                c["ties"] += 1
            c["pf"] += me
            c["pa"] += them
            for goal in g["goals"]:
                if goal["team"] == t:
                    c["goals"][goal["kind"]] += 1
            s, shots = team_sum(g, t)
            for k, v in s.items():
                c["s"][k] += v
            c["shots"] += shots
            c["poss"] += g["possession"][t]
            tip = g.get("tip") or {}
            if tip and tip["team"] == t:
                c["tip"][tip["how"]] += 1
                c["tip_t"].append(tip["t"])
                c["tips"] += 1
                c["tip_side"][t] += 1
                if g["first_goal"] == t:
                    c["tip_then_first"] += 1
            if g["first_goal"] == t:
                c["first"] += 1
        tip = g.get("tip") or {}
        if tip:
            tips += 1
            if g["first_goal"] == tip["team"]:
                tip_scored_first += 1
    out["per"] = per
    out["ot"] = ot
    out["tips"] = tips
    out["tip_scored_first"] = tip_scored_first
    return out


def f1(x):
    return "%.1f" % x


def pct(a, b):
    return "%.0f%%" % (100.0 * a / b) if b else "-"


def report(games):
    groups = defaultdict(list)
    for g in games:
        names = sorted([side_name(g["roles"][0]), side_name(g["roles"][1])], key=ORDER.index)
        skill = g["skill"][0] if g["skill"][0] == g["skill"][1] else tuple(g["skill"])
        groups[(skill, names[0], names[1])].append(g)
    lines = []
    keys = sorted(groups, key=lambda k: (str(k[0]), k[1] == k[2], k[1] == "mixed", ORDER.index(k[1]), ORDER.index(k[2])))
    # Headline table: one row a pairing.
    lines.append("| Skill | Pairing | Games | Win % (first named) | Points per game | Dunks / throws per game | OT games |")
    lines.append("|---|---|---|---|---|---|---|")
    pooled = {}
    for k in keys:
        skill, a, b = k
        p = pool(groups[k])
        pooled[k] = p
        n = p["n"]
        if a == b:
            c = p["per"][a]
            ow = c["side_wins"][0]
            lines.append("| %s | %s v %s (mirror) | %d | orange %s +/- %.0f | %s - %s (orange - teal) | %s / %s | %d |" % (
                skill, SHORT[a], SHORT[b], n, pct(ow, n), 100 * ci(ow / n, n), f1(_side_pts(groups[k], 0) / n),
                f1(_side_pts(groups[k], 1) / n), f1(c["goals"]["dunk"] / (2 * n)), f1(c["goals"]["throw"] / (2 * n)), p["ot"]))
        else:
            ca, cb = p["per"][a], p["per"][b]
            wa = ca["wins"] + 0.5 * ca["ties"]
            lines.append("| %s | %s v %s | %d (%s) | %s +/- %.0f | %s - %s | %s / %s v %s / %s | %d |" % (
                skill, SHORT[a], SHORT[b], n, ", ".join("%s %d" % (d, m) for d, m in sorted(p["dirs"].items())),
                pct(wa, n), 100 * ci(wa / n, n), f1(ca["pf"] / n), f1(ca["pa"] / n),
                f1(ca["goals"]["dunk"] / n), f1(ca["goals"]["throw"] / n), f1(cb["goals"]["dunk"] / n),
                f1(cb["goals"]["throw"] / n), p["ot"]))
    lines.append("")
    # Per-class detail, per team per game.
    for k in keys:
        skill, a, b = k
        p = pooled[k]
        n = p["n"]
        lines.append("### %s v %s, skill %s (%d games)" % (SHORT[a], SHORT[b], skill, n))
        lines.append("")
        classes = [a] if a == b else [a, b]
        teams_per = 2 * n if a == b else n   # team-games each column covers
        lines.append("| Per team, per game | " + " | ".join(SHORT[c] for c in classes) + " |")
        lines.append("|---|" + "---|" * len(classes))

        def row(label, fn):
            lines.append("| %s | %s |" % (label, " | ".join(fn(p["per"][c]) for c in classes)))

        row("Win %", lambda c: pct(c["wins"] + 0.5 * c["ties"], teams_per) if a != b else
            "orange %s, teal %s" % (pct(c["side_wins"][0], n), pct(c["side_wins"][1], n)))
        row("Points for - against", lambda c: "%s - %s" % (f1(c["pf"] / teams_per), f1(c["pa"] / teams_per)))
        row("Goals: dunk / throw / own (for)", lambda c: "%s / %s / %s" % (
            f1(c["goals"]["dunk"] / teams_per), f1(c["goals"]["throw"] / teams_per), f1(c["goals"]["own"] / teams_per)))
        row("Time on the ball (s)", lambda c: f1(c["s"]["ball_s"] / teams_per))
        row("Passes completed / thrown (picked off)", lambda c: "%s / %s (%s)" % (
            f1(c["s"]["passes_done"] / teams_per), f1(c["s"]["passes"] / teams_per), f1(c["s"]["passes_picked"] / teams_per)))
        row("Shots made / tried (%)", lambda c: "%s / %s (%s)" % (
            f1(c["s"]["shots_made"] / teams_per), f1(c["s"]["shots"] / teams_per), pct(c["s"]["shots_made"], c["s"]["shots"])))
        row("Avg shot distance, tried / made (m)", lambda c: "%s / %s" % (
            f1(c["s"]["shot_dist"] / c["s"]["shots"]) if c["s"]["shots"] else "-",
            f1(c["s"]["made_dist"] / c["s"]["shots_made"]) if c["s"]["shots_made"] else "-"))
        row("Shots by distance <6 / 6-12 / 12-18 / 18+ m (made/tried)", lambda c: " ".join(
            "%d/%d" % (sum(1 for d, m in c["shots"] if lo <= d < hi and m), sum(1 for d, m in c["shots"] if lo <= d < hi))
            for lo, hi in BUCKETS))
        row("Dunks made / tried (stuffed)", lambda c: "%s / %s (%s)" % (
            f1(c["s"]["dunks"] / teams_per), f1(c["s"]["dunk_tries"] / teams_per), f1(c["s"]["dunks_stuffed"] / teams_per)))
        row("Melee tries (tackle/shoulder/swipe)", lambda c: f1(c["s"]["tackles"] / teams_per))
        row("Blown apart: given / taken", lambda c: "%s / %s" % (
            f1(c["s"]["blown_given"] / teams_per), f1(c["s"]["blown_taken"] / teams_per)))
        row("...given by tackle / slam / truck", lambda c: "%s / %s / %s" % (
            f1(c["s"]["blown_by_tackle"] / teams_per), f1(c["s"]["blown_by_slam"] / teams_per),
            f1(c["s"]["blown_by_truck"] / teams_per)))
        row("Bumps: given / taken", lambda c: "%s / %s" % (
            f1(c["s"]["bumps_given"] / teams_per), f1(c["s"]["bumps_taken"] / teams_per)))
        row("Strips: given / taken", lambda c: "%s / %s" % (
            f1(c["s"]["strips_given"] / teams_per), f1(c["s"]["strips_taken"] / teams_per)))
        row("Steals: given / taken", lambda c: "%s / %s" % (
            f1(c["s"]["steals_given"] / teams_per), f1(c["s"]["steals_taken"] / teams_per)))
        row("Whiffs", lambda c: f1(c["s"]["whiffs"] / teams_per))
        row("Fumbles (blown apart or stripped with the ball)", lambda c: f1(c["s"]["fumbles"] / teams_per))
        row("Ball lost (fumbles + steals taken + passes picked off)", lambda c: f1(
            (c["s"]["fumbles"] + c["s"]["steals_taken"] + c["s"]["passes_picked"]) / teams_per))
        row("Interceptions / blocks / loose-ball pickups", lambda c: "%s / %s / %s" % (
            f1(c["s"]["intercepts"] / teams_per), f1(c["s"]["blocks"] / teams_per), f1(c["s"]["pickups"] / teams_per)))
        row("Abilities used / ball moves (truck, dash, spin)", lambda c: "%s / %s" % (
            f1(c["s"]["abilities"] / teams_per), f1(c["s"]["moves"] / teams_per)))
        row("Tip-offs won (air catch / ground catch / after bounce)", lambda c: "%s of %s (%d / %d / %d)%s" % (
            c["tips"], n, c["tip"]["air_catch"], c["tip"]["ground_catch"], c["tip"]["after_bounce"],
            "; orange %d, teal %d" % tuple(c["tip_side"]) if a == b else ""))
        row("Tip-off winner scored first", lambda c: pct(c["tip_then_first"], c["tips"]))
        lines.append("")
        if "mixed" in (a, b):
            lines += by_role(groups[k])
    return "\n".join(lines)


def by_role(games):
    """Inside mixed sides: each class's share, per robot per game."""
    s = defaultdict(lambda: defaultdict(float))
    robots = defaultdict(int)
    tips = defaultdict(int)
    for g in games:
        for t in (0, 1):
            if side_name(g["roles"][t]) != "mixed":
                continue
            for a in g["ath"]:
                if a["team"] != t:
                    continue
                robots[a["role"]] += 1
                for k, v in a["s"].items():
                    if k != "shot_list":
                        s[a["role"]][k] += v
        tip = g.get("tip") or {}
        if tip:
            tips[tip["role"]] += 1
    roles = [r for r in ORDER if robots.get(r)]
    out = ["Inside the mixed sides, per robot per game:", "",
           "| Per robot, per game | " + " | ".join(SHORT[r] for r in roles) + " |", "|---|" + "---|" * len(roles)]
    rows = [("Time on the ball (s)", "ball_s"), ("Passes completed", "passes_done"), ("Shots made", "shots_made"),
            ("Shots tried", "shots"), ("Dunks", "dunks"), ("Melee tries", "tackles"), ("Blown apart: given", "blown_given"),
            ("Blown apart: taken", "blown_taken"), ("Bumps: given", "bumps_given"), ("Bumps: taken", "bumps_taken"),
            ("Strips: given", "strips_given"), ("Strips: taken", "strips_taken"), ("Steals: given", "steals_given"),
            ("Steals: taken", "steals_taken"), ("Fumbles", "fumbles"), ("Loose-ball pickups", "pickups")]
    for label, key in rows:
        out.append("| %s | %s |" % (label, " | ".join(f1(s[r][key] / robots[r]) for r in roles)))
    out.append("| Points scored | %s |" % " | ".join(
        f1((2 * s[r]["shots_made"] + 2 * s[r]["pass_goals"] + 3 * s[r]["dunks"]) / robots[r]) for r in roles))
    out.append("| Tip-offs won (of %d) | %s |" % (len(games), " | ".join(str(tips[r]) for r in roles)))
    out.append("")
    return out


def _side_pts(games, t):
    return sum(g["score"][t] for g in games)


if __name__ == "__main__":
    print(report(load(sys.argv[1:])))

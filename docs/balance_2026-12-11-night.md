# Balance test, 11 Dec 2026 (night): after the roles, size rules, positions and set plays

Bots on both sides, skill 0.6, headless (`tools/selfplay.gd`), every pairing played both ways round (orange/teal
swapped, same seeds), 60 games a pairing (30 for the normal-game mirror). H = heavy (Crusher), M = medium (Dasher),
L = light (Hopper). The normal game is HLM.

| Line-up | v | Win % (first named) | Points per game |
|---|---|---|---|
| HHH | LLL | 52% +/- 13 | 11.8 - 11.9 |
| HHH | MMM | 47% +/- 13 | 9.2 - 9.6 |
| LLL | MMM | 40% +/- 12 | 11.5 - 12.2 |
| HLL | HLM | 73% +/- 11 | 7.4 - 5.5 |
| HMM | HLM | 53% +/- 13 | 7.3 - 7.3 |
| HHL | HLM | 37% +/- 12 | 5.2 - 6.8 |
| HHM | HLM | 37% +/- 12 | 5.0 - 7.4 |
| LLM | HLM | 17% +/- 9 | 6.3 - 11.7 |
| LMM | HLM | 15% +/- 9 | 5.4 - 10.3 |
| HLM | HLM | 40% +/- 18 (orange) | 5.5 - 6.2 |

Where it started this evening (before the role changes, 40 games a pairing): light stacks beat medium stacks 100% and
heavy stacks 75%; medium stacks beat heavy stacks 95%.

What moved it: the heavy owns the paint (unmovable, swats, contests 1.3x harder); size decides contests (a taller
defender widens a shot by 1 + 0.5 x height ratio cubed); the medium tucks the ball from a light's swipe and the heavy
holds on through a medium's shoulder unless the ball is on its side (HOLDS_SIDE -0.1); a strong arm is surer far out;
bots play positions and set plays.

Open: one heavy is close to a must. A team without one has nobody who owns the paint and loses about 5 in 6 to the
normal game; two heavies is worse than one; the heavy + two lights line-up is the strongest found (73% v HLM).

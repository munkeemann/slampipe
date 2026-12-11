# Slampipe (prototype)

3v3 robot ramp-ball. Carry the ball, pass it, and drop it into the hole in the other team's deck: throw it in from
anywhere for **2**, or sprint up the ramp, launch off the lip and **dunk** for **3**. A sprinting tackle into
someone's side blows them apart (they reassemble a second later); slow or glancing ones just bump. Couch multiplayer: the keyboard + mouse and every gamepad that joins play one robot
each in third person (the screen splits), and bots play the rest.

Godot 4.7.1. Double-click `play.bat`, or open the folder in Godot and press F5.

## The arena

A flat floor 44 m wide with glass all round. Near each end the hole sits on top of a round mound: a small flat deck
(2.8 m round the hole, 4 m up) with a curved ramp falling away from it on every side, 60 degrees at the lip and easing
out to the floor about 9.7 m from the hole. The mound backs onto the end glass, so from above its foot is a U round
the hole; beside it the floor runs flat right up to the glass. You can run up it from any side: fast enough over the
lip and you launch in toward the hole (blocks, dunks and alley-oops all happen up there), slowly and you walk onto
the deck. Straight in front, the flat between the two mounds is 64 m.

## Controls

Each person plays one robot in third person, the camera over its right shoulder. The crosshair in the middle of your
view is your aim, and there's no aim help. One button throws; where you aim makes it a pass or a shot:

- Crosshair on something (a teammate, the floor, a ramp, a deck, down into a hole you can see): the ball flies
  exactly through that point. That's a pass, or a shot when it's at the hole (from the ramp, the deck or the air).
- Crosshair on open air (above the deck, the glass, the roof): a real throw. Hold for power, let go; the ball leaves
  along the crosshair and gravity does the rest, so a long shot means aiming above the hole.

The power meter (over your robot's head and under the crosshair) fills in 0.75 s, then empties again at the same rate
in another colour. Let go any time: on the way down the throw goes at the lower power the meter shows. Hold it all the
way to the bottom and the throw is called off: a fake. You keep the ball, and you let go and press again to wind up.
A fake works wherever the crosshair is.

Your own motion goes into every throw, like a basketball: the ball leaves with 60% of your velocity on top of the
throw. A run-up at the target throws further, a jump on its way up adds lift, and running away throws shorter. A throw
at something still goes exactly through that point: the run-up counts toward your arm, so running at a point reaches
further than standing.

Tackles and abilities go where you look.

|                    | Keyboard + mouse              | Gamepad                         |
|--------------------|-------------------------------|---------------------------------|
| move               | WASD                          | left stick / d-pad              |
| aim (turn camera)  | mouse                         | right stick                     |
| throw (pass/shot)  | Q (hold for power; to the bottom: fake) | RT                    |
| call for the ball  | Q without the ball            | RT without the ball             |
| dunk               | Q in the air over the hole    | RT in the air over the hole     |
| melee (each robot's own move, below) | E           | X or RB                         |
| ability            | F                             | LB or Y                         |
| jump               | Space                         | A                               |
| sprint             | Shift                         | LT or L3                        |
| pause              | Esc                           | Start                           |

The keyboard + mouse is one player (a second keyboard player would have nothing to aim with). The crosshair is plain
on purpose: it never says whether a throw is lined up or who it will reach. The mouse is captured while you play
a match with it; Esc pauses and frees it, and after switching windows a click in the game takes it back.

Screens: one person full screen, two top / bottom, three or four 2x2, five or six 3x2 (an empty cell shows the
broadcast camera). Bots-only matches and the join screen use the broadcast camera.

Join screen: A / Space to join, left / right (stick, d-pad or A / D) to pick a team, up / down to pick a robot,
Start / Enter to play, Back / Esc to leave. F1 shows or hides the controls, F2 watches six bots, F3 changes bot skill.

## Robots

| Robot   | Class  | Speed (sprint) | Signature | Melee | Melee with the ball | Ability |
|---------|--------|----------------|-----------|-------|---------------------|---------|
| Crusher | heavy  | slowest (9.4 m/s); 0.7 s to get going, 1 s to stop, runs wide round corners | Hard to knock down, hits hardest | TACKLE: goes off as soon as anyone is within 2.6 m and hits everyone that close at once | TRUCK (2 s): head down, 5 m in 0.6 s, turning slowly; can't be stripped, bumps defenders aside (lights go down) | SLAM (12 s): ground pound blows apart robots within 1.6 m, bumps the rest within 4 m |
| Dasher  | medium | 11.5 m/s | The strongest arm: shoots in from about 27 m standing, the heavy from 16 m, the light from 15 m (a run-up reaches further) | SHOULDER: a hard bump that never blows anyone apart; on the ball's side, aimed at the ball, it knocks it loose | DASH (1.5 s): a 0.25 s burst, 4.5 m, faster than a sprint, nearly straight | BOOST (7 s): 1.6 s of rocket speed |
| Hopper  | light  | fastest (14.2 m/s); going in under half a second, stops and cuts nearly square | Sprints 1.7x as long, jumps highest, but easy to knock down | STEAL: a quick swipe; the ball within 1.2 m on its side, aimed at it, and it's yours. A miss leaves you off balance | SPIN (1.3 s): a 360 that puts the ball in the other hand at once and swings your run up to 70 degrees | JET (3 s): thrust in mid-air, once per jump (on the ground: a big leap) |

Carrying the ball slows anyone down (85% speed) and tires a sprint sooner, and every robot can only throw so far
(its arm), so the ball moves fastest by passing: get it to someone open further up, or to the medium.
Press throw without the ball to call for it: a bot teammate carrying it passes to you if the lane is open. After the
other team scores, a person on your team restarts with the ball.

Robots carry momentum by weight: getting going, stopping and changing direction all take longer the heavier the
robot. A heavy at full tilt slides about 5 m to a stop and swings wide on a hard cut; a light stops in half that time
and cuts nearly square. A tackle swings your run-up round to where you throw it, so it still lands hard when it's
aimed a little off the way you're running.

## Sandbox

Practise alone, with no clock and no score limit: `play.bat --sandbox` (keyboard + mouse; press A on a gamepad to
hand it over), or P / Y on the join screen (that keyboard or gamepad plays). You play orange's robot and start at the
first practice spot with the ball. It comes back to you after every goal (no kickoff), on a key, and with no
opponents after it lies dead for 3 s. The throw works exactly as in a match, but the sandbox shows guides (G turns
them all off):
- while you hold Q, the arc the ball will fly if you let go now (the real ball's physics, from your hand, up to where
  it first lands), green when it would drop in. It carries your run-up and your jump, and shortens again as the power
  falls;
- a line on the floor round the hole you attack, labelled with your robot's reach (medium 27 m, heavy 16 m, light
  15 m): the farthest you can stand still and drop a full-power throw in. It's a standing reach: a run-up at the hole
  reaches further (the arc shows how far). It follows the floor up the mound, where you reach a little further;
- after a throw, a dotted trail of where it really flew and a word under the crosshair: IN, SHORT, LONG, WIDE, RIM or
  BLOCKED, with how far off it was (a throw that wasn't at the hole says PASS and what it was aimed at).
The panel at the top left keeps the tally: throws in / tried, and dunks in / tried, and shows your standing reach.

From the flat you can't see into the hole, so a shot is a held throw into the air: look up (up to about 50 degrees;
the ball leaves at about the crosshair's angle) and hold Q for power. Long shots want 40-50 degrees and full power:
let go as the meter tops out, or run at the hole to need less.

|                                      | Keyboard  | Gamepad              |
|--------------------------------------|-----------|----------------------|
| ball back to you (to the spot)       | R         | Back                 |
| robot: heavy / medium / light        | 1 / 2 / 3 | d-pad left / right   |
| next practice spot                   | T         | d-pad up             |
| opponents: none / dummies / bots     | B         | d-pad down           |
| guides (arc, reach line, trail)      | G         | B                    |
| leave                                | Esc, then Backspace | Start, then Back |

Spots: short 12 m, medium 22 m (only the dasher reaches), wide 14 m at 45 degrees, a dunk run 6 m before the ramp,
then free (the ball comes to you where you stand). Opponents: none (the other five stand along the far end glass and never
touch the ball), dummies (three teal robots standing at midfield, a heavy and a light 2 m apart for the heavy's area
tackle; they catch throws that hit them, get blown apart and walk back), or bots (the other five play a real 3v3,
still no clock). Sandbox sessions are recorded like matches: the match line says `"mode": "sandbox"`, `sandbox`
lines record each setting and every throw's result, and `tools/session_report.py` sums the practice up.
`Godot_console --headless --path . -- --sandbox --humans=1 --quit-after=30` lets a bot play it (smoke test).

## Rules worth knowing

- How hard a tackle (the heavy's, or a trucking heavy running into you) lands comes from the tackler's speed and angle. The lunge adds a kick on top of your run-up, so
  a tackle from a sprint hits far harder than one from a standstill. Only the speed along the line into the target
  counts: square into the side or head on is full force, a shallow angle or a chase from behind is little.
  Weight helps (crushers hit harder, hoppers go down easier) and anyone in the air is easier to flatten.
  - Hard enough: the target blows apart and the ball comes loose.
  - Not hard enough: a bump. Both robots are knocked aside and the target staggers and has to start any throw
    again, but stays on its feet with the ball.
- The melee button is each robot's own move: without the ball the heavy tackles, the medium lowers a shoulder and the
  light swipes at the ball; with it the heavy trucks, the medium dashes and the light spins (the table above).
- The ball rides in one hand, out to the side and a little in front. It goes to the hand on the side of the court
  you're running toward (as you look at the hole you attack): angle right and after a second it crosses over to the
  right hand; run straight at the hole or away from it, or stand, and it stays where it is. A catch or pickup lands
  in the hand on the side you're moving to (the right if you're not). Winding up a throw brings it in to the throwing
  spot in front of you, so every throw leaves from the same place. Keep your body between the ball and a defender.
- The medium's shoulder and the light's swipe only get the ball from its side: the hit has to land on the half of the
  carrier the ball is on, and be aimed at the ball (within 35 degrees). Anything else is a bump (the shoulder: shoved
  and staggered, ball kept) or a whiff (the swipe: nothing happens to the carrier, the light is off balance). A dunker
  is the same: from the ball's side the dunk is stuffed. Losing the ball that way, you can't melee for 0.8 s.
- A throw on its way down into the hole can't be touched (goaltending). A dunk can be stopped by hitting the dunker
  (the heavy's tackle) or by getting at the ball (the shoulder or swipe, from its side).
- People's throws follow their crosshair (above). Anyone can catch one, either team. Bots pass and shoot their own
  way: their charge meter's green band is best, and distance, defenders within 2.5 m and throwing in the air all
  add spread. A person's meter has no green band: it only fills and empties.
- Every throw, bots' too, carries 60% of the thrower's velocity (not dunks or fumbles). The arm only has to make up
  the rest, so bots still land their passes and shots where they meant, and reach further running at the hole.
- One 3-minute game; a tie goes to overtime, next score wins.

## Layout

- `scripts/sim/`: the game as plain maths, no nodes: `arena.gd` (the surface), `athlete.gd` (movement and states),
  `ball.gd`, `match.gd` (rules), `bot.gd` (AI), `intent.gd` (what a player wants this tick).
- `scripts/view/`: what you see: arena, robots, ball, HUD; `camera_rig.gd` (broadcast camera), `player_cam.gd` (a
  person's third-person camera), `split_screen.gd` (who sees what: full screen or split cells, all rendering the one
  World3D) and `cross_hair.gd`. `scripts/game.gd` ties it together, `scripts/controls.gd` reads devices.
- `tests/run_tests.gd`: rules and physics checks. `tools/selfplay.gd`: bots play whole matches and print stats.
  `tools/scene_shot.gd` + `tools/render_shot.py`: export a game moment and render it in Blender (no window).
  `tools/robot_check.gd`: blows robots apart and checks the pieces scatter, stay in the arena and fly home;
  `tools/robot_render.py` renders its line-up (`docs/renders/`). `tools/view_check.gd`: for 1-6 people checks the
  split cells, each person's camera and aim, and that the cameras stay inside the glass and above the surfaces.
- `docs/concepts/`: concept art (Gemini). `v1_humans/` is the first, pre-robot set.

## Headless commands

```
Godot_console --headless --path . --script res://tests/run_tests.gd -- --test
Godot_console --headless --path . --script res://tools/selfplay.gd -- --games=10 --skill=0.6
Godot_console --headless --path . -- --bots --quit-after=10
Godot_console --headless --path . -- --humans=4 --quit-after=10      (4 bot-driven players with their own cameras)
Godot_console --headless --path . --script res://tools/view_check.gd -- --check
Godot_console --headless --path . --script res://tools/robot_check.gd -- --check
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=hit --cam=close
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=dunk --cam=player --who=1
blender -b --factory-startup --python tools/render_shot.py -- <out_dir>/hit_close.glb <out_dir>/hit_close.json out.png
```

`--humans=N` also works in a window (`play.bat --humans=4`) to see the split screen without four gamepads.
`docs/renders/player_view.png` is athlete 1's own view mid-dunk (`--shot=dunk --cam=player`), `player_view_attack.png`
the same camera carrying the ball at the ramp (`--shot=attack --cam=player --after=0`).
`arena_wide.png` and `player_view_wide.png` show the 64 x 44 m arena at kickoff (`--shot=play --after=1.5
--cam=game`, `--shot=play --after=1.0 --cam=player --who=0`); `shockwave.png` is a heavy's tackle going off.
`sandbox_medium.png` and `sandbox_heavy.png` are the sandbox guides from the player's view (`--shot=sandbox
--cam=player --who=1 --back=22`: a held full-power throw's arc dropping in; `--who=0 --back=21 --pitch=8`: the heavy's
reach line on the floor ahead, curving up the ramp at the sides).
The melee moves are staged shots (`--shot=hand|spin|strip|truck|steal|dash --cam=close`, `hand` with `--cam=player`
too): `melee_hand_player.png` and `melee_hand_left.png` the medium carrying, the ball crossed over to its left hand
as it angles left; `melee_spin.png` the light mid-spin past a defender; `melee_strip.png` a medium's shoulder just
after it knocked the ball out of a carrier's hand; `melee_truck.png` the heavy, head down, about to run through a
light; `melee_dash.png` the medium mid-dash.

## Play logs

Matches people play in a window are recorded, so they can be read afterwards: one JSON line per event in
`%APPDATA%/Godot/app_userdata/Slampipe/sessions/<YYYY-MM-DD_HH-MM-SS>/log.jsonl`, one folder per launch. It holds
every sim event (with everyone's position; throws say how much velocity they took from the thrower's motion, and
fakes are events too), a snapshot of every robot and the ball every 0.25 s, each person's presses (throw press and
release with power, whether it was falling, and what the crosshair was on, melee, ability, jump, sprint), pauses,
and the score at the end. `scripts/play_log.gd` describes the format. Headless runs never write there; add
`--log-dir=PATH` to record any run (bots only too) to `PATH/<start time>/log.jsonl` instead.

```
python tools/session_report.py                the latest session
python tools/session_report.py <folder>       a session folder name or path, its log.jsonl, or a --log-dir folder
python tools/session_report.py --list         every session, newest first
Godot_console --headless --fixed-fps 60 --path . -- --humans=2 --log-dir=<dir> --quit-after=260   (a whole match, fast)
```

The report gives, per match: each person next to the bots (time on the ball, carries, passes and where they went,
throws at the hole and what the run-up added, fakes, dunks, hits, the melee moves and what came of them, ball-hand
switches, sprinting, speed, inputs), the three robot types side by side, every score
with the possession that led to it, how often passing paid off, and how the field was used (thirds along the length,
five lanes across, x-spread, which way passes and runs go).

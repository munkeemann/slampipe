# Slampipe (prototype)

3v3 robot ramp-ball. Carry the ball, pass it, and drop it into the hole in the other team's deck: throw it in from
anywhere for **2**, or sprint up the ramp, launch off the lip and **dunk** for **3**. Hard tackles blow robots apart;
they reassemble a second later. Couch multiplayer: every keyboard layout or gamepad that joins plays one robot, and
bots play the rest.

Godot 4.7.1. Double-click `play.bat`, or open the folder in Godot and press F5.

## Controls

|            | Gamepad            | Keyboard 1 | Keyboard 2   |
|------------|--------------------|------------|--------------|
| move       | left stick / d-pad | WASD       | arrows       |
| sprint     | RT                 | Shift      | Right Ctrl   |
| jump       | A                  | Space      | Numpad 0     |
| pass       | X (aim with stick) | J          | Numpad 1     |
| throw      | hold B, let go in the green | hold K | Numpad 2 |
| dunk       | throw button in the air over the hole | | |
| tackle     | RB (juke while carrying) | L    | Numpad 3     |
| ability    | Y or LB            | I          | Numpad 5     |
| pause      | Start              | Esc        |              |

Join screen: A / Space / Numpad 0 to join, left/right to pick a team, up/down to pick a robot, Start/Enter to play.
F1 shows or hides the controls, F2 watches six bots, F3 changes bot skill.

## Robots

| Robot   | Build                         | Ability                                              |
|---------|-------------------------------|------------------------------------------------------|
| Crusher | heavy, slow, hits hardest     | SLAM (9 s): ground pound blows apart robots within 4 m |
| Dasher  | all-rounder                   | BOOST (7 s): 1.6 s of rocket speed                    |
| Hopper  | light, fast, jumps highest    | JET (3 s): thrust in mid-air, once per jump (on the ground: a big leap) |

## Rules worth knowing

- A tackle is hard (blows the target apart, ball comes loose) when it lands with enough closing speed and weight:
  head-on and side-on hits flatten people, chasing a sprinter from behind only shoves. Anyone in the air goes down.
- Carrying, the tackle button jukes instead: a quick sidestep that tackles pass straight through.
- A throw on its way down into the hole can't be touched (goaltending). A dunk can be stopped by hitting the dunker.
- Throw accuracy: the charge meter's green band is best; distance, defenders within 2.5 m and throwing in the air
  all add spread.
- One 3-minute game; a tie goes to overtime, next score wins.

## Layout

- `scripts/sim/`: the game as plain maths, no nodes: `arena.gd` (the surface), `athlete.gd` (movement and states),
  `ball.gd`, `match.gd` (rules), `bot.gd` (AI), `intent.gd` (what a player wants this tick).
- `scripts/view/`: what you see: arena, robots, ball, camera, HUD. `scripts/game.gd` ties it together,
  `scripts/controls.gd` reads devices.
- `tests/run_tests.gd`: rules and physics checks. `tools/selfplay.gd`: bots play whole matches and print stats.
  `tools/scene_shot.gd` + `tools/render_shot.py`: export a game moment and render it in Blender (no window).
  `tools/robot_check.gd`: blows robots apart and checks the pieces scatter, stay in the arena and fly home;
  `tools/robot_render.py` renders its line-up (`docs/renders/`).
- `docs/concepts/`: concept art (Gemini). `v1_humans/` is the first, pre-robot set.

## Headless commands

```
Godot_console --headless --path . --script res://tests/run_tests.gd -- --test
Godot_console --headless --path . --script res://tools/selfplay.gd -- --games=10 --skill=0.6
Godot_console --headless --path . -- --bots --quit-after=10
Godot_console --headless --path . --script res://tools/robot_check.gd -- --check
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=hit --cam=close
blender -b --factory-startup --python tools/render_shot.py -- <out_dir>/hit_close.glb <out_dir>/hit_close.json out.png
```

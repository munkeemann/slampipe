# Slampipe (prototype)

3v3 robot ramp-ball. Carry the ball, pass it, and drop it into the hole on top of the other team's mound: throw it in from
anywhere for **2**, or sprint up the ramp, launch off the lip and **dunk** for **3**. A sprinting tackle into
someone's side blows them apart (they reassemble a second later); slow or glancing ones just bump. Couch multiplayer: the keyboard + mouse and every gamepad that joins play one robot
each in third person (the screen splits), each picking which of the three robots, and bots play the rest. Online too: one PC hosts, others join it from their
own PCs (see Playing online), each with its own couch.

Godot 4.7.1. Double-click `play.bat`, or open the folder in Godot and press F5.

**Just want to play?** Download `Slampipe-windows-<date>.zip` from the
[Releases page](https://github.com/munkeemann/slampipe/releases), unzip it and double-click `Slampipe.exe` (64-bit
Windows, nothing else to install). Windows may warn that it's unsigned: More info, then Run anyway.
`python tools/build_win.py` makes that zip (the Windows preset in `export_presets.cfg`; the commit goes in, so a play
log from the build says which version it was). From then on the game updates itself: see Updating. Both build
scripts run `tools/privacy_check.py` (the builder's home folder, user name and git email) on the tracked files before
exporting and on the exported program, the archive and `slampipe-build.json` after, and stop if anything turns up.

## Steam Deck

The game runs on the Steam Deck as a native Linux program (x86_64, no Proton). Players download
`Slampipe-steamdeck-<date>.tar.gz` from the same Releases page; its README (`tools/build_readme_deck.txt`) walks
through it: Desktop Mode, download and extract, add `Slampipe.x86_64` to Steam as a non-Steam game, pick Steam
Input's **Gamepad** template so the Deck's controls reach the game as an Xbox-style pad (L2 throws, R2 sprints, the
Menu button pauses, View is Back), then play from Gaming Mode. Everything, menus included, works on the pad alone.

`python tools/build_deck.py` makes it: the "Linux (Steam Deck)" preset in `export_presets.cfg` (the Windows preset's
files, less `native/`: the locale fix is Windows-only) to `../builds/slampipe-deck/Slampipe.x86_64`, packed with the
README as `../builds/Slampipe-steamdeck-<date>.tar.gz` (a tar keeps the file runnable; a zip from Windows doesn't).
The import, the commit stamp and the export are `build_win.py`'s. Needs Godot's Linux export templates for 4.7.1.

On a Deck (Steam sets `SteamDeck=1`), or a Linux screen smaller than the 1600x900 window, the first start is
Borderless full screen, not a window (`Settings.start_display`); the saved Display setting wins after that. At
1280x800 the canvas is 1600x1000 (`stretch/aspect="expand"`), and `tools/ui_shot.gd` lays every screen out at that
size too. On Linux, settings and play logs are in `~/.local/share/godot/app_userdata/Slampipe`.

## Playing online

One PC hosts and runs the match and the bots; other PCs join it over the internet or the home network, and each of
their people plays a robot from there. Every PC keeps its couch: two people on the host's PC, one at a friend's house
and bots for the other three all works.

- **Host** (front menu): the join screen opens with a gold line on top: this PC's addresses (its Tailscale one first,
  then the home-network one) and the port. Read one out to whoever joins. People from other PCs show up on the cards
  as "Online: Gamepad 1" and the like, and pick their team, spot and robot themselves (their presses go to the host,
  which decides; the host's line-ups go out with the match, so every PC plays the same robots). The host picks the bot
  skill and starts (its Shot power and Pass speed settings, and the Developer page's Jump balls, are the match's for
  everyone too), and at the final score
  it's the host's Rematch or Change teams. The host pausing pauses everyone. Stop
  hosting (Back on the join screen, or leaving from the pause menu or the final score) sends everyone else back to
  their front menu with a note saying so.
- **Join** (front menu): type the host's address (like `100.101.102.103` or `192.168.1.20`; a name works too) and the
  port if the host changed it, then Connect. The keypad under the boxes types digits and dots with a gamepad (on a
  Steam Deck, Steam + X opens its keyboard); the last hosts you joined are buttons under it. Once in, you're on the
  host's join screen: A / Space takes a card and Q / E or LB / RB picks your robot as usual, and the host starts. Pausing doesn't stop the match for
  anyone: a bot plays your robot until you resume. Leave the game hands your robot to a bot for good. If the
  connection drops or the host stops, you're back on the front menu with a note saying why.
- **The same release on every PC.** A game of another build is turned away: "Update your game: the host has 1a2b3c4,
  you have 5d6e7f8." The join screen then has an UPDATE button (in focus), the same as the front menu's (see Updating).

**Connecting over the internet.** The easy way is [Tailscale](https://tailscale.com) (free): both people install it
and the host shares their PC with the other person's Tailscale account (or invites them to their tailnet). Nothing to
change on the router. The host's join screen then shows its Tailscale address (100.x.x.x): that's what the other
person types. Without Tailscale, the host's router has to forward **UDP port 7777** (the Online port setting) to the
host PC's home-network address (shown on the join screen), and the other person types the host's public IP address
(search "what is my IP" on the host PC). Some internet providers share one public address between customers (CGNAT);
forwarding can't work there, and Tailscale still does.

**In the same house** nothing is needed: type the home-network address the host's join screen shows.

**Windows Firewall.** The first time a PC hosts (sometimes when it joins), Windows asks whether Slampipe may use the
network: tick Private networks and click Allow. Clicked Cancel, or nobody can connect? Windows Security > Firewall &
network protection > Allow an app through firewall > Change settings, find Slampipe (or Godot when it runs from the
editor) and tick Private. If joining over Tailscale still doesn't work, tick Public too (Windows may count the
Tailscale network as a public one).

What goes over the network: the host sends each joining PC a snapshot of the match 60 times a second (only what
changed: about 360 bytes each, some 25 kB/s with the packets' own headers), and the goals, hits and other events
reliably; each joining PC sends its people's controls 60 times a second (about 5 kB/s with the headers). There's no prediction yet: on
a joining PC your robot answers your stick after a round trip to the host and back, plus about 70 ms, the jitter
buffer that keeps the picture smooth. Only the throw's power bar is counted on your own PC (how long you've held
throw), so the power you let go at is the power the host throws with.

## Updating

Release builds update themselves, on Windows and on the Steam Deck (`scripts/updater.gd`; the file work is
`scripts/update_install.gd`). Two seconds after the start, in the background and silent when offline, and again from
the front menu's top-right corner (CHECK FOR UPDATES), the game asks GitHub for the latest release
(`api.github.com/repos/munkeemann/slampipe/releases/latest`, no account; the only headers are User-Agent
`Slampipe-updater` and Accept, nothing about the player). When the release is another build, the corner says UPDATE
AVAILABLE with the release's title and UPDATE (53 MB); the update screen shows the notes' first lines (from a line
starting "New", markdown stripped), the size and DOWNLOAD AND INSTALL, which downloads with a progress bar and
CANCEL. Online's "Update your game" puts UPDATE on the join screen. All of it works on a gamepad: d-pad up from PLAY
reaches the corner.

- **Which build is newer.** Each release carries `slampipe-build.json`, written by the build scripts from the same
  stamp they pack into the game (`res://build_stamp.txt`): the commit, the day, and each archive's name, size and
  SHA-256. The same commit as this build's: up to date. Another commit: an update, unless the release's day is
  before this build's (a build of your own, ahead of it). A `+changes` build (built from uncommitted work) is never
  the same as a release. Without the file, the release's `target_commitish` counts when it's a commit hash; a branch
  name says nothing, and then nothing is offered. Not the tag's commit: a release built from one commit and tagged
  at another would offer itself again after every update. Dev runs (no build stamp) never offer anything.
- **Windows.** The zip downloads into `.slampipe-update/` next to Slampipe.exe (a folder the game can't write in,
  like Program Files, is reported before anything downloads). Its size and SHA-256 are checked (GitHub's own
  `digest`, else the build file's), it's unpacked, then each old file is renamed to `*.old` and the new one moved in;
  if a step fails every step is undone. The new Slampipe.exe starts and the old one quits; the next start deletes
  the `.old` files and the staging folder. When Godot's TLS can't reach GitHub (Avast's Web Shield and the like sign
  GitHub's pages with their own root certificate, which Windows trusts and Godot can't read) or a download drops, it
  fetches through Windows' own `curl.exe` instead.
- **Steam Deck.** The .tar.gz is unpacked by the game itself (no `tar` needed), and the new `Slampipe.x86_64`
  (runnable) and README.txt are renamed over the old ones in place: the same folder, the same name. It doesn't start
  the new build itself: Steam started this one, and a game started by the game wouldn't be Steam's (its overlay, its
  Gamepad layout, Gaming Mode's tracking). So it says "Updated. Quit, then start Slampipe again from Steam" with QUIT.
- Every failure leaves the game as it was and says why in plain words (no connection, cut short, the wrong size or
  checksum, not an archive, no Slampipe.exe in it, a folder it may not write in, a file in use). Settings and play
  logs (`user://`) are never touched.

**Releasing.** `python tools/build_win.py` and `python tools/build_deck.py` from the same commit each add their
archive to `../builds/slampipe-build.json`; upload it to the release with the two archives. The archives' names must
start `Slampipe-windows-` (`.zip`) and `Slampipe-steamdeck-` (`.tar.gz`). Builds from before the updater (the 12 Dec
2026 "inbound" build and earlier) can't update themselves: their players download the new build by hand once.

**Testing.** Flags after `--` (release builds; a dev run only checks): `--update-url=URL` (another "latest release"
JSON), `--update-check` (headless: print this build, the release and the verdict, exit 1 if the check failed),
`--update-now` (headless: install it; exit 0 installed, 1 failed, 2 nothing to install), `--update-platform=linux
--update-target=PATH` (a Steam Deck install onto a test folder, from Windows), `--update-curl` (fetch through
curl.exe). `python tools/update_check.py` runs it end to end: it exports two real Windows builds (this one, and one
stamped as a newer commit), serves a fake release from a local server, and checks the old build finds it, installs
it, restarts as the new one and cleans up, sends nothing but `Slampipe-updater`, and fails cleanly (the folder as it
was, the old build still running) with no network, a download cut short, the wrong size or checksum, a damaged
archive, no Slampipe.exe in it, a 404, and a read-only folder; then a Steam Deck install onto a fake folder. The
settings file and a play log in a stand-in user folder stay untouched. `--fixtures` rewrites `tests/update_fixture*`
(the unit tests' archives). Not tested without a Deck: the runnable bit on a real Linux file system, renaming over
the running program there, and starting again from Steam.

## The arena

A flat floor 44 m wide with glass all round. Near each end the hole sits on top of a round mound, 4 m up, with only a
thin lip round its rim (1.6 m from the hole's centre) and a curved ramp falling away on every side, 60 degrees at the
top and easing out to the floor about 8.5 m from the hole. The mound backs onto the end glass, so from above its foot
is a U round the hole; beside it the floor runs flat right up to the glass. Straight in front, the flat between the
two mounds is 66 m.

Nobody stands on top. The column of light rising out of the hole is solid to robots (the ball goes straight through
it), so you can't stand in it or fly over the hole, and the lip outside it is too thin to stand on: put a robot up
there and the beam pushes it off down the ramp. Your boots lose their grip from 45 degrees up, and past 57 you can't
push, brake or turn at all, so walking up slowly you stall short of the top and slide back. The only way up is to
run at it: fast enough and you launch off the lip, beside the beam, and have a moment in the air to dunk, block or
catch an alley-oop before you come down the ramp again. Timing is everything: a light flying in flat out gets about
0.8 s in dunk range, a medium 0.6 s, a heavy carrying the ball only a third of a second. (The mounds and the air play
the same at any Speed: see the Developer settings below.)

The whole thing sits on the roof of a skyscraper at night, about 300 m above a cyberpunk city (the look is concept B,
`docs/arena/concepts/b_sky_port.jpg`, from three Gemini concepts there). Round the glass: a steel deck a step below the
pitch, an open glass parapet with a glowing rail at the roof's edge, and slim light masts with floodlight heads. The
roof is lopsided: on the broadcast camera's side it stops a few metres past the glass, so nothing stands between that
camera and the pitch and the city drops away right there; the far side is the wide part, with a helipad ringed with
lights, a parked car, a big neon billboard on a lattice mast (its art scrolls), the stair house, air handlers, a water
tank and antennas. Below, a city of thousands of towers (the same one every launch, from a fixed seed) runs out to the
horizon: the near towers top out 60 m and more below the roof, haze lies between their tops, streams of flying traffic
crawl between them, and only a few landmark towers far off rise to the roof's height or past it. Neon trims and signs
in magenta, cyan, violet and sodium; the pitch stays the brightest thing in the picture.

It is built to be cheap on a Steam Deck with six split views: the city is merged into 19 meshes (no node or script per
building), its windows and neon are emission textures (no extra lights: the pitch's 8 floodlights and the holes' two
glows are all there is), fog and haze do the depth, and the only thing that moves is two scrolling textures (the
traffic and the billboard). `scripts/view/rooftop.gd` builds the roof, `scripts/view/skyline.gd` the city, both from
`scripts/view/mesh_pack.gd` (merged meshes), and `tools/make_arena_textures.py` paints their textures into
`assets/arena/` (procedural, no credits). The car, the billboard's mast, the water tank and the air handlers are Meshy
models (`assets/arena/props/`, 60 credits: Gemini drew each one, meshy-t2 smart topology + meshy-n1 made it, about
1,200-2,900 triangles and a 1K texture each; the car's light strips glow); `rooftop.gd` scales each into its spot and
builds a plain stand-in if the file is missing.

## Controls

Each person plays one robot in third person, the camera over its right shoulder. The crosshair in the middle of your
view is your aim, and there's no aim help. One button throws; where you aim makes it a pass or a shot:

- Crosshair on something (a teammate, the floor, a ramp, down into a hole you can see): the ball flies exactly through
  that point. That's a pass, or a shot when it's at the hole (you can see into it from up in the air off the lip).
- Crosshair on open air (above the mound, the glass, the roof): a real throw. Hold for power, let go; the ball leaves
  along the crosshair and gravity does the rest, so a long shot means aiming above the hole.

The power meter (over your robot's head and under the crosshair) fills in 0.75 s, then empties again at the same rate
in another colour. Let go any time: on the way down the throw goes at the lower power the meter shows. Hold it all the
way to the bottom and the throw is called off: a fake. You keep the ball, and you let go and press again to wind up.
A fake works wherever the crosshair is.

How fast a full-power throw goes (so how far you can shoot) and how fast passes fly are two settings, Shot power and
Pass speed (Settings below): x each robot's own arm, 120% and 130% to start.

Your own motion goes into every throw, like a basketball: the ball leaves with 60% of your velocity on top of the
throw. A run-up at the target throws further, a jump on its way up adds lift, and running away throws shorter. A throw
at something still goes exactly through that point: the run-up counts toward your arm, so running at a point reaches
further than standing.

Tackles and abilities go where you look.

Two try-outs change that, each off to start and each person's own, online too (Settings > DEVELOPER, below):

- **Directional passing.** Press throw with the crosshair off the hoop and the left stick (WASD on the keyboard) picks
  the pass's way as you let go, relative to the crosshair: the stick 45 degrees left passes 45 degrees left of where
  you look. "Off the hoop" is decided as you press: more than 20 degrees either side of the line to the hole, wider
  close in (the hole's own width as you see it plus 10 degrees: 28 at 4 m, 43 at 2 m). A teammate within 30 degrees
  of the stick's way gets it, the best lined up (and nearer breaks a tie), led to where they're running; nobody that
  way, a flat pass along it, chest high 8 to 26 m out by the power. Pressed with the crosshair on the hoop, or the
  stick centred as you let go, it's the throw above. Hold for power and the fake work the same. While you hold, an
  arrow on the floor from your robot shows where it will go.
- **Directional tackles.** The melee move without the ball (tackle, shoulder, swipe) goes the way the left stick
  points, relative to the crosshair; stick centred, at the crosshair. The shoulder and swipe get the ball by reaching
  it, not by being aimed at it: the ball anywhere within 90 degrees either side of the lunge's way (not 35 of the
  crosshair), still only from the ball's side and within the move's reach.

|                    | Keyboard + mouse              | Gamepad                         |
|--------------------|-------------------------------|---------------------------------|
| move               | WASD                          | left stick                      |
| aim (turn camera)  | mouse                         | right stick                     |
| throw (pass/shot)  | Q (hold for power; to the bottom: fake) | LT                    |
| call for the ball  | Q without the ball            | LT without the ball             |
| dunk               | Q in the air on a flight to the hole | LT in the air on a flight to the hole |
| melee (each robot's own move, below) | E           | X or RB                         |
| ability            | F                             | LB or Y                         |
| jump               | Space                         | A                               |
| sprint             | Shift                         | RT or L3                        |
| call a play: LOB / SCREEN / SPREAD / GO LONG (on offence) | 1 / 2 / 3 / 4 | d-pad up / left / right / down |
| call a defence: BLITZ / MAN / ZONE / SPY (without the ball) | 1 / 2 / 3 / 4 | d-pad up / left / right / down |
| pause              | Esc                           | Start                           |

A dunk locks in early: press throw in the air while your flight (as it goes, jet included once fired) carries you
near the hole and the robot winds a windmill overhead as it flies and slams it by itself when it gets there
(`Match.dunk_path`); pressed when the flight won't get there, it's a jump shot's wind-up as before.

The d-pad never moves your robot: in a match it calls set plays with the ball and defences without it (see Calling
plays and Calling a defence under Robots), and in practice it's the sandbox keys. The keyboard + mouse is one player
(a second keyboard player would have nothing to aim with). The crosshair is plain on purpose: it never says whether a
throw is lined up or who it will reach. The mouse is captured while you play a match with it; Esc pauses and frees it,
and after switching windows a click in the game takes it back.

Screens: one person full screen, two top / bottom, three or four 2x2, five or six 3x2 (an empty cell shows the
broadcast camera). Bots-only matches and the join screen use the broadcast camera.

F1 shows the controls card (keycaps for keyboard and gamepad, grouped: move, ball, melee, ability, and the game keys
with the plays under them, and the defences the same keys call without the ball) at any time; it also shows by itself for a few seconds at the first kickoff. F11 or
Alt+Enter switches full screen at any time.

## Menus

Everything works with the mouse, the keyboard (arrows or WASD, Enter / Space, Esc to go back) and any gamepad (stick
or d-pad, A, B to go back); whatever has focus glows cyan.

- **Front menu**: the logo (see Logo), then Play, Practice, Watch bots, Host and Join (online, see Playing online),
  How to play and Rules (side by side, like Host and Join), Settings, Quit.
- **Practice setup**: pick your robot from three cards (what it's good at, its ability, its melee), the opponents
  (none / dummies / bots), the starting spot and the drill (free practice, the alley-oop or block drills: see Drills),
  then Start. The device that pressed Start plays.
- **Join screen** (Play): a card per robot, three a team. A / Space joins, left / right (stick or A / D) picks a
  team, up / down a spot, Q / E (LB / RB on a gamepad) steps your robot through Sentinel, Vector and Relay (you
  start on your spot's own robot, and a pick goes with you to another spot), Start / Enter plays, Back / B / Esc
  leaves your spot (again: back to the front menu). The footer and the line under the title say so. Bots fill the
  empty cards, and every card shows the robot it will play, the bots' too (Picking robots, under Robots). Bot skill
  is the row under the cards (click, F3, or X on a gamepad). F2 watches six bots, P / Y goes to practice setup.
- **Pause** (Esc / Start in a match): Resume, Controls, Settings, Leave to menu. Esc / Start / B resumes;
  Backspace (or Back on a gamepad) leaves to the front menu. In practice it also has a Drill row (and in the alley-oop
  drill a Rim defender row): left / right switches.
- **Final score**: Rematch (Enter / Start), Change teams (Esc / Back: the join screen), Main menu.
- **How to play**: the game in a few short lines (scoring, throwing, power and fakes, hits, passing) and the
  robots; its Rules button opens the rules.
- **Rules**: every rule, a page at a time, big enough to read from the couch: The match (scoring, the tip-off,
  restarts, own goals, goaltending, the buzzer, overtime, replays), The inbound (the chute, its ring, the shield,
  the safety valve), The kickoff (the try-out restart: the line-up, the kick, onside kicks, touchbacks, the return, the
  formations), The ball, Contact, The robots (a card each: melee
  without and with the ball, ability and its cooldown), The paint (the ring on the floor, the faint outer ring), Size,
  Calling plays and Teams. Left / right (arrows, A / D, d-pad, stick) or LB / RB step the pages (round from the last
  to the first), a click on a tab along the top goes straight to that page, Enter / A on NEXT reads on and the last
  page's DONE goes back; Esc / B too. The words are all in `scripts/view/rules_text.gd` (`RulesText`): the robots'
  names fill in from `UiText.ROBOTS` and the match length, points and paint size from `Match`, so they follow
  changes there; the play calls and their keys are one table (`PLAYS`).
- **Join an online game** (Join): the host's address and port, a keypad for gamepads, the recent hosts and how the
  connection is going (its own Back stops trying). Online, the join screen, pause menu and final score say who hosts,
  and a joining PC's have no Start, Watch bots, Rematch or Change teams (the host's). When online play ends, a note
  says why (the host left, the connection dropped, another version) over the front menu.

During play the screen only carries the score and clock, banners, toasts, and on each person's own view the
crosshair with its power and stamina bars, their ability (gold when ready, grey with the seconds left) and, on a
split screen, their tag.

## Replays

After every score in a match (bots-only watching too, never in practice) the goal is replayed. Play runs on for
0.6 s after the ball goes in (the banner, the shake), then the match stops where it is and the replay takes the
whole screen, split screen or not, on a camera of its own, with a pulsing REPLAY tag top left saying who scored and
how (`+3 ORANGE - DUNK BY P1`) and the skip keys along the bottom:

- it shows the last 4 s before the ball went in and 0.5 s after it;
- it plays at full speed until 1.5 s before the ball goes in, eases down over 0.4 s to 0.28x, stays there for the
  last 1.1 s and 0.1 s after, then eases back up to full speed by the end. About 8.3 s in all, 4.3 of them the last
  1.2 s;
- the camera is broadcast-style: high behind the play and off to the side, far enough back for the scorer and the
  ball (it pulls back when they're far apart), then as it slows down it swings down to a low angle beside the hole,
  side-on to the way the ball comes in, picked round the hole so no robot crowds the lens, and slowly orbits it
  through the slow motion. A little shake as it goes in. It never crosses the line (it stays on the follow camera's
  side) and stays inside the glass;
- A (any gamepad), Space, Enter or a click skips it. Esc / Start pauses it like play;
- afterwards everything is exactly where it was and play goes on from the same tick: the rest of the goal's wait
  (2 s), then the restart. For the goal that ends the match (overtime), the replay, then the final score.

While it plays the match isn't stepped: the clock doesn't run, bots don't think, the audio gets no events or ticks
(the music plays on), and the live robots, ball and every camera are hidden and left exactly as they were. Its sound
is the match's own: as the replay reaches each recorded event (throws, catches, hits, the swish and the dunk) that
sound plays again, from the replay's camera, pitched down with its speed (0.6 at the slowest, so the slow motion
comes out deep), with a broadcast whoosh as it starts and a quick one back. Whistles and the buzzer aren't replayed. The
goal banner and toasts are held under it and come back for the rest of their time. The Replays setting turns it off.

How: every match tick goes on a tape (`scripts/view/replay.gd`): the last 6 s, every athlete's, intent's and the
ball's plain script variables (read by name, so new ones come along by themselves), who holds the ball, the ball's
spin as drawn and the shockwave effects. The replay draws its own robots and ball (built for each replay) from
stand-in Athletes and a stand-in Ball filled from the tape, run unseen through 1.5 s before the replay starts so a
robot already in bits shows that way. `tools/replay_check.gd` checks it all (below). `docs/renders/replay_follow.png`
is a replay's normal-speed follow 2.2 s before a dunk, `replay_slowmo.png` the slow motion beside the hole 0.2 s
before it goes in (`scene_shot.gd --shot=replay --kind=dunk --seed=3 --tau=-2.2` / `--tau=-0.2`), and
`ui_replay.png` the REPLAY tag over a 4-way split.

## Settings

From the front menu or the pause menu, in two columns: Screen and controls on the left, Game and Sound and online
on the right (down walks them in the order below). Saved as you change them to
`%APPDATA%/Godot/app_userdata/Slampipe/settings.cfg` (`user://settings.cfg`) and applied at the start.

| Setting | Values |
|---------|--------|
| Display | Windowed / Borderless (fills the screen, no mode switch) / Fullscreen (exclusive). F11 or Alt+Enter toggles |
| Field of view | 80 to 110 degrees across a 16:9 view (95) |
| Mouse sensitivity | 0.2x to 3x |
| Gamepad look sensitivity | 0.4x to 2.5x |
| Invert look up / down | off / on |
| Help hints | on / off: the controls card at the first kickoff and practice's key strip (F1 works either way) |
| Bot skill | Easy / Normal / Hard (`--skill=` sets it for one run) |
| Replays | On / Off: the replay after every score in a match (On) |
| Shot power | 100% to 200% in 5% steps (120%): how fast every throw at the hole can go, x each robot's own arm (100% is the robots as built: `Athlete.ROLES` arm). The range grows about as its square: a standing full-power shot reaches 16 / 27 / 19 m (Sentinel / Vector / Relay) at 100%, 24 / 40 / 29 m at 120%, 38 / 64 / 47 m at 150%, 70 / 115 / 86 m at 200% (83 m is hole to hole); a run-up reaches further. Bots pick their shots, aim and spread by it |
| Pass speed | 100% to 200% in 5% steps (130%): how fast every pass flies, x each robot's pace (the Relay's own 1.3x on top) and the arm behind it. Across the floor: the Sentinel about 17.5 m/s at 100% (his arm caps it), the Vector 19, the Relay 24.7; at 130% 23 / 24.7 / 32.1, so a 15 m pass takes 0.58 / 0.53 / 0.42 s (0.82 / 0.70 / 0.53 at 100%) |
| Music volume | Off to 100% (70%): the Music bus |
| Effects volume | Off to 100% (90%): the SFX bus (every sound effect, menu clicks too) |
| Online port | 1024 to 65535 (7777): the UDP port a host listens on and Join fills in (`--port=` sets it for one run) |

Headless runs (tests, tools, smoke runs) never read or write the settings file: they always play with the defaults.

**DEVELOPER**, beside DEFAULTS under the columns, opens a page of try-outs and numbers to play with: a tab per group
(SPEED, PASSING, TACKLES, RESTART, CONTACT, DEFENCE) with rows of switches and sliders, a line under the rows saying
what the row in focus does and its range, and RESET TO DEFAULTS for the whole page. The defaults are the game as it
plays now (the try-outs off; the inbound chute, the contact rules, defensive calls and jump balls on). LB / RB (Q / E, or a
click on a tab) change the tab, the d-pad (or W / S) moves, left / right (A / D) changes a slider, A (Enter) flips a
switch, B (Esc) goes back to Settings. Saved like the rest. The SPEED, RESTART, CONTACT and DEFENCE rows are game
rules: online the host's count for everyone (START), all but Defensive calls. That one, and the PASSING and TACKLES
ones, are each person's own, online too (a client's go to the host with its input). A new row is one entry in
`Settings.SPEC` (section `developer`, with `lo`/`hi`/`step`, `fmt` and `help`; a choice: `choices` and `names`) and
one in `Menus.DEV_ROWS`, whose first field is its tab.

| Developer | Values |
|-----------|--------|
| Robot speed, Time to top speed, Acceleration ramp, Mound feel kept | The pace, below (`speed_scale`, `accel_ramp`, `accel_curve`, `mound_fix`) |
| Directional passing | Off / On (Controls above) |
| Hoop wedge (stays a shot) | ±10° to ±45° (±20°): how close to the line to the hole the crosshair must be as you press for the throw to stay a shot (close in it widens to the hole's width plus 10°) (`Match.HOOP_WEDGE`) |
| Teammate cone | ±10° to ±60° in 5° steps (±30°): how far off the stick's way a teammate can be and still get the pass (`Match.PASS_CONE`) |
| Directional tackles | Off / On (Controls above) |
| Contact arc | ±30° to ±90° in 5° steps (±90°): with Directional tackles, how far off the lunge's way the ball can be and the shoulder or swipe still gets it (`Match.CONTACT_ARC`; off it's 35°, `Match.MELEE_CONE`) |
| Restart after a score | Inbound / Kickoff / Classic (Inbound): the inbound chute (Rules worth knowing), football's kickoff, or the old restart with everyone on their spots and the ball in hand (`Match.restart`, `Match.RESTARTS`). The host's online |
| Inbound: invincible time | 0 to 3 s in 0.1 s steps (1.0 s): how long the robot that takes the ball out of the chute can't be hit (or hit anyone) (`Match.INV_TIME`). The host's online |
| Inbound: a pass ends it | On / Off (On): passing or shooting ends the invincibility at once; off, it runs its time (`Match.INV_PASS_ENDS`). The host's online |
| Inbound: chute wait | 1 to 8 s in 0.5 s steps (3 s): how long the ball waits up out of the chute before it drops, a loose ball (`Match.CHUTE_WAIT`). The host's online |
| Inbound: chute rise time | 0.3 to 2.5 s in 0.1 s steps (1.0 s): how long the ball takes to come up (`Match.CHUTE_RISE`). The host's online |
| Inbound: chute from the hole | 9 to 16 m (10 m, the top of the paint): where the hatch opens, on the centre line in front of the hole (`Match.CHUTE_OUT`; under 9 it would be on the mound). The host's online |
| Kickoff: time to kick | 2 to 10 s in 0.5 s steps (5 s): with the restart Kickoff, how long the kicker has; then the game kicks it deep for them (`Match.KICK_TIME`). The host's online |
| Kickoff: onside distance | 5 to 20 m (10 m): how far past the kick line the kick must go before the kicking team may take it (`Match.KICK_ONSIDE`). The host's online |
| Sacks | On / Off (On): a hit on a robot winding up a throw is a SACK (`Match.sacks`). The host's online |
| Sack stagger | 1.0x to 3.0x in 0.1 steps (1.5x): how much longer a sacked robot stays down or staggered than after the same hit (`Match.SACK_STAGGER`). The host's online |
| Lead blocks | On / Off (On): off the ball while your team has it, melee is a BLOCK (`Match.lead_blocks`). The host's online |
| Block lock time | 0.5 to 2.0 s in 0.1 steps (1.0 s): how long a block ties a defender up, for a blocker his size or bigger (`Match.BLOCK_LOCK`). The host's online |
| Pancake size ratio | 1.2x to 3.0x in 0.1 steps (2.0x): a blocker this many times the defender's power, closing at 6 m/s x the Speed (8.7 m/s at the default 145%) or more, flattens him (`Match.PANCAKE_RATIO`; the Sentinel is 2.5x the Relay, 1.6x the Vector). The host's online |
| Pick-six burst | On / Off (On): an interception gives a burst of speed (`Match.pick_burst`); a kick caught or recovered doesn't. The host's online |
| Burst time | 0.5 to 2.0 s in 0.1 steps (1.0 s) (`Match.BURST_TIME`). The host's online |
| Burst speed | 1.1x to 1.6x in 0.05 steps (1.30x): top speed during the burst, x the robot's own (`Match.BURST_SPEED`). The host's online |
| Defensive calls | On / Off (On): without the ball, 1-4 / the d-pad call a defence for your bot teammates (Calling a defence, under Robots). Off, those presses do nothing on defence, as before (`Controls.def_calls`, `Intent.def_calls`). Each person's own, online too |
| Jump balls | On / Off (On): a pass coming down among both teams, someone jumping, is a contest (Rules worth knowing). Off, the nearest hand catches it, as before. The host's online (`Match.jump_balls`) |
| Jump ball tip margin | 0 to 25 points (8): bids this close (a perfect jump scores 80) tip the ball loose instead of anyone catching it (`Match.JB_MARGIN`). The host's online |
| Jump ball timing | 0.10 to 0.50 s in 0.05 s steps (0.25 s): how far either side of the top of the jump still scores for timing (`Match.JB_WINDOW`). The host's online |

The RESTART and CONTACT rows are rules of the match, not each person's own: like Shot power, a match takes them as it
starts (`Game.restart_rules`: `Match.RESTART_RULES`, `Match.restart_rules()` / `set_restart_rules()`;
`Game.contact_rules`: `Match.RULES`), and online the host's go out with START and rule everyone's match (a RESTART
change reaches a match already on at its next restart). `--restart=inbound|kickoff|classic` (`--kickoff=1|0` is the
old switch: kickoff / classic), `--inv-time=1.5`, `--chute-wait=4`, `--kick-time=4`, `--kick-onside=12`,
`--sacks=0|1`, `--blocks=0|1`, `--burst=0|1` set them for one run, and `tools/selfplay.gd` takes the same flags, and
`--contact=off` (all three contact rules); it prints a contact block (points, turnovers and seconds per possession,
sacks, lead blocks, pancakes, pick-six bursts per game).
The DEFENCE tab's jump-ball rows travel with the contact rules (`Match.JUMP_RULES`, in `Match.rules()` and
`Match.set_rules()`: START, the play log's match line, the online log's contact-rules line). `--jump-balls=off` and
`--def-calls=off` set the two switches for one run.

Shot power and Pass speed are the match's (`Match.shot_power`, `pass_speed`, defaults `Match.SHOT_POWER` and
`PASS_SPEED_X`): a match takes them from the settings as it starts (`Game.ball_power`), so tools and tests set them on
the match. One changed from the pause menu reaches the match on at once (practice too: its arc and reach line move).
Online the host's rule: they go out with the match's START, a joining PC's match uses them whatever its own settings
say, and a change on the host counts from its next match. The jump-ball rule travels the same way, with the contact
rules (`Match.JUMP_RULES` in `Match.rules()`: `Game.contact_rules`). `--shot-power=150` / `--pass-speed=150` (%) set
them for one run, and `tools/selfplay.gd` takes the same two flags. Neither goes below the robots as built: under 100% the
heavy can't pass out of the paint or shoot from outside it, and bot games stall (selfplay at 70% / 70%: the heavies
held the ball 2 minutes a game, 2.7 points a game, and 14 of 40 games were still level at selfplay's 400 s limit).

**The pace** (the Developer page's SPEED tab): how fast the robots move, held
like Shot power and Pass speed (the match's `Match.speed_scale`, `accel_ramp`, `accel_curve`, `mound_fix`; the
host's go to everyone online in START; `--speed-scale=145` (%) / `--accel-ramp=1.75` (s) set them for one run, and
`tools/selfplay.gd` takes those and `--accel-curve=off`, `--mound-fix=100`):

| Key | Range (default) | What it does |
|-----|-----------------|--------------|
| `speed_scale` | 80% to 200% in 5% steps (145%) | Every ground speed (run, sprint, carry, the moves' lunges and bursts, boost) x this; moves that cover a set distance (dash 4.5 m, truck 5 m, the lunges) take that much less time. 100% is the game before 12 Dec 2026. At 145% the medium crosses the 66 m floor from a standstill in 4.7 s (NBA guards: about 3.9 s for a 28.65 m court, top speed about 2 s in), the heavy 5.8, the light 3.85 |
| `accel_ramp` | 0.5 to 3 s in 0.25 s steps (1.75 s) | How long the medium takes from a standstill to 90% of its sprint; the push falls off as it nears its top speed (it was a flat push, top speed in half a second). The heavy takes 1.3x as long (2.3 s), the light 0.85x (1.5 s): the old ratios. Braking and grip go with the Speed, so a stop or a cut takes as long as before |
| `accel_curve` | on / off (on) | Off: the old flat push, x the Speed (top speed in about half a second) |
| `mound_fix` | 0% to 100% in 10% steps (100%) | How much the mounds and the air keep the old game: on a mound's ramp the pushes, the slide back and gravity's pull go with the Speed squared (the same path up, quicker), and leaving the ground (off the lip, a jump, off the deck) a robot keeps 1 / Speed of its speed, so it stalls, launches and flies as before. 0%: no help, faster robots fly higher off the lip |

Hits go with the Speed too (`Match.HARD_HIT`: a tackle has to land at the same share of top speed to blow someone
apart). Throws don't: passes and shots fly as before (the slowest pass, the heavy's at 130%, 23 m/s, still outruns the
fastest carrier, the light boosting with the ball at 19 m/s), and a throw on the run carries 0.6 of the thrower's
faster run, so a run-up reaches further than before. Sprint stamina lasts the same seconds (so it carries a robot
further). `tools/pace_check.gd` measures all of it per robot (top speeds, time to 90%, crossing the floor, stops,
cuts, where a walk up a mound stalls and how high a run launches, jumps, the moves, the tip-off ring):
`Godot_console --headless --path . --script res://tools/pace_check.gd -- --x [--scale=1.45 --ramp=1.75 --curve=on --mound=1]`.

## Sound

One looping track under the menus and matches (`assets/audio/music/arena.ogg`): a futuristic hip-hop instrumental,
boom-bap and trap drums, 808 sub bass, synth stabs, 92 BPM, an 83.5 s loop of 32 bars. It sits a little lower in a
match than in the menus, and lower again while paused.

Sound effects (`assets/audio/sfx/<name>.wav`, mono; the ones that repeat a lot also `<name>-2.wav` up to
`<name>-6.wav`), started by `scripts/audio.gd`:

| When | Sound |
|------|-------|
| the opening tip-off: 3, 2, 1, then the drop | a `ui_move` tick per count (1 a touch higher), `whistle` as it drops |
| every restart after a score (the kickoff's line-up too) | `whistle` |
| the inbound chute opening | `jet`, low, at the hatch |
| the inbounder picking it up (invincible) | `boost`, high |
| a hit coming off the shield | `hold`, low |
| the shield running out | `whiff` |
| a kickoff formation called while lined up (1-4 / the d-pad) | the same team chirp as a set play (`call_lob` ...) |
| a score | `swish` (the ball going in) with `goal` (horn and crowd), or `dunk` (bigger) for a dunk; everything else ducks under it for 1.6 s |
| the clock runs out | `buzzer`, then `banner` as the final score comes up; `banner` also for OVERTIME and each match start |
| a pass, a shot, a dunk's swing | `throw` / `shot`, louder and higher the faster the ball leaves |
| a contested shot (a defender close enough to widen it) | `contest` with the `shot`: quiet for a defender the shooter's size, full for a much bigger robot or a Sentinel in his paint, none for a smaller one (picked none for now: no sound) |
| a person holding a throw | `charge`, a hum whose pitch follows the power meter up and back down; `fake` when it runs out |
| the ball hitting something | `ball_floor`, `ball_ramp`, `ball_glass` or `rim` (the metal clank), louder the harder it hits |
| catch / pickup, the ball handed back | `catch` / `pickup` |
| a steal (STOLEN!) or an interception (PICKED OFF!) | `steal`; the interception's pick-six burst `boost` too |
| a lead block taking hold (BLOCK) | `bump`, lower; a PANCAKE is a hard hit's sounds |
| a really sharp cut (75 degrees or more from 8 m/s x the Speed: 11.6 m/s at the default 145%) or a stop from a full sprint | `skrrt` (at most one per robot every 1.6 s, one from anyone every 0.4 s, only within about 26 m) |
| DASH / SPIN / TRUCK | `dash` (whoosh) / `spin` (whirl) / `truck` (heavy stomps and rumble) |
| BOOST / JET / SLAM | `boost` (rocket burst) / `jet` (thrust) / `slam` (two metal fists hitting the floor) |
| the Sentinel's TACKLE going off | `shockwave` |
| a lunge: the Relay's STEAL / the Vector's SHOULDER / the Sentinel's TACKLE | `swipe` / `lunge` (an air-piston hiss and whoosh, lower for the Sentinel) |
| a STEAL swipe missing | `whiff`; when it reached the carrier but not the ball, `hold` on him too |
| a hit: bump / hard | `bump` / `tackle` and `blowup` (metal bursting apart and clattering); `reassemble` as it flies back together |
| a strip (STRIPPED!) | `bump` and `strip` (the ball knocked loose) |
| STUFFED! (a dunk swatted, or stolen or stripped on its way in) / BLOCKED! (a shot caught at the hole) | `stuff` (in place of `tackle` on a swat, of `strip` on a strip) / `catch` with `stuff` |
| a carrier holding on: a soft hit or a shoulder that didn't knock the ball loose | `hold` with the `bump` |
| jump, launch off the lip | `jump` / `launch` |
| landing after a real drop (falling faster than its own jump lands, or 1.1 s in the air) | `land` |
| your own robot sprinting | `step`, one quiet footstep a stride; never anyone else's |
| calling for the ball | `call` |
| an alley-oop: a pass caught in the air and dunked before landing | `oop` on top of the `dunk` |
| a set play called (1-4 / the d-pad: LOB, SCREEN, SPREAD, GO LONG; see Calling plays) | `call_lob`, `call_screen`, `call_spread`, `call_long`: a team chirp, heard only on a PC where someone on the caller's team plays, at full volume (like the word on their crosshairs); online it comes from the host's event, once |
| a defence called (the same keys without the ball: BLITZ, MAN, ZONE, SPY) | the same key's chirp (`call_lob` for BLITZ and so on), the caller's team only |
| a jump ball (JUMP BALL!) | `bump`, a little quieter, where it was contested (with the `catch`, or alone when it's tipped) |
| menus | `ui_move` (focus, a setting stepped), `ui_accept`, `ui_back` |

Robots and the ball are quieter the further they are from the nearest robot that has a camera (each person's own,
whatever the split): full volume within 7 m, down evenly to 18 dB quieter at 48 m and beyond. With nobody playing
(watching bots) the ball is the listener. Whistle, horns, buzzer, banners, the alley-oop sting and clicks are never
quieter. A missing file plays nothing.

The mix: ball bounces, catches, pickups, skids, steps, landings, jumps, bumps, swipes, lunges, steals, holds,
tackles, blow-ups, passes and shots each have 2 to 6 takes that play in turn (never the same one twice running), and
every robot sound gets a small random pitch and volume change, so nothing repeats exactly. Robot and ball sounds
play on the World bus, which a score ducks 9 dB for 1.6 s; the horns, whistle, buzzer, banners, the alley-oop sting
and clicks play on SFX, which has a small arena reverb (10% wet); Master has a gentle limiter (-0.5 dB ceiling). The
Effects volume sets SFX (World goes through it).

The sound board, `docs/sound_board.html` (open it as a file), lists every sound with all its takes: click one to
hear it, trimmed and levelled as the game plays it. The ones playing are green. The newest sounds come first, five
takes each side by side, each with the command that picks it under it (click it to copy). Say "steal: take 3", or
run `python tools/make_sfx.py --pick=steal:3`, to swap one in; nothing new is generated.

To remake them (ElevenLabs; the key is `ELEVENLABS_API_KEY` in the environment or the Windows user environment):

```
python tools/make_music.py --force                    the track (about 824 credits for 2 minutes) -> assets/audio/music/src/arena.mp3
blender -b --factory-startup --python tools/loop_music.py -- arena --bpm=92     cut it on bar lines -> arena.ogg
python tools/make_sfx.py --only=skrrt,rim [--takes=3]  new takes (3 to 16 credits each), scored, best picked
python tools/make_sfx.py --pick=skrrt:3,1             play take 3 as skrrt, take 1 in the rotation (free)
python tools/make_sfx.py --pick=contest:none          play nothing for contest; its takes stay on the board (free)
python tools/make_sfx.py --auto[=skrrt]               re-pick by the numbers (free)
python tools/make_sfx.py --prep                       re-trim, re-level and re-score every take (free)
python tools/sfx_check.py                             the numbers: length, peak, loudness, attack, tail, clipping
Godot_console --headless --path . --script res://tools/sound_check.gd -- --x
```

`loop_music.py` finds the beat (onset autocorrelation, then a fine search over the whole track), starts the loop on
a downbeat a few seconds in, ends it a whole number of 4-bar phrases later where the sound best matches the start,
and blends the last 0.6 s into what comes before the start. Prompts, lengths, loudness targets and what each sound
is scored against are in `make_sfx.py`'s SOUNDS: raw takes in `assets/audio/sfx/src/<name>.<k>.wav` (take 0 is the
first pass's), the levelled ones the board plays in `takes/`, the picks in `picks.json`. A take scores well for a fast
attack, a short ring, one clean hit, the right brightness and low end for what it is, no clipping and no cut-off
tail. The mix and when each plays are in `audio.gd` (SOUNDS, HOOKS). `sound_check.gd` checks every
hook has its file and every file is used, the variants against `picks.json` and that they rotate, each moment with a
sound of its own (lunge, whiff, steal, strip, STUFFED, BLOCKED, holding on, a contested shot, an alley-oop: fed in
by hand, and replayed from what the event noted, never from the match as it is by then), the play-call chirps (each
call its own, only for the caller's team, once a call through the game's tick), the buses
(limiter, reverb, World), the duck under a score, the volume settings, the distance rule, that the ball's hits are
heard as what they hit, that footsteps only come from a person's own robot, and counts every sound in a whole
headless bot match (skids, landings and footsteps thinned).

## Robots

The roles, as the user sees them in basketball terms: the heavy is the centre (Shaq: owns the paint at both ends,
blocks shots, wins anything close to him), the medium the star wing (Kobe / LeBron: the slasher and dunker, too fast
for bigs and too big for guards, no real weakness), the light the point guard (Iverson: fast passes, quick handles
and hands, range; attacking the rim is a prayer). Any robot can be picked, so a team can be three of one kind.

**Picking robots** (an unofficial rule for now). On the join screen each person picks their robot (Q / E, LB / RB;
until they do, they play their card's own: Sentinel, Vector, Relay down the column). Bots fill the other cards so
that every team has a Sentinel: when none of a team's people picked one, one of its bots plays it. Its other bots
play what the team is missing, the Vector first, then the Relay (then whatever there's least of), each staying on
its own card's robot when that's one of them. So two people on Relays get a bot Sentinel, two Sentinels get a bot
Vector, and one person on the Vector gets a bot Sentinel and a bot Relay; a team of bots alone is one of each. Only a
team of three people can do without a Sentinel, or play any mix (three Relays is fine): its column says "No
Sentinel: nobody owns the paint". The cards show it all before Start, and the match plays exactly that, one line-up
per team (`Match.new(seed, [orange's, teal's])`, `Match.fill_lineup`; the same line-ups `tools/selfplay.gd`'s
`--orange=` / `--teal=` play). Practice is unaffected: it has its own robot pick.

Bots play positions (`scripts/sim/bot.gd`). Each team's line-up decides them: the biggest robot is the centre, the
next the wing, the smallest the guard. With three of a kind they go by slot, so one plays each position. The
position decides where a bot goes and what it looks for. Its robot's own tools (melee move, ability, arm, speed)
decide how it does it.
- **Centre** (the heavy's job): on defence it waits up the mound in its own paint, 3.5-4.5 m from the hole on the
  ball's side, which is where a heavy reaches a dunker. It steps out to a carrier who comes into the paint or winds
  up close, jumps as a dunker comes in (a medium's dunk is only swatted by a heavy in the air), leans on anyone camped
  by the hole, and doesn't chase out to the perimeter. On offence it goes up with the play, posts up in their paint
  once the ball is over halfway (on the ball's side, or round from a defender), and finishes with a quick short shot.
  With the ball in its own end it hands it to the guard. When a chaser comes at its ball side it trucks, so it can't
  be stripped.
- **Wing** (the medium, the slasher): waits in a slot 15 m out on the weak side and cuts at the rim. With the ball,
  in its range it picks the drive or a long open shot. It dashes past whoever is in the way or closing on the ball,
  goes round a heavy guarding the rim, and dunks: off the lip, or (the medium) the long JET dunk. That means
  sprinting straight at the hole, taking off 8-11 m out and firing JET 0.4 s later. With an anchored heavy waiting
  on its line it mostly shoots or passes instead.
- **Guard** (the light, the point guard): brings it up and moves it on quickly, a cutting wing or a posted-up centre
  first. It pulls up from 8 m or more in its range and keeps moving round the arc. A light doesn't drive at an
  anchored heavy: it shoots or kicks it out. With the ball it boosts away from pressure in the open court.
- **Defence** for the wing and guard: whichever is nearer the ball (the guard is keener) takes the carrier and goes
  for the steal or strip. The other sits in the passing lane to the receiver nearest our hole. Up to halfway the
  on-ball one picks the carrier up in front rather than pressing full court.
- Kept from before: tip-offs, restarts, loose balls (the nearest two go, the centre keener near a hole), passing to a
  person who calls for it, flattening whoever closes on a teammate with the ball, and the skill levels.

**Set plays.** On top of their positions the bots run a small playbook from basketball and football. The carrier
calls a play by situation (one at a time a team, 2 s apart at least) and the teammate it's built round plays its part.
The bots never draft a person into one of theirs; people call their own (below).
- **Pick and roll**: the guard or wing has a defender on it and our centre is 3.5-10 m from him. The centre runs at
  him and knocks him off the play (the heavy's tackle at a run flattens him; right on him even a bump frees the
  ball) while the handler keeps the ball alive. Then the centre rolls to the rim, and the handler hits him if he's
  open in the paint, or drives (the wing turns the corner and goes) or pulls up.
- **Alley-oop**: a medium with JET ready, 12.5-22 m out, with no heavy of theirs near its line or the catch. It cuts
  straight at the hole, takes off 8-10 m out and jets. As it leaves the floor the carrier lobs the ball to where it
  will be (`Bot.air_path` predicts the flight), out of every defender's reach. It catches it up there and dunks. The
  guard's quick arm throws it best.
- **Drive and kick**: the light, 12-22 m out with a lane and a set defence (someone besides its man back near the
  hole), attacks the gap toward the foot of the ramp. When a second defender comes to help, it passes to the teammate
  that help came off (else whoever's open). No help by 7.5 m out: it pulls up.
- **Go route** (football): a teammate (not the centre) is behind their defence and 6 m or more ahead of the ball.
  The carrier throws it a long lob to where it will be, if it gets there before anyone of theirs.
- **Help defence**: the wing and guard step up to a carrier who drives at their hole past his man (or whose man has
  been flattened: the switch). That leaves their own man open for the kick-out.

**Calling plays.** People call plays too, on offence (their team has the ball): 1-4 on the keyboard, the d-pad on a
gamepad. Only the caller's bot teammates respond. The call shows as a word under the crosshair of everyone on that
team on this PC (LOB, SCREEN, SPREAD, GO LONG; a teammate's call has their tag in front). A call replaces whatever play
the bots were running. It ends after 5 s, when it has done its job, or when the ball goes elsewhere (a shot, another
pass, the other team), and then the bots go back to calling their own (`scripts/sim/bot.gd`, "people's calls").

| Call | Key | Pad | With the ball | Off the ball (a bot has it) |
|------|-----|-----|---------------|-----------------------------|
| LOB (alley-oop) | 1 | d-pad up | A bot cutter (the Vector if a bot plays it) runs at the rim: the JET cut if its jet is ready and it has room, else up the mound and off the lip. Your next pass is the lob to where it will be in the air; it catches and dunks. | "Lob it to me": run at the rim. The carrier lobs it to where you'll be as you get there (best: sprint straight up the mound, then press throw to dunk). |
| SCREEN (pick and roll) | 2 | d-pad left | A bot (the Sentinel if a bot plays it, else the nearest) runs at your man and knocks him off you, then rolls to the rim. Your next pass goes to the roller. | "Screen for me": a bot screens your man; the carrier finds you once you're free (or the roller). |
| SPREAD (drive and kick) | 3 | d-pad right | The bots spread to open spots round the arc (corners, wings, the top). Your next pass finds the most open one. | The bot carrier drives and kicks it out when help comes (to you first if you're open); the others spread. |
| GO LONG (go route) | 4 | d-pad down | A bot (not the Sentinel if another can) runs deep. Your next pass is the long lob leading it. | You run deep; the carrier throws it long once you're ahead and clear. |

"Your next pass" is any throw that isn't a shot: the crosshair on the floor, on the teammate or anywhere but at the
hole you attack or up into the air toward it (right on another teammate it still goes to them). The play chooses where
it goes and when it lands; how hard you held it doesn't matter. A shot is still a shot. Online, a joining PC's calls
go to the host with its other presses. In practice 1-4 and the d-pad stay sandbox keys (but LOB works in the alley-oop
drill, see Drills). Fake people (`--humans=N`,
bots with cameras) never call. The play log records every call, whether the bots ran it, whether it did its job and
whether it scored (see Play logs). Each call has its own chirp for the caller's team (Sound).

**Calling a defence.** Without the ball (the other team has it, or it's loose and not your own pass in the air) the
same keys call a defence for your bot teammates (Settings > Developer, DEFENCE: Defensive calls, on to start). The
word shows under the crosshairs of your team on this PC with DEF in front (DEF BLITZ; a teammate's with their tag),
with the key's chirp. It holds until your team gets the ball, a score or a restart, or another call; the bots play it
while the other team has the ball (`scripts/sim/bot.gd`, "defensive calls"; `Match.DEF_CALLS`, `Match.defence`).
Lined up for a kickoff the keys pick your formation instead, and with the kick in the air they do nothing; the
kickoff's own play (the coverage, the wall, the return) comes first, the called defence after it. A blitzer or a
marker can be lead-blocked like anyone: tied up, it pushes, then goes back to the call.

| Call | Key | Pad | Your bot teammates |
|------|-----|-----|--------------------|
| BLITZ | 1 | d-pad up | Both go at the carrier wherever it is: no containing in front, and the Sentinel leaves his paint too. |
| MAN | 2 | d-pad left | Each marks one of theirs, matched at the call by position (centre on centre, wing on wing; two bots swap men when that's 12 m nearer in all), 1.4 m off him, goal-side and ball-side; on him when he gets the ball. |
| ZONE | 3 | d-pad right | Two hold the lanes from the carrier to its two receivers (55% of the way out), and when it's thrown they go for the first point of the pass they can reach before it does and jump for it. |
| SPY | 4 | d-pad down | The quickest that isn't the Sentinel shadows their slasher (their Vector nearest your hole, else their wing), 2.2 m goal-side, and goes up when he does; the biggest of the rest guards the paint. |

MAN and ZONE expect you on the ball. When nobody of yours is within 4 m of the carrier, the nearest of your bots (not
the Sentinel) picks him up, or steps up to him when he drives past everyone. The Sentinel drops back into the paint
once the ball is within 18 m of your hole, unless his own man has it.

Bots on a team with no person keep the usual defence. `tools/selfplay.gd --defcall=blitz|man|zone|spy --defteam=teal`
has a stand-in person on that side (its guard, still played by its bot) call that defence every time the side loses
the ball, and `--autodef=...` has all of a side's bots play it with nobody calling it. Measured that way (40 games,
skill 0.6, seed 101, teal's guard calling it, at the default pace with the kickoff and the contact rules): teal gave
up 0.65 points per orange possession with no call, 0.65 with SPY (teal's interceptions 0.7 to 1.05 a game), 0.68 with
BLITZ (orange's turnovers 4.0 to 4.6 a game), 0.71 with ZONE (interceptions 1.1) and 0.73 with MAN, its guard still
playing the bots' usual defence rather than the ball. So no call beats the usual defence on its own: each trades
points for turnovers or picks, for a person to choose by the other team. All three of teal's bots playing BLITZ with
nobody calling it didn't beat the usual defence either (before the pace and the kickoff, over 60 games: 0.72 against
0.62), so a team with no person keeps it.

`tools/selfplay.gd` also prints a playbook block: per game, how often each play was called, done (the pick knocked
its man off, the oop was caught in the air, the kick-out was caught, the bomb was caught past halfway) and scored (a
goal within 5 s of done, the ball kept). `--noplays=orange|teal|both` stops a side calling plays, to measure what
they're worth. In the normal game (40 games, skill 0.6, both teams together) a game has about 4.6 picks (1.7 knock
their man off, 0.5 lead to a goal), 1.5 oops (0.55 caught in the air, 0.45 scored), 1.5 drive-and-kicks (0.5 kicked
and caught) and 0.4 go routes; a side with plays beat the same side without them 46-34. The medium's oop is the
big one in stacks: about 4.6 a game against three lights, 1.4 scored.

`tools/selfplay.gd` ends with a by-position block: per robot per game, its average distance from its own hole while
defending and from theirs while attacking (over the whole possession, in set play with the ball within 30 m, and
settled, with the possession at least 5 s old), its share of that time in the paint, and passes, shots, dunks,
points, moves, steals, strips, hits, blocks and swats. A heavy needs about 7 s to cross the court at a run (under 6
sprinting) and possessions last a few seconds, so the centre spends much of a game running between its two jobs.

Last comes a pace block: points a match, seconds from one score to the next (and how much of that the clock ran),
seconds a possession, how often the team restarting after a score still has the ball 5 s after it first got it (the
inbound: the pick-up; the kickoff: the receivers' catch or touchback; the old restart: the ball in hand as play
starts), how far up the floor the ball is 5 s after that, and whether that first holder was hit while shielded
(the inbound's invincible time; the others the same second after the touch) or in the 2 s after. With the inbound,
how its chutes went (how long to the pick-up, safety valves, hits that came off a shield, shields a pass ended) and
how often the bots' defence pressed, with the 5 s and 2 s numbers split by pressed or not; with the kickoff, how its
kicks went (caught, onside recoveries, touchbacks, the game's own kicks), the returns' metres gained and how they
ended. `--restart=kickoff|classic` plays the others for a side-by-side. 20 games each at skill 0.6, seed 1 (12 Dec
2026, with the hard-hit rule):

| | Inbound | Kickoff | Classic |
|---|---|---|---|
| points a match | 22.1 | 27.4 | 21.6 |
| s score to score (on the clock) | 21.3 (17.8) | 17.7 (14.0) | 21.0 (17.2) |
| restarting team has it 5 s later | 82% | 74% | 76% |
| first holder hit in its first second / the 2 s after | 0% / 28% | 29% / 15% | 0% / 0% |
| ball 5 s after the first touch (m past halfway) | -31.7 to -0.5 (31 m up) | -25.9 to 10.1 (36 m) | -7.6 to 18.5 (26 m) |

The bots took every chute the moment it was up (1.0 s), never needed the safety valve and never hit into a shield;
their defence pressed 95 of 200 inbounds, which didn't win the ball back more often (83% kept against a press, 82%
against none) but hit the inbounder in the 2 s after the shield more (36% against 20%).

The names are placeholders (Sentinel, Vector, Relay); the code still calls them `crusher`, `dasher` and `hopper`. Each carries the ball its own way, which shows how hard it is to rob (`Athlete.CARRY`): the Sentinel tucks it high
and tight against the ribs like a running back, both hands over it in a truck; the Vector carries it the same way but
looser, further from the body; the Relay palms it out at the hip like a basketball.

| Robot   | Class  | Speed (sprint) | Signature | Melee | Melee with the ball | Ability |
|---------|--------|----------------|-----------|-------|---------------------|---------|
| Sentinel (`crusher`) | heavy  | slowest (13.7 m/s); 2.3 s to 90% of it, 1 s to stop, runs wide round corners | Owns the paint (below); hard to knock down, hits hardest | TACKLE: goes off as soon as anyone is within 2.6 m and hits everyone that close at once | TRUCK (2 s): head down, 5 m in 0.4 s, turning slowly; can't be stripped, bumps defenders aside (lights go down) | SLAM (12 s): ground pound blows apart robots within 1.6 m, bumps the rest within 4 m |
| Vector (`dasher`) | medium | 16.7 m/s; 1.75 s to 90% of it | Jumps highest, and the strongest arm: shoots in from about 40 m standing, the light from 29 m, the heavy from 24 m (at the default Shot power, 120%; 27 / 19 / 16 m at 100%; a run-up reaches further) | SHOULDER: a hard bump that never blows anyone apart; on the ball's side, aimed at the ball, it knocks it loose | DASH (1.5 s): a 0.17 s burst, 4.5 m, faster than a sprint, nearly straight; nobody can steal the ball from him during it | JET (3 s): thrust in mid-air, once per jump (on the ground: a big leap). The long dunk: take off as far as 12 m out and jet about half a second later (the window is wider the closer you take off); a plain jump dunks from 5 m |
| Relay (`hopper`) | light  | fastest (20.5 m/s); 1.5 s to 90% of it, stops and cuts nearly square | Sprints 1.7x as long; a quick release (full power in 0.55 s) and quick, flat passes (1.3x the others' pace, on top of the Pass speed setting); shoots in from about 29 m (19 at 100%); easy to knock down | STEAL: a quick swipe; the ball within 1.2 m on its side, aimed at it, and it's yours. A miss leaves you off balance | SPIN (1.3 s): a 360 away from your ball hand (ball in the right hand: you spin to your left) that puts the ball in the other hand at once; a sharp cut: you plant, your run swings that way toward the stick (up to 135 degrees; 60 if the stick points the other way) and you burst out about 12% faster than you came in | BOOST (7 s): 1.6 s of rocket speed |

**The paint.** Round each hole, out to 10 m from its centre (the mound and a step round its foot; drawn on the floor as a tinted band inside a solid ring, with a fainter band out to a dashed ring at 12 m, the farthest a Vector can take off and jet in to dunk), the heavy is the
centre: in either paint no hit knocks him down (he leans into it and keeps the ball and his wind-up), nobody strips or
steals from him, his hits flatten a carrier or a dunker however soft they are (the ball pops up toward him and the
carrier's team is a beat late to it), he contests shots from 3.5 m (everyone else 2.5), his long arms reach an
opponent's shot or pass 1.5x as far, and a dunk at his rim is swatted if the dunker comes within 3 m of his chest
(3.8 in the air): a light's whenever it's in reach, a medium's or a heavy's only if he's off the ground for it (a
timed block). Standing about 4 m out from the hole on the dunker's side of the mound reaches; the far side doesn't.

**Size.** Out of the paint too, size decides close calls. A defender within 2.5 m (a heavy: 3.5) widens a bot's shot by
1 + 0.5 x (his height / the shooter's)^3: a medium shoots over a light (x1.3), a light shooting over a medium goes
x1.8 wider, and a heavy in his paint contests anyone else 1.3x more again (a light x3.1). A medium in the air for it
swats a light's dunk in reach (anyone 1.4x the dunker's power can; only the heavy swats his own size or bigger). A
heavy holds on through a medium's shoulder unless the ball's held on the shoulder's side of him; a light's swipe at a
bigger carrier needs the ball held toward it (the medium tucks it best: too big for the guards; the slow heavy's
pocket can be picked). A bot's shot spreads with distance x (20 / its arm)^2 (its arm at the match's Shot power, so the
spread at the edge of its range stays the same whatever the setting), so the medium's arm is the surest far out.

Carrying the ball slows anyone down (85% speed) and tires a sprint sooner, and every robot can only throw so far
(its arm), so the ball moves fastest by passing: get it to someone open further up, or to the medium.
Press throw without the ball to call for it: a bot teammate carrying it passes to you if the lane is open. After your
team scores you kick off, and the robot that scored kicks; after the other team scores you receive, a person on your
team the returner (Rules worth knowing).

Robots carry momentum by weight: getting going, stopping and changing direction all take longer the heavier the
robot. A heavy at full tilt slides about 5 m to a stop and swings wide on a hard cut; a light stops in half that time
and cuts nearly square. A tackle swings your run-up round to where you throw it, so it still lands hard when it's
aimed a little off the way you're running.

## Sandbox

Practise alone, with no clock and no score limit: Practice on the front menu (pick your robot, the opponents and
the starting spot first), or `play.bat --sandbox` (straight in as the Vector, keyboard + mouse; press A on a gamepad
to hand it over). You play orange's robot and start at the practice spot with the ball. It comes back to you after every goal (no restart), on a key, and with no
opponents after it lies dead for 3 s. The throw works exactly as in a match, but the sandbox shows guides (G turns
them all off):
- while you hold Q, the arc the ball will fly if you let go now (the real ball's physics, from your hand, up to where
  it first lands), green when it would drop in. It carries your run-up and your jump, and shortens again as the power
  falls;
- a line on the floor round the hole you attack, labelled with your robot's reach (at the default Shot power medium
  40 m, light 29 m, heavy 24 m): the farthest you can stand still and drop a full-power throw in. It's a standing reach:
  a run-up at the hole reaches further (the arc shows how far). It follows the floor up the mound, where you reach a
  little further, and the Shot power setting (change it from the pause menu and the line and arc move at once; a reach
  past the far end glass has no line);
- after a throw, a dotted trail of where it really flew and a word under the crosshair: IN, SHORT, LONG, WIDE, RIM or
  BLOCKED, with how far off it was (a throw that wasn't at the hole says PASS and what it was aimed at).
The panel at the top left shows which robot you are (1 / 2 / 3 light up as you switch), keeps the tally (throws in /
tried, dunks in / tried) and shows your standing reach. Practice's own keys are on a strip along the bottom.

From the flat you can't see into the hole, so a shot is a held throw into the air: look up and hold Q for power. A
held throw into open air leaves 20 degrees above the crosshair (the loft), never steeper than 80; holding the ball
with the crosshair on open air, a small ring above the crosshair marks the way it will leave. Aiming up, the camera
doesn't follow you all the way: past about 6 degrees the view tilts less than your aim and the crosshair climbs the
screen instead (easing out toward 60% of the way to the top), so for a long shot (crosshair 25-35 degrees up) the
view only tilts about 12-20 degrees, the camera stays up behind your robot, and the floor, the robots and the hole
stay in the picture. The throw still goes exactly through the crosshair, wherever it sits (Unreal's Lyra and Unity's
Cinemachine shape their cameras by pitch for the same reason). The crosshair goes up to 55. Like a real jump shot, a
higher arc comes down steeper and is more forgiving, but needs more arm: from 14 m a 45-degree throw drops in clean
if it's within about 0.7 m of the right length, a 60-degree one within 1.4 m, and past 65 it stops getting easier
while needing a lot more power. Long shots want 45-55 degrees of arc (crosshair 25-35) and full power: let go as the
meter tops out, or run at the hole to need less. A throw with the crosshair on something (a teammate, the floor) has
no loft: it goes exactly there.

|                                      | Keyboard  | Gamepad              |
|--------------------------------------|-----------|----------------------|
| ball back to you (to the spot)       | R         | Back                 |
| robot: heavy / medium / light        | 1 / 2 / 3 | d-pad left / right   |
| next robot                           | C         | d-pad left / right   |
| next practice spot                   | T         | d-pad up             |
| opponents: none / dummies / bots     | B         | d-pad down           |
| guides (arc, reach line, trail)      | G         | B                    |
| next drill (see Drills)              | V         | pause menu's Drill row |
| pause menu (Leave to menu)           | Esc       | Start                |

Spots: short 12 m, medium 22 m (at 100% Shot power only the Vector reaches it; at the default all three do), wide 14 m
at 45 degrees, a dunk run 6 m before the ramp,
then free (the ball comes to you where you stand). Opponents: none (the other five stand along the far end glass and never
touch the ball), dummies (three teal robots standing at midfield, a heavy and a light 2 m apart for the heavy's area
tackle; they catch throws that hit them, get blown apart and walk back), or bots (the other five play a real 3v3,
still no clock). Sandbox sessions are recorded like matches: the match line says `"mode": "sandbox"`, `sandbox`
lines record each setting and every throw's result, and `tools/session_report.py` sums the practice up.
`Godot_console --headless --path . -- --sandbox --humans=1 --quit-after=30` lets a bot play it (smoke test).

### Drills

Two drills in practice, picked on practice setup (the Drill row), in the pause menu, or with V (free practice, then
Alley-oop: you throw, Alley-oop: you finish, Block, round again). `--sandbox --drill=oop|oop_finish|block` starts
straight in one. The panel keeps the drill's tally, every attempt gets a word under the crosshair and a line saying
why, and the key strip shows the drill's own keys. In a drill 1-3 aren't robots (C is: the next robot), T and B do
the drill's own things, and R starts the rep or attempt again. G hides the guides.

**Alley-oop.** An alley-oop is a lob to a teammate who's already in the air, caught up there and dunked before he
lands (in a match: call LOB, 1 / d-pad up, see Calling plays). The drill has two sides, switched with T (R3):
- *You throw*: you hold the ball at the top of the key and orange's Vector waits on the wing. Call LOB (1 / d-pad up;
  in this drill the call works in practice) and he cuts at the rim and jets up off the mound; if you don't call it he
  goes by himself after 3 s. Throw at him (Q / LT, the crosshair on him) as he gets close: the pass is the lob, led to
  where he'll be. Guides show his cut (gold dots) and, once he's going, the lob from your hand to the ring where he'll
  catch it.
- *You finish*: a bot (the Relay, or the Vector if you're the Relay) holds the ball out front. Call LOB (1 / d-pad
  up), run at the rim, get up (jump, jet) and it's lobbed to you: catch it in the air and dunk (Q / LT when the dunk
  shows). The lob, its catch ring and your dunk reach round the rim are drawn.
B (d-pad down) puts teal's Sentinel at the rim to swat it (on from the start when practice setup's opponents aren't
none). Each rep says OOP! or why not: TOO EARLY (caught on the ground, or thrown before he went), TOO LATE (he came
down first, or no throw), TOO SHORT (the lob didn't reach him), SWATTED, NO DUNK (caught up there but not dunked), ON
THE GROUND, NO LOB, NO CATCH, DROPPED, MISSED, SHOT (at the hole, not to him). The tally is per side: `Oops 3 / 7`,
with your streak.

**Block.** You defend your own hole alone against rounds of ten attacks, one at a time: the big man (teal's Sentinel
driving inside), a shooter (the Relay pulling up), a dunker (the Vector taking it to the rim) and an alley-oop (the
Relay lobbing to the Vector, called like a person's LOB), round again. Stop them with what you have in a match: swats
(jump at a shot or a dunk), hits, tackles, strips, steals, sacks, a block or an interception, or a contested shot that
misses. Each attempt says what stopped it (SWAT!, STUFFED!, HIT!, STRIP!, STEAL!, SACK!, BLOCKED!, PICKED OFF!,
CONTESTED!, BALL WON...) or why it scored, with a tip. Every second stop moves the level up (one attacker, then two on
one, sharper bots, three on one); the panel has stops / tries, the round, the streak and the level. T starts a new
round. A score in a drill brings no restart: the drill hands the ball out for the next attempt itself.

The play log has a `sandbox` line for every drill pick (`"do": "drill"`), rep or attempt, call and result
(`"what": "oop"` / `"block"`, with its word and detail).

## Rules worth knowing

- The match opens with a tip-off. Everyone stands on a ring round centre court, each team in its own half (the
  heavy 8 m out, the medium 11.5 m, the light 15.4 m: each as far as it sprints from a standstill in 1.3 s, so they
  all get there within a few hundredths of a second of each other, at any Speed). The ball hangs 24 m up, at most 1.2 m off the centre spot, and a gold ring on the floor
  marks where it will land. "TIP-OFF", a 3-2-1 countdown (0.7 s a beat, robots held still), then it drops straight
  down and everyone is let go together. It takes about 1.5 s to fall to catching height, and a robot that sprints
  straight in gets there about a quarter of a second ahead of it. Then it's about who is under it and who jumps on
  time: jump as it passes halfway down (about 14 m up) and you meet it at the top of your jump. Jump early and
  you're already coming down when it arrives. Hit whoever catches it with your melee move. If nobody gets a hand to
  it, it bounces and it's a loose ball. Bots send two in and keep one back.
  After a goal there's no tip-off: the ball comes up the inbound chute (below). Overtime plays straight on from the buzzer, with no
  tip-off either.
- After every score, the inbound chute (Settings > Developer, RESTART: Inbound, the default). Nobody is moved: after
  the goal pause and the replay play goes on from where everyone stands, and a hatch opens in the floor of the team
  that let it in, on the centre line 10 m out from its hole (the top of its paint, flat floor; Chute from the hole),
  with a glow round its rim, a light column and a ring 2.2 m across on the floor round it, in that team's colour, and a
  jet hiss. The ball rises out of it over 1 s (Chute rise time), seams lit in that team's colour, and waits there
  chest high (1.25 m). Only the inbounding team can take it, by walking into it as with any loose ball; the clock
  waits while it is in the chute. The other team can't step into the ring (it pushes them back out), and inside it
  nobody can hit or be hit. Whoever picks it up is INVINCIBLE for 1 s (Invincible time; a toast says INBOUND in their
  colour, a boost sound plays and a shimmering shield in their colour wraps them, flickering out at the end): no
  tackle, shoulder, swipe, SLAM, truck, sack or lead block lands on them (a lunge comes off the shield: the hitter
  bounces back and staggers as after a miss, and a dull clank plays), and they can't hit anyone either. A pass or a
  shot ends it at once (A pass ends it). The defence can press: stand right at the ring's edge, cut off the run and
  the lanes, and hit the moment the shield is gone. Nobody takes it in 3 s after it is up (Chute wait)? It drops out,
  a loose ball for anyone. Bots: the inbounding team sends whoever stands best to take it (a person on the team if one
  is near), the others spread to outlets up the floor or run; the defence either presses (one on the hatch, one on
  the best outlet, more often when they trail, always when trailing late) or falls back to its own end. During the
  inbound the defence's d-pad calls (Calling a defence) work as ever, and its bots play them from the hatch; the
  inbounding team's do nothing until the ball is out.
- With the restart Kickoff instead, a kickoff, football's with the ball thrown (with Classic, the team that let it in
  just restarts with the ball in hand at the front of its half, as before). After the goal
  pause and the replay both teams line up, the clock stopped. The team that scored kicks: the robot that scored
  stands on the centre spot with the ball (an own goal: a person on the kicking team, else its strongest arm), its
  teammates on their side of the kick line across centre court, which glows in their colour. The team that let it in
  receives, deep in its own half: one robot deep (the returner, a person or the quickest robot), the others in front
  of it, all of them at least 10 m back from the kick line, where a line in their colour glows. Nobody can cross
  their line before the kick (run at it and you stop there), but you can move about in your own area.
  The kicker kicks with an ordinary throw: the crosshair, held for power, at their shot arm. Not kicked within 5 s
  (Time to kick), the game kicks it deep for them. Bots kick deep into the receivers' half, a little to one side or
  the other, and now and then short in front of the returners.
  While it's in the air the receivers can take it anywhere; the kicking team only once it has gone 10 m past the kick
  line (Onside distance): get to a short one first and it's theirs again, an onside kick. A kick can never score:
  into the hole, off the rim or onto the deck by it, it's a touchback and the receivers get the ball at the top of
  that paint. A receiver's catch starts the return, live play from there: the kicking team's bots run down in lanes
  and close in, the receivers' bots wall off the returner and knock coverage out of the way. Bots return the ball
  behind their wall for a moment, then play it like any other possession.
  Lined up, the play calls (1-4 / the d-pad) pick your team's formation, shown under your teammates' crosshairs.
  Receiving: Up a middle WEDGE (the default), Left WALL LEFT, Right WALL RIGHT (the return goes that way), Down ALL
  DEEP (two returners side by side, everyone back). Kicking: Up ONSIDE (everyone bunched beside the kicker, for a
  short one), anything else COVER (spread across the line, the default). Bots on a team with no person on it pick
  their own.

- How hard a tackle (the heavy's, or a trucking heavy running into you) lands comes from the tackler's speed and angle. The lunge adds a kick on top of your run-up, so
  a tackle from a sprint hits far harder than one from a standstill (and with the acceleration ramp a sprint takes a
  run-up: a heavy needs about 9 m of it to flatten a medium out on the court). Only the speed along the line into the target
  counts: square into the side or head on is full force, a shallow angle or a chase from behind is little.
  Weight helps (Sentinels hit harder, Relays go down easier) and anyone in the air is easier to flatten.
  - Hard enough: the target blows apart and the ball comes loose.
  - Not hard enough: a bump. Both robots are knocked aside and the target staggers and has to start any throw
    again, but stays on its feet with the ball (unless it was winding up: a sack, below).
- The melee button is each robot's own move: without the ball the heavy tackles, the medium lowers a shoulder and the
  light swipes at the ball; with it the heavy trucks, the medium dashes and the light spins (the table above).
- The ball rides in one hand, out to the side and a little in front. It goes to the hand on the side you're cutting
  toward, judged by which way you run up or down the court (either way: running back toward your own end, angling to
  your right still means your right hand): after a second it crosses over. Run straight up or down the court, straight
  across it, or stand, and it stays where it is. A catch or pickup lands in the hand on the side you're moving to (running
  straight across, as you look at the hole you attack; the right if you're not moving). Winding up a throw brings it in to the throwing
  spot in front of you, so every throw leaves from the same place. Keep your body between the ball and a defender.
- The medium's shoulder and the light's swipe only get the ball from its side: the hit has to land on the half of the
  carrier the ball is on, and be aimed at the ball (within 35 degrees; with Directional tackles on, the lunge only has
  to reach it: within the contact arc, 90 degrees either side to start). The shoulder is a body blow, so it also jars it
  loose from straight behind or beside the ball (only a ball held clearly on the far side, more than about 110 degrees
  round, is safe from it), and its lunge is longer and faster than the heavy's tackle (0.28 s, up to 24.7 m/s: from
  3.5 m behind a carrier sprinting flat out it still gets there). Anything else is a bump (the shoulder: shoved
  and staggered, ball kept) or a whiff (the swipe: nothing happens to the carrier, the light is off balance). A dunker
  is the same: from the ball's side the dunk is stuffed. Losing the ball that way, you can't melee for 0.8 s.
- Three rules from football (each on to start, each a switch on Settings > Developer with its numbers; the match's,
  online the host's):
  - **Sacks.** Any defensive melee that lands on a carrier winding up a throw (the charge, or a locked-in dunk's
    windmill) is a SACK: the heavy's tackle, the medium's shoulder, the light's swipe on the body, and the slam. The
    ball pops loose whatever the side and hold-on rules say, the carrier stays down (or staggered) 1.5x as long, and
    SACKED! comes up. A light's swipe that takes the ball as ever is still a steal. A heavy in his paint keeps his
    protection there. A "sack" event (after the hit's own), counted as `sacks`.
  - **Lead blocks.** Your team has the ball and you don't: the melee button is a BLOCK instead of your defensive move,
    a short lunge (0.3 s / the Speed, the run-up plus 3 m/s x the Speed, like the other lunges). Touching an opponent
    (not the carrier) ties the two of you together for 1 s (a smaller blocker holds for less: x the power ratio, so
    the Relay on the Sentinel holds 0.4 s): neither can move freely or use the melee button, and the pair slides the
    way the stronger push goes (each robot's stick x its top speed x its power). It lets go on time, at a turnover, a
    knock-down or anyone getting the ball. A blocker 2x the defender's power or more coming in at 6 m/s x the Speed
    (8.7 m/s at 145%) or faster flattens him instead: a PANCAKE (a normal knock-down; the Sentinel on the Relay).
    "BLOCK" in small letters, "PANCAKE!" big. Bots use it: on a drive or a return the nearest of them to a defender in
    the carrier's way goes and blocks him (one of them at a time, 3 s apart, never a much bigger robot), and the
    screens of their set plays are blocks too.
  - **Pick-six burst.** Catching the other team's pass (an interception, PICKED OFF!) gives a 1 s burst at 1.3x top
    speed (and quicker acceleration), with a trail of glowing after-images: run it back.
- Jump balls (Settings > Developer, DEFENCE, on to start; online the host's): a pass on its way down that robots of
  both teams can reach as the first of them gets a hand to it (within reach plus 0.45 m), with any of them off the
  ground, is a contest, not the nearest hand's catch (all of them standing, it's the nearest hand's as before). Each
  scores: 35 for being in the air, up to 45 for meeting it at the top of the jump (none 0.25 s either side of the
  top), and size, 50 x its height over the Vector's (the Sentinel +10, the Relay -7.5). The best catches it ("JUMP
  BALL!"). Within 8 points of the best of the other team, it's tipped: up and away, a loose ball nobody in the contest
  can grab for 0.3 s. Shots, a person's throw at the hole, the tip-off and a kickoff's kick are as before, and so is a
  catch nobody contests. Bots go up for a contested pass, timing the top of their jump to it like at the tip-off (off
  by up to 0.16 s at the lowest skill). The play log has every contest with each robot's score. One the other team
  wins is an interception (PICKED OFF!), so it gets the pick-six burst too. Bots pass to whoever is open, so in bot
  games they're rare (16 in 380 games: 9 won by the passer's side, 4 by the other, 3 tipped); they come from people's
  lobs into a crowd.
- A throw on its way down into the hole can't be touched (goaltending). A dunk can be stopped by hitting the dunker
  (the heavy's tackle), by getting at the ball (the shoulder or swipe, from its side), or by a swat (the paint, Size).
- People's throws follow their crosshair (above; with Directional passing on, one pressed off the hoop goes the left
  stick's way). Anyone can catch one, either team. Bots pass and shoot their own
  way: their charge meter's green band is best, and distance (less for a strong arm), defenders close by (more the
  taller they are than the shooter: see Size) and throwing in the air all add spread. A person's meter has no green band: it only fills and empties.
- Every throw, bots' too, carries 60% of the thrower's velocity (not dunks or fumbles). The arm only has to make up
  the rest, so bots still land their passes and shots where they meant, and reach further running at the hole.
- One 3-minute game; a tie goes to overtime, next score wins.

## Robot models

The robots are 3D models: option 2 of each of the mockups in `docs/robots/mockups/` (the Sentinel a hydraulic
bulldozer, the Vector a fighter jet, the Relay a kangaroo with a magnet palm), drawn front-on in an A-pose
(`docs/robots/sheets/`) and made into textured models by Meshy (image to 3D, smart topology, about 12,600 triangles
each). `tools/build_robots.py`, run in Blender with no window, makes the game's models from them:

```
blender -b --factory-startup --python tools/build_robots.py -- <folder with sentinel_meshy.glb ...> [--only=relay] [--debug=<dir>]
```

It scales each to 1.9 m (the game scales it by the robot's size), cuts it at the joints into the parts the game moves
(body, chest, upper arms, forearms, hands, thighs, shins: every loose piece goes whole to its nearest bone), hangs the
arms straight down, and writes `assets/robots/<crusher|dasher|hopper>.glb` with markers for the joints, the hands and
the jet nozzles, the orange texture, a teal one (the orange turned) and a glow mask for each (visors and lamps).
`--debug` renders each robot's parts in flat colours to check the cut. `scripts/view/robot_view.gd` hangs the parts on
the same pivots the old shape-built robots used (they're still there for a role without a model); the carrying hand
goes onto the ball palm first (`RobotView.HOLD`: the palm on the surface facing the centre, the forearm turned and the
wrist bent to lay it there, the arm kept out of the ball). The Sentinel wraps its arm round the outside of its tuck,
the claw over the front, so the views draw that ball 0.27 m in from the sim's spot (`CarryDraw`: in against its side
and a little forward; it fades in after a catch and is gone by the time a wound-up throw leaves the hand, and the
sim's ball doesn't move); the Vector and the Relay lay the palm on top. `tools/fit_check.gd` measures how
far the ball sinks into each part in each carry, and `scene_shot.gd --shot=lineup --who=N` renders a team side by
side with N holding the ball.

What you see while they play is the skin: Meshy also rigged each model (a 24-bone humanoid skeleton, the same mesh and
UVs) and animated it walking and running. Meshy gave all three the same jog, so the Vector's and the Sentinel's runs are
reshaped in Blender first: the Vector sprints (forward lean, high knee drive, toe-first landings, a hard arm pump with
the elbows at a right angle) and the Sentinel lumbers (the body drops onto each heavy footfall, legs a little apart,
the shoulders swing round and roll against the legs, the arms swing wide and loose). Put each robot's
`<name>_run.glb` and `<name>_walk.glb` from Meshy in one folder and run

```
blender -b --factory-startup --python tools/edit_runs.py -- <that folder>
blender -b --factory-startup --python tools/build_rigs.py -- <that folder> [--only=relay]
```

The first writes `vector_run_sprint.glb` and `sentinel_run_lumber.glb` next to Meshy's files (the knobs are its
`STYLES`); the second plays those as their robots' runs (`--run=vector:vector_run` puts Meshy's jog back).

`build_rigs.py` writes `assets/robots/<role>_skin.glb` (the skinned mesh and skeleton, scaled and placed like the cut model, no
animation, no images: the game puts the team's texture on it) and `assets/robots/gait.json` (the skeleton's joints at
rest and at 32 steps round each clip). `scripts/view/robot_gait.gd` turns those steps into the robot's pose channels
(chest turn, arm pitch, yaw and roll, elbow, hip, knee, ankle, how high the hips ride; for the reshaped runs also the
chest's roll and how far the thighs swing out), so Meshy's walk and run go
through the same pose code as the tackles, throws and dunks, and the hand still goes onto the ball (carrying it,
a robot runs a little guarded: less of the shoulder swing toward the ball, of the drop and of the knee drive on that
side, so none of them pushes the body into it). The robot's pivots
sit on the skeleton's joints and its bones follow them each frame. The Relay doesn't use the run: it bounds on both
feet like a kangaroo, longer bounds the faster it goes. When a robot blows apart the skin hides and the cut parts fly
off; they come back together and the skin takes over again. The hands are driven too (a wrist on each forearm), so the
palm turns onto the ball; `fit_check.gd` measures the bent skin itself, and `scene_shot.gd --shot=hold --who=N
--hand=left|right --move=stand|run|sprint` renders a carrier close up.

## Logo

`docs/logo/options.png` shows the five logo options side by side, numbered, each with its icon at 64 and 32 px on a
dark and a light background. They're `docs/logo/logo_1.png` to `logo_5.png` (see-through), each with its icon
`icon_N.png`: 1 a SLAM / PIPE wordmark whose A is the mound with the ball dropping into its hole, 2 a round crest with
a Vector jet-dunking, 3 an S drawn as a ramp on an app tile over the word, 4 the Sentinel as a team mascot holding the
ball, 5 the ball smashing through the word. Gemini made them (`tools/make_image.py`, with the robot line-up and the
launch concept art as references) on flat magenta, kept in `docs/logo/raw/`; `python tools/use_logo.py --cut` cuts
them out again and redraws the sheet.

Option 3 is in the game now: its S tile reads best at icon sizes. `python tools/use_logo.py N` puts option N in
instead, writing `assets/logo/`:

- `icon.png` (256 px): the project icon (`application/config/icon`), the window icon on Linux.
- `icon.ico` (16 to 256 px): on Windows the window and taskbar icon (`application/config/windows_native_icon`) and
  `Slampipe.exe`'s own icon (the Windows preset's `application/icon`; Godot writes it into the exe itself, no rcedit).
- `splash.png`: the boot splash, the logo on the menus' navy (`application/boot_splash/bg_color` is the same).
- `logo.png`: the front menu's title, 200 canvas px high over the buttons (`Menus._logo`; the word SLAMPIPE if the
  file is missing).

Then open the editor once (or `Godot_console --headless --path . --import`) and rebuild. On the Steam Deck the logo
shows on the boot splash and the menu; Steam doesn't take a non-Steam game's icon from the game itself.

## Layout

- `scripts/sim/`: the game as plain maths, no nodes: `arena.gd` (the surface), `athlete.gd` (movement and states),
  `ball.gd`, `match.gd` (rules), `bot.gd` (AI), `intent.gd` (what a player wants this tick).
- `scripts/net/`: online play. `net.gd`: hosting and joining (Godot's ENet, UDP, no RPCs), the version check, the
  lobby across PCs, each joining PC's controls to the host (latest wins; quiet for half a second, away in the pause
  menu, or gone: a bot plays the robot), the host's snapshots and events out, and on a joining PC the jitter buffer
  that draws the host's match a few ticks behind (its own Match, never stepped: written from snapshots, so the
  views, HUD, sounds and replays work as they do on the host; only its own robots' throw wind-up is counted there).
  `snap.gd`: the snapshot codec (the match, ball, robots and intents found by their properties, like the replay tape;
  only what changed lately, positions to the millimetre). `game.gd` calls into it at a few points; the sim (`scripts/sim/`) doesn't know it exists.
- `scripts/audio.gd`: music and sound effects (the Sound section above); `default_bus_layout.tres` its buses.
- `scripts/view/`: what you see: arena, robots, ball, HUD; `camera_rig.gd` (broadcast camera), `player_cam.gd` (a
  person's third-person camera), `split_screen.gd` (who sees what: full screen or split cells, all rendering the one
  World3D) and `cross_hair.gd` (each person's crosshair, bars, ability and tag). The flat screens: `hud.gd` (score,
  clock, banners, toasts, practice's panel and key strip), `menus.gd` (front menu, practice setup, join screen,
  settings, how to play, rules, pause, final score), `controls_card.gd`, `ui_option.gd` (one setting on a line),
  `ui_theme.gd` (the one Theme: colours, font sizes, panels, buttons, focus) and `ui_text.gd` (every word about
  robots and controls, in one table each), `rules_text.gd` (every word of the rules, page by page). `replay.gd`: the replay after a score (its tape, its own robots, ball
  and camera, the slow motion). `scripts/game.gd` ties it together, `scripts/controls.gd` reads
  devices, `scripts/settings.gd` keeps the settings.
- `tests/run_tests.gd`: rules and physics checks. `tools/selfplay.gd`: bots play whole matches and print stats (and
  each position's numbers, see Robots).
  `tools/dunk_reach.gd`: how far out each robot can take off and still dunk (and when the medium's jet works).
  `tools/scene_shot.gd` + `tools/render_shot.py`: export a game moment and render it in Blender (no window).
  `tools/replay_check.gd`: the replay after a score: the tape, the timing and slow motion, that it starts after a
  goal, draws everything where and as it was recorded, full screen on its own camera, puts the sim and every live
  view back exactly, skips (Space, Enter, click), pauses, none in practice or with the setting off, the match-ending
  goal, and that the same seed ends in exactly the same state with and without replays.
  `tools/net_check.py`: online play end to end: a host and a client on this PC over 127.0.0.1 (two people on each),
  plus a game of another build; checks the client gets in and plays two robots on the host, a robot picked on the
  client's join screen is the one it plays in the host's match (and the client builds the host's line-ups), its input
  moves them, its try-out modes (Settings > Developer) reach the host, its set play call reaches the host's bots
  (and its chirp plays on the client once a call), so does its defensive call, its picture matches the host's to the
  centimetre, the host's Shot power and Pass speed and its jump-ball rule are its match's (not its own), goals
  reach it with their sounds and replay, leaving hands its robots to bots, the other build is turned away, and what
  the host sends a client a second.
  `tools/robot_check.gd`: blows robots apart and checks the pieces scatter, stay in the arena and fly home;
  `tools/robot_render.py` renders its line-up (`docs/renders/`). `tools/view_check.gd`: for 1-6 people checks the
  split cells, each person's camera and aim, and that the cameras stay inside the glass and above the surfaces,
  then the menus, the pause menu, the rules (opened, paged and left with a gamepad, the keyboard and clicks), the join
  screen (robot picks with keys and a gamepad, the bots' fill, the note, the match and play log playing the cards),
  online's Host / Join menus with a gamepad and the settings (their
  two columns walked in order; Shot power and Pass speed reaching the match and practice's reach line and arc; the
  ticks a goal's replay holds the match are left to replay_check), the Developer page with a gamepad, and its two
  try-outs through real key presses (W + A and Q pass to the teammate 45 degrees left; D and E swipe the ball off a
  carrier beside you), and a defensive call through the real 1 key (BLITZ without the ball, LOB with it, nothing with
  Defensive calls off). `tools/ui_shot.gd` + `tools/ui_shot.py`: lay
  every screen out headless at several window sizes, check it (overlap, text past its box, off screen) and draw
  flat mock-ups of it.
- `docs/logo/`: the logo options (see Logo); `tools/use_logo.py` puts one in.
- `docs/arena/concepts/`: the three rooftop concepts (Gemini, `tools/make_image.py`); B is the one built (see The
  arena). `docs/arena/renders/`: Blender renders of it as built (`arena_shot.gd` cameras broadcast, player, edge and
  back, and two of the far deck's props, deck_props and deck_machinery; `scene_shot.gd` moments dunk_game and
  attack_player). `assets/arena/`: the rooftop's and city's textures, from
  `tools/make_arena_textures.py`.
- `assets/robots/`: the robot models (see Robot models): the cut parts from `tools/build_robots.py`, the skins and
  `gait.json` from `tools/build_rigs.py`.
- `docs/concepts/`: concept art (Gemini, `tools/make_image.py`). 01, 04, 05 and 07 are the robots, hits and
  abilities. 09-19 show the game as it is now: the round mounds with their light columns, the launch, the tip-off,
  each robot's melee, shielding the ball, the long shot and a title splash. The art often draws the mounds smaller
  and nearer than they really are; the renders in `docs/renders/` show the true shapes. `v2_ramps/` is the older
  set with full-width ramps and decks, and `v1_humans/` the first, pre-robot set.

## Headless commands

```
Godot_console --headless --path . --script res://tests/run_tests.gd -- --test
Godot_console --headless --path . --script res://tools/selfplay.gd -- --games=10 --skill=0.6 [--shot-power=120 --pass-speed=130] [--restart=inbound|kickoff|classic] [--contact=off]
                                                                     ([--speed-scale=145 --accel-ramp=1.75 --accel-curve=on --mound-fix=100])
Godot_console --headless --path . --script res://tools/pace_check.gd -- --x [--scale=1.45 --ramp=1.75]   (each robot's pace)
Godot_console --headless --path . -- --bots --quit-after=10
Godot_console --headless --path . -- --humans=4 --quit-after=10      (4 bot-driven players with their own cameras)
Godot_console --headless --path . --script res://tools/view_check.gd -- --check
Godot_console --headless --path . --script res://tools/robot_check.gd -- --check
Godot_console --headless --path . --script res://tools/replay_check.gd -- --x
Godot_console --headless --path . --script res://tools/sound_check.gd -- --x
Godot_console --headless --path . --script res://tools/ui_shot.gd -- <out_dir> [--size=1600x900,1280x720] [--only=front,lobby]
                                                                     (--only=rules: every page of the rules, rules_1 ...)
python tools/ui_shot.py <out_dir>                                    (draws the layouts ui_shot.gd wrote)
python tools/net_check.py [--keep=<dir>]                             (online play end to end, under a minute)
python tools/update_check.py [--reuse] [--scratch=<dir>]             (the updater end to end, about 5 minutes)
python tools/privacy_check.py [FILE ...]                             (no home folder, user name or email in them)
Godot_console --headless --path . -- --host --humans=1 --start-when=1 --quit-after=60
Godot_console --headless --path . -- --join=127.0.0.1 --humans=1 --quit-after=50
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=hit --cam=close
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=dunk --cam=player --who=1
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=replay --kind=dunk --tau=-0.2
Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> --shot=jumpball --cam=close
Godot_console --headless --path . --script res://tools/selfplay.gd -- --games=40 --defcall=zone --defteam=teal   (or --defcall=none, --autodef=zone, --jump-balls=off)
blender -b --factory-startup --python tools/render_shot.py -- <out_dir>/hit_close.glb <out_dir>/hit_close.json out.png
```

Flags after `--`: `--bots` (watch six bots), `--quick` (keyboard + mouse plays orange's Vector), `--sandbox`
(practice), `--humans=N`, `--skill=0..1`, `--shot-power=PCT`, `--pass-speed=PCT` (the two settings for this run, e.g.
`--shot-power=150`), `--sacks=0|1`, `--blocks=0|1`, `--burst=0|1` (the contact rules for this run), `--jump-balls=off`,
`--def-calls=off` (the DEFENCE tab's two switches), `--drill=oop|oop_finish|block` (with `--sandbox`: straight into
a practice drill),
`--quit-after=SECONDS`, `--log-dir=PATH`, and the updater's (see Updating: `--update-check`, `--update-now`,
`--update-url=URL`, ...). The first four skip the menus;
with none of them the game opens on the front menu (a smoke run then ends with `mode MENU`).
Online: `--host` (host from the start: the join screen, with the `--humans` people on it), `--join=ADDRESS[:PORT]`,
`--port=N`, `--start-when=N` (the host starts once N spots are taken from other PCs), `--net-test` (log positions
every 10 host ticks and the goals; the client's first robot sprints to its own end for 1.5 s once play starts, then
calls SPREAD (up to 3 times) while its team has the ball, and BLITZ once while the other team has it; a test host stops 6 s after the last PC left), `--net-goal-at=SECONDS` (a test host drops the ball into a hole then, until a
goal counts), `--net-rematch-at=SECONDS` (a host starts a rematch that far into the match), `--net-build=X` (pretend to be build X), `--leave-after=SECONDS` or
`--leave-after=goal` (a client leaves then, or 12 s after the first goal; a `--net-test` client that hasn't made its
test calls yet stays up to 15 s more for them), `--net-pick=ROLE` (a client's first
`--humans` bot picks that robot, `crusher` / `dasher` / `hopper`, through the host before the others join). The smoke line adds what online play did. The smoke line also
counts the replays shown (`--fixed-fps 60 -- --bots --quit-after=45` plays fast and always has some).

`docs/renders/ui_*.png` are `ui_shot` mock-ups of the menus and the HUD: flat drawings of the real layout (every
box, colour and line of text where Godot puts it), not screenshots: no 3D, and a stand-in font.

`--humans=N` also works in a window (`play.bat --humans=4`) to see the split screen without four gamepads.
`docs/renders/jump_ball.png` is a jump ball a moment before the first hand gets to it (`--shot=jumpball --cam=close`):
a long lob coming down at centre court, orange's Vector and teal's both at the top of their jumps under it, teal's
Relay jumping late in front (orange's, on time, then wins it 78 to 66). `docs/renders/def_call.png` is a called
BLITZ 0.9 s on (`--shot=defcall --cam=close --after=0.9`): orange's person (its Relay, left) called it as teal's Relay
brought the ball up, orange's Vector (P1's ring) is on the carrier and orange's Sentinel is out of its paint (right)
and coming.
`docs/renders/chute.png` is the inbound chute 0.55 s after it opens (`--shot=chute --cam=close --after=0.55`): the
hatch open at the top of teal's paint, its steel leaves folded back, the light column and the ring round it, the ball
halfway up with its seams lit teal, teal's Vector beside it to take it and orange's Vector waiting at the ring's edge.
`docs/renders/inbound.png` is the pick-up 0.5 s on (`--shot=inbound --cam=close --after=0.5`): teal's Vector running it
up the floor inside its shield (the teal capsule and bands), orange's Vector right on it, its lunge just turned away.
The practice drills (`--shot=oop|oopfin|blockdrill --cam=close`, see `tools/scene_shot.gd`): `docs/renders/drill_oop.png`
is the alley-oop, you throw, 0.45 s after LOB (`--shot=oop --who=2 --at=cut --after=0.45`): your Relay with the ball,
the Vector cutting with his path in gold dots up the mound and the lob from your hand to the catch ring up there.
`drill_oop_finish.png` you finish, 0.45 s after the Relay's lob (`--shot=oopfin --who=1 --at=lob --after=0.45`): the
ball on its way, your Vector running at the rim under the catch ring and the dunk-reach ring round the rim.
`drill_block.png` the block drill's first stop, 0.12 s on (`--shot=blockdrill --who=0 --after=0.12`): your Sentinel's
hit has blown teal's driving Sentinel apart at the foot of the mound and the ball is yours.
`docs/renders/player_view.png` is athlete 1's own view mid-dunk (`--shot=dunk --cam=player`), `player_view_attack.png`
the same camera carrying the ball at the ramp (`--shot=attack --cam=player --after=0`).
`arena_wide.png` and `player_view_wide.png` show the 64 x 44 m arena at kickoff (`--shot=play --after=1.5
--cam=game`, `--shot=play --after=1.0 --cam=player --who=0`); `shockwave.png` is a heavy's tackle going off.
`sandbox_medium.png` and `sandbox_heavy.png` are the sandbox guides from the player's view (`--shot=sandbox
--cam=player --who=1 --back=22`: a held full-power throw's arc dropping in; `--who=0 --back=21 --pitch=8`: the heavy's
reach line on the floor ahead, curving up the ramp at the sides). Both are from before the Shot power setting (at 100%:
the line is further out now, and a full-power throw from 22 m drops in from a steeper arc).
The round mound at each end: `mound_overview.png` (from above one end: the U against the end glass, the floor flat
beside it), `mound_player.png` (from midfield at eye height) and `mound_deck.png` (the deck, hole and lip), made by
`tools/arena_shot.gd` (the arena alone; `--cam=overview|player|deck|cut|back|flank|broadcast|edge|skyline`), and `mound_dunk.png`,
a dunk in a bot match (`--shot=dunk --seed=4 --cam=game`). Renders older than these still show the full-width ramps.
Those mound pictures still show the old 2.8 m deck; since then the top is only a thin lip round the rim, and the beam
over the hole blocks robots: `beam_top.png` (the top now, `arena_shot.gd --cams=deck`) and `beam_dunk.png` (a dunk
from beside the beam, `--shot=dunk --seed=4 --cam=close`). `aim_lookup.png`: the practice view looking up at 68
degrees 10 m out (`--shot=sandbox --cam=player --who=1 --back=10 --pitch=68`): the camera low behind the robot, which
sits in the bottom corner, the arc and the beam clear (at full power this one sails long; from before the loft, the
camera since stays higher). `aim_reticle_14m.png` / `aim_reticle_22m.png`: aiming a shot now (crosshair 32 / 30 degrees up, 14 / 22 m out): the view stays low-tilted, the crosshair high up the screen, the robot, mound and hole in the picture. `aim_loft.png` (before the rising crosshair): the same view with the loft, crosshair 30 degrees up 22 m out
(`--back=22 --pitch=30`): the camera chest high, the robot bottom left, the mound and beam ahead.
The melee moves are staged shots (`--shot=hand|spin|strip|truck|steal|dash --cam=close`, `hand` with `--cam=player`
too): `melee_hand_player.png` and `melee_hand_left.png` the medium carrying, the ball crossed over to its left hand
as it angles left; `melee_spin.png` the light mid-spin past a defender; `melee_strip.png` a medium's shoulder just
after it knocked the ball out of a carrier's hand; `melee_truck.png` the heavy, head down, about to run through a
light; `melee_dash.png` the medium mid-dash.
`tipoff.png` is the opening drop, 0.9 s after the ball is let go (`--shot=tipoff --after=0.9 --cam=close`): the ball
16 m up over the gold ring and the line marking where it comes down, the robots sprinting in from the ring.

## Play logs

Matches people play in a window are recorded, so they can be read afterwards: one JSON line per event in
`%APPDATA%/Godot/app_userdata/Slampipe/sessions/<YYYY-MM-DD_HH-MM-SS>/log.jsonl`, one folder per launch. It holds
which robot each player plays (the team line-ups, and whether a person picked theirs), every sim event (with everyone's position; throws say how much velocity they took from the thrower's motion, and
fakes are events too), a snapshot of every robot and the ball every 0.25 s, each person's presses (throw press and
release with power, whether it was falling, and what the crosshair was on, melee, ability, jump, sprint, the set
plays they called), how each called play went (play_call, call_start, call_end with done and why, call_scored), each
kickoff (kick_lineup, kick_call, kick with who, power and where it was aimed, kick_touch: catch, onside recovery or
touchback, return_end: tackled, passed, shot or scored and the metres gained), each inbound (chute_open with who was
nearest, chute_up, inbound with who took it and how long it took, shielded: a hit that came off the shield, inv_end:
time or pass, chute_loose: the safety valve), the defences called (def_call,
def_end) and every jump ball with each contestant's score (jump_ball), pauses, menu picks and settings changes,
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
with the possession that led to it, the set plays people called (per call: how often, run by the bots, did its job,
scored, and why the rest fell through), how often passing paid off, and how the field was used (thirds along the
length, five lanes across, x-spread, which way passes and runs go).

SLAMPIPE  -  3v3 robot ramp-ball (an early prototype)

HOW TO START
  1. Unzip this folder anywhere (the desktop is fine). Keep the files together.
  2. Double-click Slampipe.exe.
  3. Windows may say "Windows protected your PC", because the game isn't signed.
     Click "More info", then "Run anyway". Your antivirus may scan it the first time.

UPDATING
  When a newer build is out, the front menu says so at the top right: UPDATE AVAILABLE and the
  new build's name. Click UPDATE (on a gamepad: d-pad up from PLAY, then A), read what's new and
  pick DOWNLOAD AND INSTALL. The game downloads the new build (about 50 MB), puts it in place of
  this one and starts again by itself. Your settings and match logs stay as they are.
  - CHECK FOR UPDATES in the same corner looks again. Online, "Update your game" comes with an
    UPDATE button too.
  - When it starts, the game asks GitHub which build is the newest. It sends nothing about you,
    and without internet it says nothing and you play as usual.
  - If anything goes wrong, the game stays exactly as it was and says why. You can always get the
    newest zip from https://github.com/munkeemann/slampipe/releases and unzip it over this folder.
  - Keep the Slampipe folder somewhere of yours (Desktop, Documents, Downloads). In Program Files,
    Windows doesn't let the game replace its own files.
  - Builds older than this one can't update themselves: anyone on an older one gets this zip by
    hand once. From this build on, UPDATE does it.

NEW IN THIS BUILD
  - A rooftop arena over a neon city.
  - Everyone is faster (145%), with a longer run-up to top speed. The Vector sprints, the
    Sentinel lumbers.
  - After a score the ball comes up a chute near the hole that was scored on. Only the team that
    was scored on can take it, and whoever does can't be hit for 1 second (a shield).
  - Football contact: a hit on someone winding up a throw is a SACK; off the ball, your melee is
    a lead BLOCK (a Sentinel flattens a Relay: a PANCAKE); an interception gives a burst of speed.
    A sprinting Sentinel blows a Vector or a Relay apart.
  - Calling a defence: without the ball, 1-4 / the d-pad call BLITZ, MAN, ZONE or SPY.
  - Jump balls: a pass coming down among both teams is a contest. Time your jump.
  - Dunks: throw in the air on the way to the hole and the dunk locks in. It goes when you get
    there, unless a defender hits or tackles you first.
  - The robots hold the ball properly: the Sentinel wraps it, the others palm it.
  - Practice has drills: the alley-oop (you throw, or you finish) and Block (stop ten attacks
    on your hole). Pick one on practice setup's Drill row, in the pause menu, or with V.

PLAYING
  - From the menu, start a match. Bots fill every robot nobody is playing.
  - On the join screen each person picks their robot: Q / E on the keyboard, LB / RB on a
    gamepad, through Sentinel (the heavy), Vector (medium) and Relay (light). Every card shows
    the robot it will play, the bots' too. The bots make sure each team has a Sentinel, unless
    all three of a team are people: then anything goes (three Relays is fine).
  - Up to 6 people can play on one PC: one on keyboard + mouse, the rest on gamepads
    (split screen). Or play online: see PLAYING ONLINE below.
  - Practice (the sandbox) is for trying shots alone, or a drill: the alley-oop (you throw to a
    bot cutting to the rim, or you call for the lob and finish it) or Block (ten attacks on your
    hole to stop). Each says what went right or wrong. The keys for each show at the bottom.
  - Settings > Game: Shot power (how far every robot can throw at the hole) and Pass speed
    (how fast passes fly). 100% is each robot's own arm; they start at 120% and 130%.
  - Settings > DEVELOPER: the rules to try out, on tabs (Q / E, or LB / RB): SPEED, PASSING,
    TACKLES, RESTART, CONTACT, DEFENCE. Reset puts them all back.
    Two try-outs are off to start. Directional passing (PASSING): throw with the crosshair off
    the hoop and the pass goes the way WASD / the left stick points (right: straight right), to
    a teammate that way if there is one; letting go of the stick with the throw still counts.
    Directional tackles (TACKLES): the tackle, shoulder or swipe goes the way the stick points.
    RESTART picks what happens after a score: the chute (Inbound), Kickoff, or Classic.
  - F1 shows the controls at any time. F11 or Alt+Enter toggles full screen. Esc pauses.

PLAYING ONLINE
  One PC hosts, the others join it from their own PCs. Everyone needs the same release:
  the game says "Update your game" when they differ. Each PC can still have people on its
  couch, and bots fill the robots nobody plays.
  - Host: press HOST on the front menu. The top of the join screen shows this PC's addresses
    and port. Read one out to whoever joins. People who join show up on the cards and pick
    their own robots; when everyone has one, press Start.
  - Join: press JOIN, type the host's address (and the port if they changed it), Connect.
    Then take a card and pick your robot on the join screen as usual. The host starts the
    match.
  Getting the two PCs to talk:
  - Over the internet, the easy way is Tailscale (free, https://tailscale.com). Both of you
    install it and sign in; the host shares their PC with the other person's account. The one
    joining types the host's Tailscale address (it starts with 100.), shown on the host's screen.
  - Or the host's router forwards UDP port 7777 to the host PC (the home-network address on the
    host's screen), and the one joining types the host's public IP address ("what is my IP").
  - In the same house, type the home-network address shown on the host's screen (192.168...).
  - The first time you host, Windows asks whether Slampipe may use the network: tick Private
    networks and click Allow. If you clicked Cancel, or nobody can connect: Windows Security >
    Firewall & network protection > Allow an app through firewall > Change settings, find
    Slampipe and tick Private (and Public if it still doesn't work over Tailscale).
  - The port is in Settings (Online port), if 7777 is taken.
  - Everyone plays with the host's Shot power and Pass speed, and the host's Developer
    SPEED, RESTART, CONTACT and DEFENCE.

CONTROLS          Keyboard + mouse          Gamepad
  move            WASD                      left stick
  aim / camera    mouse                     right stick
  throw / shoot   Q (hold for power)        LT (hold for power)
  melee           E                         X or RB
  ability         F                         LB or Y
  jump            Space                     A
  sprint          Shift                     RT
  call a play     1 / 2 / 3 / 4             d-pad up / left / right / down
  (or a defence, without the ball)
  pause           Esc                       Start

  Aim at a teammate to pass. Aim into the open air above the hole and hold for
  power to shoot. Jump at the hole and throw to dunk; throw early in the air and
  the dunk locks in, and goes when you get there.

  Plays (when your team has the ball; your bot teammates run them):
    1 / up     LOB      a bot cuts to the rim: your next pass is the alley-oop.
                        Without the ball: run at the rim and the carrier lobs it to you.
    2 / left   SCREEN   a bot (the Sentinel first) knocks your man off you, then rolls
                        to the rim for your pass.
    3 / right  SPREAD   the bots spread out to catch: your next pass finds the open one.
    4 / down   GO LONG  a bot runs deep for a long pass. Without the ball: you run deep.

  Defences (when they have the ball; your bot teammates play them):
    1 / up     BLITZ    both bots go at the carrier, the Sentinel too.
    2 / left   MAN      each bot sticks to one of theirs.
    3 / right  ZONE     two bots sit in the passing lanes and jump for the pass.
    4 / down   SPY      a quick bot shadows their cutter and goes up with him; the
                        Sentinel guards the paint.

HELPING OUT
  The game keeps a log of every match on your PC (nothing is sent anywhere):
    %APPDATA%\Godot\app_userdata\Slampipe\sessions
  Paste that line into the File Explorer address bar to open it. Zip the newest
  folder and send it over with what felt fun or off. Those logs show exactly what
  happened in your games.

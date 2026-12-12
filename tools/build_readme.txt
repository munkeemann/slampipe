SLAMPIPE  -  3v3 robot ramp-ball (an early prototype)

HOW TO START
  1. Unzip this folder anywhere (the desktop is fine). Keep the files together.
  2. Double-click Slampipe.exe.
  3. Windows may say "Windows protected your PC", because the game isn't signed.
     Click "More info", then "Run anyway". Your antivirus may scan it the first time.

PLAYING
  - From the menu, start a match. Bots fill every robot nobody is playing.
  - On the join screen each person picks their robot: Q / E on the keyboard, LB / RB on a
    gamepad, through Sentinel (the heavy), Vector (medium) and Relay (light). Every card shows
    the robot it will play, the bots' too. The bots make sure each team has a Sentinel, unless
    all three of a team are people: then anything goes (three Relays is fine).
  - Up to 6 people can play on one PC: one on keyboard + mouse, the rest on gamepads
    (split screen). Or play online: see PLAYING ONLINE below.
  - Practice (the sandbox) is for trying shots alone.
  - Settings > Game: Shot power (how far every robot can throw at the hole) and Pass speed
    (how fast passes fly). 100% is each robot's own arm; they start at 120% and 130%.
  - Settings > DEVELOPER: two try-outs, both off to start (off is the game as it was).
    Directional passing: throw with the crosshair off the hoop and the pass goes the way
    WASD / the left stick points as you let go (45 degrees left of where you look: 45 left),
    to a teammate that way if there is one. Directional tackles: the tackle, shoulder or
    swipe goes the way the stick points, and gets the ball by reaching it, not by aim.
    Sliders there tune them (how close to the hoop stays a shot, and so on).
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
  - Everyone plays with the host's Shot power and Pass speed.

CONTROLS          Keyboard + mouse          Gamepad
  move            WASD                      left stick
  aim / camera    mouse                     right stick
  throw / shoot   Q (hold for power)        LT (hold for power)
  melee           E                         X or RB
  ability         F                         LB or Y
  jump            Space                     A
  sprint          Shift                     RT
  call a play     1 / 2 / 3 / 4             d-pad up / left / right / down
  pause           Esc                       Start

  Aim at a teammate to pass. Aim into the open air above the hole and hold for
  power to shoot. Jump at the hole and throw to dunk.

  Plays (when your team has the ball; your bot teammates run them):
    1 / up     LOB      a bot cuts to the rim: your next pass is the alley-oop.
                        Without the ball: run at the rim and the carrier lobs it to you.
    2 / left   SCREEN   a bot (the Sentinel first) knocks your man off you, then rolls
                        to the rim for your pass.
    3 / right  SPREAD   the bots spread out to catch: your next pass finds the open one.
    4 / down   GO LONG  a bot runs deep for a long pass. Without the ball: you run deep.

HELPING OUT
  The game keeps a log of every match on your PC (nothing is sent anywhere):
    %APPDATA%\Godot\app_userdata\Slampipe\sessions
  Paste that line into the File Explorer address bar to open it. Zip the newest
  folder and send it over with what felt fun or off. Those logs show exactly what
  happened in your games.

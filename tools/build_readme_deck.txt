SLAMPIPE ON THE STEAM DECK  -  3v3 robot ramp-ball (an early prototype)

This is the Linux version of the game: the Steam Deck runs it as it is. It doesn't need Proton or
anything else installed. The whole game is one file, Slampipe.x86_64.

NEW IN THIS BUILD
  - A rooftop arena over a neon city.
  - Everyone is faster (145%), with a longer run-up to top speed. The Vector sprints, the
    Sentinel lumbers.
  - After a score the ball comes up a chute near the hole that was scored on. Only the team that
    was scored on can take it, and whoever does can't be hit for 1 second (a shield).
  - Football contact: a hit on someone winding up a throw is a SACK; off the ball, your melee is
    a lead BLOCK (a Sentinel flattens a Relay: a PANCAKE); an interception gives a burst of speed.
    A sprinting Sentinel blows a Vector or a Relay apart.
  - Calling a defence: without the ball, the d-pad calls BLITZ, MAN, ZONE or SPY.
  - Jump balls: a pass coming down among both teams is a contest. Time your jump.
  - Dunks: throw in the air on the way to the hole and the dunk locks in. It goes when you get
    there, unless a defender hits or tackles you first.
  - The robots hold the ball properly: the Sentinel wraps it, the others palm it.
  - Practice has drills: the alley-oop (you throw, or you finish) and Block (stop ten attacks
    on your hole). Pick one on practice setup's Drill row (d-pad up, then left / right) or in
    the pause menu.

PUTTING IT ON THE DECK (once, about 10 minutes)
  1. Switch to Desktop Mode: press the Steam button, then Power, then Switch to Desktop.
     Steam + X brings up the on-screen keyboard whenever you need to type.
  2. Open the web browser and go to
         https://github.com/munkeemann/slampipe/releases
     Under the newest release, click Slampipe-steamdeck-<date>.tar.gz. It lands in Downloads.
  3. Open Dolphin (the folder icon on the taskbar) and go to Downloads. Right-click the file and pick
     Extract > Extract archive here. You get a folder called Slampipe. Move it somewhere it can stay,
     like your Home folder (drag it onto Home on the left and pick Move Here).
  4. Open the Slampipe folder. Right-click Slampipe.x86_64 > Properties > Permissions and make sure
     "Is executable" (or "Allow executing file as program") is ticked. It usually is already. OK.
  5. Open Steam (the icon on the desktop). At the bottom left, click Add a Game > Add a Non-Steam
     Game. Click Browse, go to the Slampipe folder, pick Slampipe.x86_64 and click Open. Make sure
     its box is ticked, then click Add Selected Programs.
     (If Browse shows no file, set the file type at the bottom to All Files.)
     Nicer name: in the Steam library, right-click Slampipe.x86_64 > Properties and type Slampipe.
  6. Double-click Return to Gaming Mode on the desktop.

SETTING UP THE CONTROLS (once)
  In Gaming Mode, Slampipe is in the Library under Non-Steam. Before the first game:
  1. Open its page and press the controller icon to the right of the Play button.
  2. Pick the current layout at the top, then Templates, then Gamepad, and apply it.
  That makes the Deck's buttons reach the game like an Xbox controller, which is what Slampipe
  reads. The trackpads do nothing with this layout, and nothing in the game needs them.
  Also leave Properties > Compatibility switched off: it's a Linux game and must not run in Proton.

UPDATING
  When a newer build is out, the front menu says so at the top right: UPDATE AVAILABLE and the
  new build's name. From PLAY press d-pad up to reach UPDATE, then A. Read what's new and pick
  DOWNLOAD AND INSTALL. When it says "Updated", pick QUIT, then press Play in Steam again: the new
  build starts. It replaces Slampipe.x86_64 where it is, under the same name, so Steam's entry and
  your controller layout stay as they are, and so do your settings and match logs.
  - CHECK FOR UPDATES in the same corner looks again. Online, "Update your game" comes with an
    UPDATE button too.
  - When it starts, the game asks GitHub which build is the newest. It sends nothing about you,
    and without internet it says nothing and you play as usual.
  - If anything goes wrong, the game stays exactly as it was and says why. You can always do it
    by hand: steps 2 and 3 of PUTTING IT ON THE DECK, then move the new Slampipe.x86_64 and
    README.txt into your Slampipe folder, replacing the old ones (Steam's entry points at that
    file, so it stays).
  - Builds older than this one can't update themselves: anyone on an older one puts this one on
    by hand once, as above. From this build on, UPDATE does it.

PLAYING
  Press Play. The game fills the screen. Everything works with the Deck's buttons alone:
  in menus the d-pad or left stick moves, A picks, B goes back.
  Always start it from Steam (Gaming Mode is best). Double-clicked in Desktop Mode, the Deck's
  buttons act as a mouse and keyboard instead of a controller.
  - Play: on the join screen press A to take a card. Left stick left / right picks a team, up / down
    a spot, and L1 / R1 change your robot: Sentinel (the heavy), Vector (medium) or Relay (light).
    The Menu button (three lines, right of the screen) starts. X changes how good the bots are, Y
    goes to practice. Bots play every robot nobody took, and every card shows which robot it will
    be. The bots make sure each team has a Sentinel, unless all three of a team are people: then
    anything goes (three Relays is fine).
  - More people: pair more controllers (Bluetooth, or USB through a dock). Each one that presses A
    on the join screen gets a robot and the screen splits. Or play online: see below.
  - Pause: the Menu button. From there you can resume, see the controls, change settings or leave.
    Settings > Game has Shot power (how far every robot can throw at the hole) and Pass speed
    (how fast passes fly): 100% is each robot's own arm; they start at 120% and 130%.
    Settings > DEVELOPER has the rules to try out, on tabs (L1 / R1): SPEED, PASSING, TACKLES,
    RESTART, CONTACT, DEFENCE. Reset puts them all back. Two try-outs are off to start.
    Directional passing (PASSING): throw with the crosshair off the hoop and the pass goes the
    way the left stick points (right: straight right), to a teammate that way if there is one;
    letting go of the stick with the throw still counts. Directional tackles (TACKLES): the
    tackle, shoulder or swipe goes the way the stick points. RESTART picks what happens after a
    score: the chute (Inbound), Kickoff, or Classic.
  - Quit: Quit on the game's front menu, or the Steam button > Exit Game.

PLAYING ONLINE
  One machine hosts (a PC or a Deck), the others join it from their own. Everyone needs the same
  release: the game says "Update your game" when they differ. Bots fill the robots nobody plays.
  - Join: pick JOIN on the front menu. Type the host's address with the keypad under the box
    (the d-pad moves to a key, A types it), or press Steam + X for the keyboard. Then Connect,
    and take a card on the host's join screen with A (L1 / R1 pick your robot). The host starts
    the match.
    The hosts you joined before are buttons on the same screen.
  - Host: pick HOST. The top of the join screen shows this Deck's addresses and port: read one
    out to whoever joins. When everyone has a robot, press the Menu button to start.
  - In the same house, the host's home-network address (192.168...) is all you need.
  - Over the internet, the host's router forwards UDP port 7777 to the host machine and you type
    the host's public IP address. Or both of you use Tailscale (free, https://tailscale.com) and
    type the host's Tailscale address (it starts with 100.); putting Tailscale on a Deck takes
    some setting up in Desktop Mode (search the web for "Tailscale Steam Deck").
  - The port is in Settings (Online port), if 7777 is taken.
  - Everyone plays with the host's Shot power and Pass speed, and the host's Developer SPEED,
    RESTART, CONTACT and DEFENCE.

CONTROLS ON THE DECK
  move              left stick
  aim / camera      right stick
  throw / shoot     L2 (hold for power, let go to throw)
  melee             X or R1
  ability           L1 or Y
  jump              A
  sprint            R2 (or click the left stick in)
  call a play       d-pad up / left / right / down (when your team has the ball)
  call a defence    d-pad up / left / right / down (when they have it)
  pause             Menu button (three lines, right of the screen)
  leave / back      View button (two squares, left of the screen); B in menus

  The game's own help shows Xbox names: LT / RT / LB / RB are L2 / R2 / L1 / R1 on the Deck,
  Start is the Menu button and Back is the View button.

  Aim at a teammate to pass. Aim into the open air above the hole and hold for power to shoot.
  Jump at the hole and throw to dunk; throw early in the air and the dunk locks in, and goes
  when you get there.

  Plays on the d-pad (your bot teammates run them):
    up     LOB      a bot cuts to the rim: your next pass is the alley-oop. Without the ball:
                    run at the rim and the carrier lobs it to you.
    left   SCREEN   a bot (the Sentinel first) knocks your man off you, then rolls to the rim
                    for your pass.
    right  SPREAD   the bots spread out to catch: your next pass finds the open one.
    down   GO LONG  a bot runs deep for a long pass. Without the ball: you run deep.

  Defences on the d-pad (when they have the ball; your bot teammates play them):
    up     BLITZ    both bots go at the carrier, the Sentinel too.
    left   MAN      each bot sticks to one of theirs.
    right  ZONE     two bots sit in the passing lanes and jump for the pass.
    down   SPY      a quick bot shadows their cutter and goes up with him; the Sentinel
                    guards the paint.

  If the game runs unevenly, press the ... button > Performance and set the frame rate limit to 30.

HELPING OUT
  The game keeps a log of every match on the Deck (nothing is sent anywhere). In Desktop Mode, open
  Dolphin, click in the address bar at the top and type
      ~/.local/share/godot/app_userdata/Slampipe/sessions
  then Enter. Right-click the newest folder > Compress, and send the file over with what felt fun or
  off. Those logs show exactly what happened in your games.

FOR THE CURIOUS
  Slampipe.x86_64 is a 64-bit Linux (x86_64) program. It runs on other Linux PCs too, with any
  graphics card that does Vulkan. Settings and logs live in ~/.local/share/godot/app_userdata/Slampipe.

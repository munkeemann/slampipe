class_name Match
extends RefCounted
## One 3v3 game: the rules on top of Athlete and Ball. Pure logic, no nodes, so bots can play it headless.
##
## Orange (team 0) attacks the +z hole, teal (team 1) the -z hole. A throw that drops into the hole is worth 2,
## a dunk 3. The melee button is a class's move: without the ball the heavy's area tackle (lands hard: the robot blows
## apart for a second and the ball comes loose), the medium's shoulder (a hard bump that knocks the ball loose when it
## lands on the ball's side, aimed at it) and the light's swipe (steals a ball in reach on the near side); with the
## ball the heavy's truck, the medium's dash and the light's spin (Athlete). A carrier's ball sits in one hand: the
## hand on the side of the court it runs toward, after a second (_hands).
## Read what happened from `events` (Game drains it each frame; tools drain it each tick).

enum Phase { KICKOFF, PLAY, GOAL, OVER }

const LENGTH := 180.0
const KICKOFF_TIME := 1.2       # the hold before a restart after a goal
# The opening tip-off: everyone is held on a ring round centre court for a short countdown (3, 2, 1, a beat each)
# while the ball hangs up under the ceiling; then it drops straight down and everybody is let go at once, so the ball's
# fall is the race's clock. The ring is set so the robots that sprint straight in get there just before it does: the
# catch is decided by who is under it and jumps at the right moment, and the hits that follow.
const TIPOFF_BEAT := 0.7        # s a countdown beat lasts
const TIPOFF_HOLD := 3.0 * TIPOFF_BEAT
const DROP_Y := 24.0            # m: the ball hangs (and drops from) this high, 2 m under the ceiling
const DROP_OFF := 1.2           # m: and up to this far off the centre spot, somewhere new each match
const TIPOFF_ANGLE := 60.0      # degrees: the side spots on the ring, round from straight behind the centre
# How far out each class stands: as far as it sprints from a standstill in TIPOFF_RUN s at the match's pace
# (Athlete.sprint_dist; at the default pace the heavy 7.8 m, the medium 11.3, the light 15.1), so sprinting straight in
# they all get under the ball together, a moment before it comes down (it falls to hand height in about 1.5 s).
const TIPOFF_RUN := 1.3
const LINEUP := ["crusher", "dasher", "hopper"]   # a team's robots by slot when nobody picks: one of each
const GOAL_TIME := 2.6
const POINTS_THROW := 2
const POINTS_DUNK := 3
const PASS_SPEED := 19.0
# An impact (see hit_impact) is a speed, so it goes with the pace (Athlete.set_pace): x Athlete.pace of these.
const HARD_HIT_1 := 12.0       # the impact a tackle needs to blow someone apart (at pace 1); less is a bump
static var HARD_HIT := HARD_HIT_1 * Athlete.PACE
# A heavier robot sprinting into a lighter one blows it apart at this share of HARD_HIT (full_speed_hit). (12 Dec, from
# a play log: the heavy's sprinting tackles came to 15.2-15.7 on a medium, under HARD_HIT's 17.4, and only bumped it,
# while the same tackles blew a light apart; he'd only got to 60-75% of his top speed, which takes him a while.)
const FULL_HIT := 0.85
const AIR_HIT := 1.2           # someone in the air is easier to flatten
const CALL_TIME := 1.5         # how long a person's call for the ball lasts
# A person's set play (Intent.call: 1-4 / the d-pad, Controls): on offence (their team has the ball, in play) it
# counts: Athlete.play_call / play_calls and a "play_call" event; the bots' playbook (Bot.book) answers it. While the
# play is live, the person on the ball has Intent.play_to: a throw of theirs that isn't a shot is the play's pass.
const CALLS := ["lob", "screen", "spread", "long"]
# A person's defence (the same keys without the ball: their team doesn't have it, or it's loose but not their own
# pass in the air), when their own Defensive calls setting is on (Intent.def_calls; Settings' Developer page, on to
# start; off, a press on defence does nothing, as it always did). The key's defence (DEF_CALLS) is their team's
# (defence[team], defence_by, defence_t: set_defence) until their team gets the ball, a score or restart, or another
# call; the caller's bot teammates play it (Bot, "defensive calls"). Events "def_call" and "def_end".
const DEF_CALLS := {"lob": "blitz", "screen": "man", "spread": "zone", "long": "spy"}
# Jump balls (Settings' Developer page, a game rule: on to start, online the host's; jump_balls off is the game as it
# was): a pass on its way down that robots of both teams can reach as the first of them gets a hand to it (within
# GRAB_REACH + JB_SLACK of their body, an anchored heavy's reach as for any pass), one of them off the ground, is a
# contest, not the nearest robot's catch (all of them standing, it's the nearest hand's as ever). Each scores (jump_score) for being off the ground (JB_AIR), for meeting it at the top of the jump (JB_TIME,
# down to nothing jb_window s from the top) and for size (JB_SIZE x its height over the medium's, as a share: the
# heavy +10, the light -7.5). The best catches it; within jb_margin of the best of the other team it's tipped: up
# and away (JB_POP, JB_POP_UP, JB_TURN off the way it was going), a loose ball none of them can grab for JB_HOLD s.
# Shots (a person's at the hole too), the tip-off and goaltending are as ever; so is a catch nobody contests.
const JB_SLACK := 0.45          # m past GRAB_REACH
const JB_AIR := 35.0            # points
const JB_TIME := 45.0
const JB_SIZE := 50.0
const JB_MARGIN := 8.0          # points (Settings: jb_margin)
const JB_WINDOW := 0.25         # s from the top of the jump (Settings: jb_window)
const JB_POP := 3.0             # m/s, flat
const JB_POP_UP := 5.0
const JB_TURN := 1.2            # rad either side
const JB_HOLD := 0.3            # s
const TACKLE_AOE_R := 2.6      # a heavy's tackle goes off as soon as anyone is this close, and hits everyone this close
const AOE_SHARE := 0.65        # ...each at least this share of his speed, whichever way they stand
const TACKLE_REACH := 0.5     # on top of both bodies' radii
const GRAB_REACH := 0.95       # from the body's axis
const DUNK_REACH := 3.2        # horizontal distance to the hole a dunk can start from
const DUNK_LOCK_SLACK := 0.6    # a person's dunk locks in early when the flight passes this close to DUNK_REACH
const SLAM_R := 4.0            # crusher's ground pound reach: bumps everyone in it
const SLAM_HARD_R := 1.6       # and blows apart those this close
const SLAM_IMPACT := 9.0
const DUNK_TIME := 0.42
const PRESSURE_R := 2.5
# The paint: round each hole, the mound and a step round its foot. A heavy in either paint (anchored) is the centre the
# user asked for, "Shaq ... excels in the paint in both ends. Blocks shots, demolishes attackers, protects the rim.
# Wins every matchup that gets close to him": no hit knocks him down there and nobody strips or steals from him (he
# finishes through contact); his hits there flatten a carrier or a dunker whatever their speed and the ball pops his
# way; he contests shots from further off and his long arms reach further for an opponent's shot or pass; and a dunk
# at his rim within his reach gets swatted: a light's always ("light has to pray for safety attacking the rim"),
# anyone bigger's only when he's off the ground for it (a timed block).
const PAINT_R := 10.0           # m from the hole's centre, flat (the mound's foot is 8.5)
const PAINT_PUSH := 0.35        # an anchored heavy budges this much of a shove
const PAINT_REACH := 1.5        # x GRAB_REACH for an opponent's shot or pass
const PRESSURE_BIG := 3.5       # a heavy contests a shot from this far (PRESSURE_R for the rest)
const SWAT_REACH := 3.0         # m from the heavy's chest to a dunker's chest: swatted (standing about 4 m out from the
                                # hole on the dunker's side of the mound reaches; the far side doesn't)
const SWAT_JUMP := 0.8          # m more reach in the air
const SWAT_FREE := 0.5          # a dunker this much of his power or less is swatted standing; heavier needs his jump
const SWAT_BIGGER := 1.4        # anyone else (out of the paint rule: the medium) swats a dunker this much lighter if he's
                                # off the ground for it: a light attacking the rim prays (the user's words)
const PAINT_CONTEST := 1.3      # a heavy in his paint contests a shot this much more again (rim protection; see contest())
const CONTEST := 0.5            # a defender as tall as the shooter widens a shot 1 + this; x (his height / the shooter's)^3,
                                # so a medium shoots over a light (x1.3) and a light shooting over a medium is x1.8
const HOLDS_ON := 1.3           # a carrier this much stronger than a shoulder (the heavy v the medium) holds on to the ball
const HOLDS_SIDE := -0.1        # unless it's held toward the shoulder (ball_exposed's behind: -this; others: SHOULDER_BEHIND)
# A light's swipe at a bigger carrier needs the ball held at least Athlete.tuck toward it (dot): the medium's 0.45, too big
# for the guards; the slow heavy's only 0.15 (fast hands pick his pocket).
const SPREAD_ARM := 20.0        # a bot's shot spreads with distance x (SPREAD_ARM / its arm)^2: a stronger arm is surer far out
const PAINT_POP := 3.5          # a ball he knocks loose comes toward him this fast (and up PAINT_POP_UP)
const PAINT_POP_UP := 4.0
const PAINT_HOLD := 0.35        # s: and the carrier's teammates can't grab it this soon
# Melee: the medium's shoulder and the light's swipe go for the ball. Either gets it only when the ball is on the side
# of the carrier that faces them and the move is aimed within MELEE_CONE of the line to it (ball_exposed). The
# shoulder is a body blow: it jars the ball loose from square behind or beside too, and only a ball held clearly on
# the far side (more than about 110 degrees round from the shoulder) is safe from it.
const MELEE_CONE := 35.0       # degrees
const SHOULDER_BEHIND := 0.35  # the shoulder's side rule: ball offset . line to the shoulder (both unit) above minus this
const SWIPE_REACH := 1.2       # a swipe takes the ball if it's this close to the light's chest
const SWIPE_BODY := 0.3        # a swipe that gets this close to the carrier (on top of both radii) without the ball whiffs
const STRIP_SPEED := 6.0       # a stripped ball flies off along the shoulder's lunge this fast (and up STRIP_UP)
const STRIP_UP := 3.5
const BUMP_IMPACT_1 := 8.0     # a shoulder's bump shoves at least this hard (at pace 1)
static var BUMP_IMPACT := BUMP_IMPACT_1 * Athlete.PACE
const BUMP_STAGGER := 0.6
const TRUCK_REACH := 0.3       # the truck runs into defenders this close in front of him (on top of both radii)
# The ball hand: a carrier cutting toward one side wants the ball in that hand, judged by which way it runs up or down
# the court (not by the hole it attacks: running back toward its own end, its right is the other side); once it has
# wanted the other hand for HAND_SWITCH s in a row, the ball crosses over.
const STRIP_GRAB := 0.3         # s: a stripped ball gets away from the shoulder first (a loose ball, not a steal)
const LOST_CD := 0.8            # s: after losing the ball to a steal or a strip, no melee (no snatching it straight back)
const HAND_SWITCH := 1.0
const HAND_STRAIGHT := 15.0    # degrees: running this close to straight at or away from the hole wants neither hand
const HAND_MOVING := 1.0       # m/s: slower than this wants neither
const HAND_ACROSS := 12.0      # degrees: running this close to straight across the court wants neither
const CATCH_GRACE := 0.18       # a fresh throw can't be picked off by the other team this soon (a defender standing
							   # beside the thrower doesn't get it for free; one out in front still does)
# People have one throw (shoot) and no help: no snapping to teammates, no leading, no forgiveness, no random spread.
# Where the crosshair is decides the throw. On something (a robot, the floor, a ramp, a deck, down into a hole you
# can see): the ball flies exactly through that point, at passing pace. On open air (above a deck, the glass, the
# roof): a real throw - hold shoot for power (THROW_MIN up to the thrower's arm, m/s, over Athlete.POWER_TIME), let go, and the
# ball leaves along the crosshair at that speed; gravity does the rest, so a long shot means aiming above the hole.
# Held past full the power falls back at the same rate; held to the bottom (Athlete.FAKE_TIME) the wind-up is called
# off - no throw, the ball kept, a "fake" event - and a throw takes a fresh press. Letting go on the way down throws
# at the power the meter shows then. A fake works with the crosshair on anything.
# That launch line is pointed from the hand to cross the crosshair's ray where the ray hits (no sideways parallax
# from the over-the-shoulder camera). Anyone can catch a person's throw; it's called a shot when it's headed at the
# hole they attack, else a pass.
# Every throw (people's and bots', not dunks or fumbles) carries INHERIT of the thrower's own velocity, like a
# basketball: a run-up at the hole throws further, a jump on the way up adds lift, running away throws shorter. The arm
# limits only the throw's own part (the ball's launch less the inherited part), so an exact throw still goes exactly
# through its point (running at it, it reaches further), and bots still land theirs where they meant.
const AIM_HOLE_R := 4.0        # how near the hole an exact throw's point must be to count as a shot
const AIM_RANGE := 100.0
const THROW_MIN := 6.0
const LOFT := 0.349             # a held throw into open air leaves 20 degrees above the crosshair's line (a long shot at
                                # 50 degrees is aimed about 30 up, still looking toward the hole, the camera still up)...
const LOFT_TOP := 1.396         # ...but never steeper than 80
const THROW_MAX := 26.0         # (unused by people now: each robot has its own arm, Athlete.arm)
const INHERIT := 0.6            # share of the thrower's velocity the ball leaves with (reach grows with speed squared:
								# a full sprint at the hole already reaches ~40% further, the light's ~65%)
# Shot power and pass speed: the Settings menu's two dials for the ball, the same for everyone in a match (Game sets
# them as a match starts; online the host's, Net's START). 1 is each robot's own arm and pass pace (Athlete.ROLES).
# shot_power x the arm: every throw at the hole (a bot's shot, a person's held throw, an exact throw down into the hole)
# can go this much faster, so the range grows about as its square; pass_speed x every pass's pace and the arm behind
# it (passes are capped by Athlete.arm x pass_pace x pass_speed, not by shot_power). The defaults are livelier than the
# robots' own: the user (11 Dec) "remember that even high school basketball players can throw it the length of the
# court with enough arc ... definitely faster ball movement and longer shots are needed". At 1.2 the medium's standing
# full-power shot reaches about 40 m (27 at 1); passes fly 30% quicker.
const SHOT_POWER := 1.2
const PASS_SPEED_X := 1.3
# The pace (Athlete.set_pace): the Developer settings, the same for everyone in a match like the ball's two (Game sets
# them as a match starts; online the host's, Net's START). Every new Match starts at the defaults.
#   speed_scale: x every speed along the ground (1 is the game before 12 Dec; 1.45 is the user's "about 40% faster").
#     Passes still outrun every carrier: the slowest pass flies 19 x PASS_SPEED_X = 24.7 m/s, the fastest carrier (the
#     light boosting with the ball) runs 19.1 m/s, 17.5 sprinting; so the throws and the arms stay as they were.
#   accel_ramp: s the medium takes to get to 90% of its sprint from a standstill (Athlete.RAMP_TIME); the others in
#     their ratios.
#   accel_curve: the ramp on; off, the old even push (top speed in half a second), x the speed scale.
#   mound_fix: 0..1, how much the mounds and the air keep the old pace (Athlete.MOUND_BLEND, air_div).
const SPEED_SCALE := Athlete.PACE
const ACCEL_RAMP := Athlete.RAMP_TIME
# Directional passing and tackles: each person's own try-out modes (Intent.dir_pass / dir_tackle, from Settings'
# Developer page; bots never use them, and off is the game as it always played).
# The hoop wedge decides a press of throw with the ball: the crosshair's heading (flat) within it stays a shot, exactly
# as ever; outside it the throw is a directional pass, its way read off the stick when it's let go (or the firm push it
# was let go from, up to DIR_STICK_GRACE before: pass_stick). The wedge's point
# is the robot and it opens toward the hole they attack (the user's sketch: narrow at the player, widening up to the
# hoop): +-Intent.wedge degrees of the line to the hole (HOOP_WEDGE, 20), and close in wide enough to take in the hole
# itself as seen from there plus WEDGE_MARGIN (10 m out: +-17.4, so 20; 4 m out: +-28; on the deck at 2 m: +-43).
const HOOP_WEDGE := 20.0
const WEDGE_MARGIN := 10.0
const PASS_CONE := 30.0         # degrees: a teammate within this of the stick's way gets the directional pass (led)
const DIR_PASS_NEAR := 8.0      # m: with nobody that way, a flat pass along the stick reaches this far at no power...
const DIR_PASS_FAR := 26.0      # ...and this far at full power (chest high where it gets to)
const DIR_STICK_GRACE := 0.15   # s: a stick let go up to this long before the throw is still read as pushed (pass_stick)
const CONTACT_ARC := 90.0       # degrees: a directional lunge's path reaches a ball this far round either side of it
# Contact rules from football (the user's "do the rest of your ideas too"), each a rule of the match (Settings'
# Developer page; online the host's, Net's START), each on to start; off, the game plays exactly as before them.
#   Sacks: any defensive melee that lands on a carrier winding up a throw (winding_up: the charge, or a locked-in
#     dunk's windmill) knocks the ball loose whatever the tuck and hold-on rules say, and the carrier stays down or
#     staggered SACK_STAGGER x as long. A "sack" event (SACKED!). A heavy in the paint keeps his protection.
#   Lead blocks: without the ball while your team has it, the melee button is a BLOCK (Athlete.start_block, _block): a
#     short lunge; touching an opponent ties the two together for BLOCK_LOCK s (less for a smaller blocker: x the
#     power ratio, at least BLOCK_HOLD_MIN of it), in which neither can act and the pair slides the way the stronger
#     push goes (power and speed). A blocker PANCAKE_RATIO x the defender's power or more, coming in at PANCAKE_SPEED,
#     flattens him instead (a pancake: a normal knock-down). "lead_block", "pancake", "lead_block_end" events.
#   Pick-six burst: catching the other team's pass ("intercept") gives BURST_TIME s at BURST_SPEED x top speed (and
#     quicker to get going): run it back. A "pick_burst" event.
const SACK_STAGGER := 1.5       # x the hit's usual down time or stagger
const SHOVE_STAGGER := 0.45     # a shove's stagger (Athlete.shove), what a swipe's sack staggers by
const BLOCK_LOCK := 1.0         # s a block ties a defender up (a blocker his size or bigger)
const BLOCK_HOLD_MIN := 0.3     # a smaller blocker holds that share of it at least (the power ratio, down to this)
const BLOCK_REACH := 0.35       # m on top of both bodies' radii: a block lunge touches
const PANCAKE_RATIO := 2.0      # a blocker this many times the defender's power (the heavy on the light) ...
const PANCAKE_SPEED := 6.0      # ... closing at this (m/s, at pace 1: x Athlete.pace) or more flattens him
const BLOCK_DRAG := 0.5         # a locked pair slides at this share of the stronger push
const BLOCK_EASE := 10.0        # m/s per s (at pace 1: x Athlete.pace): how quickly the pair's slide follows the pushes
const BLOCK_APART := 1.5        # m beyond touching: a pair pulled this far apart (a hit) is let go
const BLOCK_SPACE := 0.45       # m between the two bodies of a tied-up pair: arms' length, hands on each other
const BURST_TIME := 1.0
const BURST_SPEED := 1.3
## The contact rules' settings, by name: the Match var, the Settings key and START's (Net) are all the same word.
const RULES := ["sacks", "sack_stagger", "lead_blocks", "block_lock", "pancake_ratio", "pick_burst", "burst_time",
		"burst_speed"]
## The jump-ball rule's (JB_SLACK) the same way: rules() / set_rules() carry them with the contact rules.
const JUMP_RULES := ["jump_balls", "jb_margin", "jb_window"]
# The restart after a score (`restart`, one of RESTARTS; Settings' Developer page, its RESTART tab; online the host's):
#   inbound: the ball comes up out of a chute in the floor at the top of the paint the team that let it in defends,
#     theirs to pick up, and the one who does is invincible for a moment; nobody is moved (see "the inbound chute").
#   kickoff: football's, the scorers throw it deep (see "the kickoff").
#   classic: kickoff()'s restart, everyone back on their spots and the ball in the hand of the team that let it in.
const RESTARTS := ["inbound", "kickoff", "classic"]
const RESTART := "inbound"
# The inbound chute (see "the inbound chute" near the end). The user (12 Dec): "after scoring, let's have the ball come
# up from a hole that opens in front of the hoop, near the top of the paint. the inbounding team can pick it up and
# becomes invincible for one second, which prevents the defense from overplaying but still allows a 'press'."
const CHUTE_OUT := 10.0         # m out from the hole's centre, along the centre line: the hatch (the top of the paint)
const CHUTE_RISE := 1.0         # s the ball takes to come up out of it
const CHUTE_Y := 1.25           # m it comes up to and waits at (chest high, in any robot's reach)
const CHUTE_DEEP := 0.6         # m under the floor it starts from
const CHUTE_WAIT := 3.0         # s it waits up there for the inbounding team; then it drops, a loose ball (the safety valve)
const CHUTE_RING := 2.2         # m: the hatch's ring. The defence is kept out of it (it can't stand on the ball), and
                                # nobody of the inbounding team in it can be hit, or hit anyone, while the ball's there
const RING_PUSH := 6.0          # m/s a defender inside the ring is pushed back out at
const INV_TIME := 1.0           # s the robot that picks it up is invincible (0: not at all)
const INV_PASS_ENDS := true     # its throw (a pass) ends that early: the protection is for the pick-up
## The restart's settings, by name (like RULES): the Match var, the Settings key and START's are the same word.
const RESTART_RULES := ["restart", "inv_time", "inv_pass_ends", "chute_wait", "chute_rise", "chute_out", "kick_time",
		"kick_onside"]
# The kickoff after a score: football's, the ball thrown (see "the kickoff" near the end). kick_time and kick_onside are
# the match's (Settings' Developer page; online the host's, like Shot power).
const KICK_TIME := 5.0          # s the kicker has to kick; then the game kicks deep for them
const KICK_ONSIDE := 10.0       # m past the kick line a kick must go before the kicking team may take it
const KICK_NEUTRAL := 10.0      # m: lined up, the receivers keep at least this far back from the line
const KICK_DEEP := Vector2(24.0, 31.0)     # m past the line a deep kick (the game's, the bots') comes down
const KICK_SHORT := Vector2(2.5, 6.0)      # m past kick_onside a short one (an onside try) comes down
const KICK_HANG := 2.3          # s a deep kick hangs in the air...
const KICK_HANG_SHORT := 1.3    # ...and a short one
const KICK_CATCH_Y := 1.5       # m: the height those kicks are aimed to come down through (chest high)
# The formations, picked with the play calls (Intent.call: 1-4, the d-pad) while lined up: the call -> the formation,
# for the receivers (wall left: screen, the d-pad's left; wall right: spread, its right; a wedge up the middle: lob, up;
# everyone back deep: long, down; left and right as they face up the floor) and the kickers (onside, bunched round
# the kicker to chase a short kick: lob, up; any other call spreads them out to cover). Unpicked: wedge and cover.
const KICK_FORMS := {"recv": {"screen": "left", "spread": "right", "lob": "wedge", "long": "deep"},
		"kick": {"lob": "onside", "screen": "cover", "spread": "cover", "long": "cover"}}

var athletes: Array[Athlete] = []
var ball := Ball.new()
var score := [0, 0]
var clock := LENGTH
var overtime := false
var phase := Phase.KICKOFF
var restart_team := -1         # after a score the team that let it in restarts with the ball (-1: a jump ball)
var phase_t := KICKOFF_TIME
var time := 0.0
var rng := RandomNumberGenerator.new()
var events: Array[Dictionary] = []
var stats := {}
var shot_error_scale := 1.0    # tests set 0 for perfect throws
var possession := [0.0, 0.0]
var shot_power := SHOT_POWER   # x every arm for a throw at the hole (see SHOT_POWER)
var pass_speed := PASS_SPEED_X # x every pass's pace and its arm (see SHOT_POWER)
var speed_scale := SPEED_SCALE:  # the pace (see SPEED_SCALE): setting any of these four sets Athlete's
	set(v):
		speed_scale = v
		_pace()
var accel_ramp := ACCEL_RAMP:
	set(v):
		accel_ramp = v
		_pace()
var accel_curve := true:
	set(v):
		accel_curve = v
		_pace()
var mound_fix := 1.0:
	set(v):
		mound_fix = v
		_pace()
var mirror := false            # an online client's copy of the host's match (never stepped): no plays answered here
var jump_balls := true         # the jump-ball rule (JB_SLACK above; Game sets these from Settings, online the host's)
var jb_margin := JB_MARGIN
var jb_window := JB_WINDOW
var defence := ["", ""]        # each team's called defence (DEF_CALLS' values; "" none), who called it and when
var defence_by := [-1, -1]
var defence_t := [0.0, 0.0]
# The contact rules (see SACK_STAGGER): Game sets them from the Developer page as a match starts (online the host's).
var sacks := true
var sack_stagger := SACK_STAGGER
var lead_blocks := true
var block_lock := BLOCK_LOCK
var pancake_ratio := PANCAKE_RATIO
var pick_burst := true
var burst_time := BURST_TIME
var burst_speed := BURST_SPEED
var restart := RESTART         # the restart after a score (RESTARTS); Game sets it as a match starts (online the host's)
var inv_time := INV_TIME       # the inbound chute's (see CHUTE_OUT)
var inv_pass_ends := INV_PASS_ENDS
var chute_wait := CHUTE_WAIT
var chute_rise := CHUTE_RISE
var chute_out := CHUTE_OUT
var kick_time := KICK_TIME
var kick_onside := KICK_ONSIDE
var _ret := {}                 # the receivers' return under way: {who, team, from (z), t, shot (its end waits on it)}
var _kick_note := {}           # a bot's or the game's kick this tick, for its event: {aim, power}


static func attack_side(team: int) -> int:
	return 1 if team == 0 else -1


static func team_name(team: int) -> String:
	return "ORANGE" if team == 0 else "TEAL"


## roles: one line-up for both teams, by slot (["crusher", "dasher", "hopper"]: one of each), or one per team,
## [orange's, teal's] (the join screen's picks, fill_lineup; tools/selfplay.gd's --orange / --teal).
func _init(seed_value: int = 1, roles: Array = LINEUP) -> void:
	rng.seed = seed_value
	_pace()
	var per_team := not roles.is_empty() and roles[0] is Array
	for team in 2:
		var list: Array = roles[team] if per_team else roles
		for i in list.size():
			var a := Athlete.new()
			a.id = athletes.size()
			a.team = team
			a.set_role(list[i])
			a.label = "%s %d" % [team_name(team).substr(0, 1), i + 1]
			athletes.append(a)
	kickoff()


## The match's pace into Athlete (and the impacts that go with it). At the tip-off, before the drop, everyone moves to
## their ring for the new pace.
func _pace() -> void:
	Athlete.set_pace(speed_scale, accel_ramp, accel_curve, mound_fix)
	HARD_HIT = HARD_HIT_1 * Athlete.pace
	BUMP_IMPACT = BUMP_IMPACT_1 * Athlete.pace
	if phase == Phase.KICKOFF and ball.tipoff and not athletes.is_empty():
		_tipoff_places(ball.pos)


## A team's line-up for the join screen's picks: picks[slot] is the robot a person plays there, "" where a bot plays.
## (An unofficial rule for now.) Three people play what they picked, any mix, no heavy at all included. Otherwise the
## bots make sure of a heavy: when no person on the team plays one, a bot does; the other bots play what the team is
## missing (the medium first, then the light), then whatever there's least of. A bot keeps its own slot's robot
## (LINEUP) when that's one of them. No people: one of each, as LINEUP.
static func fill_lineup(picks: Array) -> Array:
	var out := picks.duplicate()
	var free := []
	for s in out.size():
		if String(out[s]) == "":
			free.append(s)
	if free.is_empty():
		return out
	var need := []
	for r in LINEUP:
		if not out.has(r):
			need.append(r)   # LINEUP's order: the heavy first, then the medium, then the light
	while need.size() < free.size():
		var least := ""
		for r in LINEUP:
			if least == "" or out.count(r) + need.count(r) < out.count(least) + need.count(least):
				least = r
		need.append(least)
	need.resize(free.size())
	for s in free.duplicate():
		if s < LINEUP.size() and need.has(LINEUP[s]):
			out[s] = LINEUP[s]
			need.erase(LINEUP[s])
			free.erase(s)
	for s in free:
		out[s] = need.pop_front()
	return out


## Who plays what: [orange's roles, teal's], each by slot.
func lineups() -> Array:
	var out := [[], []]
	for a in athletes:
		out[a.team].append(a.role)
	return out


# --- flow ---

func kickoff() -> void:
	if restart_team < 0:
		_tipoff()
		return
	_kick_clear()
	var spots := [Vector2(0, -8), Vector2(-12, -15), Vector2(12, -15)]
	var count := [0, 0]
	for a in athletes:
		var sp: Vector2 = spots[count[a.team] % spots.size()]
		count[a.team] += 1
		var dir := attack_side(a.team)
		a.spawn(sp.x, sp.y * dir, Vector3(0, 0, dir))
	ball.holder = null
	ball.pos = Vector3(0, 6.0, 0)
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.tipoff = false
	if restart_team >= 0:
		# The team that let one in restarts with the ball, from the front of its half: a person on that team if
		# there is one (they should get to play with it), else whoever stands at the front spot.
		var restarter: Athlete = null
		for a in athletes:
			if a.team == restart_team and (restarter == null or (a.human and not restarter.human)):
				restarter = a
		if restarter != null:
			for o in athletes:
				o.has_ball = false
			ball.holder = restarter
			restarter.has_ball = true
			_new_hand(restarter)
			ball.pos = restarter.hand()
			ball.prev_pos = ball.pos
	phase = Phase.KICKOFF
	phase_t = KICKOFF_TIME
	_event({"type": "kickoff", "team": restart_team})


## Where tip-off slot i (0, 1, 2 on a team) stands for an athlete of this team and role: on the ring round the
## centre spot, in its own half: slot 0 straight behind the centre, slots 1 and 2 TIPOFF_ANGLE round to either side
## on its own left and right. The other team's ring is this one turned half round the centre spot (not mirrored, so
## its left and right, and the ball's hands, match), and each class faces its opposite number across the circle.
static func tipoff_spot(team: int, slot: int, role: String) -> Vector3:
	var r := Athlete.sprint_dist(role if Athlete.ROLES.has(role) else "dasher", TIPOFF_RUN)
	var ang := deg_to_rad(TIPOFF_ANGLE) * (0.0 if slot % 3 == 0 else (-1.0 if slot % 3 == 1 else 1.0))
	var s := attack_side(team)
	return Vector3(s * r * sin(ang), 0.0, -s * r * cos(ang))


## The opening: everyone on the ring facing the ball, the ball hanging up high over (nearly) the centre spot, and the
## countdown starts. Emits "kickoff" with tipoff: true and the first "tipoff_count" (3).
func _tipoff() -> void:
	var off := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * DROP_OFF
	var hang := Vector3(off.x, DROP_Y, off.y)
	_tipoff_places(hang)
	ball.holder = null
	ball.pos = hang
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.flight = 0.0
	ball.rimmed = false
	ball.at_hole = false
	ball.tipoff = true
	_kick_clear()
	phase = Phase.KICKOFF
	phase_t = TIPOFF_HOLD
	_event({"type": "kickoff", "team": -1, "tipoff": true, "drop_at": hang, "hold": TIPOFF_HOLD})
	_event({"type": "tipoff_count", "n": 3})


## Everyone on their tip-off ring (tipoff_spot), facing the ball hanging at `hang`.
func _tipoff_places(hang: Vector3) -> void:
	var count := [0, 0]
	for a in athletes:
		var sp := tipoff_spot(a.team, count[a.team], a.role)
		count[a.team] += 1
		var face := Vector3(hang.x - sp.x, 0, hang.z - sp.z)
		a.spawn(sp.x, sp.z, face.normalized() if face.length() > 0.1 else Vector3(0, 0, attack_side(a.team)))


## Where the tip-off ball will come down (on the floor under it), or where it hangs before the drop.
func drop_spot() -> Vector3:
	return Arena.ground_point(ball.pos.x, ball.pos.z)


func step(dt: float) -> void:
	time += dt
	for a in athletes:
		a.prev_pos = a.pos
	ball.prev_pos = ball.pos
	match phase:
		Phase.OVER:
			return
		Phase.KICKOFF when ball.kick == "set":
			pass   # lined up for the kickoff after a score: play goes on, held at the lines (_kick_step; the clock waits)
		Phase.KICKOFF:
			var beat := ceili(phase_t / TIPOFF_BEAT - 0.001)
			phase_t -= dt
			for a in athletes:
				a.tick(0.0)
			if ball.tipoff and beat > 1 and ceili(phase_t / TIPOFF_BEAT - 0.001) < beat:
				_event({"type": "tipoff_count", "n": beat - 1})
			if phase_t > 0.0:
				return
			phase = Phase.PLAY
			if ball.tipoff:
				# The drop: straight down from where it hangs, and everyone is let go.
				ball.vel = Vector3.ZERO
				ball.flight = 0.0
				_count("tipoffs")
				_event({"type": "tipoff_drop", "pos": ball.pos, "land": drop_spot()})
			elif ball.holder == null:
				ball.vel = Vector3(rng.randf_range(-1.0, 1.0), 2.0, 0.0)
			_event({"type": "play"})
		Phase.GOAL:
			phase_t -= dt
			if phase_t <= 0.0:
				if overtime or (clock <= 0.0 and score[0] != score[1]):
					_end()
				elif restart == "inbound":
					_chute_open()    # the ball comes up out of the floor, nobody moved (see "the inbound chute")
				elif restart == "kickoff":
					_kick_lineup()   # the kickoff after a score (see "the kickoff")
				else:
					kickoff()
				return
		Phase.PLAY:
			if not overtime and ball.chute == "":   # (the clock waits while the ball is in the chute)
				clock = maxf(clock - dt, 0.0)
				if clock <= 0.0:
					if score[0] == score[1]:
						overtime = true
						_event({"type": "overtime"})
					else:
						_end()
						return
			if ball.holder != null:
				possession[ball.holder.team] += dt
	for a in athletes:
		if a.intent.call != "":
			_call(a, a.intent.call)
			a.intent.call = ""   # (a press: used up)
	_actions(dt)
	for a in athletes:
		if a.state == Athlete.State.DUNK:
			_dunk_step(a, dt)
		else:
			var was_grounded := a.grounded
			a.tick(dt)
			if was_grounded and not a.grounded and a.vel.y > 3.0 and absf(Arena.hole_dist(a.pos) - Arena.DECK_R) < 0.05:
				_count("lip_launches")
	_hands(dt)
	_contacts()
	_lead_blocks(dt)
	_kick_step(dt)   # the kickoff after a score: the lines, the kick, the return (see "the kickoff")
	_chute_step(dt)  # the inbound chute: the ring, the ball's wait, the picker's invincibility (see "the inbound chute")
	_swats()
	_ball_step(dt)
	_def_tick()


func _end() -> void:
	phase = Phase.OVER
	var w := -1
	if score[0] != score[1]:
		w = 0 if score[0] > score[1] else 1
	_event({"type": "over", "winner": w})


func _event(e: Dictionary) -> void:
	e["t"] = time
	events.append(e)


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


func _count(key: String, n: float = 1.0) -> void:
	stats[key] = stats.get(key, 0.0) + n


# --- actions from intents ---

func _actions(dt: float) -> void:
	var ball_live := phase == Phase.PLAY or ball.kick == "set"   # (lined up for a kickoff: the kicker kicks)
	for a in athletes:
		var it := a.intent
		var shoot_press := it.shoot and not a.shoot_was
		a.shoot_was = it.shoot
		if a.dunk_lock >= 0.0:
			# A dunk locked in mid-air: it goes as soon as the flight gets where the lock-in said it would (DUNK_REACH
			# and the hole's height give or take DUNK_LOCK_SLACK, as dunk_path), or as it comes down on the lip by the
			# hole; it's off when it can't come (landed short, the ball lost, knocked about). Once it starts the
			# defence can still stuff it (a hit, a tackle, a swipe or a swat), and until then sack it.
			# (12 Dec: a flight the lock-in passed went by 3.53 m up, under the 3.6 can_dunk wants, and fizzled.)
			if not a.has_ball or a.state != Athlete.State.RUN or not ball_live:
				a.dunk_lock = -1.0
			else:
				a.dunk_lock += dt
				if can_dunk(a, DUNK_LOCK_SLACK, true):
					start_dunk(a)
				elif a.grounded:
					a.dunk_lock = -1.0
		if a.state != Athlete.State.RUN:
			if a.charge >= 0.0 and not a.has_ball:
				a.charge = -1.0
			continue
		if a.lock_t > 0.0:
			continue   # tied up in a lead block: no moves at all until it lets go (_lead_blocks)
		if it.jump and a.grounded:
			a.jump()
			_event({"type": "jump", "who": a.id})
		if it.ability and a.ability_cd <= 0.0:
			use_ability(a)
		# (shielded: invincible, or in the chute's ring: it can't be hit, and it can't hit or barge anyone either)
		if it.tackle and a.tackle_cd <= 0.0 and not shielded(a) and (_offence(a) if a.has_ball else _defence(a)):
			continue
		if not a.has_ball or not ball_live:
			a.charge = -1.0
			# A person pressing throw without the ball calls for it: a teammate carrying it passes if they can.
			if shoot_press and aiming(a) and ball_live and not a.has_ball:
				a.call_t = CALL_TIME
				_event({"type": "call", "who": a.id})
			continue
		if it.pass_ball:
			pass_ball(a)
		elif aiming(a):
			# A person's throw: press to start winding up, hold for power (up to full, then back down), let go to
			# throw. Held to the bottom it's a fake: called off, ball kept, and it takes a fresh press to wind up again.
			# Pressed in the air near the hole it's a dunk; pressed in the air on its way there (the flight as it goes
			# carries it near enough), the dunk locks in and goes by itself when it gets there.
			if a.dunk_lock >= 0.0:
				pass
			elif shoot_press and not a.grounded and can_dunk(a):
				start_dunk(a)
			elif shoot_press and not a.grounded and a.charge < 0.0 and dunk_path(a):
				a.dunk_lock = 0.0
				_count("dunk_locks")
				_event({"type": "dunk_lock", "who": a.id})
			elif shoot_press and a.charge < 0.0:
				a.charge = 0.0
				# Directional passing: shot or pass is decided here, on the press, by the hoop wedge.
				a.throw_pass = it.dir_pass and not in_hoop_wedge(a.pos, it.aim, Arena.hole_center(attack_side(a.team)),
						it.wedge)
			elif a.charge >= 0.0:
				if it.shoot:
					a.charge += dt
					if a.charge >= a.fake_time() - 0.0001:
						a.charge = -1.0
						_count("fakes")
						_event({"type": "fake", "who": a.id, "air": not a.grounded})
				else:
					shoot(a)
		elif it.shoot:
			if not a.grounded and can_dunk(a):
				start_dunk(a)
			elif a.charge < 0.0:
				a.charge = 0.0
			else:
				a.charge += dt
				if a.charge >= Athlete.CHARGE_MAX:
					shoot(a)
		elif a.charge >= 0.0:
			shoot(a)


## A set play called (Intent.call). It counts on offence, in play: the caller's team has the ball.
func _call(a: Athlete, call: String) -> void:
	if ball.kick == "set":
		_kick_call(a, call)   # lined up for a kickoff: the calls pick the formations (see "the kickoff")
		return
	if _def_call(a, call):
		return
	var h := ball.holder
	if phase != Phase.PLAY or h == null or h.team != a.team or not (call in CALLS):
		return
	a.play_call = call
	a.play_calls += 1
	_count("calls")
	_event({"type": "play_call", "who": a.id, "call": call, "ball": h.id})


## An event from outside the rules (the bots' playbook: how a person's call went). Never on a mirror.
func note(e: Dictionary) -> void:
	if not mirror:
		_event(e)


# --- defensive calls (DEF_CALLS) ---

## A person's call key without the ball, as a defence (their Defensive calls setting on, in play and not a kickoff's
## kick, their team without the ball and not their own pass in the air). True when it counted that way ("def_call" {who, team, call, key, ball});
## false leaves it to the play calls (which want the ball: on defence, nothing, as ever).
func _def_call(a: Athlete, key: String) -> bool:
	if not a.intent.def_calls or phase != Phase.PLAY or ball.kick != "" or not DEF_CALLS.has(key):
		return false   # (lined up for a kickoff the keys pick formations, _kick_call; a kick in the air: nothing)
	var h := ball.holder
	if h != null and h.team == a.team:
		return false
	if ball.chute != "" and ball.chute_team == a.team:
		return false   # (the ball coming up out of the chute is theirs: the inbound)
	if h == null and ball.kind == "pass" and ball.thrower != null and ball.thrower.team == a.team:
		return false
	set_defence(a.team, DEF_CALLS[key], a.id)
	_count("def_calls")
	_event({"type": "def_call", "who": a.id, "team": a.team, "call": DEF_CALLS[key], "key": key,
			"ball": h.id if h != null else -1})
	return true


## Team t defends with `call` (DEF_CALLS' values), called by athlete `by` (-1: nobody, a tool's), replacing any.
func set_defence(t: int, call: String, by: int) -> void:
	if defence[t] != "":
		_end_defence(t, "called")
	defence[t] = call
	defence_by[t] = by
	defence_t[t] = time


## Team t's defence is over: "def_end" {who, team, call, why (ball: they got it / restart: a score or a restart /
## called: another call), secs}.
func _end_defence(t: int, why: String) -> void:
	_event({"type": "def_end", "who": defence_by[t], "team": t, "call": defence[t], "why": why,
			"secs": time - float(defence_t[t])})
	defence[t] = ""
	defence_by[t] = -1


## After every step: a called defence ends once its team has the ball, or play stops (a score, a restart).
func _def_tick() -> void:
	for t in 2:
		if defence[t] == "":
			continue
		if phase != Phase.PLAY:
			_end_defence(t, "restart")
		elif ball.holder != null and ball.holder.team == t:
			_end_defence(t, "ball")


## What a person's aim (a.intent.aim / aim_from) points at right now, for their crosshair and for their throws.
## Empty when the athlete isn't aiming (bots). Keys:
##   hole: bool       a shot now would go at the hole they attack
##   on_target: bool  that shot is lined up to drop in (before the charge meter's spread)
##   mate: int        id of the teammate a pass now would go to, -1 for none (a pass into space)
##   point: Vector3   where the aim ray meets the arena (or a point far along it)
func aim_info(a: Athlete) -> Dictionary:
	if not aiming(a):
		return {}
	var it := a.intent
	var dir := it.aim.normalized()
	var miss := aim_miss(it.aim_from, dir, Arena.hole_center(attack_side(a.team)))
	var hole := miss.length() <= AIM_HOLE_R
	var hit := aim_point(it.aim_from, dir, a)
	var who: int = hit.who
	return {"hole": hole, "on_target": hole and miss.length() < Arena.HOLE_R - Ball.RADIUS - Arena.RIM_TUBE,
			"mate": who if who >= 0 and athletes[who].team == a.team else -1, "who": who,
			"point": hit.point, "surface": hit.surface, "miss": miss}


func aiming(a: Athlete) -> bool:
	return a.intent.aim.length_squared() > 0.5


## Where an aim ray "lands" against a hole centre c, on the hole's plane: the ray's sideways miss as is, and a miss
## above/below the centre (as seen down the ray) as long/short. Vector3.INF when the hole is behind the ray.
static func aim_miss(from: Vector3, dir: Vector3, c: Vector3) -> Vector3:
	var along := (c - from).dot(dir)
	if along <= 0.0:
		return Vector3.INF
	var d := from + dir * along - c
	var fwd := Vector3(dir.x, 0, dir.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(c.x - from.x, 0, c.z - from.z)
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	return right * d.dot(right) + fwd * d.y


## Where an aim ray first hits something: a robot standing in it (not `skip`, not one that's in bits), the floor,
## ramps or decks ("surface"), or where it leaves through the glass or the roof, or runs out of range.
## {point, surface: bool, who: athlete id or -1}.
func aim_point(from: Vector3, dir: Vector3, skip: Athlete = null) -> Dictionary:
	var best_t := INF
	var who := -1
	for t in athletes:
		if t == skip or t.is_down():
			continue
		var r := t.radius()
		var hit_t := _ray_capsule(from, dir, t.pos + t.up * r, t.pos + t.up * (t.height() - r), r)
		if hit_t < best_t:
			best_t = hit_t
			who = t.id
	var p := from
	var step := 0.25
	var walked := 0.0
	while walked < minf(AIM_RANGE, best_t):
		var nxt := p + dir * step
		if absf(nxt.x) > Arena.HALF_WID or absf(nxt.z) > Arena.BACK_Z or nxt.y > Arena.CEILING:
			return {"point": p, "surface": false, "who": -1}
		var gy := Arena.ground_y(nxt.x, nxt.z)
		if nxt.y <= gy:
			var above := p.y - Arena.ground_y(p.x, p.z)
			var t := clampf(above / maxf(above - (nxt.y - gy), 0.0001), 0.0, 1.0)
			var q := p.lerp(nxt, t)
			q.y = Arena.ground_y(q.x, q.z)
			return {"point": q, "surface": true, "who": -1}
		p = nxt
		walked += step
	if who >= 0:
		return {"point": from + dir * best_t, "surface": false, "who": who}
	return {"point": p, "surface": false, "who": -1}


## Distance along a ray (unit dir) to where it enters a capsule (segment p0-p1, radius r); INF if it misses.
static func _ray_capsule(o: Vector3, d: Vector3, p0: Vector3, p1: Vector3, r: float) -> float:
	var u := p1 - p0
	var w := o - p0
	var b := d.dot(u)
	var c := u.dot(u)
	var dd := d.dot(w)
	var e := u.dot(w)
	var den := c - b * b
	var t := clampf((e - b * dd) / den, 0.0, 1.0) if den > 0.000001 else 0.0
	var seg := p0 + u * t
	var s := maxf((seg - o).dot(d), 0.0)
	var dist := (o + d * s).distance_to(seg)
	if dist > r:
		return INF
	return maxf(s - sqrt(r * r - dist * dist), 0.0)


## Flat direction for a move-type action (spin, dash, truck, boost, jet): the stick if it's pushed, else where the person is
## aiming, else the way the robot faces.
func _move_dir(a: Athlete) -> Vector3:
	var d := Vector3(a.intent.move.x, 0, a.intent.move.z)
	if d.length_squared() >= 0.04:
		return d.normalized()
	if aiming(a):
		var f := Vector3(a.intent.aim.x, 0, a.intent.aim.z)
		if f.length_squared() > 0.0001:
			return f.normalized()
	return Vector3(a.facing.x, 0, a.facing.z).normalized()


## Flat direction a person's aim points (tackles go here); falls back like _move_dir.
func _aim_dir(a: Athlete) -> Vector3:
	if aiming(a):
		var f := Vector3(a.intent.aim.x, 0, a.intent.aim.z)
		if f.length_squared() > 0.0001:
			return f.normalized()
	return _move_dir(a)


func _aim(a: Athlete, move: Vector3) -> Vector3:
	var d := Vector3(move.x, 0, move.z)
	if d.length_squared() < 0.04:
		d = Vector3(a.facing.x, 0, a.facing.z)
	return d.normalized()


# --- melee: the tackle button ---

## Without the ball: the class's defensive move, where the person aims (bots: the way they push); with directional
## tackles (Intent.dir_tackle) the way their stick points, the crosshair's way when it's centred (_move_dir: the stick
## is turned with the camera, so that's relative to the crosshair). The heavy's area tackle and the medium's shoulder
## are the same lunge (state TACKLE); the light's is a swipe at the ball.
func _defence(a: Athlete) -> bool:
	if lead_blocks and blocking(a):
		return _block(a)
	var dir := _move_dir(a) if a.intent.dir_tackle and aiming(a) else _aim_dir(a)
	if a.defence == "swipe":
		a.start_swipe(dir)
		_count("swipes")
	else:
		a.start_tackle(dir)
		if a.defence == "shoulder":
			_count("shoulders")
	_count("tackles")
	_event({"type": "tackle", "who": a.id, "move": a.defence, "dir": dir})
	return true


## With the ball: the class's offensive move, along the stick (else the aim, else facing). The truck needs the ground.
func _offence(a: Athlete) -> bool:
	var dir := _move_dir(a)
	match a.offence:
		"spin":
			a.start_spin(dir)
			_switch_hand(a, "spin")
			_count("spins")
			_event({"type": "spin", "who": a.id, "dir": a.move_goal, "side": _side_name(a.ball_side)})
		"dash":
			a.start_dash(dir)
			_count("dashes")
			_event({"type": "dash", "who": a.id, "dir": dir})
		"truck":
			if not a.grounded:
				return false
			a.start_truck(dir)
			_count("trucks")
			_event({"type": "truck", "who": a.id, "dir": dir})
		_:
			return false
	return true


## Where b's ball is now: in its hand (or winding up), or overhead in a dunk.
func held_ball(b: Athlete) -> Vector3:
	return dunk_hand(b) if b.state == Athlete.State.DUNK else b.ball_point()


## Whether a move by a going `aim` gets at b's ball: the ball is on the side of b that faces a, and the move is aimed
## within MELEE_CONE of the line from a to the ball (all flat).
## Directional tackles (a person's Intent.dir_tackle) go by contact instead of aim (cone: _melee_cone): the same side
## rule (b's body between a and the ball keeps it), and the ball on the lunge's path: ahead of a, within the person's
## contact arc (CONTACT_ARC, 90: anywhere in front) of the way the lunge goes. How near it must be is the move's own
## reach, as ever (the swipe's SWIPE_REACH from the chest, the shoulder's body contact); the crosshair plays no part.
func ball_exposed(a: Athlete, b: Athlete, aim: Vector3, behind: float = 0.0, cone: float = MELEE_CONE) -> bool:
	var bp := held_ball(b)
	var off := Vector3(bp.x - b.pos.x, 0, bp.z - b.pos.z)
	var to_a := Vector3(a.pos.x - b.pos.x, 0, a.pos.z - b.pos.z)
	if off.length() < 1e-4 or to_a.length() < 1e-4 or off.normalized().dot(to_a.normalized()) <= -behind:
		return false
	var line := Vector3(bp.x - a.pos.x, 0, bp.z - a.pos.z)
	var flat := Vector3(aim.x, 0, aim.z)
	if line.length() < 0.05 or flat.length_squared() < 1e-6:
		return true
	return rad_to_deg(flat.angle_to(line)) <= cone


## How far round from a's lunge its move gets at a ball (ball_exposed's cone): MELEE_CONE of where it was aimed, or
## with directional tackles (Intent.dir_tackle) the person's contact arc: the lunge's path reaching it.
static func _melee_cone(a: Athlete) -> float:
	return a.intent.contact_arc if a.intent.dir_tackle else MELEE_CONE


# --- the ball hand ---

static func _side_name(s: float) -> String:
	return "right" if s > 0.0 else "left"


## The hand a's run asks for: +1 right, -1 left, 0 neither. Judged by the way a runs up or down the court, whichever
## hole that's toward: right = that way x up, so the ball goes in the hand on the side the robot cuts toward (running
## back toward its own end it's the same rule, not mirrored by the hole it attacks). Neither when standing, running
## within HAND_STRAIGHT of straight up or down the court, or running nearly straight across it (no up or down to
## judge by: the ball stays where it is; a new ball, `fresh`, goes by the hole a attacks then).
static func wanted_hand(a: Athlete, fresh: bool = false) -> float:
	var v := Vector3(a.vel.x, 0, a.vel.z)
	if v.length() < HAND_MOVING:
		return 0.0
	var u := v.normalized()
	var way := signf(u.z)
	if absf(u.z) < sin(deg_to_rad(HAND_ACROSS)):
		if not fresh:
			return 0.0
		way = attack_side(a.team)
	var right := Vector3(0, 0, way).cross(Vector3.UP)
	var lat := u.dot(right)
	if absf(lat) < sin(deg_to_rad(HAND_STRAIGHT)):
		return 0.0
	return signf(lat)


## A carrier's ball moves to the hand its run asks for once it has asked for HAND_SWITCH s in a row (not while
## winding up a throw, dunking or down).
func _hands(dt: float) -> void:
	for a in athletes:
		if not a.has_ball or a.charge >= 0.0 or a.is_down() or a.state == Athlete.State.DUNK:
			a.hand_t = 0.0
			continue
		var want := wanted_hand(a)
		if want == 0.0 or want == a.ball_side:
			a.hand_t = 0.0
			continue
		a.hand_t += dt
		if a.hand_t >= HAND_SWITCH - 0.0001:
			_switch_hand(a, "run")


## The ball crosses over to the other hand (a "hand" event: log only).
func _switch_hand(a: Athlete, why: String) -> void:
	a.ball_side = -a.ball_side
	a.swap_t = Athlete.SWAP_TIME
	a.hand_t = 0.0
	_count("hand_switches")
	_event({"type": "hand", "who": a.id, "side": _side_name(a.ball_side), "why": why})


## A new ball (catch, pickup, steal, restart) starts in the hand on the side a runs toward, else the right.
func _new_hand(a: Athlete) -> void:
	var want := wanted_hand(a, true)
	a.ball_side = want if want != 0.0 else 1.0
	a.hand_t = 0.0
	a.swap_t = 0.0


# --- passing, throwing, dunking ---

## The teammate a pass goes to: the one best lined up with the stick (or pass_dir), else the most open one ahead.
func pick_receiver(a: Athlete) -> Athlete:
	var aim := a.intent.pass_dir
	if aim.length_squared() < 0.04:
		aim = a.intent.move
	aim = Vector3(aim.x, 0, aim.z)
	var side := attack_side(a.team)
	var best: Athlete = null
	var best_score := -INF
	for t in athletes:
		if t == a or t.team != a.team or t.is_down():
			continue
		var to := Vector3(t.pos.x - a.pos.x, 0, t.pos.z - a.pos.z)
		var dist := to.length()
		var sc := 0.0
		if aim.length_squared() >= 0.04:
			sc = aim.normalized().dot(to / maxf(dist, 0.01)) * 10.0 - dist * 0.05
		else:
			sc = (t.pos.z - a.pos.z) * side * 0.2 + open_space(t) - dist * 0.08
		if sc > best_score:
			best_score = sc
			best = t
	return best


## Distance from an athlete to the nearest standing opponent.
func open_space(t: Athlete) -> float:
	var near := 99.0
	for o in athletes:
		if o.team != t.team and not o.is_down():
			near = minf(near, o.pos.distance_to(t.pos))
	return near


func pass_ball(a: Athlete) -> void:
	if ball.kick == "set" and not aiming(a):
		_kick_to(a, a.intent.pass_at, a.intent.pass_time)   # a bot's kickoff (see "the kickoff")
		return
	if aiming(a):
		_throw_person(a, a.throw_point())
		return
	if a.intent.pass_time > 0.0:
		pass_to_point(a, pick_receiver(a), a.intent.pass_at, a.intent.pass_time, {}, a.intent.pass_exact)
		return
	_lead_pass(a, pick_receiver(a))


## A bot's pass to r (null: into space, the way it moves): led to where r will be when it gets there, at passing pace
## (a longer one flies higher), within the arm. extra goes into the pass event.
func _lead_pass(a: Athlete, r: Athlete, extra: Dictionary = {}) -> void:
	var from := a.throw_point()
	var w := inherited(a)
	var pace := pace_of(a)
	var target: Vector3
	if r == null:
		target = a.pos + _aim(a, a.intent.move) * 10.0 + Vector3.UP
	else:
		var c := r.center()
		target = c
		for i in 4:   # lead the receiver: where they'll be when the ball arrives (the arm may make it a lob)
			var d0 := target - from
			var hd0 := Vector2(d0.x, d0.z).length()
			var t0 := clampf(hd0 / (PASS_SPEED * pace), 0.25 / pace, 1.6)
			var v0 := within_arm(from, target, Vector3(d0.x / t0, (d0.y + 0.5 * Ball.GRAVITY * t0 * t0) / t0, d0.z / t0),
					a.arm * pace, w)
			var est := hd0 / maxf(Vector2(v0.x, v0.z).length(), 1.0)
			target = c + r.run_ahead(est)   # (still speeding up the ramp, maybe)
		target.y = maxf(target.y, Arena.ground_y(target.x, target.z) + 1.1)
	var d := target - from
	var t := clampf(Vector2(d.x, d.z).length() / (PASS_SPEED * pace), 0.25 / pace, 1.6)
	var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
	# The ball flies v (the run-up is part of it): the arm only has to make up the rest (the light's flick: faster).
	v = within_arm(from, target, v, a.arm * pace, w)
	_release(a, from, v, "pass")
	ball.pass_target = r
	_count("passes")
	var e := {"type": "pass", "who": a.id, "to": r.id if r != null else -1, "inherit": w}
	e.merge(extra)
	_event(e)


## A pass to a chosen point at a chosen moment (the bots' alley-oop lob and lead passes: Intent.pass_at /
## pass_time): from a's hand through `point` `t` s from now if the arm can manage it, else within_arm's nearest throw.
## It homes in on r like any pass (r may be null: a pass into space) unless exact. Emits the usual pass event, with
## "lob": true (and extra).
func pass_to_point(a: Athlete, r: Athlete, point: Vector3, t: float, extra: Dictionary = {},
		exact: bool = false) -> void:
	var from := a.throw_point()
	var w := inherited(a)
	var d := point - from
	var pace := pace_of(a)
	t = maxf(t, 0.25 / pace)
	var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
	v = within_arm(from, point, v, a.arm * pace, w)
	_release(a, from, v, "pass")
	ball.pass_target = null if exact else r
	_count("passes")
	_count("lobs")
	var e := {"type": "pass", "who": a.id, "to": r.id if r != null else -1, "inherit": w, "lob": true}
	e.merge(extra)
	_event(e)


## A person's throw: see the note at the top. Released as a "pass" so anyone can catch it; the event says shot or
## pass.
## What a person's throw would do if they let go now from `from`: {v (the ball's launch velocity, the run-up's share
## included), inherit (that share: INHERIT x the thrower's velocity), real (open air: held power and the crosshair's
## angle), hit (the aim point), at_hole, power, falling (the power was on its way back down), short (an exact throw at a
## point out of reach even with this run-up)}. No side effects (the sandbox's arc uses it).
func person_throw(a: Athlete, from: Vector3) -> Dictionary:
	var dir := a.intent.aim.normalized()
	var hit := aim_point(a.intent.aim_from, dir, a)
	var side := attack_side(a.team)
	var c := Arena.hole_center(side)
	var real: bool = not (hit.surface or hit.who >= 0)
	var power := throw_power(a)
	var w := inherited(a)
	var v: Vector3
	var at_hole := false
	var short := false
	if real:
		v = real_dir(a, from) * lerpf(THROW_MIN, a.arm, power) * shot_power + w
		at_hole = dir.z * side > 0.0 and dir.y > 0.0
	else:
		var target := _ball_at(hit)
		at_hole = hit.who < 0 and target.y > Arena.HOLE_Y - 0.5 \
				and Vector2(target.x - c.x, target.z - c.z).length() <= AIM_HOLE_R
		# A pass (not a shot) at the match's pass speed (the light's: a quick flick, faster than its arm throws a shot);
		# a shot at passing pace, its arm at the match's shot power.
		if at_hole:
			v = within_arm(from, target, through(from, target), arm_of(a), w)
		else:
			v = within_arm(from, target, through(from, target, pace_of(a)), a.arm * pace_of(a), w)
		short = not passes_through(from, target, v)
	return {"v": v, "inherit": w, "real": real, "hit": hit, "at_hole": at_hole, "power": power,
			"falling": power_falling(a), "short": short}


func _throw_person(a: Athlete, from: Vector3) -> void:
	var dp := dir_pass_of(a)
	if not dp.is_empty():
		_dir_pass(a, from, dp.way, dp.to)
		return
	var pt := person_throw(a, from)
	var mate := _play_mate(a, pt)
	if mate != null:
		# A called play's pass (Intent.play_to): to the teammate the play is for, where the play wants it.
		_face_throw(a)
		_count("play_passes")
		if a.intent.pass_time > 0.0:
			pass_to_point(a, mate, a.intent.pass_at, a.intent.pass_time, {"play": true}, a.intent.pass_exact)
		else:
			_lead_pass(a, mate, {"play": true})
		return
	var hit: Dictionary = pt.hit
	var c := Arena.hole_center(attack_side(a.team))
	var real: bool = pt.real
	var power: float = pt.power
	var v: Vector3 = pt.v
	var at_hole: bool = pt.at_hole
	_face_throw(a)
	_release(a, from, v, "pass")
	ball.shot_team = a.team
	ball.at_hole = at_hole
	var hd := Vector2(c.x - from.x, c.z - from.z).length()
	# For the play log: where from, how fast, what it inherited from the thrower's motion, where the crosshair was,
	# whether the power was falling, and whether the arm fell short of the aimed point.
	var detail := {"from": from, "v": v, "inherit": pt.inherit, "point": hit.get("point", Vector3.ZERO), "arm": arm_of(a),
			"falling": pt.falling, "short": pt.short}
	if at_hole:
		_count("shots")
		_count("shot_dist", hd)
		var e := {"type": "shot", "who": a.id, "quality": power if real else 1.0, "power": power, "real": real,
				"dist": hd}
		e.merge(detail)
		_event(e)
	else:
		_count("passes")
		var e := {"type": "pass", "who": a.id, "to": hit.who, "real": real, "power": power}
		e.merge(detail)
		_event(e)


## The teammate a person's throw goes to as their called play's pass (Intent.play_to), or null: the throw goes where the
## crosshair says. Not a shot (at the hole they attack), and not with the crosshair right on another teammate.
func _play_mate(a: Athlete, pt: Dictionary) -> Athlete:
	var to := a.intent.play_to
	if to < 0 or to >= athletes.size() or pt.at_hole:
		return null
	var r := athletes[to]
	if r == a or r.team != a.team or r.is_down():
		return null
	var who: int = (pt.hit as Dictionary).get("who", -1)
	if who >= 0 and who != to and athletes[who].team == a.team:
		return null
	return r


# --- directional passing (a person's Intent.dir_pass; see HOOP_WEDGE) ---

## The hoop wedge's half-width (degrees) for a robot `dist` m (flat) from the hole: at least `wedge`, and close in wide
## enough to take in the hole itself as seen from there, plus WEDGE_MARGIN.
static func wedge_half(dist: float, wedge: float = HOOP_WEDGE) -> float:
	return maxf(wedge, rad_to_deg(atan2(Arena.HOLE_R, maxf(dist, 0.01))) + WEDGE_MARGIN)


## Whether an aim (`aim`: the crosshair's ray, only its heading counts) from a robot standing at `at` points into the
## hoop wedge round the hole `hole` (half-width wedge_half): a throw pressed so stays a shot. Aiming straight up or
## down (no heading) counts as in.
static func in_hoop_wedge(at: Vector3, aim: Vector3, hole: Vector3, wedge: float = HOOP_WEDGE) -> bool:
	var to := Vector2(hole.x - at.x, hole.z - at.z)
	var f := Vector2(aim.x, aim.z)
	if to.length() < 0.01 or f.length() < 0.0001:
		return true
	return rad_to_deg(absf(f.angle_to(to))) <= wedge_half(to.length(), wedge)


## The way a person's stick points, flat and unit (Intent.move is the stick turned with their camera, so its forward
## is the crosshair's heading: the stick 45 degrees left is 45 degrees left of where they aim); ZERO when it's centred.
static func stick_dir(a: Athlete) -> Vector3:
	var d := Vector3(a.intent.move.x, 0, a.intent.move.z)
	return d.normalized() if d.length() >= Athlete.STICK_MIN else Vector3.ZERO


## The way the stick says a directional pass goes if it's let go now (flat, unit; ZERO: the middle): the stick as it
## is, unless it's back in the middle, or only weakly pushed, within DIR_STICK_GRACE of a firmer push (Athlete
## note_stick): then that push. People let the stick go as they let go of the throw, and it springs back to the
## middle (the user's 12 Dec log: every throw but one went to the crosshair) or a little past it, the other way (the
## one that didn't went 90 degrees left for a push to the right).
static func pass_stick(a: Athlete) -> Vector3:
	var now := Vector3(a.intent.move.x, 0, a.intent.move.z)
	var l := minf(now.length(), 1.0)
	var kept := a.stick_age < DIR_STICK_GRACE and a.stick_firm > 0.0
	if l >= Athlete.STICK_MIN and not (kept and l < a.stick_firm - Athlete.STICK_EASE):
		return now.normalized()
	return a.stick_way if kept else Vector3.ZERO


## The teammate a directional pass the way `way` (flat, unit) goes to: of those on their feet within `cone` degrees of
## it, the best lined up (a degree counts as 4 m nearer, so of two about as well lined up the nearer); null for none.
## Never one practice keeps out of play (Athlete.benched: they never catch).
func dir_receiver(a: Athlete, way: Vector3, cone: float = PASS_CONE) -> Athlete:
	var best: Athlete = null
	var best_score := INF
	for t in athletes:
		if t == a or t.team != a.team or t.is_down() or t.benched:
			continue
		var to := Vector3(t.pos.x - a.pos.x, 0, t.pos.z - a.pos.z)
		if to.length() < 0.5:
			continue
		var ang := rad_to_deg(way.angle_to(to))
		if ang > cone:
			continue
		var sc := ang + to.length() * 0.25
		if sc < best_score:
			best_score = sc
			best = t
	return best


## A person's directional pass if they let go now: {way: the stick's way (flat, unit: pass_stick), to: the teammate it
## goes to (or null: a flat pass along the way), late: s since the stick was pushed that way, as of the last tick (0:
## it still is)}. Empty when it isn't one: directional passing off, a wind-up that started with the crosshair in the
## hoop wedge (a shot), or the stick in the middle (and not just let go: the crosshair decides, as ever).
func dir_pass_of(a: Athlete) -> Dictionary:
	if not (a.throw_pass and a.intent.dir_pass and a.has_ball and a.charge >= 0.0 and aiming(a)):
		return {}
	var way := pass_stick(a)
	if way == Vector3.ZERO:
		return {}
	var late := 0.0 if way.is_equal_approx(stick_dir(a)) else a.stick_age
	return {"way": way, "to": dir_receiver(a, way, a.intent.pass_cone), "late": late}


## Where a's directional pass would go if let go now (flat, unit: at the teammate it reaches, else along the stick):
## the HUD's arrow. ZERO when it isn't one (dir_pass_of).
func dir_pass_way(a: Athlete) -> Vector3:
	var dp := dir_pass_of(a)
	if dp.is_empty():
		return Vector3.ZERO
	var r: Athlete = dp.to
	if r == null:
		return dp.way
	var to := Vector3(r.pos.x - a.pos.x, 0, r.pos.z - a.pos.z)
	return to.normalized()


## What a's directional pass would be if let go now from `from`, without throwing it (the guides arc's, and the throw's
## own): dir_pass_of's {way, to, late} and v (the launch, the run-up's share included), target (where it's thrown to:
## where the teammate will be, or the flat pass's end), inherit, power, play (a called play's pass to that teammate:
## pass_to_point's). Empty when it isn't one.
func dir_pass_throw(a: Athlete, from: Vector3) -> Dictionary:
	var dp := dir_pass_of(a)
	if dp.is_empty():
		return {}
	var out := dp.duplicate()
	out.merge(_dir_launch(a, from, dp.way, dp.to))
	return out


## The launch of a directional pass from `from` along `way` (flat, unit) or to teammate r: {v, target, inherit, power,
## play}. To r: their called play's pass if r is who it's for (pass_to_point's: through pass_at at pass_time), else
## led to where they'll be the way the bots' passes are (_lead_pass's lead, the same sums). Nobody: flat along `way`
## from the hand, so it leaves exactly that way, reaching DIR_PASS_NEAR up to DIR_PASS_FAR m by the held power (no
## further than the glass that way), chest high, at passing pace.
func _dir_launch(a: Athlete, from: Vector3, way: Vector3, r: Athlete) -> Dictionary:
	var w := inherited(a)
	var pace := pace_of(a)
	var power := throw_power(a)
	var target: Vector3
	var v: Vector3
	var play := false
	if r != null and r.id == a.intent.play_to and a.intent.pass_time > 0.0:
		play = true
		target = a.intent.pass_at
		var d0 := target - from
		var t0 := maxf(a.intent.pass_time, 0.25 / pace)
		v = within_arm(from, target, Vector3(d0.x / t0, (d0.y + 0.5 * Ball.GRAVITY * t0 * t0) / t0, d0.z / t0),
				a.arm * pace, w)
	elif r != null:
		var c := r.center()
		target = c
		for i in 4:
			var d0 := target - from
			var hd0 := Vector2(d0.x, d0.z).length()
			var t0 := clampf(hd0 / (PASS_SPEED * pace), 0.25 / pace, 1.6)
			var v0 := within_arm(from, target, Vector3(d0.x / t0, (d0.y + 0.5 * Ball.GRAVITY * t0 * t0) / t0, d0.z / t0),
					a.arm * pace, w)
			var est := hd0 / maxf(Vector2(v0.x, v0.z).length(), 1.0)
			target = c + r.run_ahead(est)
		target.y = maxf(target.y, Arena.ground_y(target.x, target.z) + 1.1)
		var d := target - from
		var t := clampf(Vector2(d.x, d.z).length() / (PASS_SPEED * pace), 0.25 / pace, 1.6)
		v = within_arm(from, target, Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t), a.arm * pace, w)
	else:
		var dist := lerpf(DIR_PASS_NEAR, DIR_PASS_FAR, power)
		if absf(way.x) > 0.001:
			dist = minf(dist, ((Arena.HALF_WID - 0.5) * signf(way.x) - from.x) / way.x)
		if absf(way.z) > 0.001:
			dist = minf(dist, ((Arena.BACK_Z - 0.5) * signf(way.z) - from.z) / way.z)
		var p := from + way * maxf(dist, 1.0)
		target = Vector3(p.x, Arena.ground_y(p.x, p.z) + 1.1, p.z)
		v = within_arm(from, target, through(from, target, pace), a.arm * pace, w)
	return {"v": v, "target": target, "inherit": w, "power": power, "play": play}


## Degrees round from +z (atan2(x, z): the play log's and the cameras' yaw) of a flat direction.
static func heading(v: Vector3) -> float:
	return rad_to_deg(atan2(v.x, v.z))


## A directional pass (dir_pass_throw's): to teammate r led to where they'll be, homing in (their called play's own
## pass if r is who it's for), or with nobody that way a flat pass along `way`. The pass event carries dir, power,
## from, stick_hd (the stick's way), aim_hd (the crosshair's), hd (the ball's as it leaves) and late (s since the stick
## was pushed that way: 0, it still was).
func _dir_pass(a: Athlete, from: Vector3, way: Vector3, r: Athlete) -> void:
	var dp := dir_pass_of(a)
	var ln := _dir_launch(a, from, way, r)
	var v: Vector3 = ln.v
	var extra := {"dir": true, "power": ln.power, "from": from, "stick_hd": heading(way),
			"aim_hd": heading(a.intent.aim), "hd": heading(v), "late": dp.get("late", 0.0)}
	_count("dir_passes")
	if r != null and r.id == a.intent.play_to:
		_count("play_passes")
		extra["play"] = true
	if ln.play:
		pass_to_point(a, r, a.intent.pass_at, a.intent.pass_time, extra, a.intent.pass_exact)
	else:
		_release(a, from, v, "pass")
		ball.pass_target = r
		_count("passes")
		var e := {"type": "pass", "who": a.id, "to": r.id if r != null else -1, "inherit": ln.inherit, "v": v,
				"point": ln.target}
		e.merge(extra)
		_event(e)
	var face := way if r == null else Vector3(r.pos.x - a.pos.x, 0, r.pos.z - a.pos.z).normalized()
	if face.length_squared() > 0.0001:
		a.facing = face


## The launch velocity that carries a ball from `from` exactly through `to` at passing pace (a longer pass flies
## higher rather than faster than 24 m/s across), x pace (the light's passes are quicker and flatter).
static func through(from: Vector3, to: Vector3, pace: float = 1.0) -> Vector3:
	var d := to - from
	var hd := Vector2(d.x, d.z).length()
	var t := maxf(clampf(hd / (PASS_SPEED * pace), 0.25 / pace, 1.6), hd / (24.0 * pace))
	return Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)


## A throw whose own part (the launch less `inherit`, what the ball carries from the thrower's motion) is no faster
## than `arm`: the wanted launch (one that goes through `to`) if the arm can manage it, else the flattest launch that
## still gets there, else (out of reach) the arm at full in the direction that gets closest, which falls short.
## Returns the ball's whole launch velocity, the inherited part included. Standing still (no inherit) it's the
## textbook answer: the low arc at full arm, or full arm at the angle that goes furthest.
static func within_arm(from: Vector3, to: Vector3, want: Vector3, arm: float, inherit := Vector3.ZERO) -> Vector3:
	if (want - inherit).length() <= arm:
		return want
	var d := to - from
	var flat := Vector2(d.x, d.z)
	var x := flat.length()
	if x < 0.01:
		return inherit + (want - inherit).normalized() * arm
	if inherit.length_squared() > 0.0001:
		return _within_arm_moving(d, arm, inherit)
	var g := Ball.GRAVITY
	var v2 := arm * arm
	var disc := v2 * v2 - g * (g * x * x + 2.0 * d.y * v2)
	var ang: float
	if disc >= 0.0:
		ang = atan((v2 - sqrt(disc)) / (g * x))
	else:
		ang = PI / 4.0 + 0.5 * atan2(d.y, x)
	var h := flat / x
	return Vector3(h.x * cos(ang), sin(ang), h.y * cos(ang)) * arm


## The launch that carries a ball over `d` (from the hand to the target) in flight time t.
static func _launch_in(d: Vector3, t: float) -> Vector3:
	return Vector3(d.x / t, d.y / t + 0.5 * Ball.GRAVITY * t, d.z / t)


## within_arm for a thrower on the move: the arm's part of a launch that takes flight time t is
## |_launch_in(d, t) - inherit|. The flattest launch is the shortest flight whose part is within the arm (found by a
## scan of flight times, then bisection); none within it, the arm at full toward the flight that needs the least.
static func _within_arm_moving(d: Vector3, arm: float, inherit: Vector3) -> Vector3:
	var top := arm + inherit.length()
	var lo := Vector2(d.x, d.z).length() / top * 0.99           # no launch can cross the ground faster than this
	var hi := 2.0 * top / Ball.GRAVITY + sqrt(2.0 * maxf(-d.y, 0.0) / Ball.GRAVITY) + 0.5
	lo = maxf(lo, 0.01)
	const N := 160
	var step := (hi - lo) / N
	var best_t := lo
	var best := INF
	var prev := lo
	for i in range(1, N + 1):
		var t := lo + step * i
		var part := (_launch_in(d, t) - inherit).length()
		if part <= arm:
			return _launch_in(d, _arm_edge(d, arm, inherit, prev, t))
		if part < best:
			best = part
			best_t = t
		prev = t
	# No sampled flight is within the arm: home in on the one that needs the least (golden section round the best
	# sample). Within the arm after all (a reach right at the edge), take its edge; else full arm that way, short.
	var a := maxf(best_t - step, lo)
	var b := minf(best_t + step, hi)
	const R := 0.6180339887
	for k in 40:
		var c1 := b - R * (b - a)
		var c2 := a + R * (b - a)
		if (_launch_in(d, c1) - inherit).length() < (_launch_in(d, c2) - inherit).length():
			b = c2
		else:
			a = c1
	var tm := 0.5 * (a + b)
	var need := _launch_in(d, tm) - inherit
	if need.length() <= arm:
		return _launch_in(d, _arm_edge(d, arm, inherit, maxf(tm - step, lo), tm))
	return inherit + need.normalized() * arm


## Bisects for the flight time where a launch's arm part comes down to `arm`, between t_out (too much) and t_in
## (within the arm).
static func _arm_edge(d: Vector3, arm: float, inherit: Vector3, t_out: float, t_in: float) -> float:
	for k in 30:
		var mid := 0.5 * (t_out + t_in)
		if (_launch_in(d, mid) - inherit).length() <= arm:
			t_in = mid
		else:
			t_out = mid
	return t_in


## Whether a ball launched at v from `from` passes (within a couple of centimetres) through `to`.
static func passes_through(from: Vector3, to: Vector3, v: Vector3) -> bool:
	var d := to - from
	var hv := Vector2(v.x, v.z).length()
	var x := Vector2(d.x, d.z).length()
	if hv < 0.001:
		return x < 0.05 and (d.y <= 0.0 or v.y * v.y >= 2.0 * Ball.GRAVITY * d.y)
	var t := x / hv
	var at := from + v * t + Vector3(0, -0.5 * Ball.GRAVITY * t * t, 0)
	return at.distance_to(to) < 0.05


## What a throw carries from the thrower's own motion (the run-up, a jump on its way up).
static func inherited(a: Athlete) -> Vector3:
	return a.vel * INHERIT


## How fast a's arm throws at the hole in this match (m/s): its robot's arm x shot_power. A bot's shot, a person's
## held throw at full power and an exact throw down into the hole are no faster than this (less the run-up).
func arm_of(a: Athlete) -> float:
	return a.arm * shot_power


## How much quicker than PASS_SPEED a's passes fly in this match: its robot's pass pace x pass_speed. A pass's own part
## (less the run-up) is no faster than Athlete.arm x this.
func pace_of(a: Athlete) -> float:
	return a.pass_pace * pass_speed


## How far (flat) a throw from `from` can reach the hole's height: the edge of someone's shooting range.
static func arm_reach(arm: float, from_y: float) -> float:
	var g := Ball.GRAVITY
	var v2 := arm * arm
	var h := Arena.HOLE_Y + 0.6 - from_y   # come down into the hole, not graze its rim
	var r2 := v2 * v2 / (g * g) - 2.0 * h * v2 / g
	return sqrt(maxf(r2, 0.0))


## Where the ball's centre should go for it to touch the aimed point: a ball's radius off a floor or deck.
func _ball_at(hit: Dictionary) -> Vector3:
	var p: Vector3 = hit.point
	if hit.surface:
		p += Arena.ground_normal(p.x, p.z) * Ball.RADIUS
	return p


func _face_throw(a: Athlete) -> void:
	var f := Vector3(a.intent.aim.x, 0, a.intent.aim.z)
	if f.length_squared() > 0.0001:
		a.facing = f.normalized()


## How well-timed a throw's release was, 0..1: best when let go in the sweet spot of the charge meter.
static func shot_quality(charge: float) -> float:
	if charge < 0.72:
		return lerpf(0.35, 1.0, clampf(charge / 0.72, 0.0, 1.0))
	if charge <= 0.92:
		return 1.0
	return maxf(0.2, 1.0 - (charge - 0.92) * 2.5)


func pressured(a: Athlete) -> bool:
	for o in athletes:
		if o.team != a.team and not o.is_down() \
				and o.center().distance_to(a.center()) < (PRESSURE_BIG if o.anchor else PRESSURE_R):
			return true
	return false


## How much wider pressure makes a's shot: 1 when nobody's within PRESSURE_R (a heavy: PRESSURE_BIG), else the
## tallest such defender's 1 + CONTEST x (his height / a's)^3: bigger robots shoot over smaller ones. A heavy in his
## paint on anyone else's shot, x PAINT_CONTEST more (light x3.1, medium x2.4; a light on a medium is x1.3).
func contest(a: Athlete) -> float:
	var k := 1.0
	for o in athletes:
		if o.team != a.team and not o.is_down() \
				and o.center().distance_to(a.center()) < (PRESSURE_BIG if o.anchor else PRESSURE_R):
			var f := 1.0 + CONTEST * pow(o.height() / a.height(), 3.0)
			if anchored(o) and not a.anchor:
				f *= PAINT_CONTEST
			k = maxf(k, f)
	return k


## In either paint: within PAINT_R of a hole's centre (flat).
static func in_paint(p: Vector3) -> bool:
	for side in [-1, 1]:
		var c := Arena.hole_center(side)
		if Vector2(p.x - c.x, p.z - c.z).length() < PAINT_R:
			return true
	return false


## A heavy on his feet in either paint: he owns it (see PAINT_R).
static func anchored(a: Athlete) -> bool:
	return a.anchor and not a.is_down() and in_paint(a.pos)


## How spread a throw from here would be (metres, one standard deviation at the ring), for the HUD and bots.
func shot_spread(a: Athlete, quality: float) -> float:
	var c := Arena.hole_center(attack_side(a.team))
	var from := a.throw_point()
	var hd := Vector2(c.x - from.x, c.z - from.z).length()
	var sigma := (0.2 + 0.035 * hd * pow(SPREAD_ARM / arm_of(a), 2.0)) * (1.9 - 1.3 * quality)
	sigma *= contest(a)
	if not a.grounded:
		sigma *= 1.15
	return sigma


func shoot(a: Athlete) -> void:
	var side := attack_side(a.team)
	var c := Arena.hole_center(side)
	var from := a.throw_point()
	var q := shot_quality(a.charge)
	var sigma := shot_spread(a, q) * shot_error_scale
	var tgt := c + Vector3(rng.randfn(0.0, sigma), 0.0, rng.randfn(0.0, sigma))
	if aiming(a):
		_throw_person(a, from)
		return
	var hd := Vector2(c.x - from.x, c.z - from.z).length()
	var apex := maxf(from.y, Arena.HOLE_Y) + 2.2 + 0.16 * hd
	var vy := sqrt(2.0 * Ball.GRAVITY * (apex - from.y))
	var total := vy / Ball.GRAVITY + sqrt(2.0 * (apex - Arena.HOLE_Y) / Ball.GRAVITY)
	var v := Vector3((tgt.x - from.x) / total, vy, (tgt.z - from.z) / total)
	# The ball flies v whatever the bot's run-up: the arm makes up the rest (and running at the hole, needs less).
	var w := inherited(a)
	v = within_arm(from, tgt, v, arm_of(a), w)
	_release(a, from, v, "shot")
	ball.shot_team = a.team
	a.charge = -1.0
	_count("shots")
	_count("shot_dist", hd)
	_event({"type": "shot", "who": a.id, "quality": q, "dist": hd, "inherit": w})


## Whether a dunk can start now: in the air within DUNK_REACH of the hole and up near its height. A locked-in dunk
## (Athlete.dunk_lock) passes slack, the lock-in's own (DUNK_LOCK_SLACK, as dunk_path), and landing: coming down on
## the lip by the hole counts too.
func can_dunk(a: Athlete, slack := 0.0, landing := false) -> bool:
	if not a.has_ball or (a.grounded and not landing):
		return false
	var c := Arena.hole_center(attack_side(a.team))
	var hd := Vector2(a.pos.x - c.x, a.pos.z - c.z).length()
	return hd < DUNK_REACH + slack and a.pos.y > Arena.HOLE_Y - 0.4 - slack


## Whether a's flight from here, as it goes now with no more input, passes where a dunk can start (DUNK_REACH, give
## or take DUNK_LOCK_SLACK) before it lands: a person's throw press then locks the dunk in.
func dunk_path(a: Athlete) -> bool:
	if a.grounded or not a.has_ball:
		return false
	var c := Arena.hole_center(attack_side(a.team))
	var p := a.pos
	var v := a.vel
	var step := 1.0 / 60.0
	for i in 150:
		v.y -= Athlete.GRAVITY * step
		p += v * step
		if Vector2(p.x - c.x, p.z - c.z).length() < DUNK_REACH + DUNK_LOCK_SLACK and p.y > Arena.HOLE_Y - 0.4 - DUNK_LOCK_SLACK:
			return true
		if v.y < 0.0 and p.y < Arena.ground_y(p.x, p.z):
			return false
	return false


func start_dunk(a: Athlete) -> void:
	a.dunk_lock = -1.0
	a.state = Athlete.State.DUNK
	a.dunk_t = 0.0
	a.dunk_from = a.pos
	a.dunk_side = attack_side(a.team)
	a.charge = -1.0
	a.facing = -_dunk_out(a)
	_count("dunk_tries")
	_event({"type": "dunk_start", "who": a.id})


## Which way out from the hole the dunker came in from (the mound can be run up from any side).
func _dunk_out(a: Athlete) -> Vector3:
	var c := Arena.hole_center(a.dunk_side)
	var d := Vector3(a.dunk_from.x - c.x, 0, a.dunk_from.z - c.z)
	return d.normalized() if d.length() > 0.2 else Vector3(0, 0, -a.dunk_side)


## Where a dunker's feet come down: just off the lip on the side they came in from (there's no deck to stand on), to
## slide back down the ramp.
func _dunk_land(a: Athlete) -> Vector3:
	var p := Arena.hole_center(a.dunk_side) + _dunk_out(a) * maxf(a.beam_clear(), Arena.DECK_R + 0.3)
	return Arena.ground_point(p.x, p.z)


## Where the ball is during a dunk: overhead on the way up, then slammed down into the hole.
func dunk_hand(a: Athlete) -> Vector3:
	var overhead := a.pos + Vector3.UP * (2.1 * a.size) - _dunk_out(a) * 0.5
	if a.dunk_t < 0.6:
		return overhead
	var k := minf((a.dunk_t - 0.6) / 0.4, 1.0)
	return overhead.lerp(Arena.hole_center(a.dunk_side) + Vector3(0, 0.45, 0), k)


func _dunk_step(a: Athlete, dt: float) -> void:
	a.dunk_t += dt / DUNK_TIME
	var c := Arena.hole_center(a.dunk_side)
	var land := _dunk_land(a)
	var top := land + Vector3(0, 1.4, 0)
	var t := a.dunk_t
	if t < 0.6:
		var k := t / 0.6
		k = 1.0 - (1.0 - k) * (1.0 - k)
		a.pos = a.dunk_from.lerp(top, k)
	else:
		var k := minf((t - 0.6) / 0.4, 1.0)
		a.pos = top.lerp(land, k * k)
	a.vel = (a.pos - a.prev_pos) / maxf(dt, 0.0001)
	a.up = a.up.slerp(Vector3.UP, clampf(10.0 * dt, 0.0, 1.0)).normalized()
	if t >= 1.0:
		# Slam: the ball goes down the hole and the dunker lands on the deck beside it.
		if a.has_ball:
			_release(a, c + Vector3(0, 0.45, 0), Vector3(0, -7.0, 0), "dunk")
			a.grab_cd = 0.8
		a.state = Athlete.State.RUN
		a.place(land.x, land.z)


# --- abilities ---

func use_ability(a: Athlete) -> void:
	match a.ability:
		"boost":
			a.ability_t = Athlete.BOOST_TIME
			if aiming(a):
				# A person's boost launches the way they push the stick, or the way they're looking.
				var bd := _move_dir(a)
				a.boost_dir = bd
				a.facing = bd
				if a.grounded:
					a.set_ground_vel(bd, Athlete.BOOST_SPEED)
		"jet":
			if not a.grounded and a.jet_used:
				return
			var fwd := _move_dir(a) if aiming(a) else _aim(a, a.intent.move)
			if a.grounded:
				a.jump()
				a.vel.y += 3.5
			else:
				a.vel.y = Athlete.JET_UP
			a.vel.x += fwd.x * Athlete.JET_FORWARD
			a.vel.z += fwd.z * Athlete.JET_FORWARD
			a.jet_used = true
			a.ability_t = 0.35
		"slam":
			if not a.grounded or shielded(a):
				return
			a.ability_t = 0.4
			for o in athletes:
				if o.team == a.team or not o.can_be_hit():
					continue
				var off := Vector3(o.pos.x - a.pos.x, 0, o.pos.z - a.pos.z)
				if off.length() > SLAM_R or o.pos.y - Arena.ground_y(o.pos.x, o.pos.z) > 1.2:
					continue
				if shielded(o):
					_shielded(a, o, "slam")   # invincible (the inbound's pick-up, or in the chute's ring): untouched
					continue
				var dir := (off.normalized() if off.length() > 0.01 else a.facing) + Vector3.UP * 0.3
				var had := o.has_ball
				var sack := sackable(o)
				var hard := off.length() <= SLAM_HARD_R and not anchored(o)
				if hard:
					o.knock_down(dir.normalized(), SLAM_IMPACT)
					if sack:
						o.timer = Athlete.DOWN_TIME * sack_stagger
					if had:
						_fumble(o, dir.normalized())
						_count("fumbles")
					_count("slam_hits")
				else:
					o.shove(Vector3(dir.x, 0, dir.z).normalized(), SLAM_IMPACT * 0.6)
					if sack:
						_sack_pop(a, o, Vector3(dir.x, 0, dir.z).normalized())
					_count("slam_bumps")
				var e := {"type": "hit", "by": a.id, "on": o.id, "hard": hard, "impact": SLAM_IMPACT,
						"fumble": had and (hard or sack), "stuffed": false, "slam": true}
				if sack:
					e["sack"] = true
				_event(e)
				if sack:
					_sack_event(a, o, "slam", hard)
	a.ability_cd = a.ability_cooldown
	_count("ability_" + a.ability)
	_event({"type": "ability", "who": a.id, "ability": a.ability})


## 0..1: how much of a full-power throw a person's hold has built: up to full over the robot's power_time
## (Athlete.POWER_TIME; the light's is quicker), then back down at the same rate (0 at fake_time(), where the wind-up
## is called off).
static func throw_power(a: Athlete) -> float:
	return power_at(a.charge, a.power_time)


## throw_power for a hold of `held` seconds, full at `full`.
static func power_at(held: float, full: float = Athlete.POWER_TIME) -> float:
	if held <= full + 0.0001:   # (a tick's rounding either side of the top is the top)
		return clampf(held / full, 0.0, 1.0)
	return clampf(2.0 - held / full, 0.0, 1.0)


## A person's power is past full and on its way back down (toward a fake).
static func power_falling(a: Athlete) -> bool:
	return a.charge > a.power_time + 0.0001


## The line from the hand to the crosshair's ray, crossing it where it hits something (no parallax).
func launch_dir(a: Athlete, from: Vector3) -> Vector3:
	var dir := a.intent.aim.normalized()
	var hit := aim_point(a.intent.aim_from, dir, a)
	var dist := clampf((hit.point as Vector3).distance_to(a.intent.aim_from), 6.0, 45.0)
	var through := a.intent.aim_from + dir * dist
	return (through - from).normalized()


## Which way a held throw into open air leaves the hand: launch_dir lifted by LOFT (CrossHair marks it).
func real_dir(a: Athlete, from: Vector3) -> Vector3:
	return lofted(launch_dir(a, from))


## d tipped up by LOFT in its own vertical plane, no steeper than LOFT_TOP (already steeper: unchanged).
static func lofted(d: Vector3) -> Vector3:
	var flat := Vector2(d.x, d.z)
	var h := flat.length()
	if h < 0.0001:
		return d
	var el := atan2(d.y, h)
	var up := minf(el + LOFT, LOFT_TOP)
	if up <= el:
		return d
	var f := flat / h
	return Vector3(f.x * cos(up), sin(up), f.y * cos(up))


## For a crosshair ray (from, dir) of a's: whether it's on open air (a throw now would be a held one, lofted), and the
## way that throw would leave the hand. The view's CrossHair marks it every frame from the camera itself.
func real_aim(a: Athlete, from: Vector3, dir: Vector3) -> Dictionary:
	var hit := aim_point(from, dir, a)
	if hit.surface or hit.who >= 0:
		return {"real": false, "dir": Vector3.ZERO}
	var dist := clampf((hit.point as Vector3).distance_to(from), 6.0, 45.0)
	return {"real": true, "dir": lofted((from + dir * dist - a.throw_point()).normalized())}


func _release(a: Athlete, from: Vector3, v: Vector3, kind: String) -> void:
	ball.holder = null
	a.has_ball = false
	a.charge = -1.0
	ball.pos = from
	ball.vel = v
	ball.thrower = a
	ball.kind = kind
	ball.flight = 0.0
	ball.pass_target = null
	ball.shot_team = -1
	ball.rimmed = false
	ball.at_hole = false
	a.grab_cd = maxf(a.grab_cd, 0.35)
	if a.inv_t > 0.0 and inv_pass_ends:
		_inv_end(a, "pass")   # the inbound's invincibility is for the pick-up: letting go of the ball ends it


# --- contact ---

func _contacts() -> void:
	# Find every tackle that connects first, then apply them, so neither team wins ties by going first.
	var hits := []
	var bounced := {}   # tackler id -> the invincible robot its lunge ran into (shielded: it bounces off)
	for a in athletes:
		if a.state != Athlete.State.TACKLE:
			continue
		for b in athletes:
			if b.team == a.team:
				continue
			var d := b.center() - a.center()
			if a.aoe_tackle:
				if Vector2(d.x, d.z).length() > TACKLE_AOE_R or absf(d.y) > 1.8:
					continue
			elif d.length() > a.radius() + b.radius() + TACKLE_REACH:
				continue
			if not b.can_be_hit():
				continue
			if shielded(b):
				if not bounced.has(a.id):
					bounced[a.id] = b
				continue
			hits.append([a, b, d.normalized() if d.length() > 0.01 else a.facing])
			if not a.aoe_tackle:
				break
	# Judge every hit from this moment's speeds before changing anything, so the order robots are listed in never
	# matters. Two robots tackling each other: the harder hit wins, close to even both bounce off (a clash).
	var impact := {}
	for h in hits:
		var a: Athlete = h[0]
		var b: Athlete = h[1]
		var imp := hit_impact(a, b, h[2])
		if a.aoe_tackle:
			var flat := Vector3(a.vel.x, 0, a.vel.z)
			imp = maxf(imp, AOE_SHARE * flat.length() * sqrt(a.power / b.power) * (AIR_HIT if not b.grounded else 1.0))
		impact[_pair(a, b)] = imp
	var dropped := {}
	var clashed := {}
	for h in hits:
		var a: Athlete = h[0]
		var b: Athlete = h[1]
		var back := _pair(b, a)
		if not impact.has(back) or a.id > b.id:
			continue
		var ia: float = impact[_pair(a, b)]
		var ib: float = impact[back]
		if absf(ia - ib) < 0.15 * maxf(ia, ib):
			dropped[_pair(a, b)] = true
			dropped[back] = true
			clashed[a.id] = true
			clashed[b.id] = true
			_count("clashes")
			_event({"type": "clash", "a": a.id, "b": b.id})
		elif ia > ib:
			dropped[back] = true
		else:
			dropped[_pair(a, b)] = true
	# Each robot takes only the hardest hit on it this tick; each tackler lands everything it still has.
	var strongest := {}
	for h in hits:
		var key := _pair(h[0], h[1])
		if dropped.has(key):
			continue
		var b: Athlete = h[1]
		if not strongest.has(b.id) or impact[key] > impact[_pair(strongest[b.id][0], b)]:
			strongest[b.id] = h
	var by := {}
	for id in strongest:
		var h: Array = strongest[id]
		var a: Athlete = h[0]
		if not by.has(a.id):
			by[a.id] = []
		by[a.id].append(h)
	for id in clashed:
		if not by.has(id):
			athletes[id].after_hit(false)
	for id in by:
		var a := athletes[id]
		var group: Array = by[id]
		if a.defence == "shoulder" and not a.aoe_tackle:
			var stripped := false
			for h in group:
				stripped = _shoulder(a, h[1], h[2], impact[_pair(a, h[1])]) or stripped
			a.after_bump(stripped)
			continue
		if a.aoe_tackle:
			_count("shockwaves")
			_event({"type": "shockwave", "who": a.id, "pos": Arena.ground_point(a.pos.x, a.pos.z),
					"radius": TACKLE_AOE_R})
		var any_hard := false
		for h in group:
			var dir: Vector3 = h[2]
			if a.aoe_tackle:
				var fd := Vector3(dir.x, 0, dir.z)
				dir = fd.normalized() if fd.length() > 0.01 else dir
			any_hard = _land(a, h[1], dir, impact[_pair(a, h[1])], a.aoe_tackle) or any_hard
		a.after_hit(any_hard)
	# A lunge that ran into an invincible robot and nobody else: it bounces off the shield (the target untouched).
	for id in bounced:
		if by.has(id) or clashed.has(id):
			continue
		var a := athletes[id]
		if a.state != Athlete.State.TACKLE:
			continue
		if a.defence == "shoulder" and not a.aoe_tackle:
			a.after_bump(false)
		else:
			a.after_hit(false)
		_shielded(a, bounced[id], a.defence)
	_swipes()
	_trucks()
	# Bodies push each other apart (lying bodies and dunkers don't).
	for i in athletes.size():
		var a := athletes[i]
		if a.is_down() or a.state == Athlete.State.DUNK:
			continue
		for j in range(i + 1, athletes.size()):
			var b := athletes[j]
			if b.is_down() or b.state == Athlete.State.DUNK:
				continue
			var d := b.center() - a.center()
			var need := a.radius() + b.radius()
			var dist := d.length()
			if dist >= need or dist < 0.0001:
				continue
			var n := d / dist
			var overlap := need - dist
			var wa := b.power / (a.power + b.power)
			_nudge(a, -n * overlap * wa)
			_nudge(b, n * overlap * (1.0 - wa))


func _nudge(a: Athlete, push: Vector3) -> void:
	a.nudge(push)


## How hard a hit lands: the hitter's speed along the line between them (so a glancing hit counts for little and a
## square one from the side for a lot), less however fast the target is getting away along it (a chase from behind
## is soft), plus a little of the target's own speed when it runs into the hit; scaled by how much heavier the
## hitter is. The hitter's speed and angle decide it.
static func hit_impact(a: Athlete, b: Athlete, n: Vector3) -> float:
	var av := a.vel.dot(n)
	var bv := b.vel.dot(n)
	var closing := av - (bv if bv > 0.0 else bv * 0.3)
	var impact := maxf(closing, 0.0) * sqrt(a.power / b.power)
	if not b.grounded:
		impact *= AIR_HIT
	return impact


## Whether a's hit on b (impact as hit_impact) is a heavier robot's at full tilt: a outweighs b (power), was sprinting,
## and hit hard enough for FULL_HIT of HARD_HIT. It blows b apart. (A jog, a glancing hit or a chase from behind still
## only bumps: the impact counts the angle and the target's getting away.)
static func full_speed_hit(a: Athlete, b: Athlete, impact: float) -> bool:
	return a.power > b.power and a.intent.sprint and impact >= FULL_HIT * HARD_HIT


## A key for "a hits b".
static func _pair(a: Athlete, b: Athlete) -> int:
	return a.id * 100 + b.id


## The target's side of a hit: blown apart (and the ball loose) if hard enough, else bumped. extra goes into the event.
func _land(a: Athlete, b: Athlete, dir: Vector3, impact: float, aoe: bool, extra: Dictionary = {}) -> bool:
	var had_ball := b.has_ball
	var paint_hit := anchored(a) and (had_ball or b.state == Athlete.State.DUNK)
	if paint_hit:
		impact = maxf(impact, HARD_HIT)   # in his paint he flattens a carrier or a dunker, however he gets there
	var hard := impact >= HARD_HIT or full_speed_hit(a, b, impact)
	var wall := anchored(b)
	if wall:
		hard = false                      # and nothing flattens him there
	var sack := sackable(b)               # winding up a throw: a sack (not a heavy in his paint: wall)
	var was_dunking := b.state == Athlete.State.DUNK
	var winding := b.charge >= 0.0
	var av := Vector3(a.vel.x, 0, a.vel.z)
	var angle := rad_to_deg(av.angle_to(Vector3(dir.x, 0, dir.z))) if av.length() > 0.1 else -1.0
	# Where the hit came from relative to the target's own running: 0 from behind, 90 the side, 180 head on.
	var bv := Vector3(b.vel.x, 0, b.vel.z)
	var from_angle := rad_to_deg(bv.angle_to(Vector3(dir.x, 0, dir.z))) if bv.length() > 0.5 else -1.0
	if hard:
		b.knock_down(dir, impact)
		if sack:
			b.timer = Athlete.DOWN_TIME * sack_stagger
		if had_ball:
			if paint_hit:
				_pop_to(a, b)
			else:
				_fumble(b, dir)
		_count("hard_hits")
		if paint_hit:
			_count("paint_hits")
		if had_ball:
			_count("fumbles")
		if was_dunking:
			_count("dunks_stuffed")
		_count("hard_by_" + a.role)
	elif wall:
		# A heavy in his paint just leans into it: barely moved, the ball and any wind-up kept.
		b.shove(dir, impact * PAINT_PUSH)
		b.stagger = 0.0
		_count("paint_walls")
	else:
		# A bump: knocked aside and the wind-up broken (start the throw again), but still on your feet with the ball.
		b.shove(dir, impact)
		b.charge = -1.0
		if sack:
			_sack_pop(a, b, dir)
		_count("soft_hits")
		_count("soft_by_" + a.role + ("_aoe" if aoe else ""))
	var e := {"type": "hit", "by": a.id, "on": b.id, "hard": hard, "impact": impact, "fumble": had_ball and (hard or sack),
			"stuffed": was_dunking and hard, "aoe": aoe, "speed": av.length(), "angle": angle,
			"sprint": a.intent.sprint, "by_role": a.role, "on_role": b.role, "charge_lost": winding,
			"from_angle": from_angle, "paint": paint_hit, "wall": wall}
	e.merge(extra)
	if sack:
		e["sack"] = true
	_event(e)
	if sack:
		_sack_event(a, b, "tackle", hard)
	return hard


## A medium's shoulder landing on b: a hard bump (shoved, staggered, any wind-up broken), never blown apart. On a
## carrier it knocks the ball loose along the lunge if it lands on the ball's side, aimed at the ball (ball_exposed;
## never from a trucking heavy): a "strip", else a "bump". Returns whether it stripped.
func _shoulder(a: Athlete, b: Athlete, dir: Vector3, impact: float) -> bool:
	var had := b.has_ball
	var dunking := b.state == Athlete.State.DUNK
	var winding := b.charge >= 0.0
	var wall := anchored(b)
	var sack := sackable(b)   # winding up a throw: it comes loose whatever the side and hold-on rules say
	var strip := had and not wall and b.state != Athlete.State.TRUCK \
			and (sack or ball_exposed(a, b, a.tackle_dir, SHOULDER_BEHIND if b.power < a.power * HOLDS_ON or dunking
					else -HOLDS_SIDE, _melee_cone(a)))
	var bp := held_ball(b) if had else b.center()
	if wall:
		b.shove(dir, maxf(impact, BUMP_IMPACT) * PAINT_PUSH)   # a heavy in his paint: a shoulder just bounces off
	else:
		b.shove(dir, maxf(impact, BUMP_IMPACT))
		b.stagger = maxf(b.stagger, BUMP_STAGGER)
		if sack:
			b.stagger = BUMP_STAGGER * sack_stagger
		b.charge = -1.0
	if strip:
		var kick := Vector3(a.tackle_dir.x, 0, a.tackle_dir.z).normalized() * STRIP_SPEED
		_release(b, bp, kick + Vector3.UP * STRIP_UP + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)), "fumble")
		b.grab_cd = 0.8
		b.tackle_cd = maxf(b.tackle_cd, LOST_CD)
		a.grab_cd = maxf(a.grab_cd, STRIP_GRAB)
		_count("strips")
		_count("fumbles")
		if dunking:
			_count("dunks_stuffed")
	else:
		_count("bumps")
	var av := Vector3(a.vel.x, 0, a.vel.z)
	var e := {"type": "strip" if strip else "bump", "by": a.id, "on": b.id, "impact": impact, "move": "shoulder",
			"ball": had, "dir": a.tackle_dir, "at": bp, "stuffed": strip and dunking, "charge_lost": winding,
			"speed": av.length(), "by_role": a.role, "on_role": b.role}
	if sack:
		e["sack"] = true
	_event(e)
	if sack:
		_sack_event(a, b, "shoulder", false)
	return strip


## Lights' swipes this tick: the ball in reach on the near side, the swipe aimed at it: a steal. Reaching the
## carrier's body without that (the ball on the far side, or not aimed at), or running out: a whiff.
func _swipes() -> void:
	for a in athletes:
		if a.whiffed:
			a.whiffed = false
			_count("whiffs")
			_event({"type": "whiff", "who": a.id, "on": -1})
		if a.state != Athlete.State.SWIPE:
			continue
		for b in athletes:
			if b.team == a.team or not b.has_ball or b.is_down():
				continue
			var near := held_ball(b).distance_to(a.center()) <= SWIPE_REACH
			if shielded(b):
				if near or (b.center() - a.center()).length() <= a.radius() + b.radius() + SWIPE_BODY:
					# Invincible (the inbound's pick-up): the hand comes off the shield, the ball stays put.
					a.state = Athlete.State.RUN
					a.timer = 0.0
					a.stagger = Athlete.SWIPE_MISS
					a.vel *= 0.5
					_shielded(a, b, "swipe")
					break
				continue
			# Not from a trucking heavy, a heavy in his paint, or a dashing medium (too big for a guard to reach in on).
			# A bigger carrier (HOLDS_ON x the swiper's power: the light on the medium or the heavy) keeps the ball
			# tucked: the swipe has to find it held well toward it (too big for the guards).
			if near and b.state != Athlete.State.TRUCK and b.state != Athlete.State.DASH and not anchored(b) \
					and ball_exposed(a, b, a.tackle_dir, -b.tuck if b.power >= a.power * HOLDS_ON else 0.0, _melee_cone(a)):
				_steal(a, b)
				break
			if (b.center() - a.center()).length() <= a.radius() + b.radius() + SWIPE_BODY:
				if sackable(b):
					_swipe_sack(a, b)   # on the body of a carrier winding up a throw: a sack, not a whiff
					break
				a.state = Athlete.State.RUN
				a.timer = 0.0
				a.stagger = Athlete.SWIPE_MISS
				a.vel *= 0.5
				_count("whiffs")
				_event({"type": "whiff", "who": a.id, "on": b.id})
				break


func _steal(a: Athlete, b: Athlete) -> void:
	var dunking := b.state == Athlete.State.DUNK
	b.has_ball = false
	b.charge = -1.0
	b.grab_cd = maxf(b.grab_cd, 0.8)
	b.tackle_cd = maxf(b.tackle_cd, LOST_CD)
	ball.holder = a
	a.has_ball = true
	a.charge = -1.0
	a.state = Athlete.State.RUN
	a.timer = 0.0
	a.hit_someone = true
	ball.kind = ""
	ball.pass_target = null
	ball.shot_team = -1
	ball.at_hole = false
	_new_hand(a)
	_count("steals")
	if dunking:
		_count("dunks_stuffed")
	_event({"type": "steal", "who": a.id, "on": b.id, "stuffed": dunking, "air": not b.grounded, "by_role": a.role,
			"on_role": b.role})


## A dunk at a hole a heavy is anchored by: the dunker within SWAT_REACH of his chest (more in the air) and the ball
## is swatted out (toward him) and the dunker flattened. A light dunker is swatted whenever he's in reach; anyone
## heavier (SWAT_FREE) only if he's off the ground: the block has to be timed.
func _swats() -> void:
	for d in athletes:
		if d.state != Athlete.State.DUNK or not d.has_ball or d.dunk_t >= 0.95 or shielded(d):
			continue
		var c := Arena.hole_center(d.dunk_side)
		for h in athletes:
			if h.team == d.team or h.is_down() or Vector2(h.pos.x - c.x, h.pos.z - c.z).length() > PAINT_R:
				continue
			# The heavy in his paint; or anyone in the air for it a good deal bigger than the dunker (a medium on a light).
			var big := anchored(h)
			if not big and (h.grounded or h.power < d.power * SWAT_BIGGER):
				continue
			var chest := h.pos + Vector3.UP * (0.75 * h.height())   # he reaches up, however the slope tilts him
			if chest.distance_to(d.center()) > SWAT_REACH + (SWAT_JUMP if not h.grounded else 0.0):
				continue
			if d.power > h.power * SWAT_FREE and h.grounded:
				continue
			var dir := Vector3(d.pos.x - h.pos.x, 0, d.pos.z - h.pos.z)
			dir = dir.normalized() if dir.length() > 0.05 else -h.facing
			d.knock_down((dir + Vector3.UP * 0.4).normalized(), HARD_HIT)
			_pop_to(h, d)
			_count("swats")
			_count("dunks_stuffed")
			_count("hard_hits")
			_event({"type": "hit", "by": h.id, "on": d.id, "hard": true, "impact": HARD_HIT, "fumble": true,
					"stuffed": true, "swat": true, "aoe": false, "speed": 0.0, "angle": -1.0, "sprint": false,
					"by_role": h.role, "on_role": d.role, "charge_lost": false, "from_angle": -1.0, "paint": big,
					"wall": false})
			break


## Trucking heavies run into the defenders in front of them: each is bumped aside once a truck (shoved, or knocked
## down if the hit is hard enough: the usual impact rules), and the heavy keeps the ball and most of his speed.
func _trucks() -> void:
	for a in athletes:
		if a.state != Athlete.State.TRUCK:
			continue
		var fwd := a.move_dir
		for b in athletes:
			if b.team == a.team or not b.can_be_hit() or b.state == Athlete.State.DUNK or a.truck_hits.has(b.id) \
					or shielded(b):
				continue
			var d := b.center() - a.center()
			var flat := Vector3(d.x, 0, d.z)
			if d.length() > a.radius() + b.radius() + TRUCK_REACH or flat.length() < 0.01 \
					or flat.normalized().dot(fwd) < 0.2:
				continue
			var n := flat.normalized()
			var aside := n - fwd * n.dot(fwd)
			if aside.length() < 0.15:
				aside = fwd.cross(Vector3.UP) * (1.0 if b.id % 2 == 0 else -1.0)
			a.truck_hits.append(b.id)
			_count("truck_hits")
			_land(a, b, (fwd * 0.6 + aside.normalized()).normalized(), hit_impact(a, b, n), false, {"truck": true})
			a.move_speed *= Athlete.TRUCK_SLOW


## A heavy in his paint knocks the ball loose: it pops up toward him (and the carrier's teammates are a beat late).
func _pop_to(a: Athlete, b: Athlete) -> void:
	var from := held_ball(b)
	var to := a.center() - from
	var flat := Vector3(to.x, 0, to.z)
	var d := flat.normalized() if flat.length() > 0.05 else -a.facing
	_release(b, from, d * PAINT_POP * clampf(flat.length() / 2.0, 0.4, 1.0) + Vector3.UP * PAINT_POP_UP, "fumble")
	b.grab_cd = 0.8
	for o in athletes:
		if o.team == b.team and o != b:
			o.grab_cd = maxf(o.grab_cd, PAINT_HOLD)
	_count("paint_pops")


func _fumble(b: Athlete, dir: Vector3) -> void:
	var from := held_ball(b)
	_release(b, from, dir * 5.0 + Vector3.UP * 6.0 + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2)), "fumble")
	b.grab_cd = 0.8


# --- contact rules: sacks, lead blocks, pick-six bursts (see SACK_STAGGER) ---

## The match's contact rules and jump-ball rule as {name: value} (RULES, JUMP_RULES): Net's START, the play log.
func rules() -> Dictionary:
	var out := {}
	for k in RULES + JUMP_RULES:
		out[k] = get(k)
	return out


## Sets the contact rules and jump-ball rule from {name: value} (RULES, JUMP_RULES; a missing one keeps its value):
## Game, from the Developer page's settings or, online, the host's START.
func set_rules(d: Dictionary) -> void:
	for k in RULES + JUMP_RULES:
		if d.has(k):
			var v: Variant = d[k]
			set(k, bool(v) if get(k) is bool else float(v))


## b has the ball and is winding up a throw: a person's or a bot's charge, or a person's locked-in dunk (its windmill,
## Athlete.dunk_lock). Not the dunk itself (that's stuffed, as ever).
static func winding_up(b: Athlete) -> bool:
	return b.has_ball and (b.charge >= 0.0 or b.dunk_lock >= 0.0) and b.state != Athlete.State.DUNK


## A defensive hit landing on b now is a sack: sacks on, in play (never the kicker lined up for a kickoff, Ball.kick
## "set"), b winding up, and not a heavy in the paint (he keeps that) or invincible (shielded).
func sackable(b: Athlete) -> bool:
	return sacks and phase == Phase.PLAY and ball.kick != "set" and winding_up(b) and not anchored(b) and not shielded(b)


## A sacked carrier still on its feet (bumped by a tackle, a shoulder or a slam): the ball pops loose along the hit,
## the stagger runs sack_stagger x as long, and the hitter doesn't get first touch (STRIP_GRAB).
func _sack_pop(a: Athlete, b: Athlete, dir: Vector3) -> void:
	b.stagger = maxf(b.stagger, SHOVE_STAGGER) * sack_stagger
	b.charge = -1.0
	b.dunk_lock = -1.0
	if b.has_ball:
		_fumble(b, dir)
		_count("fumbles")
	b.tackle_cd = maxf(b.tackle_cd, LOST_CD)
	a.grab_cd = maxf(a.grab_cd, STRIP_GRAB)


## A light's swipe reaching the body of a carrier winding up (sackable): the ball knocked out of the wind-up along the
## swipe, the carrier staggered, the light on its feet (no whiff). A "strip" with move swipe, then the sack.
func _swipe_sack(a: Athlete, b: Athlete) -> void:
	var bp := held_ball(b)
	var winding := b.charge >= 0.0
	var dir := Vector3(a.tackle_dir.x, 0, a.tackle_dir.z)
	dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3(b.pos.x - a.pos.x, 0, b.pos.z - a.pos.z).normalized()
	_release(b, bp, dir * STRIP_SPEED * 0.8 + Vector3.UP * STRIP_UP + Vector3(rng.randf_range(-1, 1), 0,
			rng.randf_range(-1, 1)), "fumble")
	b.grab_cd = 0.8
	b.tackle_cd = maxf(b.tackle_cd, LOST_CD)
	b.stagger = maxf(b.stagger, SHOVE_STAGGER * sack_stagger)
	b.dunk_lock = -1.0
	a.state = Athlete.State.RUN
	a.timer = 0.0
	a.hit_someone = true
	a.vel *= 0.5
	a.grab_cd = maxf(a.grab_cd, STRIP_GRAB)
	_count("strips")
	_count("fumbles")
	_event({"type": "strip", "by": a.id, "on": b.id, "impact": 0.0, "move": "swipe", "ball": true, "dir": a.tackle_dir,
			"at": bp, "stuffed": false, "charge_lost": winding, "speed": Vector3(a.vel.x, 0, a.vel.z).length(),
			"by_role": a.role, "on_role": b.role, "sack": true})
	_sack_event(a, b, "swipe", false)


## A sack happened (after its hit / strip event): the count and a "sack" event (SACKED! on screen).
func _sack_event(a: Athlete, b: Athlete, move: String, hard: bool) -> void:
	_count("sacks")
	_event({"type": "sack", "by": a.id, "on": b.id, "move": move, "hard": hard, "by_role": a.role, "on_role": b.role,
			"at": b.center()})


## a is on the team with the ball, in play, and hasn't got it: with lead_blocks its melee button is a block.
func blocking(a: Athlete) -> bool:
	return phase == Phase.PLAY and ball.holder != null and ball.holder.team == a.team and not a.has_ball


## The melee button as a lead block: a short lunge where the person aims (with directional tackles, the stick's way)
## or where a bot pushes. A "tackle" event with move "block".
func _block(a: Athlete) -> bool:
	var dir := _move_dir(a) if a.intent.dir_tackle and aiming(a) else _aim_dir(a)
	a.start_block(dir)
	_count("block_tries")
	_event({"type": "tackle", "who": a.id, "move": "block", "dir": dir})
	return true


## Lead blocks, each tick after the other contact. A block lunge that touches an opponent (not one with the ball, down,
## dunking or tied up already; the nearest) ties him up or pancakes him (_engage). Every tied-up pair slides as its
## pushes say until its time is up, or a hit, the ball or the end of play breaks it up (_hold_pair). Runs whatever the
## rule says (a pair tied up as it was turned off still lets go); with nobody blocking it changes nothing.
func _lead_blocks(dt: float) -> void:
	for a in athletes:
		if a.state != Athlete.State.BLOCK:
			continue
		var best: Athlete = null
		var best_d := INF
		for b in athletes:
			if b.team == a.team or not b.can_be_hit() or b.state == Athlete.State.DUNK or b.lock_t > 0.0 or b.has_ball \
					or shielded(b):
				continue
			var d := b.center() - a.center()
			var flat := Vector2(d.x, d.z).length()
			if flat > a.radius() + b.radius() + BLOCK_REACH or absf(d.y) > 1.5:
				continue
			if flat < best_d:
				best_d = flat
				best = b
		if best != null:
			_engage(a, best)
	for a in athletes:
		if a.lock_t <= 0.0:
			continue
		if a.lock_lead:
			_hold_pair(a, dt)
		else:
			var lead: Athlete = athletes[a.lock_with] if a.lock_with >= 0 and a.lock_with < athletes.size() else null
			if lead == null or lead.lock_with != a.id or not lead.lock_lead:
				a.lock_t = 0.0   # (its blocker was reset under it: a restart, practice moving robots)
				a.lock_with = -1


## A block lunge (a) touches b: a blocker pancake_ratio x b's power or more, closing at PANCAKE_SPEED, flattens him
## (_pancake); else the two are tied up for block_lock s, less for a smaller blocker (x the power ratio, down to
## BLOCK_HOLD_MIN of it), b's own lunge smothered. A "lead_block" event.
func _engage(a: Athlete, b: Athlete) -> void:
	var n := Vector3(b.pos.x - a.pos.x, 0, b.pos.z - a.pos.z)
	n = n.normalized() if n.length() > 0.01 else Vector3(a.tackle_dir.x, 0, a.tackle_dir.z).normalized()
	var ratio := a.power / b.power
	var closing := a.vel.dot(n) - maxf(b.vel.dot(n), 0.0)
	a.state = Athlete.State.RUN
	a.timer = 0.0
	a.hit_someone = true
	if ratio >= pancake_ratio - 0.001 and closing >= PANCAKE_SPEED * Athlete.pace:
		_pancake(a, b, n, closing)
		return
	if b.lunging() or b.state == Athlete.State.BLOCK:
		b.state = Athlete.State.RUN
		b.timer = 0.0
	var t := block_lock * clampf(ratio, BLOCK_HOLD_MIN, 1.0)
	a.lock_t = t
	b.lock_t = t
	a.lock_with = b.id
	b.lock_with = a.id
	a.lock_lead = true
	b.lock_lead = false
	a.facing = n
	b.facing = -n
	_count("lead_blocks")
	_event({"type": "lead_block", "by": a.id, "on": b.id, "lock": t, "speed": closing, "by_role": a.role,
			"on_role": b.role, "at": (a.center() + b.center()) * 0.5})


## A pancake: the defender flattened like any hard hit (blown apart, back up a second later); a "hit" with pancake: true
## (the sounds and shake of one), then a "pancake" event (PANCAKE! on screen).
func _pancake(a: Athlete, b: Athlete, n: Vector3, closing: float) -> void:
	var impact := maxf(hit_impact(a, b, n), HARD_HIT)
	b.knock_down((n + Vector3.UP * 0.2).normalized(), impact)
	a.vel *= 0.6
	a.stagger = maxf(a.stagger, 0.1)
	_count("pancakes")
	_event({"type": "hit", "by": a.id, "on": b.id, "hard": true, "impact": impact, "fumble": false, "stuffed": false,
			"aoe": false, "speed": closing, "angle": -1.0, "sprint": a.intent.sprint, "by_role": a.role,
			"on_role": b.role, "charge_lost": false, "from_angle": -1.0, "paint": false, "wall": false, "pancake": true})
	_event({"type": "pancake", "by": a.id, "on": b.id, "impact": impact, "speed": closing, "by_role": a.role,
			"on_role": b.role})


## One tied-up pair a tick (a the blocker): let go when its time is up, the play stops, either is down or dunking or
## gets the ball, the other team gets the ball, or something pulls them apart; else they slide as one, from the
## momentum they had toward the pushes (each robot's stick x its top speed x its power; BLOCK_DRAG of it), facing each
## other and kept at arms' length (BLOCK_SPACE between the bodies).
func _hold_pair(a: Athlete, dt: float) -> void:
	var b: Athlete = athletes[a.lock_with] if a.lock_with >= 0 and a.lock_with < athletes.size() else null
	var why := ""
	if b == null or b.lock_with != a.id:
		why = "lost"
	elif phase != Phase.PLAY:
		why = "play"
	elif a.is_down() or b.is_down() or a.state == Athlete.State.DUNK or b.state == Athlete.State.DUNK:
		why = "down"
	elif a.has_ball or b.has_ball:
		why = "ball"
	elif ball.holder != null and ball.holder.team != a.team:
		why = "turnover"
	elif Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z).length() > a.radius() + b.radius() + BLOCK_APART:
		why = "apart"
	else:
		a.lock_t = maxf(a.lock_t - dt, 0.0)
		b.lock_t = a.lock_t
		if a.lock_t <= 0.0:
			why = "time"
	if why != "":
		_unlock(a, b, why)
		return
	var pa := a.power
	var pb := b.power
	var cur := (Vector3(a.vel.x, 0, a.vel.z) * pa + Vector3(b.vel.x, 0, b.vel.z) * pb) / (pa + pb)
	var want := (_push(a) * pa + _push(b) * pb) / (pa + pb) * BLOCK_DRAG
	var v := cur.move_toward(want, BLOCK_EASE * Athlete.pace * dt)
	for x: Athlete in [a, b]:
		if x.grounded:
			x.set_ground_vel(v, v.length())
		else:
			x.vel.x = v.x
			x.vel.z = v.z
	var d := Vector3(b.pos.x - a.pos.x, 0, b.pos.z - a.pos.z)
	var dist := d.length()
	if dist > 0.01:
		var n := d / dist
		a.facing = n
		b.facing = -n
		var gap := dist - (a.radius() + b.radius() + BLOCK_SPACE)
		if absf(gap) > 0.02:
			var wa := pb / (pa + pb)
			var k := minf(1.0, 10.0 * dt)
			a.nudge(n * gap * wa * k)
			b.nudge(-n * gap * (1.0 - wa) * k)


## Which way and how hard a tied-up robot pushes: its stick (or a bot's move) x its top speed, flat.
static func _push(x: Athlete) -> Vector3:
	var mv := Vector3(x.intent.move.x, 0, x.intent.move.z)
	if mv.length() > 1.0:
		mv = mv.normalized()
	return mv * x.top_speed()


## A pair let go: both free at once. A "lead_block_end" event (why: time / down / ball / turnover / apart / play / lost).
func _unlock(a: Athlete, b: Athlete, why: String) -> void:
	a.lock_t = 0.0
	a.lock_with = -1
	a.lock_lead = false
	if b != null and b.lock_with == a.id:
		b.lock_t = 0.0
		b.lock_with = -1
		b.lock_lead = false
	_event({"type": "lead_block_end", "by": a.id, "on": b.id if b != null else -1, "why": why})


## An interception (pick_burst on): burst_time s at burst_speed x top speed to run it back (Athlete.burst_t). A
## "pick_burst" event.
func _pick_burst(a: Athlete) -> void:
	a.burst_t = burst_time
	a.burst_k = burst_speed
	_count("pick_bursts")
	_event({"type": "pick_burst", "who": a.id, "secs": burst_time, "x": burst_speed})


# --- the ball ---

func _ball_step(dt: float) -> void:
	if ball.holder != null:
		var h := ball.holder
		ball.pos = held_ball(h)
		ball.vel = h.vel
		return
	if ball.chute != "":
		_chute_ball(dt)   # coming up out of the floor, or waiting there for the inbounding team (see "the inbound chute")
		return
	var side := ball.fly(dt)
	if ball.kick == "air" and _kick_dead(side):
		return   # a kick never scores: into a hole, onto a deck or the rim it's a touchback (see "the kickoff")
	if side != 0 and phase == Phase.PLAY:
		_score(side)
	if phase == Phase.PLAY:
		_try_grab()
	if ball.tipoff and ball.holder == null and ball.pos.y - Arena.ground_y(ball.pos.x, ball.pos.z) < Ball.RADIUS + 0.05:
		# Nobody got a hand to the tip-off: it hits the floor and bounces up again, a loose ball like any other.
		ball.tipoff = false
		_count("tipoff_bounces")
		_event({"type": "tipoff_touch", "how": "bounce", "who": -1, "team": -1, "pos": ball.pos})


func _score(side: int) -> void:
	var team := 0 if side == 1 else 1
	var dunk := ball.kind == "dunk"
	var pts := POINTS_DUNK if dunk else POINTS_THROW
	score[team] += pts
	var by := ball.thrower
	var own := by != null and by.team != team
	var kind := "dunk" if dunk else ("own" if own else "throw")
	_count("goals_" + kind)
	_event({"type": "goal", "team": team, "points": pts, "kind": kind, "by": by.id if by != null else -1,
			"rimmed": ball.rimmed})
	phase = Phase.GOAL
	phase_t = GOAL_TIME
	restart_team = 1 - team


func _try_grab() -> void:
	if ball.kind == "dunk":
		return
	# Goaltending: a throw on its way down into the hole can't be touched.
	if (ball.kind == "shot" or ball.kind == "pass") and ball.vel.y < 0.0 and Arena.hole_dist(ball.pos) < Arena.HOLE_R + 0.6 			and ball.pos.y < Arena.HOLE_Y + 3.0:
		return
	var best: Athlete = null
	var best_d := GRAB_REACH
	var near := []   # [athlete, d] for everyone near enough to contest it (jump balls)
	for a in athletes:
		if not a.can_grab():
			continue
		if ball.chute != "" and a.team != ball.chute_team:
			continue   # in the chute: the inbounding team's alone
		if ball.kick == "air" and a.team == ball.kick_team and not ball.kick_far:
			continue   # a kick: its kicking team may take it only once it's gone kick_onside past the line (onside)
		if ball.kind == "shot" and a.team == ball.shot_team:
			continue
		if (ball.kind == "shot" or ball.kind == "pass") and ball.flight < CATCH_GRACE and ball.thrower != null \
				and a.team != ball.thrower.team:
			continue
		var d := _dist_to_body(a, ball.pos)
		if anchored(a) and (ball.kind == "shot" or ball.kind == "pass") and ball.thrower != null \
				and ball.thrower.team != a.team:
			d /= PAINT_REACH   # his long arms: an opponent's shot or pass in reach that much further
		if d <= GRAB_REACH + JB_SLACK:
			near.append([a, d])
		# A dead heat (two robots reaching it on the same tick) is a coin toss, not whoever is listed first.
		if d < best_d - 0.001 or (best != null and absf(d - best_d) <= 0.001 and rng.randf() < 0.5):
			best_d = d
			best = a
	if best == null:
		return
	var jb := _jump_ball(near) if jump_balls else {}
	if jb.has("tipped"):
		return
	if not jb.is_empty():
		best = jb.winner
	var how := "pickup"
	if ball.kind == "pass" and ball.thrower != null:
		how = "catch" if ball.thrower.team == best.team else ("block" if ball.at_hole else "intercept")
	elif ball.kind == "shot":
		how = "block"
	var kicked := ball.kick == "air"   # (a kick caught or recovered is never a pick-six burst)
	if kicked:
		_kick_touched(best)   # the first hand on a kick (see "the kickoff")
	var inbound := ball.chute != ""
	ball.holder = best
	best.has_ball = true
	best.charge = -1.0
	_new_hand(best)
	ball.kind = ""
	ball.pass_target = null
	ball.shot_team = -1
	_count(how + "s")
	_event({"type": how, "who": best.id})
	if inbound:
		_inbound(best)   # out of the chute: invincible for a moment (see "the inbound chute")
	if not jb.is_empty():
		_event(jb.event)   # (after the catch: the HUD's JUMP BALL! over PICKED OFF!)
	if how == "intercept" and pick_burst and not kicked:
		_pick_burst(best)   # (a jump ball the defence wins is an interception: it bursts too)
	if ball.tipoff:
		# The first hand on the tip-off: caught on its way down, before it ever hit the floor.
		ball.tipoff = false
		_count("tipoff_catches")
		_event({"type": "tipoff_touch", "how": "catch", "who": best.id, "team": best.team, "air": not best.grounded,
				"height": ball.pos.y, "pos": ball.pos})


## Jump balls (JB_SLACK above): `near` is everyone who can reach the ball as the first of them gets a hand to it. Not a
## contest ({}): it isn't a pass on its way down (or it's a person's throw at the hole), they're all one team's, or
## they're all standing.
## Else every one of them scores (jump_score), the event {type "jump_ball", who (the winner, -1 tipped), team,
## tipped, by (the passer), to (who it was meant for, -1 none), won ("att": the passer's team, "def", "" tipped), pos,
## scores [{who, team, score, air, timing, size}], best first} and stats jump_balls, jump_balls_att / _def /
## jump_ball_tips. Tipped: the ball pops up and away and {tipped: true}; won: {winner, event} (the caller catches it).
func _jump_ball(near: Array) -> Dictionary:
	if ball.kind != "pass" or ball.at_hole or ball.tipoff or ball.kick == "air" or ball.vel.y >= 0.0 \
			or ball.thrower == null:
		return {}   # (a kickoff's kick in the air is never one: its kind is "kick" anyway)
	var teams := {}
	var up := false
	for n in near:
		teams[(n[0] as Athlete).team] = true
		up = up or not (n[0] as Athlete).grounded
	if teams.size() < 2 or not up:
		return {}
	var bids := []
	for n in near:
		var s := jump_score(n[0])
		s["d"] = n[1]
		bids.append(s)
	bids.sort_custom(func(x, y):
		if absf(x.score - y.score) > 0.0001:
			return x.score > y.score
		return x.d < y.d if absf(x.d - y.d) > 0.0001 else x.who < y.who)
	var top: Dictionary = bids[0]
	var rival := {}
	for s in bids:
		if s.team != top.team:
			rival = s
			break
	var winner := athletes[top.who]
	var tipped := float(top.score) - float(rival.score) < jb_margin
	var att := ball.thrower.team
	var scores := []
	for s in bids:
		scores.append({"who": s.who, "team": s.team, "score": snappedf(s.score, 0.01), "air": s.air,
				"timing": snappedf(s.timing, 0.001), "size": snappedf(s.size, 0.001)})
	var e := {"type": "jump_ball", "who": -1 if tipped else winner.id, "team": -1 if tipped else winner.team,
			"tipped": tipped, "by": ball.thrower.id, "to": ball.pass_target.id if ball.pass_target != null else -1,
			"won": "" if tipped else ("att" if winner.team == att else "def"), "pos": ball.pos, "scores": scores}
	_count("jump_balls")
	if not tipped:
		_count("jump_balls_" + String(e.won))
		return {"winner": winner, "event": e}
	_count("jump_ball_tips")
	var flat := Vector3(ball.vel.x, 0, ball.vel.z)
	var way := flat.normalized() if flat.length() > 0.5 else Vector3(0, 0, attack_side(att))
	way = way.rotated(Vector3.UP, rng.randf_range(-JB_TURN, JB_TURN))
	ball.vel = way * JB_POP + Vector3.UP * JB_POP_UP
	ball.kind = "fumble"
	ball.pass_target = null
	for n in near:
		(n[0] as Athlete).grab_cd = maxf((n[0] as Athlete).grab_cd, JB_HOLD)
	_event(e)
	return {"tipped": true}


## A robot's bid for a jump ball (JB_SLACK above): {who, team, score, air (off the ground), timing (1 at the top of
## its jump, 0 from jb_window s either side of it: how long gravity takes to bring it to the top, or has since),
## size (its height over the medium's, as a share)}.
func jump_score(a: Athlete) -> Dictionary:
	var air := not a.grounded
	var timing := 0.0
	if air:
		timing = clampf(1.0 - absf(a.vel.y) / Athlete.GRAVITY / maxf(jb_window, 0.01), 0.0, 1.0)
	var size := a.size - 1.0   # (height is 1.9 m x size: the medium's is 1)
	return {"who": a.id, "team": a.team, "score": (JB_AIR if air else 0.0) + JB_TIME * timing + JB_SIZE * size,
			"air": air, "timing": timing, "size": size}


func _dist_to_body(a: Athlete, p: Vector3) -> float:
	var lo := a.pos + a.up * 0.3
	var hi := a.pos + a.up * (a.height() + 0.3)
	var seg := hi - lo
	var t := clampf((p - lo).dot(seg) / seg.length_squared(), 0.0, 1.0)
	return p.distance_to(lo + seg * t)


# --- the kickoff (after a score) ---
# The user (12 Dec): "i like the kickoff! ... let the player who scored launch the ball like a shot." With restart "kickoff",
# the restart after a goal is football's kickoff with the ball thrown, instead of kickoff()'s reset with the ball in
# hand (the tip-off still opens a match):
#   The line-up (_kick_lineup, after the goal pause and any replay; Phase.KICKOFF with Ball.kick "set", the clock
#   stopped): the team that scored kicks from its side of the kick line across centre court (z = 0), the robot that
#   scored on the centre spot with the ball (an own goal: a person of theirs, else the strongest arm), the rest along
#   the line. The team that let it in receives, deep in its own half (the end it defends, where the kick goes): one or
#   two returners deepest, the rest in front of them, none nearer the line than KICK_NEUTRAL. Everyone moves about
#   freely in their own area (_kick_hold stops them at its edge). The play calls pick each team's formation
#   (KICK_FORMS, kick_spots; Ball.kick_call0 / 1).
#   The kick: the kicker's throw, the very same as any (a person's crosshair and power; a bot's pass to a point,
#   kick_spot: deep into the receivers' half, now and then short), at the kicker's shot arm (arm_of). Not thrown within
#   kick_time, the game kicks deep for them.
#   In the air (Ball.kick "air"; play on, the clock running) until the first hand on it: the receivers can take it
#   anywhere; the kicking team only once it has gone kick_onside past the line (Ball.kick_far: football's onside
#   kick). It can't score: into a hole, off a rim or onto a deck it's a touchback, the receivers' ball at the top of
#   that paint (the nearest of them put there with it, a person first).
#   The return: a receiver's catch or pickup starts it (Ball.kick_ret) and it runs until the returner lets go of the
#   ball or loses it.
# Events: "kickoff" {team (kicking), kick: true, kicker} and "kick_lineup" {team, receivers, kicker, scorer (-1: an own
# goal), forms [orange's, teal's], time, onside}; "kick_call" {who, team, call, form, kicking}; "kick" {who, team,
# from, v, speed, power (0..1 of the arm), aim (where it was aimed to come down), past (m past the line), auto (the
# game kicked it), short}; "kick_touch" {who, team, how: catch (in the air) / pickup (off the floor) / onside (the
# kicking team's, past kick_onside) / touchback, onside, air, pos, secs (since the kick), past}; "return_end" {who,
# team, why: tackled (how: hit / strip / steal) / passed / shot / scored, gain (m up the floor from the catch), secs,
# from, to (z)}.

## The way the kick goes (the kicking team's attack side), +1 toward +z.
func kick_side() -> int:
	return attack_side(ball.kick_team) if ball.kick_team >= 0 else 1


## Team t's kickoff formation now (KICK_FORMS' values): its call, else wedge (receiving) or cover (kicking).
func kick_form(t: int) -> String:
	var f: String = ball.kick_call0 if t == 0 else ball.kick_call1
	if f != "":
		return f
	return "cover" if t == ball.kick_team else "wedge"


## Team t in the order kick_spots places them: the kicking team's kicker first (the robot with the ball), the
## receivers' returners first (people, then the smallest robots: the quickest), each then by id.
func kick_order(t: int) -> Array[Athlete]:
	var list: Array[Athlete] = []
	for a in athletes:
		if a.team == t:
			list.append(a)
	if t == ball.kick_team:
		list.sort_custom(func(x, y): return x.has_ball if x.has_ball != y.has_ball else x.id < y.id)
	else:
		list.sort_custom(func(x, y):
			if x.human != y.human:
				return x.human
			if absf(x.size - y.size) > 0.001:
				return x.size < y.size
			return x.id < y.id)
	return list


## Where n robots line up for a kickoff in formation `form` (KICK_FORMS), in kick_order's order; s: the way the kick
## goes (kick_side). Kicking: the kicker on the centre spot, the rest just behind the line, spread across it (cover) or
## bunched beside him (onside). Receiving, measured from the line toward the end they defend: the returner deep in the
## middle (deep: two side by side, everyone back), the rest in front of him in a wedge, or off to the side the return
## will go (left / right as they face up the floor, toward the line: their right is +s x).
static func kick_spots(form: String, n: int, s: int) -> Array[Vector3]:
	var flat := []   # Vector2(x as the receivers' right, distance past the line)
	match form:
		"cover":
			flat = [Vector2(0, 0), Vector2(-11, -1.5), Vector2(11, -1.5), Vector2(-19, -1.5), Vector2(19, -1.5)]
		"onside":
			flat = [Vector2(0, 0), Vector2(-2.5, -1.0), Vector2(2.5, -1.0), Vector2(-5, -1.0), Vector2(5, -1.0)]
		"left", "right":
			var k := -1.0 if form == "left" else 1.0
			flat = [Vector2(0, 29), Vector2(k * 6, 19), Vector2(k * 12, 21), Vector2(k * 17, 23), Vector2(-k * 5, 21)]
		"deep":
			flat = [Vector2(-6, 29), Vector2(6, 29), Vector2(0, 25), Vector2(-12, 27), Vector2(12, 27)]
		_:   # wedge
			flat = [Vector2(0, 29), Vector2(-4, 19), Vector2(4, 19), Vector2(-8, 21), Vector2(8, 21)]
	var out: Array[Vector3] = []
	for i in n:
		var f: Vector2 = flat[mini(i, flat.size() - 1)]
		out.append(Arena.ground_point(f.x * s, f.y * s))
	return out


## Where a's formation puts it while lined up (kick_spots for its team, kick_order's place).
func kick_spot_of(a: Athlete) -> Vector3:
	var order := kick_order(a.team)
	var spots := kick_spots(kick_form(a.team), order.size(), kick_side())
	return spots[maxi(order.find(a), 0)]


## Where a kick by team t is aimed to come down (KICK_CATCH_Y up): deep into the receivers' half (KICK_DEEP past the
## line, across the middle), or short (KICK_SHORT past `onside`, nearer the middle): an onside try.
static func kick_spot(t: int, short: bool, r: RandomNumberGenerator, onside: float = KICK_ONSIDE) -> Vector3:
	var s := attack_side(t)
	var along := r.randf_range(onside + KICK_SHORT.x, onside + KICK_SHORT.y) if short \
			else r.randf_range(KICK_DEEP.x, KICK_DEEP.y)
	var x := r.randf_range(-6.0, 6.0) if short else r.randf_range(-9.0, 9.0)
	return Vector3(x, KICK_CATCH_Y, s * along)


## Who kicks for team t: the robot that scored (the last to let go of the ball, unless it's an own goal), else a
## person of theirs, else the strongest arm.
func _kicker_of(t: int) -> Athlete:
	if ball.thrower != null and ball.thrower.team == t:
		return ball.thrower
	var best: Athlete = null
	for a in athletes:
		if a.team == t and (best == null or (a.human and not best.human) or (a.human == best.human and a.arm > best.arm)):
			best = a
	return best


## After the goal pause: both teams line up for the kickoff (see "the kickoff").
func _kick_lineup() -> void:
	var kt := 1 - restart_team
	var s := attack_side(kt)
	var kicker := _kicker_of(kt)
	var scorer := ball.thrower.id if ball.thrower != null and ball.thrower.team == kt else -1
	_kick_clear()
	ball.kick = "set"
	ball.kick_team = kt
	for a in athletes:
		a.has_ball = false
	kicker.has_ball = true
	var orders := [kick_order(0), kick_order(1)]
	for t in 2:
		var order: Array[Athlete] = orders[t]
		var spots := kick_spots(kick_form(t), order.size(), s)
		for i in order.size():
			# The kickers face the way they kick, the receivers face the kick coming.
			order[i].spawn(spots[i].x, spots[i].z, Vector3(0, 0, s if t == kt else -s))
	kicker.has_ball = true
	ball.holder = kicker
	_new_hand(kicker)
	ball.pos = kicker.hand()
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.flight = 0.0
	ball.rimmed = false
	ball.at_hole = false
	ball.tipoff = false
	phase = Phase.KICKOFF
	phase_t = kick_time
	_count("kick_lineups")
	_event({"type": "kickoff", "team": kt, "kick": true, "kicker": kicker.id})
	_event({"type": "kick_lineup", "team": kt, "receivers": 1 - kt, "kicker": kicker.id, "scorer": scorer,
			"forms": [kick_form(0), kick_form(1)], "time": kick_time, "onside": kick_onside})


## A play call while lined up: the caller's team's formation (KICK_FORMS). Bots and people alike.
func _kick_call(a: Athlete, call: String) -> void:
	if not (call in CALLS):
		return
	var kicking := a.team == ball.kick_team
	var form: String = KICK_FORMS["kick" if kicking else "recv"][call]
	if a.team == 0:
		ball.kick_call0 = form
	else:
		ball.kick_call1 = form
	_count("kick_calls")
	_event({"type": "kick_call", "who": a.id, "team": a.team, "call": call, "form": form, "kicking": kicking})


## The kickoff, every tick after the moves and contacts: lined up, the kicker's clock (the game kicks deep for them
## when it runs out), the kick once the kicker lets go, and everyone held in their area; in the air, whether it has
## gone far enough for the kicking team to take it; and the return.
func _kick_step(dt: float) -> void:
	if ball.kick == "set":
		ball.kick_t += dt
		phase_t = maxf(kick_time - ball.kick_t, 0.0)
		var auto := false
		if ball.holder != null and ball.kick_t >= kick_time - 0.0001:
			_kick_to(ball.holder, kick_spot(ball.kick_team, false, rng, kick_onside), KICK_HANG)
			auto = true
		if ball.holder == null:
			_kicked(auto)
		else:
			_kick_hold()
	elif ball.kick == "air":
		ball.kick_t += dt
		if not ball.kick_far and ball.pos.z * kick_side() >= kick_onside:
			ball.kick_far = true
	if not _ret.is_empty():
		_return_step()


## Lined up: everyone in their own area. The kicking team on its side of the line (the kicker may stand on it), the
## receivers KICK_NEUTRAL back from it; anyone who runs at the edge stops there.
func _kick_hold() -> void:
	var s := kick_side()
	for a in athletes:
		var past := a.pos.z * s
		if a.team == ball.kick_team and past > 0.0:
			a.pos.z = 0.0
			if a.vel.z * s > 0.0:
				a.vel.z = 0.0
		elif a.team != ball.kick_team and past < KICK_NEUTRAL:
			a.pos.z = s * KICK_NEUTRAL
			if a.vel.z * s < 0.0:
				a.vel.z = 0.0


## A kick from a's hand to come down through `point` `t` s from now, as near as a's shot arm (arm_of) gets it
## (within_arm). No point or time given (a bot's pass with neither): a deep one.
func _kick_to(a: Athlete, point: Vector3, t: float) -> void:
	if t <= 0.0 or point == Vector3.ZERO:
		point = kick_spot(a.team, false, rng, kick_onside)
		t = KICK_HANG
	var from := a.throw_point()
	var w := inherited(a)
	var v := within_arm(from, point, _launch_in(point - from, t), arm_of(a), w)
	var face := Vector3(point.x - a.pos.x, 0, point.z - a.pos.z)
	if face.length() > 0.1:
		a.facing = face.normalized()
	_release(a, from, v, "kick")
	_kick_note = {"aim": point, "power": clampf((v - w).length() / arm_of(a), 0.0, 1.0)}


## The kicker let go: the kick is in the air and play is on.
func _kicked(auto: bool) -> void:
	var k := ball.thrower
	var note := _kick_note
	_kick_note = {}
	if note.is_empty() and k != null:
		for e in events:   # a person's kick: their throw, as its own event told it (the sound's); it isn't one in the
			if (e.type == "pass" or e.type == "shot") and int(e.get("who", -1)) == k.id:   # stats
				note = {"aim": e.get("point", Vector3.ZERO), "power": float(e.get("power", -1.0))}
				_count(e.type + "es" if e.type == "pass" else "shots", -1.0)
				if e.type == "shot":
					_count("shot_dist", -float(e.get("dist", 0.0)))
	ball.kick = "air"
	ball.kick_t = 0.0
	ball.kick_far = false
	ball.kind = "kick"
	ball.pass_target = null
	ball.shot_team = -1
	ball.at_hole = false
	phase = Phase.PLAY
	phase_t = 0.0
	_count("kicks")
	var aim: Vector3 = note.get("aim", Vector3.ZERO)
	var past := aim.z * kick_side()
	_event({"type": "kick", "who": k.id if k != null else -1, "team": ball.kick_team, "from": ball.pos, "v": ball.vel,
			"speed": ball.vel.length(), "power": note.get("power", -1.0), "aim": aim, "past": past, "auto": auto,
			"short": past < kick_onside + KICK_SHORT.y + 1.0})
	_event({"type": "play"})


## A kick in the air that would score or come to rest at a hole: into it (side != 0), off a rim, or down on a deck.
## That's a touchback (true).
func _kick_dead(side: int) -> bool:
	var p := ball.pos
	var deck := Arena.mound_r(p.x, p.z) <= Arena.DECK_R + Ball.RADIUS and p.y <= Arena.HOLE_Y + Ball.RADIUS + 0.25
	if side == 0 and not ball.rimmed and not deck:
		return false
	_touchback(side)
	return true


## A touchback: the receivers' ball at the top of the paint at the end it died (Arena.HOLE_Q - PAINT_R out on the
## centre line), in the hands of the nearest of them (a person first, one on its feet first), put there.
func _touchback(side: int) -> void:
	var end := Arena.side_of(ball.pos.z)
	var rt := 1 - ball.kick_team
	var spot := Arena.ground_point(0.0, end * (Arena.HOLE_Q - PAINT_R))
	var r: Athlete = null
	var best := INF
	for a in athletes:
		if a.team != rt:
			continue
		var k := a.pos.distance_to(spot) + (0.0 if a.human else 1000.0) + (500.0 if a.is_down() else 0.0)
		if k < best:
			best = k
			r = a
	var secs := ball.kick_t
	ball.kick = ""
	r.place(spot.x, spot.z)
	r.facing = Vector3(0, 0, attack_side(rt))
	if r.is_down():
		r.state = Athlete.State.RUN
		r.timer = 0.0
	for o in athletes:
		o.has_ball = false
	ball.holder = r
	r.has_ball = true
	r.charge = -1.0
	_new_hand(r)
	ball.pos = r.hand()
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.flight = 0.0
	ball.rimmed = false
	ball.at_hole = false
	_count("touchbacks")
	_event({"type": "kick_touch", "how": "touchback", "who": r.id, "team": rt, "onside": false, "air": false,
			"pos": spot, "secs": secs, "past": spot.z * kick_side(), "in_hole": side != 0})


## The first hand on a kick: the kick is over. A receiver's starts the return.
func _kick_touched(a: Athlete) -> void:
	var onside := a.team == ball.kick_team
	var how := "onside" if onside else ("catch" if ball.kind == "kick" else "pickup")
	var secs := ball.kick_t
	ball.kick = ""
	_count({"catch": "kick_catches", "pickup": "kick_pickups", "onside": "onside_recoveries"}[how])
	_event({"type": "kick_touch", "how": how, "who": a.id, "team": a.team, "onside": onside, "air": not a.grounded,
			"pos": ball.pos, "secs": secs, "past": ball.pos.z * kick_side()})
	if not onside:
		ball.kick_ret = a.id
		_ret = {"who": a.id, "team": a.team, "from": a.pos.z, "t": time}


## The return, every tick: over once the returner lets go of the ball (a pass; a shot or a dunk once it's in or not)
## or loses it.
func _return_step() -> void:
	var r := athletes[int(_ret.who)]
	if _ret.has("shot"):
		if score[r.team] > int(_ret.score):
			_return_end("scored")
		elif ball.holder != null or ball.kind == "" or phase != Phase.PLAY:
			_return_end("shot")
		return
	if r.has_ball:
		return
	_ret["to"] = r.pos.z
	var threw := ball.holder == null and ball.thrower == r and ball.kind in ["pass", "shot", "dunk"]
	if threw and (ball.kind != "pass" or ball.at_hole):
		_ret["shot"] = true
		_ret["score"] = score[r.team]
		ball.kick_ret = -1
	elif threw:
		_return_end("passed")
	else:
		var how := ""
		for e in events:
			if (e.type == "hit" or e.type == "strip") and int(e.get("on", -1)) == r.id:
				how = e.type
			elif e.type == "steal" and int(e.get("on", -1)) == r.id:
				how = "steal"
		_return_end("tackled", how)


func _return_end(why: String, how: String = "") -> void:
	var r := athletes[int(_ret.who)]
	var to := float(_ret.get("to", r.pos.z))
	var gain := (to - float(_ret.from)) * attack_side(r.team)
	_count("returns")
	_count("return_gain", gain)
	var e := {"type": "return_end", "who": r.id, "team": r.team, "why": why, "gain": gain, "secs": time - float(_ret.t),
			"from": float(_ret.from), "to": to}
	if how != "":
		e["how"] = how
	_event(e)
	_ret = {}
	ball.kick_ret = -1


## No kickoff under way, and no ball in the chute (every restart: a tip-off, the old restart, practice's hand-back).
func _kick_clear() -> void:
	ball.kick = ""
	ball.kick_team = -1
	ball.kick_t = 0.0
	ball.kick_far = false
	ball.kick_ret = -1
	ball.kick_call0 = ""
	ball.kick_call1 = ""
	_ret = {}
	_kick_note = {}
	ball.chute = ""   # (every restart comes through here: no ball in the chute either; see "the inbound chute")
	ball.chute_t = 0.0


# --- the inbound chute (after a score) ---
# With restart "inbound" (the default) nobody is moved after a score: once the goal pause (and any replay) is over, play
# just goes on, as in basketball. A hatch opens in the floor at the end the team that let it in defends, chute_out m
# out from that hole on the centre line (the top of the paint; chute_spot), and the ball comes up out of it over
# chute_rise s to CHUTE_Y, chest high, and waits there (Ball.chute "rise", then "up").
#   It's the inbounding team's alone to take: a robot of theirs in reach picks it up (_try_grab), and nobody else can
#   touch it. Until then the defence is kept out of the hatch's ring (CHUTE_RING: it can't stand on the ball; one
#   inside is pushed back out at RING_PUSH), and the inbounding team's robots inside the ring can't be hit by anything
#   (shielded) or hit anyone (no melee, no SLAM): the ring is neutral ground. The clock waits while the ball is in the
#   chute (a basketball inbound's starts on the touch).
#   The safety valve: not picked up within chute_wait s of coming up, it drops where it is, a loose ball like any other.
#   Whoever picks it up is invincible for inv_time s (Athlete.inv_t): no tackle, shoulder, swipe, SLAM, truck, sack,
#   swat, lead block or pancake knocks it down or takes the ball (shielded); a lunge into it bounces off and a swipe
#   comes off it. Nor can it hit anyone (no melee, no SLAM, no truck or lead block of its own), so a heavy can't bully
#   through the press with it. The defence can stand as close as it likes (bodies still push) and hit the moment it's
#   over. With
#   inv_pass_ends (on to start) letting go of the ball ends it early: the protection is for the pick-up.
# Events: "kickoff" {team (inbounding), inbound: true, at} and "chute_open" {team, at, rise, wait, inv, near (flat m
# from the hatch to each inbounding robot, by id)} as the hatch opens, then "play"; "chute_up" {team, secs} when the
# ball is up and live; "inbound" {who, team, secs (since the hatch opened), pos, inv} as it's picked up (after its
# "pickup"); "chute_loose" {team, pos, secs} when nobody took it in time; "inv_end" {who, why: time / pass, held (s it
# lasted)}; "shielded" {by, on, move (tackle / shoulder / swipe / slam), ring (the ring's, not a pick-up's)}: a hit
# that came off.

## The hatch at the end `side` (+1 the +z end): chute_out m out from that hole's centre along the centre line, on the
## floor.
func chute_spot(side: int) -> Vector3:
	return Arena.ground_point(0.0, side * (Arena.HOLE_Q - chute_out))


## a is on the inbounding team, inside the open chute's ring (CHUTE_RING of the hatch, flat) while the ball's in it.
func in_chute_ring(a: Athlete) -> bool:
	return ball.chute != "" and a.team == ball.chute_team \
			and Vector2(a.pos.x - ball.chute_at.x, a.pos.z - ball.chute_at.z).length() < CHUTE_RING


## Nothing can hit b now: invincible after picking the ball up out of the chute, or inside its ring before that.
func shielded(b: Athlete) -> bool:
	return b.inv_t > 0.0 or in_chute_ring(b)


## After the goal pause: the hatch opens at the end the team that let it in defends, and the ball starts up.
func _chute_open() -> void:
	var t := restart_team
	var at := chute_spot(-attack_side(t))
	_kick_clear()
	ball.holder = null
	ball.pos = at + Vector3(0, -CHUTE_DEEP, 0)
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.flight = 0.0
	ball.rimmed = false
	ball.at_hole = false
	ball.tipoff = false
	ball.chute = "rise"
	ball.chute_team = t
	ball.chute_t = 0.0
	ball.chute_at = at
	phase = Phase.PLAY
	phase_t = 0.0
	var near := {}
	for a in athletes:
		if a.team == t:
			near[a.id] = snappedf(Vector2(a.pos.x - at.x, a.pos.z - at.z).length(), 0.01)
	_count("chutes")
	_event({"type": "kickoff", "team": t, "inbound": true, "at": at})
	_event({"type": "chute_open", "team": t, "at": at, "rise": chute_rise, "wait": chute_wait, "inv": inv_time,
			"near": near})
	_event({"type": "play"})


## The chute, every tick after the moves and contacts: the picker's invincibility running out; and while the ball is
## in the chute, the ring (the defence pushed out, the inbounding team in it marked: Athlete.in_ring), the ball coming
## up, and the safety valve.
func _chute_step(dt: float) -> void:
	for a in athletes:
		if a.inv_t > 0.0:
			a.inv_t = maxf(a.inv_t - dt, 0.0)
			if a.inv_t <= 0.0:
				_inv_end(a, "time")
		a.in_ring = in_chute_ring(a)
	if ball.chute == "":
		return
	ball.chute_t += dt
	var c := Vector2(ball.chute_at.x, ball.chute_at.z)
	for a in athletes:
		if a.team == ball.chute_team:
			continue
		var off := Vector2(a.pos.x, a.pos.z) - c
		var d := off.length()
		var want := CHUTE_RING + a.radius()
		if d >= want:
			continue
		var n := off / d if d > 0.01 else Vector2(0.0, float(attack_side(ball.chute_team)))
		a.nudge(Vector3(n.x, 0, n.y) * minf(want - d, RING_PUSH * dt))
		var inward := -(a.vel.x * n.x + a.vel.z * n.y)
		if inward > 0.0:
			a.vel.x += n.x * inward   # its run into the ring stops at the edge
			a.vel.z += n.y * inward
	if ball.chute == "rise" and ball.chute_t >= chute_rise - 0.0001:
		ball.chute = "up"
		_event({"type": "chute_up", "team": ball.chute_team, "secs": ball.chute_t})
	elif ball.chute == "up" and ball.chute_t >= chute_rise + chute_wait - 0.0001:
		_chute_loose()


## Where the ball is in the chute: coming up (easing to a stop at CHUTE_Y), then waiting there; live once it's up.
func _chute_ball(dt: float) -> void:
	var k := clampf(ball.chute_t / maxf(chute_rise, 0.01), 0.0, 1.0)
	var e := 1.0 - (1.0 - k) * (1.0 - k)
	var p := ball.chute_at + Vector3(0, lerpf(-CHUTE_DEEP, CHUTE_Y, e), 0)
	ball.vel = (p - ball.pos) / maxf(dt, 0.0001)
	ball.pos = p
	if ball.chute == "up" and phase == Phase.PLAY:
		_try_grab()


## Nobody took it in time: it drops where it is, a loose ball (and the clock goes again).
func _chute_loose() -> void:
	var secs := ball.chute_t
	ball.chute = ""
	ball.vel = Vector3.ZERO
	ball.flight = 0.0
	ball.kind = ""
	_count("chute_loose")
	_event({"type": "chute_loose", "team": ball.chute_team, "pos": ball.pos, "secs": secs})


## a picked it up out of the chute: invincible for inv_time s.
func _inbound(a: Athlete) -> void:
	var secs := ball.chute_t
	ball.chute = ""
	a.in_ring = false
	if inv_time > 0.0:
		a.inv_t = inv_time
		a.inv_max = inv_time
	_count("inbounds")
	_event({"type": "inbound", "who": a.id, "team": a.team, "secs": secs, "pos": a.pos, "inv": inv_time})


## a's invincibility is over: its time ran out, or it let go of the ball (inv_pass_ends).
func _inv_end(a: Athlete, why: String) -> void:
	var held := a.inv_max - a.inv_t
	a.inv_t = 0.0
	_count("inv_ends_" + why)
	_event({"type": "inv_end", "who": a.id, "why": why, "held": held})


## A hit by a came off b's shield (shielded): b untouched.
func _shielded(a: Athlete, b: Athlete, move: String) -> void:
	_count("shielded")
	_event({"type": "shielded", "by": a.id, "on": b.id, "move": move, "ring": b.inv_t <= 0.0})


## The restart's settings as {name: value} (RESTART_RULES): Net's START, the play log.
func restart_rules() -> Dictionary:
	var out := {}
	for k in RESTART_RULES:
		out[k] = get(k)
	return out


## Sets the restart's settings from {name: value} (RESTART_RULES; a missing one keeps its value; a restart that isn't
## one of RESTARTS is the default): Game, from the Developer page's settings or, online, the host's START.
func set_restart_rules(d: Dictionary) -> void:
	for k in RESTART_RULES:
		if not d.has(k):
			continue
		var v: Variant = d[k]
		var cur: Variant = get(k)
		if cur is bool:
			set(k, bool(v))
		elif cur is String:
			set(k, String(v) if String(v) in RESTARTS else RESTART)
		else:
			set(k, float(v))


# --- sandbox support (scripts/sandbox.gd) ---
# Practice mode runs an ordinary match on its own terms: Sandbox calls hold_clock every tick (no clock, no score
# limit), places robots with Athlete.spawn and hands the ball back with give_ball (no kickoff, no goal pause).

## Keeps the clock full, so it never runs out and there's no overtime.
func hold_clock() -> void:
	clock = LENGTH
	overtime = false


## Puts the ball in a's hands where a stands and plays on at once. Emits {"type": "give", "who"}.
func give_ball(a: Athlete) -> void:
	for o in athletes:
		o.has_ball = false
	ball.holder = a
	a.has_ball = true
	a.charge = -1.0
	_new_hand(a)
	ball.pos = a.hand()
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.flight = 0.0
	ball.rimmed = false
	ball.at_hole = false
	ball.tipoff = false
	_kick_clear()
	phase = Phase.PLAY
	phase_t = 0.0
	_event({"type": "give", "who": a.id})

class_name RulesText
extends RefCounted
## Every word of the Rules screen (the front menu's RULES: Menus._build_rules), in one place. Change the wording here
## and the screen follows. Each page is one screen, read from the couch: a gold lead line, then short lines.
##
## A line starting with spaces goes on from the one before it (indented, no bullet).
## In the text: {heavy} {medium} {light} are the robots' names from UiText.ROBOTS ({heavies} ... the plurals), so a
## rename there reaches the rules too; {length} {throw} {dunk} {paint} {kick_time} {onside} {neutral} {inv} {wait}
## {chute_out} come from Match's constants (the restart's: their defaults). say() fills them.
## Robot facts are from scripts/sim/athlete.gd (ROLES) and match.gd; the abilities' cooldowns are read from ROLES.

## The pages, in order. title: the page's heading; tab: its name on the tab row (the title if none); lead: the one
## line to remember; lines: the rest. kind "robots" adds a column per robot (ROBOTS below), "plays" the play calls
## (PLAYS below), "defences" the defensive calls (DEFENCES below), all between the lead and the lines.
const PAGES := [
	{"title": "THE MATCH", "tab": "MATCH",
		"lead": "3 v 3 for {length}. Get the ball in their hole: a throw scores {throw}, a dunk {dunk}.",
		"lines": [
			"Each team's hole sits on top of a mound near its end. Attack theirs, guard yours.",
			"Tip-off: the ball hangs under the ceiling, over a gold ring on the floor. 3, 2, 1: it drops, everyone runs.",
			"Jump as it passes halfway down and you meet it at the top of your jump.",
			"After a score the ball comes up out of the floor for the team that let it in (THE INBOUND).",
			"Own goal: a ball that drops in your own hole scores {throw} for them, whoever threw it.",
			"Goaltending: nobody can touch a throw on its way down into the hole.",
			"At 0:00 the match ends at once: a ball still in the air doesn't count.",
			"Tied at 0:00? Overtime: the clock stops and the next score wins.",
			"Every score is replayed. A, Space, Enter or a click skips it (Settings turns replays off).",
		]},
	{"title": "THE INBOUND", "tab": "INBOUND",
		"lead": "After a score nobody moves: the ball comes up out of the floor for the team that let it in.",
		"lines": [
			"A hatch opens in the floor {chute_out} m out from that team's hole, at the top of its paint.",
			"The ball rises out of it and waits there, chest high. Only the team that let it in can take it.",
			"The other team can't step inside the glowing ring round the hatch. Inside it nobody can hit or be hit.",
			"Whoever picks it up is INVINCIBLE for {inv} s (the shield): no hit, steal, SLAM or sack lands on them,",
			"   and they can't hit anyone either. Passing or shooting ends it early.",
			"Press them: stand close, cut off the run and the passes, and hit the moment the shield is gone.",
			"Nobody takes it in {wait} s? It drops: a loose ball, anyone's. The clock waits while it's in the hatch.",
			"Settings > Developer, RESTART: the old restarts instead (the KICKOFF, or CLASSIC: ball in hand).",
		]},
	{"title": "THE KICKOFF", "tab": "KICKOFF",
		"lead": "A try-out restart: the scorers kick off, the robot that scored throws it deep.",
		"lines": [
			"Both teams line up. The kickers stand behind the kick line across the middle, the scorer on the spot.",
			"The receivers wait deep in their own half, {neutral} m back from the line. Nobody crosses before the kick.",
			"The kick is a throw: crosshair, hold for power. Not kicked in {kick_time} s? The game kicks it deep.",
			"The receivers can take it anywhere. The kickers only once it's {onside} m past the line: an onside kick.",
			"A kick never scores. Into the hole or onto the deck: a touchback, their ball at the top of the paint.",
			"Catch it and run it back behind your wall. Kickers: run down your lanes and bring the returner down.",
			"Lined up, the d-pad (1 to 4) picks your formation. Receiving: Up WEDGE, Left / Right a WALL that side,",
			"   Down ALL DEEP. Kicking: Up ONSIDE, bunched for a short kick; anything else COVER.",
			"Pick it in Settings > Developer, RESTART (Kickoff). The host's choice counts online.",
		]},
	{"title": "THE BALL", "tab": "BALL",
		"lead": "One throw button (Q or LT). The crosshair is exact: no aim help.",
		"lines": [
			"Loose ball: run into it to pick it up. Anyone can catch a throw, either team.",
			"Crosshair on a teammate, the floor or into the hole: the ball goes exactly there.",
			"Crosshair on open air: hold throw for power, let go. Aim above the hole for range.",
			"The power meter fills, then empties. Let go any time; on the way down it throws softer.",
			"Hold it all the way to the bottom: a fake. No throw, and you keep the ball.",
			"Your run counts: run at the target to throw further, jump to add lift.",
			"Dunk: sprint up the mound and off the lip, and press throw while your flight carries you to the hole",
			"   (a JET counts once fired). It locks in: you windmill it and slam it by yourself. Too far: a jump shot.",
			"Walk up the mound and you slide back. Nobody stands on top: the light over the hole pushes you off.",
			"No ball? Press throw to call for it: a bot teammate passes if the lane is open.",
			"Try-out (Settings > Developer): pressed off the hoop, the pass goes the way the left stick points.",
		]},
	{"title": "CONTACT",
		"lead": "Melee (E, or X / RB) is your robot's own move. A hit's force is speed and angle.",
		"lines": [
			"Sprint square into their side, or head on: full force. A glancing hit or a chase from behind: little.",
			"Hard enough: the robot blows apart and drops the ball. It flies back together a second later.",
			"Not hard enough: a bump. Knocked aside, still up with the ball. Winding up a throw? See FOOTBALL.",
			"A {heavy} hits hardest, a {light} goes down easiest, anyone in the air is easier to flatten.",
			"A hard hit or a {medium}'s shoulder on the ball's side knocks it loose. A {light}'s swipe takes it.",
			"It rides in the hand on the side you cut toward: keep your body between it and the defender.",
			"In bits you're out of play, and nobody can hit you again until just after you're back up.",
			"Lost the ball to a steal or a strip? No melee for a moment: no snatching it straight back.",
			"A dunk can be stopped: hit the dunker, get at the ball from its side, or swat it (THE PAINT).",
			"Try-out (Settings > Developer): melee goes the way the left stick points, and reaching the ball is enough.",
		]},
	{"title": "FOOTBALL RULES", "tab": "FOOTBALL",
		"lead": "Three rules from football. Each one can be switched off in Settings > Developer.",
		"lines": [
			"SACK: hit a robot while it's winding up a throw (or windmilling a dunk) and the ball pops loose.",
			"   Any melee does it, and the {heavy}'s ground pound. The robot stays down longer, too.",
			"   Not a {heavy} in its paint: it keeps its protection there.",
			"BLOCK: your team has the ball and you don't? Melee is a block: a short lunge.",
			"   The defender it touches is tied up with you for about a second: he can't move freely or use melee.",
			"   You slide the way the stronger robot pushes. A smaller blocker holds for less.",
			"PANCAKE: a much bigger robot blocking at speed flattens him instead (a {heavy} on a {light}).",
			"PICK-SIX: pick off a pass and get a second of extra speed to run it back.",
			"Online, the host's settings for these are everyone's.",
		]},
	{"title": "THE ROBOTS", "tab": "ROBOTS", "kind": "robots",
		"lead": "Melee and ability do something different on each. Any robot can be picked.",
		"lines": []},
	{"title": "THE PAINT", "tab": "PAINT",
		"lead": "The ring on the floor round each hole is the paint, {paint} m out. It's {heavy} country.",
		"lines": [
			"In either paint, a {heavy} on its feet can't be knocked down, stripped or robbed.",
			"It leans into hits: it keeps the ball, and any throw it's winding up.",
			"It flattens any carrier or dunker it hits, however softly. The ball pops up its way.",
			"Its long arms reach 1.5x as far for the other team's passes and shots.",
			"It swats dunks at its own hole: a {light}'s whenever in reach, bigger ones only if it jumps for them.",
			"To reach a dunker, stand about 4 m out from the hole on the dunker's side. The far side is too far.",
			"Bots' shots near it go wider: it contests from further out, and harder.",
			"The faint outer ring: a {medium} can take off from inside it, JET in the air and still dunk.",
		]},
	{"title": "SIZE",
		"lead": "Out of the paint too, size decides the close calls.",
		"lines": [
			"How each carries the ball shows how hard it is to rob:",
			"   a {heavy} tucks it high and tight, both hands over it in a truck;",
			"   a {medium} carries it the same way, looser and further out; a {light} palms it out at the hip.",
			"A {light}'s swipe at a bigger carrier needs the ball held out toward it. A {medium} tucks it best.",
			"A {heavy} with the ball holds on through a {medium}'s shoulder, unless it's held on that side.",
			"A {medium} jumping at a {light}'s dunk swats it. Bigger dunks: only a {heavy} in its paint.",
			"A defender close by makes a bot's shot go wider, the taller the wider. Yours go where you aim.",
			"Weight is momentum: a {heavy} slides about 5 m to a stop and swings wide; a {light} cuts nearly square.",
		]},
	{"title": "CALLING PLAYS", "tab": "PLAYS", "kind": "plays",
		"lead": "In a match, call a play and a teammate runs it: the d-pad on a gamepad, 1 to 4 on the keyboard.",
		"lines": [
			"Bots run their own plays too: pick and roll, alley-oop, drive and kick, the go route.",
		]},
	{"title": "DEFENCE", "kind": "defences",
		"lead": "No ball? The same keys call a defence, and your bot teammates play it.",
		"lines": [
			"It holds until your team gets the ball or play restarts. Press another to switch.",
			"JUMP BALL: a pass coming down among both teams, someone jumping, goes to the best jump.",
			"   Being up counts, meeting it at the top of your jump counts most, then size. Too close: it's tipped loose.",
			"Settings > Developer turns either off. Online, jump balls are the host's.",
		]},
	{"title": "TEAMS",
		"lead": "Bots play every robot nobody plays.",
		"lines": [
			"On the couch, the keyboard + mouse and every gamepad play one robot each. The screen splits.",
			"Online, friends join from their own PCs, each with their own couch.",
			"Each person can pick any robot.",
			"Bots fill in so every team has a {heavy}, unless three people make up the team and pick otherwise.",
			"Bot skill (Easy, Normal or Hard) is on the join screen and in Settings.",
			"Bots play positions: the biggest robot is the centre, the next the wing, the smallest the guard.",
			"After the other team scores, the bots leave the ball in the hatch to a person on your team who's nearest.",
		]},
]

## The play calls (page CALLING PLAYS): [d-pad direction, keyboard key, name, what happens]. One place, so the keys
## are easy to change.
const PLAYS := [
	["Up", "1", "LOB", "A teammate cuts to the rim for an alley-oop."],
	["Left", "2", "SCREEN", "Pick and roll: a teammate frees you from your man, then rolls to the rim."],
	["Right", "3", "SPREAD", "Teammates spread out for a kick-out pass."],
	["Down", "4", "GO LONG", "A teammate runs deep."],
]

## The defensive calls (page DEFENCE): the same keys without the ball (Match.DEF_CALLS), the same columns.
const DEFENCES := [
	["Up", "1", "BLITZ", "Both teammates rush the carrier, the {heavy} too."],
	["Left", "2", "MAN", "Each teammate marks one of theirs, tight and goal-side."],
	["Right", "3", "ZONE", "Teammates sit in the passing lanes and jump the pass."],
	["Down", "4", "SPY", "One shadows their slasher (their {medium}); the other guards the paint."],
]

## The robots page, a column each: role, what it's like, and the melee button without and with the ball. The
## ability's name is UiText.ROBOTS' and its cooldown Athlete.ROLES'.
const ROBOTS := {
	"crusher": {
		"role": "the centre",
		"is": "Slowest. Hits hardest, hardest to knock down. Owns the paint.",
		"melee": ["TACKLE", "Hits everyone within 2.6 m at once."],
		"ball": ["TRUCK", "A 5 m charge, head down: can't be stripped."],
		"ability": "Ground pound: blows apart robots right by it.",
	},
	"dasher": {
		"role": "the slasher",
		"is": "Jumps highest, throws furthest.",
		"melee": ["SHOULDER", "A hard bump. On the ball's side, aimed at it: the ball comes loose."],
		"ball": ["DASH", "A burst past sprint speed. Nobody can steal the ball in it."],
		"ability": "Thrust in mid-air, once per jump: the long dunk.",
	},
	"hopper": {
		"role": "the point guard",
		"is": "Fastest, sprints longest, quickest release. Easy to knock down.",
		"melee": ["STEAL", "A swipe: reach the ball on its side and it's yours."],
		"ball": ["SPIN", "Plants and cuts away from the ball, up to 135 degrees, out faster. It swaps hands."],
		"ability": "1.6 s of rocket speed.",
	},
}


## The text with its {words} filled in.
static func say(s: String) -> String:
	return s.format(words())


static func words() -> Dictionary:
	var w := {"throw": str(Match.POINTS_THROW), "dunk": str(Match.POINTS_DUNK), "paint": str(roundi(Match.PAINT_R)),
			"kick_time": str(roundi(Match.KICK_TIME)), "onside": str(roundi(Match.KICK_ONSIDE)),
			"neutral": str(roundi(Match.KICK_NEUTRAL)), "inv": ("%d" % roundi(Match.INV_TIME)) if is_equal_approx(Match.INV_TIME,
			roundf(Match.INV_TIME)) else ("%.1f" % Match.INV_TIME), "wait": str(roundi(Match.CHUTE_WAIT)),
			"chute_out": str(roundi(Match.CHUTE_OUT))}
	var mins := Match.LENGTH / 60.0
	w["length"] = ("%d minutes" % roundi(mins)) if is_equal_approx(mins, roundf(mins)) \
			else ("%d seconds" % roundi(Match.LENGTH))
	for pair in [["heavy", "crusher"], ["medium", "dasher"], ["light", "hopper"]]:
		var name := String(UiText.robot(pair[1]).name).capitalize()
		w[pair[0]] = name
		w[pair[0].trim_suffix("y") + ("ies" if pair[0].ends_with("y") else "s")] = name + "s"
	return w


## Seconds between uses of a robot's ability (Athlete.ROLES).
static func cooldown(role: String) -> int:
	return roundi(float(Athlete.ROLES[role].cooldown))


## A page's name on the tab row.
static func tab(i: int) -> String:
	return String(PAGES[i].get("tab", PAGES[i].title))

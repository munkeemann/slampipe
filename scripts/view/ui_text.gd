class_name UiText
extends RefCounted
## Every word the menus and cards show about robots and controls, in one place. Change the wording here and the
## practice cards, the join screen, the controls card and the How to play page all follow.

## Per class. `line`: one line for the join screen and How to play. `good`: three short lines for the practice
## cards. `ability` / `ability_text`: its special. `melee` / `melee_ball`: what the MELEE button does without the
## ball and with it (the practice cards show "<melee> With the ball: <melee_ball>").
const ROBOTS := {
	"crusher": {
		"name": "SENTINEL", "weight": "Heavy",
		"line": "The centre: owns the paint round both holes.",
		"good": ["Unmovable near a hole", "Swats dunks, hits hardest", "Slow to start and stop"],
		"ability": "SLAM", "ability_text": "Ground pound: blows apart robots close by.",
		"melee": "Tackle everyone round him.", "melee_ball": "Truck.",
	},
	"dasher": {
		"name": "VECTOR", "weight": "Medium",
		"line": "The slasher: jumps highest, dunks, shoots from far out.",
		"good": ["Jumps highest", "Longest throw", "Too fast for bigs, too big for guards"],
		"ability": "JET", "ability_text": "Thrust in mid-air, once per jump.",
		"melee": "Shoulder: knocks the ball loose.", "melee_ball": "Dash.",
	},
	"hopper": {
		"name": "RELAY", "weight": "Light",
		"line": "The point guard: fastest, quick hands and passes.",
		"good": ["Fastest", "Quick release and passes", "Easy to knock down"],
		"ability": "BOOST", "ability_text": "A burst of rocket speed.",
		"melee": "Steal the ball.", "melee_ball": "Spin away from the ball hand: a sharp cut.",
	},
}
const ROLE_ORDER := ["crusher", "dasher", "hopper"]

## The controls card: groups of [what, keyboard + mouse keys, gamepad buttons, note]. Several keys: "A|B" (either).
## A row without keys is a plain line under the row before it (what the same button does where). "Try-outs" is
## Settings > Developer's directional passing and tackles (off to start).
const CONTROLS := [
	{"title": "MOVE", "rows": [
		["Move", "W A S D", "L stick", ""],
		["Aim", "Mouse", "R stick", ""],
		["Jump", "Space", "A", ""],
		["Sprint", "Shift", "RT|L3", ""],
		["Try-outs", "", "", "L stick aims passes, melee"],
	]},
	{"title": "BALL", "rows": [
		["Throw", "Q", "LT", "Hold for power, let go."],
		["Pass", "", "", "aim at a teammate"],
		["Shot", "", "", "aim at the hole: 2"],
		["Dunk", "", "", "in the air by the hole: 3"],
		["Call", "", "", "throw without the ball"],
	]},
	{"title": "MELEE", "rows": [
		["Melee", "E", "X|RB", "Your robot's own move."],
	]},
	{"title": "ABILITY", "rows": [
		["Ability", "F", "LB|Y", "Your robot's special move."],
	]},
]
const CONTROLS_FOOT := [["Pause", "Esc", "Start"], ["This card", "F1", ""], ["Full screen", "F11", ""]]   # its GAME column
## ... and under it the set plays: [what, keyboard, gamepad, note (which number / d-pad way is which; without the
## ball the same keys call a defence, Match.DEF_CALLS), the note on the card over play (short: it mustn't grow taller
## and reach the crosshair)].
const CONTROLS_PLAYS := ["Plays", "1-4", "D-pad",
		"1 Up: Lob     2 Left: Screen\n3 Right: Spread   4 Down: Go long\nNo ball, a defence: Blitz, Man, Zone, Spy",
		"Lob, Screen, Spread, Go long\nNo ball: Blitz, Man, Zone, Spy"]

## A set play called on offence (Match.CALLS): the word on the caller's team's screens.
const CALL_WORDS := {"lob": "LOB", "screen": "SCREEN", "spread": "SPREAD", "long": "GO LONG"}
## A defence called with the same keys without the ball (Match.DEF_CALLS' values): shown after "DEF".
const DEF_WORDS := {"blitz": "BLITZ", "man": "MAN", "zone": "ZONE", "spy": "SPY"}
## ... and lined up for a kickoff, the formation it picks (Match.KICK_FORMS): receiving Up wedge, Left / Right the
## return wall that side, Down everyone deep; kicking Up onside, anything else cover.
const KICK_WORDS := {"wedge": "WEDGE", "left": "WALL LEFT", "right": "WALL RIGHT", "deep": "ALL DEEP",
		"onside": "ONSIDE", "cover": "COVER"}

## At most two, one line each (under the controls card).
const TIPS := [
	"Crosshair on a teammate or the hole: the ball goes exactly there.",
	"On open air: hold for power. It fills, then empties; let it run out to fake.",
]

## Practice's own keys: [what, keyboard, gamepad].
const PRACTICE_KEYS := [
	["Ball back", "R", "Back"],
	["Robot", "1|2|3", "D-pad left / right"],
	["Spot", "T", "D-pad up"],
	["Opponents", "B", "D-pad down"],
	["Guides", "G", "B"],
	["Drill", "V", ""],
	["Menu", "Esc", "Start"],
]
## The practice drills (scripts/drill.gd, Drill.PICKS' order): their names on practice setup and the pause menu, a line
## for each, and the key strip in each drill (a key "" isn't shown for that device).
const DRILL_NAMES := ["Free practice", "Alley-oop: you throw", "Alley-oop: you finish", "Block"]
const DRILL_TEXT := ["Throw, dunk and hit as you like.", "Lob it to a cutting Vector: he catches and dunks.",
		"Call LOB, cut, go up: catch the Relay's lob and dunk.", "Stop ten attacks on your hole."]
const DRILL_KEYS := {
	"oop": [["Call LOB", "1", "D-pad up"], ["Throw / dunk", "Q", "LT"], ["Switch side", "T", "R3"],
			["Rim defender", "B", "D-pad down"], ["Robot", "C", "D-pad left / right"], ["Rep again", "R", "Back"],
			["Drill", "V", ""], ["Menu", "Esc", "Start"]],
	"block": [["Tackle", "E", "X"], ["Jump", "Space", "A"], ["New round", "T", "R3"], ["Robot", "C", "D-pad left / right"],
			["Again", "R", "Back"], ["Drill", "V", ""], ["Menu", "Esc", "Start"]],
}

## The How to play page: [heading, lines].
const HOW_TO := [
	["Score", [
		"Drop the ball into the hole on the other team's mound.",
		"A throw from anywhere scores 2. A dunk scores 3.",
		"3 minutes. A tie goes to overtime: next score wins.",
	]],
	["Throw", [
		"One button throws. The crosshair decides what it is.",
		"On a teammate, the floor or the hole: it goes exactly there.",
		"On open air: hold for power. Aim above the hole for range.",
	]],
	["Power", [
		"The meter fills, then empties again. Let go any time.",
		"Held to the bottom, the throw is called off: a fake.",
		"A run-up throws further. A jump adds lift.",
	]],
	["Hit", [
		"Heavy: sprint a tackle into their side to blow them apart.",
		"Medium and light: come at the ball's side, aim at the ball.",
		"The ball rides on the side you run toward: shield it.",
	]],
	["Team", [
		"Carrying slows you down: pass to move the ball fast.",
		"Throw without the ball to call for it.",
		"1-4 or the d-pad: a play with the ball, a defence without.",
	]],
]

const FOE_NAMES := ["None", "Dummies", "Bots"]
const FOE_TEXT := ["Alone on the pitch.", "Three standing at midfield to hit.", "A real 3v3, no clock."]

## What the front menu says under the button in focus.
const MENU_TEXT := {
	"play": "Keyboard + mouse and every gamepad play one robot each. Bots fill the rest.",
	"practice": "Alone, no clock. Pick a robot and learn to throw, dunk and hit.",
	"watch": "Six bots play a match.",
	"host": "Host an online match: friends join from their own PCs, bots fill the rest.",
	"join": "Join a friend's online match: type the address they read out.",
	"howto": "The game in a minute.",
	"rules": "Every rule, page by page: the ball, hits, robots, the paint, plays.",
	"controls": "Every button, for keyboard and gamepad.",
	"settings": "Full screen, sensitivity, field of view, volume, and the Developer try-outs.",
	"quit": "Close the game.",
}


static func robot(role: String) -> Dictionary:
	return ROBOTS.get(role, ROBOTS.dasher)

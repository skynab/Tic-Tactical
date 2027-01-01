extends RefCounted
class_name GamePresets

# The ready-made games in the New Game dialog's Preset dropdown. Picking one
# fills in the dialog's controls (see NewGameDialog._on_preset_selected), and the player
# can change anything from there. The opponent is never touched.
#
# Each entry:
#   name, text      — what the dropdown and the line under it say
#   rows, cols, k   — the board, and how many in a row make a line
#   arrows          — arrow uses each
#   arrows_end_turn — (optional, default true)
#   stars           — where ★ cells go: "off", "corners" or "random"
#   target          — points needed to win, or 0 for "first win condition"
#   shapes          — the win conditions that count: kind -> points
#   notakto         — (optional) play Notakto on this many 3x3 boards, side by
#                     side with a gap between (see GameLogic)
#   tiles           — (optional) special tiles to scatter: kind -> how many
#   powers          — (optional) bonus powers for both sides: item id -> how
#                     many each, relic id -> 1
const LIST := [
	{
		"name": "Classic",
		"text": "Three in a row on a 3x3 board, with arrows to shake it up.",
		"rows": 3, "cols": 3, "k": 3,
		"arrows": 3, "stars": "corners", "target": 0,
		"shapes": {"line": 3},
	},
	{
		"name": "Classic 4x4",
		"text": "Four in a row, a 2x2 square or a diamond: the first one made wins.",
		"rows": 4, "cols": 4, "k": 4,
		"arrows": 3, "stars": "corners", "target": 0,
		"shapes": {"line": 3, "square": 2, "diamond": 2},
	},
	{
		"name": "Cornered",
		"text": "All four corners pay as much as a line. Bolts pin whatever lands on them, so arrows won't always save you.",
		"rows": 4, "cols": 4, "k": 4,
		"arrows": 2, "stars": "off", "target": 6,
		"shapes": {"line": 4, "corners": 4, "l_shape": 2},
		"tiles": {"bolt": 3},
	},
	{
		"name": "Ice Rink",
		"text": "Plenty of arrows and a slippery floor. Pieces slide until something stops them.",
		"rows": 5, "cols": 5, "k": 4,
		"arrows": 6, "stars": "random", "target": 8,
		"shapes": {"line": 4, "square": 2, "diamond": 2},
		"tiles": {"ice": 7, "wall": 2},
	},
	{
		"name": "Gold Rush",
		"text": "Every shape through a gold tile pays extra. Fight over the rich ground.",
		"rows": 5, "cols": 5, "k": 4,
		"arrows": 3, "stars": "corners", "target": 12,
		"shapes": {"line": 4, "square": 2, "l_shape": 2, "t_shape": 2},
		"tiles": {"gold": 6},
	},
	{
		"name": "Minefield",
		"text": "Watch your step: each trap you place on gives your opponent a point.",
		"rows": 6, "cols": 6, "k": 4,
		"arrows": 3, "stars": "random", "target": 10,
		"shapes": {"line": 4, "square": 2, "diamond": 2},
		"tiles": {"trap": 9, "bolt": 3},
	},
	{
		"name": "Wildfire",
		"text": "Nothing lasts on a fire tile: a piece left there burns up after 4 turns. Score with it, or slide it clear.",
		"rows": 5, "cols": 5, "k": 4,
		"arrows": 4, "stars": "random", "target": 10,
		"shapes": {"line": 4, "square": 2, "l_shape": 2},
		"tiles": {"fire": 8},
	},
	{
		"name": "Swiss Cheese",
		"text": "A board full of holes. Shove your opponent's pieces into them.",
		"rows": 6, "cols": 6, "k": 4,
		"arrows": 5, "stars": "off", "target": 8,
		"shapes": {"line": 4, "square": 2, "l_shape": 2},
		"tiles": {"void": 4, "pit": 4},
	},
	{
		"name": "Shape Hunt",
		"text": "Lines don't count. Build L's, T's, crosses, rings and knight's moves instead.",
		"rows": 5, "cols": 5, "k": 4,
		"arrows": 3, "stars": "corners", "target": 10,
		"shapes": {"l_shape": 2, "t_shape": 2, "x_cross": 3, "ring": 4, "knight": 3},
	},
	{
		"name": "Chaos",
		"text": "Nothing stays put. Pieces wrap round the edges, and everyone has a Swap, a Rotate and two Nudges.",
		"rows": 5, "cols": 5, "k": 4,
		"arrows": 5, "stars": "random", "target": 10,
		"shapes": {"line": 4, "square": 2, "diamond": 2},
		"powers": {"swap": 1, "rotate": 1, "nudge": 2, "wraparound": 1},
	},
	{
		"name": "Heist",
		"text": "Few arrows, but you can erase or take each other's marks, and bolt down your own.",
		"rows": 4, "cols": 4, "k": 4,
		"arrows": 1, "stars": "off", "target": 7,
		"shapes": {"line": 4, "square": 2, "l_shape": 2},
		"powers": {"eraser": 1, "convert": 1, "pin": 1, "anchor": 1},
	},
	{
		"name": "Five in a Row",
		"text": "Gomoku: a big open board, no arrows, and the first five in a row wins.",
		"rows": 12, "cols": 12, "k": 5,
		"arrows": 0, "stars": "off", "target": 0,
		"shapes": {"line": 3},
	},
	{
		"name": "Notakto",
		"text": "Everyone plays X, and whoever makes three in a row loses.",
		"rows": 3, "cols": 3, "k": 3,
		"arrows": 0, "stars": "off", "target": 0, "notakto": 1,
		"shapes": {"line": 3},
	},
	{
		"name": "Notakto x3",
		"text": "Everyone plays X on three boards. Three in a row kills a board; whoever kills the last one loses.",
		"rows": 3, "cols": 11, "k": 3,
		"arrows": 0, "stars": "off", "target": 0, "notakto": 3,
		"shapes": {"line": 3},
	},
]

# "Ice Rink · 5x5", for the dropdown: the name and the board's size (each
# board's, in Notakto).
static func title(preset: Dictionary) -> String:
	var size := "3x3" if preset.has("notakto") else "%dx%d" % [preset["cols"], preset["rows"]]
	return "%s · %s" % [Lang.t(String(preset["name"]).trim_suffix(" " + size)), size]

class_name Puzzles
extends RefCounted

# The puzzles: positions where you're X, O never moves, and you have a few
# moves to score so many points. Each asks for the most that can be scored, and
# can't be done without an arrow or in fewer moves. PuzzleMode plays them. A name is also what the profile
# remembers a solved one by, so don't reuse one. tests/find_puzzles.gd finds more,
# and DailyPuzzles has the ones for the daily puzzle.
#
# Each entry:
#   name, k    — what it's called, and how many in a row make a line
#   shapes     — what scores: kind -> points
#   board      — the position, a string per row
#   ground     — (optional) its tiles, by GROUND
#   arrows     — how many of the moves can be arrows
#   moves,goal — how many you get, and the points to score
#   solution   — one way to do it: a cell to place on, or an arrow
const GROUND := {"i": "ice", "g": "gold", "#": "wall", "o": "pit", "b": "bolt", " ": "void"}

const LIST := [
	{
		"name": "Nudge", "k": 3, "shapes": {"line": 3, "corners": 2},
		"board": [".XO", ".OX", "..."],
		"arrows": 1, "moves": 2, "goal": 3,
		"solution": ["down", 0],
	},
	{
		"name": "Fall In", "k": 3, "shapes": {"line": 3},
		"board": ["O.X", "XO.", ".XO"],
		"arrows": 1, "moves": 2, "goal": 3,
		"solution": ["up", 8],
	},
	{
		"name": "The Long Way Round", "k": 3, "shapes": {"line": 3, "corners": 2},
		"board": ["XX.", "XO.", "OXO"],
		"arrows": 1, "moves": 2, "goal": 6,
		"solution": ["right", 0],
	},
	{
		"name": "Make Room", "k": 3, "shapes": {"line": 3},
		"board": ["XX.", "XOX", "O.O"],
		"arrows": 1, "moves": 2, "goal": 6,
		"solution": ["down", 0],
	},
	{
		"name": "Side Step", "k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2},
		"board": ["OXXX", ".O..", "..OO", ".O.X"],
		"arrows": 1, "moves": 2, "goal": 4,
		"solution": ["left", 3],
	},
	{
		"name": "Tight Squeeze", "k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2},
		"board": ["O..X", "..OX", "XXXO", ".O.."],
		"arrows": 1, "moves": 2, "goal": 4,
		"solution": ["right", 8],
	},
	{
		"name": "Hand in Glove", "k": 4, "shapes": {"square": 2, "l_shape": 2},
		"board": ["XOXO", ".OXO", "...X", ".XXO"],
		"arrows": 2, "moves": 3, "goal": 6,
		"solution": [10, "up", 5],
	},
	{
		"name": "Second Helping", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": ["X...", ".XXX", "O...", "O.O."],
		"arrows": 2, "moves": 3, "goal": 8,
		"solution": [2, "right", 2],
	},
	{
		"name": "Clear the Table", "k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2},
		"board": ["....", "..O.", "XX.X", "...O"],
		"arrows": 2, "moves": 3, "goal": 8,
		"solution": [10, "left", 11],
	},
	{
		"name": "Double Duty", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": ["X.O.", "....", "XX.O", ".XOX"],
		"arrows": 2, "moves": 3, "goal": 8,
		"solution": [5, "down", 8],
	},
	{
		"name": "Thin Ice", "k": 4, "shapes": {"square": 2, "l_shape": 2},
		"board": ["XOX.", "OXX.", "...X", "...."],
		"ground": ["..i.", "....", "..#.", "...i"],
		"arrows": 2, "moves": 3, "goal": 6,
		"solution": [7, "left", 2],
	},
	{
		"name": "Glide Path", "k": 4, "shapes": {"diamond": 2, "t_shape": 3},
		"board": ["O.X.", "XX.O", "X.X.", "..O."],
		"ground": ["....", "..i.", "..i.", ".ii."],
		"arrows": 1, "moves": 3, "goal": 7,
		"solution": [13, "right", 6],
	},
	{
		"name": "Black Ice", "k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2},
		"board": ["X.XX", "X.O.", "....", "...O"],
		"ground": [".i..", ".ii.", "...i", "...."],
		"arrows": 2, "moves": 3, "goal": 10,
		"solution": [1, "down", 5],
	},
	{
		"name": "Slip and Slide", "k": 4, "shapes": {"diamond": 2, "t_shape": 3},
		"board": ["O.O.", "X..X", "XO.O", "XXX."],
		"ground": ["....", "....", ".i#.", "i..."],
		"arrows": 2, "moves": 3, "goal": 4,
		"solution": ["right", "up", 6],
	},
	{
		"name": "Mind the Gap", "k": 4, "shapes": {"t_shape": 3, "l_shape": 2},
		"board": [".O..", "O..X", "OX.X", "...."],
		"ground": ["....", "....", "....", "o#.."],
		"arrows": 2, "moves": 3, "goal": 7,
		"solution": [10, "down", 10],
	},
	{
		"name": "Up Against It", "k": 4, "shapes": {"t_shape": 3, "l_shape": 2},
		"board": ["....", "XXO.", "....", "XOXO"],
		"ground": ["....", "b...", "....", ".b.."],
		"arrows": 1, "moves": 3, "goal": 7,
		"solution": [8, "up", 9],
	},
	{
		"name": "Hold Fast", "k": 4, "shapes": {"line": 4, "square": 2, "corners": 3},
		"board": ["....", ".O.X", ".XO.", "OXX."],
		"ground": ["....", "..g.", "b...", ".g.."],
		"arrows": 2, "moves": 3, "goal": 8,
		"solution": [8, "left", 3],
	},
	{
		"name": "Edge Case", "k": 4, "shapes": {"square": 2, "diamond": 2},
		"board": ["X.OX", "OX..", "X.O.", ".O.X"],
		"ground": [".o..", "..#.", "....", "...."],
		"arrows": 2, "moves": 3, "goal": 2,
		"solution": ["down", "right", 8],
	},
	{
		"name": "Rich Seam", "k": 4, "shapes": {"knight": 2, "l_shape": 2},
		"board": ["O....", "O....", "...XX", "X.XO.", "OX..."],
		"ground": ["..i.g", "...g.", ".....", "..i..", "i.i.."],
		"arrows": 2, "moves": 3, "goal": 9,
		"solution": ["up", 7, "right"],
	},
	{
		"name": "Scattered", "k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2},
		"board": [".X...", ".X...", ".XO..", "O.O..", ".X..X"],
		"ground": ["ii...", ".i..g", ".....", "gi...", "....."],
		"arrows": 1, "moves": 3, "goal": 13,
		"solution": [16, "left", 0],
	},
	{
		"name": "Leap of Faith", "k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2},
		"board": ["..O..", "....O", ".....", "O...X", "XXX.X"],
		"ground": ["..g..", "g....", ".....", ".....", "g...."],
		"arrows": 1, "moves": 3, "goal": 14,
		"solution": [23, "right", 20],
	},
	{
		"name": "Crossfire", "k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2},
		"board": ["O...", "X...", "XX..", "XO.."],
		"ground": ["....", ".b..", ".b..", "...."],
		"arrows": 2, "moves": 3, "goal": 6,
		"solution": [5, "up", 1],
	},
	{
		"name": "Knight Shift", "k": 4, "shapes": {"knight": 2, "square": 2},
		"board": [".XOX", "OO..", "XX.O", "...."],
		"ground": ["...g", ".g..", "....", "...."],
		"arrows": 2, "moves": 3, "goal": 6,
		"solution": [7, "up", 11],
	},
	{
		"name": "Left Turn", "k": 4, "shapes": {"diamond": 2, "t_shape": 3},
		"board": ["..XX", ".OX.", ".O.X", "O..O"],
		"ground": [".#..", "....", "....", "...."],
		"arrows": 1, "moves": 3, "goal": 8,
		"solution": [7, "left", 7],
	},
	{
		"name": "Trapdoor", "k": 4, "shapes": {"diamond": 2, "t_shape": 3},
		"board": ["XXXO", "....", "..OX", "OO.."],
		"ground": ["....", "..o.", "....", "...o"],
		"arrows": 2, "moves": 3, "goal": 6,
		"solution": [5, "down", 1],
	},
	{
		"name": "Saddle Up", "k": 4, "shapes": {"t_shape": 3, "l_shape": 2},
		"board": [".X..", "O.X.", ".X..", "OX.X"],
		"ground": ["....", "...g", "....", "...i"],
		"arrows": 1, "moves": 3, "goal": 9,
		"solution": [14, "right", 6],
	},
	{
		"name": "Bull's-Eye", "k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2},
		"board": ["X.XO", "OX.X", "XO..", "X..X"],
		"ground": [".#..", "....", "....", ".#.."],
		"arrows": 2, "moves": 3, "goal": 8,
		"solution": [10, "left", 12],
	},
	{
		"name": "Tilt", "k": 4, "shapes": {"line": 4, "l_shape": 2},
		"board": [".X.X", "..X.", "..OX", "O..X"],
		"ground": ["...i", "i...", "....", "...."],
		"arrows": 2, "moves": 3, "goal": 12,
		"solution": [7, "down", 3],
	},
	{
		"name": "Around the Corner", "k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2},
		"board": [".XXX", "..OX", "..XX", "..O."],
		"ground": ["....", ".ii.", ".i..", "...."],
		"arrows": 2, "moves": 3, "goal": 8,
		"solution": ["left", "down", 6],
	},
	{
		"name": "Long Jump", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": [".X.X.", "..X.X", "...OO", ".X...", "O..O."],
		"ground": [".....", "..bo.", ".....", ".....", "....."],
		"arrows": 1, "moves": 3, "goal": 8,
		"solution": [2, "left", 6],
	},
	{
		"name": "Wide Open", "k": 4, "shapes": {"line": 4, "square": 2, "corners": 3},
		"board": [".X.X.", ".....", "XXX.X", ".....", "OOXO."],
		"ground": [".....", ".i...", "i....", ".....", "i...."],
		"arrows": 2, "moves": 3, "goal": 16,
		"solution": [13, "up", 6],
	},
	{
		"name": "Four Beats", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": ["XXX.", ".O..", "..O.", ".X.X"],
		"ground": ["....", "....", "#...", "...b"],
		"arrows": 2, "moves": 4, "goal": 8,
		"solution": ["down", 1, "down", 6],
	},
	{
		"name": "Clockwork", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": ["OOX.", ".XX.", ".X..", ".O.."],
		"ground": ["....", "....", "...g", "...g"],
		"arrows": 2, "moves": 4, "goal": 13,
		"solution": ["down", 11, "right", 15],
	},
	{
		"name": "One More Time", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": ["XO..", ".O.X", "..XO", ".X.."],
		"ground": ["....", "....", ".o..", "...."],
		"arrows": 1, "moves": 4, "goal": 6,
		"solution": [14, 15, "up", 14],
	},
	{
		"name": "Chain Reaction", "k": 4, "shapes": {"line": 4, "square": 2, "corners": 3},
		"board": ["XX.O", "OOX.", "XX.X", "OX.."],
		"ground": ["....", "...b", ".b..", "...."],
		"arrows": 1, "moves": 4, "goal": 16,
		"solution": [7, 10, "right", 10],
	},
	{
		"name": "Grand Finale", "k": 4, "shapes": {"square": 2, "t_shape": 3},
		"board": ["....", "X.XX", ".X..", "XOO."],
		"ground": ["gi..", "....", "i...", "...."],
		"arrows": 2, "moves": 4, "goal": 14,
		"solution": ["up", 1, "left", 5],
	},
]

static func cols(puzzle: Dictionary) -> int:
	return String(puzzle["board"][0]).length()

static func board_of(puzzle: Dictionary) -> Array:
	return Array("".join(puzzle["board"]).split("")).map(func(c): return ".XO".find(c))

static func tiles_of(puzzle: Dictionary) -> Array:
	return Array("".join(puzzle.get("ground", [])).split("")).map(func(c): return GROUND.get(c, ""))

# Its shapes as GameLogic.build_patterns takes them.
static func config_of(puzzle: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for kind in puzzle["shapes"]:
		out[kind] = {"enabled": true, "points": int(puzzle["shapes"][kind])}
	return out

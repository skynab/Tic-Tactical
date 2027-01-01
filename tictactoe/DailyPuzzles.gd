class_name DailyPuzzles
extends RefCounted

# The daily puzzle: everyone gets the same one each day, by their own calendar.
# They come from LIST in order, and each time round it the boards are turned or
# mirrored another way, so it's 960 days before one comes up just as it was.
#
# Entries are as in Puzzles.LIST, without names. tests/find_puzzles.gd found
# them. Adding to LIST changes which day gets which.

# The ways to turn a board: whether to swap its rows and columns, then whether to
# flip it left to right, and top to bottom.
const TURNS := 8

# The puzzle for `date_key` ("YYYY-MM-DD"), with that as its "day".
static func for_day(date_key: String) -> Dictionary:
	var day := int(Time.get_unix_time_from_datetime_string(date_key + "T12:00:00")) / 86400
	var puzzle := turned(LIST[posmod(day, LIST.size())], posmod(day / LIST.size(), TURNS))
	puzzle["day"] = date_key
	return puzzle

# `puzzle` turned the `way`-th way, 0 being as it is. Boards here are square.
static func turned(puzzle: Dictionary, way: int) -> Dictionary:
	var out := puzzle.duplicate(true)
	out["name"] = "Daily puzzle"
	for part in ["board", "ground"]:
		if puzzle.has(part):
			var size: int = puzzle[part].size()
			var squares: Array = []
			squares.resize(size * size)
			for i in range(squares.size()):
				squares[_turn_cell(i, size, way)] = String(puzzle[part][i / size])[i % size]
			for r in range(size):
				out[part][r] = "".join(squares.slice(r * size, (r + 1) * size))
	out["solution"] = puzzle["solution"].map(func(move):
		return _turn_arrow(move, way) if move is String else _turn_cell(move, puzzle["board"].size(), way))
	return out

static func _turn_cell(cell: int, size: int, way: int) -> int:
	var at := Vector2i(cell % size, cell / size)
	if way & 4:
		at = Vector2i(at.y, at.x)
	if way & 1:
		at.x = size - 1 - at.x
	if way & 2:
		at.y = size - 1 - at.y
	return at.y * size + at.x

static func _turn_arrow(arrow: String, way: int) -> String:
	if way & 4:
		arrow = {"left": "up", "up": "left", "right": "down", "down": "right"}[arrow]
	if way & 1:
		arrow = {"left": "right", "right": "left"}.get(arrow, arrow)
	if way & 2:
		arrow = {"up": "down", "down": "up"}.get(arrow, arrow)
	return arrow

const LIST := [
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["XOX.", "XO..", "X...", "..OX"], "ground": ["i...", "..i.", "....", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [12, "down", 0]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["...X", "OOX.", "X..X", "...."], "ground": ["....", ".i..", "ii..", "...."], "arrows": 1, "moves": 3, "goal": 6, "solution": [10, 14, "right"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".X.O", "..X.", "OX..", "OXO."], "ground": ["....", "#..#", "....", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [5, "up", 6]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": [".X.X", "....", "XXXX", ".XOO"], "ground": ["....", "#..#", "....", "...."], "arrows": 1, "moves": 3, "goal": 11, "solution": [5, 6, "right"]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["O....", ".X...", ".OXX.", "X.O..", "..OX."], "ground": [".....", "ob...", ".....", ".....", "....."], "arrows": 2, "moves": 3, "goal": 6, "solution": [2, 7, "up"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".XX.", "XOXO", "O..X", "...O"], "ground": ["...o", "....", "....", ".b.."], "arrows": 1, "moves": 3, "goal": 5, "solution": ["down", 1, 2]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["O.XO", "X.X.", "..XX", "...."], "ground": ["...g", "....", "....", "...g"], "arrows": 1, "moves": 3, "goal": 10, "solution": [5, "up", 3]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["OX.O", "X.X.", "X.X.", ".O.X"], "ground": ["...i", "....", "..i.", "g..."], "arrows": 1, "moves": 3, "goal": 10, "solution": [5, "up", 5]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["OX..", ".OO.", "OX.X", "X..X"], "ground": ["....", "....", "..bb", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": [13, 14, "up"]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": [".....", "XXOXX", "..O..", "X..X.", "OOX.."], "ground": [".#...", ".....", ".....", ".....", "....."], "arrows": 2, "moves": 3, "goal": 6, "solution": [0, 10, "up"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["O...O", "...X.", "...X.", "..O.X", "...XX"], "arrows": 2, "moves": 3, "goal": 10, "solution": [18, "down", 19]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["XOXX", "OXX.", "..O.", "X.OX"], "ground": ["....", ".g..", "....", "...."], "arrows": 2, "moves": 3, "goal": 6, "solution": [7, "down", 1]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": ["XOX.", ".OXX", ".OX.", "X.O."], "ground": ["....", "....", "....", "..b."], "arrows": 1, "moves": 3, "goal": 10, "solution": [3, "down", 3]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["..X.", "O.X.", "...X", "X.O."], "ground": ["....", "i..i", "....", "i..."], "arrows": 1, "moves": 3, "goal": 6, "solution": [5, 10, "up"]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": ["XO.O", "XO..", ".X..", "X..X"], "ground": ["..#.", "i...", "..i.", "...."], "arrows": 2, "moves": 3, "goal": 6, "solution": [8, "up", 9]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": [".XOX", "....", "X.OX", "XX.X"], "ground": ["..i.", ".#..", "....", "i..."], "arrows": 1, "moves": 3, "goal": 6, "solution": [9, "up", 12]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["X.XX", ".X..", "OO..", "XO.."], "ground": ["....", "....", "...i", "..gi"], "arrows": 2, "moves": 3, "goal": 8, "solution": [1, "left", 5]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["O.XX", "X..O", ".XXO", "X..O"], "ground": ["....", "..o.", "....", "..o."], "arrows": 1, "moves": 3, "goal": 8, "solution": [8, "up", 12]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": [".XO.", "..XX", "..XO", ".XO."], "ground": ["....", "..g.", "....", "...."], "arrows": 2, "moves": 3, "goal": 9, "solution": [5, "right", 10]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["XX.X", "O.XX", "OOX.", "X..."], "ground": [".i..", "....", "....", "i.#."], "arrows": 2, "moves": 3, "goal": 14, "solution": [2, "down", "down"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["O...", "...O", ".X.X", "X.XX"], "ground": ["....", "....", "..g.", "...."], "arrows": 1, "moves": 3, "goal": 14, "solution": [10, "right", 14]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["....", ".X.X", "OO..", "XXX."], "ground": ["....", ".b..", "....", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": [15, "up", "up"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": [".XX.", "X.O.", "...O", ".XO."], "ground": ["....", ".i.i", ".g..", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [0, "down", 5]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["X.O.", "X..X", "..XO", "X.XO"], "ground": [".#..", "i...", "....", "...i"], "arrows": 2, "moves": 3, "goal": 8, "solution": [5, 8, "up"]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": [".O..", "XOXX", "X...", "X.XX"], "ground": ["..o.", "....", ".o..", "...."], "arrows": 1, "moves": 3, "goal": 5, "solution": ["right", 8, 10]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".XO.", "XOX.", ".X.X", ".O.."], "ground": [".b..", "....", "....", "...b"], "arrows": 2, "moves": 3, "goal": 8, "solution": [10, "up", 3]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["X..X", "OXO.", "O..X", ".OXX"], "ground": ["....", "....", ".b..", ".b.."], "arrows": 2, "moves": 3, "goal": 14, "solution": [7, 10, "left"]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": ["...O", ".XXX", ".OX.", ".O.."], "ground": ["....", ".i.i", "....", "...#"], "arrows": 2, "moves": 3, "goal": 8, "solution": [2, 11, "down"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["....", "OXX.", "XOX.", "O..."], "ground": ["....", ".b.b", "....", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [2, 14, "left"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["...X", "XXXO", "..O.", "O..O"], "ground": ["....", "....", "..b.", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [0, "down", 5]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["XO.X", "..O.", "XX..", "...X"], "ground": ["....", ".i..", "....", ".#.."], "arrows": 2, "moves": 3, "goal": 6, "solution": [4, 12, "down"]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["....O", ".....", "X...X", "O.X..", ".XX.."], "ground": [".....", "...#.", ".....", ".....", "#...."], "arrows": 2, "moves": 3, "goal": 6, "solution": [23, "left", 17]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": [".OX.", "X.XO", ".X..", ".OO."], "arrows": 1, "moves": 3, "goal": 10, "solution": [5, "left", 9]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["XX.O", ".X..", "XO..", "O.XO"], "ground": ["..i.", "#...", "....", "...."], "arrows": 1, "moves": 3, "goal": 7, "solution": ["right", 0, 12]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["..XX", ".XOX", "...X", "OXX."], "ground": ["....", "....", "#...", "..i."], "arrows": 2, "moves": 3, "goal": 7, "solution": [9, 10, "left"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".X.X", "OO..", ".X.X", "OXX."], "ground": ["....", "..i.", "....", "i..."], "arrows": 1, "moves": 3, "goal": 10, "solution": [10, "up", 6]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["OX..", ".XO.", "XOX.", "X..."], "ground": ["....", "..i.", "g...", "...."], "arrows": 1, "moves": 3, "goal": 7, "solution": [13, "up", 12]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["O..X", "O.O.", "XXXX", "O..."], "ground": ["....", "....", "g...", "...i"], "arrows": 1, "moves": 3, "goal": 11, "solution": [13, "left", 13]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["OXXX", "...O", "OO..", ".X.X"], "ground": ["....", "o.o.", "....", "...."], "arrows": 2, "moves": 3, "goal": 7, "solution": ["left", 3, 15]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["..XO", "..O.", "..O.", "XXX."], "ground": [".o..", "....", "o...", "...."], "arrows": 2, "moves": 3, "goal": 6, "solution": [9, "up", 13]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": [".OX.", "...X", "..XO", "OX.O"], "ground": ["....", "o...", "....", ".b.."], "arrows": 1, "moves": 3, "goal": 8, "solution": [6, 14, "left"]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": ["...X", ".XXO", "OOXX", "X.X."], "ground": ["#..i", "....", "....", "i..."], "arrows": 1, "moves": 3, "goal": 5, "solution": ["left", 7, 15]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": [".X.X", ".OXX", "X.X.", "OXOO"], "ground": [".b..", "....", "....", "...b"], "arrows": 1, "moves": 3, "goal": 12, "solution": [0, 2, "left"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": [".X..", "..XO", "X..O", "OX.X"], "ground": ["....", "....", "ii..", "...g"], "arrows": 2, "moves": 3, "goal": 11, "solution": [10, 14, "right"]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": ["O...", ".OX.", "O.OX", "XX.X"], "ground": ["...o", "....", "....", "...b"], "arrows": 2, "moves": 3, "goal": 6, "solution": [7, "down", 6]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": [".X.X", "OX..", "..X.", "O.X."], "ground": ["....", "....", ".g..", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": [9, "up", 9]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["..XX", "X.O.", "O.XX", "X.X."], "ground": ["....", "....", "...g", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [9, "right", 14]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["OXXX", "X..X", ".OXO", ".X.."], "arrows": 1, "moves": 3, "goal": 10, "solution": [6, "right", 6]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["....", "..XO", ".X.O", ".XXO"], "ground": ["....", ".i..", "....", ".i.."], "arrows": 1, "moves": 3, "goal": 12, "solution": [10, "up", 5]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["..XO", ".XO.", "X.OX", "X..."], "ground": [".#..", "....", "....", ".#.."], "arrows": 2, "moves": 3, "goal": 6, "solution": [0, 4, "up"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["X.O.", "O...", "XXOX", "XOX."], "ground": ["..b.", "....", "....", "...o"], "arrows": 1, "moves": 3, "goal": 10, "solution": [3, 6, "up"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["XX.X", ".XO.", "X..X", "X.O."], "ground": ["....", "o...", ".o..", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [2, "down", 2]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": [".XO.", "OX..", ".OXO", "XXX."], "ground": ["....", "....", "..b.", "...o"], "arrows": 2, "moves": 3, "goal": 7, "solution": [8, "up", 6]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": [".O.X", ".O.X", "...X", ".XOX"], "ground": ["#.#.", "....", "....", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [10, 6, "up"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["O...", "XX.O", "...X", ".X.."], "ground": ["....", "b...", "....", "b..."], "arrows": 2, "moves": 3, "goal": 8, "solution": [1, 9, "up"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["....", "X.XO", "OX..", "..X."], "ground": ["....", "....", "..#.", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [5, "left", 9]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["XXX.", "X.X.", "..O.", "..OX"], "ground": ["....", "....", "...#", ".#.."], "arrows": 1, "moves": 3, "goal": 11, "solution": [5, 9, "down"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["XX..", "O.XO", "X..O", "O..."], "ground": ["....", "....", "..#i", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": [2, 3, "down"]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["X..X", "XXO.", ".XO.", ".XOX"], "ground": ["g...", "....", "...g", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [8, "up", 8]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["X...", "X.O.", ".X.O", "...X"], "ground": ["....", ".i..", "...i", "..#."], "arrows": 2, "moves": 3, "goal": 8, "solution": [8, 12, "up"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": [".O..", ".XOO", "X.XX", ".X.X"], "ground": ["...o", "....", "....", "..o."], "arrows": 1, "moves": 3, "goal": 12, "solution": [9, "right", 8]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["XX.O", "X.OO", "....", "OX.."], "ground": ["....", "....", ".i.#", ".i.."], "arrows": 1, "moves": 3, "goal": 8, "solution": [8, "right", 6]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["..X.", "..O.", ".OOX", ".X.X"], "ground": ["....", "....", "....", "g..i"], "arrows": 2, "moves": 3, "goal": 6, "solution": ["left", 13, 15]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": ["X.OX", "...X", "XXOX", "OX.O"], "ground": [".b..", "....", "....", ".b.."], "arrows": 1, "moves": 3, "goal": 6, "solution": [4, 5, "down"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".OXO", ".XXO", "...O", ".X.."], "arrows": 1, "moves": 3, "goal": 8, "solution": [10, "up", 5]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".XX.", "X.XO", "O.XO", "..OX"], "ground": ["....", ".o..", ".b..", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [3, "right", 6]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["....", "...X", "X.XO", "X..O"], "ground": ["....", "..o.", "...b", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [5, 9, "right"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["...O", "OX..", "XXXO", "X.O."], "ground": ["..b.", "....", "....", "b..."], "arrows": 1, "moves": 3, "goal": 14, "solution": [1, 13, "left"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["XOXO", "OX.X", "...X", ".XX."], "ground": ["..b.", "....", "...b", "...."], "arrows": 2, "moves": 3, "goal": 14, "solution": [6, 10, "right"]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": ["...O", "OXXO", "X.X.", "..OX"], "ground": ["#...", "i...", "....", ".i.."], "arrows": 2, "moves": 3, "goal": 8, "solution": [9, "down", 13]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["X.O.", "X..O", ".X.X", "XO.O"], "ground": ["....", ".b..", "o...", "...."], "arrows": 1, "moves": 3, "goal": 6, "solution": ["right", 6, 9]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".X..", "X.XX", "O...", "...O"], "ground": ["..o.", "....", "....", "o..."], "arrows": 2, "moves": 3, "goal": 8, "solution": [5, "left", 1]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": [".O.X", "XX.X", "O.O.", ".O.X"], "ground": ["..i.", ".i..", "....", ".i.."], "arrows": 2, "moves": 3, "goal": 12, "solution": [6, "left", 7]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["XO..", "O.X.", "...X", "...X"], "ground": ["....", "....", "..#.", "...."], "arrows": 2, "moves": 3, "goal": 7, "solution": [3, 7, "down"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["OXO.", "XX.X", ".OO.", ".X.X"], "ground": ["....", "....", "....", "..b."], "arrows": 2, "moves": 3, "goal": 12, "solution": [6, "right", 4]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["....", "OX.X", ".XXO", "X..X"], "ground": ["....", "....", "..b.", "...."], "arrows": 2, "moves": 3, "goal": 12, "solution": [1, 13, "up"]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": [".X..", "O..O", "X.X.", ".X.X"], "ground": ["...o", "..b.", "....", "...."], "arrows": 2, "moves": 3, "goal": 7, "solution": [5, 6, "up"]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": [".XOX", "XX..", "XO.X", "X..O"], "ground": ["....", "..b.", "b...", "...."], "arrows": 1, "moves": 3, "goal": 6, "solution": [0, "down", 1]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": [".OOX", "O.X.", "...X", "..OX"], "ground": ["...g", "....", "....", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [7, "up", 6]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["..XX", ".XO.", "O.XX", ".OO."], "ground": ["o...", ".b..", "....", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [7, 15, "left"]},
	{"k": 4, "shapes": {"square": 2, "l_shape": 2}, "board": ["XOX.", ".OXO", ".X.X", "XOX."], "arrows": 1, "moves": 3, "goal": 6, "solution": [10, "up", 11]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["....", "XOOO", ".XX.", "...X"], "ground": ["..i.", "....", ".i..", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [11, "down", 12]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["OO..", ".XX.", "X.OX", "X..."], "ground": ["....", "..i.", "i...", "..#."], "arrows": 1, "moves": 3, "goal": 7, "solution": ["down", 0, 3]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": [".XXO.", "O...X", ".XX..", "....X", "....."], "ground": [".....", "....b", ".....", ".....", "..b.."], "arrows": 1, "moves": 3, "goal": 12, "solution": [7, 13, "up"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["..XX", "X...", "X.XX", "O.OX"], "ground": ["....", "....", "b...", "..b."], "arrows": 2, "moves": 3, "goal": 14, "solution": [0, 1, "down"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["X...", "OXX.", "O.OX", "X.XO"], "ground": ["....", ".b..", "....", ".o.."], "arrows": 2, "moves": 3, "goal": 8, "solution": [1, 9, "up"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": [".XXX", "OOX.", ".O.X", "XX.O"], "ground": ["....", "....", "..b.", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [0, 10, "down"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["....", ".O.X", "OXO.", ".X.X"], "ground": ["...o", ".b..", "....", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [12, 14, "up"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["O.X.", "XX.X", "X..O", ".X.."], "arrows": 1, "moves": 3, "goal": 12, "solution": [6, "left", 7]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["OX.X", "X.O.", "XX..", ".XOX"], "ground": ["....", "....", "..i#", "...."], "arrows": 1, "moves": 3, "goal": 14, "solution": [5, 10, "right"]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["O..O", ".XXO", "X.OX", "..XX"], "ground": ["i...", "#...", "...i", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [12, 13, "up"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["OXO.", ".X.X", "X..O", ".O.."], "ground": ["....", "....", "..b.", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": [6, 10, "right"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": [".X..", "O.XX", "O...", "O.X."], "ground": ["....", "...b", "....", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [2, 10, "right"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": [".XX.", ".X..", ".X..", "..OO"], "ground": ["#...", "....", "i...", "...i"], "arrows": 1, "moves": 3, "goal": 10, "solution": [6, "left", 6]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": [".XOX", "O...", "O.XX", ".X.X"], "ground": ["...i", "....", "....", ".i.g"], "arrows": 2, "moves": 3, "goal": 8, "solution": [7, "down", 10]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["X...", "..XO", "O.X.", ".XX."], "ground": ["b...", "....", "..b.", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [2, "right", 11]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["....", "XOX.", "O..X", "XOOX"], "ground": ["..#.", "...i", "....", "...."], "arrows": 1, "moves": 3, "goal": 7, "solution": [7, 10, "up"]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["XX..", "OX..", "XXO.", "X.X."], "ground": ["....", "...o", "...o", "...."], "arrows": 2, "moves": 3, "goal": 12, "solution": [13, "up", 13]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["....", "..XO", "XX..", "XO.."], "ground": ["....", "....", "....", "..ig"], "arrows": 2, "moves": 3, "goal": 6, "solution": [4, "down", 9]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["O.O.", ".XX.", "..XO", "..X."], "ground": ["..b.", "....", "....", "o..."], "arrows": 2, "moves": 3, "goal": 7, "solution": [8, 13, "up"]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["....", "..O.", ".XO.", "XX.X"], "ground": ["#...", "....", "....", "..#."], "arrows": 2, "moves": 3, "goal": 5, "solution": ["up", 10, 13]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["O..X", "OX.O", "XX..", "X.XO"], "ground": ["gg..", "....", "....", "...."], "arrows": 2, "moves": 3, "goal": 7, "solution": ["up", 6, 9]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["XXX.", "XOXO", "...X", "X.O."], "ground": ["....", "....", "o...", "...o"], "arrows": 1, "moves": 3, "goal": 6, "solution": [3, "right", 0]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["..X.", "OO..", ".XXO", ".OXX"], "arrows": 1, "moves": 3, "goal": 6, "solution": [6, "down", 11]},
	{"k": 4, "shapes": {"line": 4, "l_shape": 2}, "board": ["OX.O", "X...", "XXOX", "OXX."], "ground": ["....", ".#..", "....", "...."], "arrows": 1, "moves": 3, "goal": 8, "solution": [15, "right", 6]},
	{"k": 4, "shapes": {"knight": 2, "square": 2}, "board": ["..O..", "X..O.", ".X...", ".XX..", "X...X"], "ground": [".....", ".....", ".....", "#..#.", "....."], "arrows": 2, "moves": 3, "goal": 8, "solution": [10, 12, "right"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["..X.", ".XXO", "O...", "XXOX"], "ground": ["....", "...b", ".b..", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [10, "up", 5]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": ["...O", "OXXO", ".O.X", "XX.X"], "ground": ["....", "....", "..ig", "...."], "arrows": 1, "moves": 3, "goal": 12, "solution": [14, "up", 10]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["O..O", ".X..", "X.XX", "OO.."], "ground": ["....", "....", "..b.", "...."], "arrows": 1, "moves": 3, "goal": 10, "solution": [9, "down", 14]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["OXXX", "...X", "..XO", "OXOX"], "ground": ["....", "....", "#...", "...."], "arrows": 1, "moves": 3, "goal": 12, "solution": [9, "left", 3]},
	{"k": 4, "shapes": {"x_cross": 3, "diamond": 2, "square": 2}, "board": ["..OX", "...X", "X.XO", ".X.X"], "ground": ["....", "...g", ".g..", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": ["up", 1, 14]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["O.O.", ".OXX", ".X.X", ".O.."], "ground": ["....", "....", "....", ".g.."], "arrows": 2, "moves": 3, "goal": 7, "solution": ["left", 13, 9]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": [".OX.", "OXXX", "...X", "X.OX"], "ground": ["...o", "....", ".o..", "...."], "arrows": 2, "moves": 3, "goal": 10, "solution": ["left", 2, 7]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "corners": 3}, "board": ["X.OX", "X.X.", "..XX", "OX.O"], "ground": ["....", "....", "....", ".b.."], "arrows": 2, "moves": 3, "goal": 12, "solution": [8, 9, "down"]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["O..X", ".OXX", "....", "OO.X"], "arrows": 2, "moves": 3, "goal": 8, "solution": [11, "up", 6]},
	{"k": 4, "shapes": {"line": 4, "square": 2, "diamond": 2}, "board": [".OX.", "XXOX", ".XO.", "O..."], "ground": ["b...", "....", "..b.", "...."], "arrows": 1, "moves": 3, "goal": 6, "solution": [8, "right", 12]},
	{"k": 4, "shapes": {"diamond": 2, "t_shape": 3}, "board": ["XX..", ".X..", "XXO.", "OO.."], "ground": ["....", "....", "...g", ".i.."], "arrows": 2, "moves": 3, "goal": 7, "solution": [6, "down", "right"]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["X...", ".XXX", "XO.O", "X.X."], "arrows": 2, "moves": 3, "goal": 8, "solution": [2, "right", 2]},
	{"k": 4, "shapes": {"t_shape": 3, "l_shape": 2}, "board": ["XO..", "XX.O", "..X.", "X..."], "ground": ["....", "....", "....", ".#.."], "arrows": 2, "moves": 3, "goal": 8, "solution": [8, "up", 5]},
	{"k": 4, "shapes": {"square": 2, "t_shape": 3}, "board": ["..XO", "....", ".XXO", "..X."], "ground": [".#..", ".#..", "....", "...."], "arrows": 2, "moves": 3, "goal": 8, "solution": [6, "down", 9]},
]

extends SceneTree

# Looks for new puzzles (see Puzzles.gd): deals random positions, plays out
# every line of moves, and keeps the ones whose best score takes an arrow and
# every move, and comes from only one set of moves. From the repo root:
#
#   godot --headless --path tictactoe --script res://tests/find_puzzles.gd -- --count=10 --seed=1
#
#   --count=N    how many to find (default 10)
#   --seed=N     where to start dealing from (default 1)
#   --size=N     how many squares a side (default 4)
#   --moves=N    how many moves each takes (default 3; 4 is slow)
#   --turns=0    skip checking that it works turned and mirrored, as the daily
#                ones are (two shapes sharing a mark can pay differently then)
#   --seconds=N  stop after this long, whatever's been found (default 50)
#
# It prints each as a line for DailyPuzzles.LIST. One for Puzzles.LIST needs a
# name as well.

const SHAPES := [
	{"line": 4, "square": 2, "diamond": 2},
	{"square": 2, "l_shape": 2},
	{"square": 2, "t_shape": 3},
	{"diamond": 2, "t_shape": 3},
	{"t_shape": 3, "l_shape": 2},
	{"line": 4, "l_shape": 2},
	{"line": 4, "square": 2, "corners": 3},
	{"x_cross": 3, "diamond": 2, "square": 2},
	{"knight": 2, "square": 2},
]
# What's on the ground: up to this many of each.
const TILES := [{}, {"i": 3}, {"#": 1, "i": 2}, {"g": 2}, {"b": 2}, {"o": 1, "b": 1}, {"#": 2}, {"i": 2, "g": 1}, {"o": 2}]
const MIN_GOAL := 4

var _size := 4
var _moves := 3
var _check_turns := true
var _patterns: Array = []
var _tiles: Array = []
# What the search has found: the best score, the best without an arrow or with a
# move to spare, one way to the best, and the sets of moves that get there.
var _best := 0
var _short := 0
var _line: Array = []
var _ways: Dictionary = {}
var _lines: Dictionary = {}

func _initialize() -> void:
	var options := {"count": 10, "seed": 1, "size": 4, "moves": 3, "turns": 1, "seconds": 50}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		if parts.size() != 2 or not options.has(parts[0]) or not parts[1].is_valid_int():
			printerr("Unknown option %s" % arg)
			quit(2)
			return
		options[parts[0]] = int(parts[1])
	_size = options["size"]
	_moves = options["moves"]
	_check_turns = options["turns"] != 0
	var rng := RandomNumberGenerator.new()
	rng.seed = options["seed"]
	var found := 0
	var dealt := 0
	var started := Time.get_ticks_msec()
	while found < options["count"] and Time.get_ticks_msec() - started < options["seconds"] * 1000:
		dealt += 1
		var puzzle := _deal(rng)
		if not puzzle.is_empty():
			found += 1
			print("\t%s," % JSON.stringify(puzzle, "", false))
	printerr("%d found, of %d dealt." % [found, dealt])
	quit()

# A random position, as a puzzle if it makes one and {} if it doesn't.
func _deal(rng: RandomNumberGenerator) -> Dictionary:
	var shapes: Dictionary = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
	var arrows := rng.randi_range(1, 2)
	var ground: Array = []
	ground.resize(_size * _size)
	ground.fill(".")
	var kinds: Dictionary = TILES[rng.randi_range(0, TILES.size() - 1)]
	for kind in kinds:
		for n in range(rng.randi_range(1, kinds[kind])):
			ground[rng.randi_range(0, ground.size() - 1)] = kind
	var puzzle := {"k": 4, "shapes": shapes, "board": [], "arrows": arrows, "moves": _moves}
	var tiles := ground.map(func(c): return Puzzles.GROUND.get(c, ""))
	var board: Array = []
	board.resize(_size * _size)
	board.fill(0)
	var open: Array = range(board.size()).filter(func(i): return GameLogic.is_open(tiles, i))
	for player in [1, 2]:
		for n in range(rng.randi_range(4, 7) if player == 1 else rng.randi_range(2, 4)):
			board[open.pop_at(rng.randi_range(0, open.size() - 1))] = player
	if open.size() <= _moves:
		return {}
	var floor_rows: Array = []
	for r in range(_size):
		puzzle["board"].append("".join(board.slice(r * _size, (r + 1) * _size).map(func(v): return ".XO"[v])))
		floor_rows.append("".join(ground.slice(r * _size, (r + 1) * _size)))
	if ground.any(func(c): return c != "."):
		puzzle["ground"] = floor_rows
	var answer := solve(puzzle)
	if answer.is_empty() or answer["best"] < MIN_GOAL or answer["short"] >= answer["best"] or answer["ways"] != 1:
		return {}
	puzzle["goal"] = answer["best"]
	puzzle["solution"] = answer["line"]
	for way in range(1, DailyPuzzles.TURNS if _check_turns else 1):
		var other := solve(DailyPuzzles.turned(puzzle, way))
		if other["best"] != answer["best"] or other["short"] >= answer["best"] or other["ways"] != 1 \
				or not _lines.has(DailyPuzzles.turned(puzzle, way)["solution"]):
			return {}
	return puzzle

# Everything there is to know about `puzzle`: the "best" score, the best in
# fewer moves or without an arrow ("short"), a "line" of moves to the best, and
# how many "ways" there are, counting the same moves in another order once. {} if
# a shape is made already.
func solve(puzzle: Dictionary) -> Dictionary:
	_size = Puzzles.cols(puzzle)
	_moves = puzzle["moves"]
	_tiles = Puzzles.tiles_of(puzzle)
	_patterns = GameLogic.apply_tiles(
		GameLogic.build_patterns(_size, _size, puzzle["k"], Puzzles.config_of(puzzle), 1), _tiles)
	var board := Puzzles.board_of(puzzle)
	if not GameLogic.completed_patterns(board, _patterns).is_empty():
		return {}
	_best = 0
	_short = 0
	_line = []
	_ways = {}
	_lines = {}
	_search(board, {1: {}, 2: {}}, 0, puzzle["arrows"], [])
	return {"best": _best, "short": _short, "line": _line, "ways": _ways.size()}

# Play every move from here, `line` being the ones so far.
func _search(board: Array, claimed: Dictionary, points: int, arrows: int, line: Array) -> void:
	var left := _moves - line.size()
	if left == 0:
		return
	var tries: Array = []
	if arrows > 0:
		tries.append_array(GameLogic.SHIFT_DIRECTIONS)
	for i in range(board.size()):
		if board[i] == 0 and GameLogic.is_open(_tiles, i):
			tries.append(i)
	for move in tries:
		var after: Array
		var owed := claimed
		if move is String:
			after = GameLogic.shift_board(board, _size, _size, move, [], _tiles)
			if after == board:
				continue
			# What a mark has been paid for goes with it.
			owed = GameLogic.carry_claims(claimed, BoardMotion.moved_cells(
				BoardMotion.shift_moves(board, _size, _size, move, [], _tiles)))
		else:
			after = board.duplicate()
			after[move] = 1
		var now: Dictionary = GameLogic.resolve_round(after, _patterns, owed, {1: points, 2: 0}, true, 999, 1,
			_tiles, {"opening": true})
		var total: int = now["points"][1]
		var so_far: Array = line + [move]
		if left > 1 or not so_far.any(func(m): return m is String):
			_short = maxi(_short, total)
		if total > _best:
			_best = total
			_ways = {}
			_lines = {}
			_line = so_far
		if total == _best and left == 1:
			var key := so_far.map(func(m): return str(m))
			key.sort()
			_ways[",".join(key)] = true
			_lines[so_far] = true
		_search(after, now["claimed"], total, arrows - (1 if move is String else 0), so_far)

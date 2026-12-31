extends RefCounted
class_name NotaktoAI

# The computer opponent for Notakto (see GameLogic's Notakto section), where
# making a line is what you don't want, so AIPlayer's scoring is no use.
#
# The game is small enough to solve outright. A board is a 9-bit mask of its
# marks. Turned and mirrored to one standard form, only 46 live boards are
# left, so `mover_wins` can search every position, remembering its answers.
#
# Arrows slide all the live boards at once, so then the boards can't be turned
# separately and there are far too many positions for that. With arrows left it
# looks as far ahead as WORK allows (see `_best_with_arrows`), which is to the
# end late in a game, and judges what it can't see past as if nobody had any.
#
# How often each difficulty plays the solved move. The rest of the time it
# plays anything that doesn't lose on the spot.
const PERFECT := {
	AIPlayer.EASY: 0.0,
	AIPlayer.MEDIUM: 0.65,
	AIPlayer.HARD: 1.0,
}

# Positions to look at for one move when there are arrows about, and how many
# solved ones to remember.
const WORK := 2500
const REMEMBER := 100000

# Stands for a dead board, which no longer matters.
const DEAD := 512

# Mask -> its standard form, or DEAD.
static var _standard: Array = []
# Live standard form -> the standard forms one more mark can make of it.
static var _next: Dictionary = {}
# Packed position (see `mover_wins`) -> whether the player to move wins it.
static var _solved: Dictionary = {}
# Arrow direction -> mask -> the mask after the slide.
static var _slid: Dictionary = {}
# The same as _solved for positions with arrows, by _arrow_key.
static var _solved_arrows: Dictionary = {}
# The search in progress: what it found at its current depth without seeing the
# end, the positions it may still look at, and whether it has had to guess.
static var _guesses: Dictionary = {}
static var _work := 0
static var _guessed := false

# Pick a move. Of the `state` AIPlayer.choose_move takes, this needs "board",
# "notakto_boards" and "difficulty", and with arrows "player", "shifts_left" and
# "arrows_end_turn". Returns a placement, a shift, or {} if there's no move.
#
# `pause` is as in AIPlayer.think_move.
static func think_move(state: Dictionary, rng: RandomNumberGenerator, pause: Callable) -> Dictionary:
	var boards := int(state["notakto_boards"])
	var masks := board_masks(state["board"], boards)
	var moves := _moves(masks)
	if moves.is_empty():
		return {}
	var left: Dictionary = state.get("shifts_left", {})
	var me := int(state.get("player", 1))
	var mine := int(left.get(me, 0))
	var theirs := int(left.get(3 - me, 0))
	if mine > 0:
		for direction in GameLogic.SHIFT_DIRECTIONS:
			# One that moves nothing would only look like a mistake.
			if _slide(masks, direction) != masks:
				moves.append([direction])
	var safe: Array = moves.filter(func(move): return not _all_dead(_after(masks, move)))
	if safe.is_empty():
		return _place(moves, boards, rng)
	if rng.randf() >= float(PERFECT.get(int(state.get("difficulty", AIPlayer.MEDIUM)), 1.0)):
		return _place(safe, boards, rng)
	if mine > 0 or theirs > 0:
		var best: Array = await _best_with_arrows(masks, safe, mine, theirs,
			bool(state.get("arrows_end_turn", true)), pause)
		return {} if best.is_empty() else _place(best, boards, rng)
	var winning: Array = []
	for move in _moves(masks):
		if pause.is_valid() and not await pause.call():
			return {}
		if not mover_wins(_after(masks, move)):
			winning.append(move)
	if not winning.is_empty():
		return _place(winning, boards, rng)
	# Lost against perfect play, so leave as few right answers as possible.
	var fewest := 1 << 30
	var hardest: Array = []
	for move in safe:
		if pause.is_valid() and not await pause.call():
			return {}
		var answers := _winning_moves(_after(masks, move)).size()
		if answers < fewest:
			fewest = answers
			hardest = []
		if answers == fewest:
			hardest.append(move)
	return _place(hardest, boards, rng)

# Whether the player to move wins with best play. `masks` holds each board's
# marks, as from `board_masks`. Once every board is dead the player to move has
# won, since the other one killed the last.
static func mover_wins(masks: Array) -> bool:
	_prepare()
	var live: Array = masks.map(func(mask): return _standard[mask]).filter(func(mask): return mask != DEAD)
	if live.is_empty():
		return true
	# The order of the boards makes no difference.
	live.sort()
	var key := 0
	for mask in live:
		key = key * 1024 + int(mask) + 1
	if not _solved.has(key):
		_solved[key] = _search(live)
	return _solved[key]

# The moves of `safe` to choose from when there are arrows left. Looks one move
# further ahead at a time until it has seen to the end or done enough work, and
# keeps the moves that still look won. If none do in the end, it takes those that
# held out longest. Returns [] if `pause` gives up.
static func _best_with_arrows(
		masks: Array, safe: Array, mine: int, theirs: int, ends_turn: bool, pause: Callable) -> Array:
	if _solved_arrows.size() > REMEMBER:
		_solved_arrows.clear()
	_work = WORK
	var best := safe
	var depth := 0
	while true:
		_guesses.clear()
		_guessed = false
		var winning: Array = []
		var certain: Array = []
		for move in safe:
			if pause.is_valid() and not await pause.call():
				return []
			var before := _guessed
			_guessed = false
			if _wins_by(masks, move, mine, theirs, ends_turn, depth):
				winning.append(move)
				if not _guessed:
					certain.append(move)
			_guessed = _guessed or before
		if not certain.is_empty():
			return certain
		# Cut short, this depth is no better than the last.
		if _work <= 0 and depth > 0:
			return best
		if not winning.is_empty():
			best = winning
		if not _guessed:
			return best
		depth += 1
	return best

# Whether the player to move wins by playing `move`, looking `depth` further.
static func _wins_by(masks: Array, move: Array, mine: int, theirs: int, ends_turn: bool, depth: int) -> bool:
	var after := _after(masks, move)
	if move.size() > 1:
		return not _wins_with_arrows(after, theirs, mine, ends_turn, depth)
	if ends_turn:
		return not _wins_with_arrows(after, theirs, mine - 1, ends_turn, depth)
	return _wins_with_arrows(after, mine - 1, theirs, ends_turn, depth)

# `mover_wins` for a player with `mine` arrows against `theirs`. Sets _guessed
# if the answer rests on anything beyond `depth`.
static func _wins_with_arrows(masks: Array, mine: int, theirs: int, ends_turn: bool, depth: int) -> bool:
	var live: Array = masks.filter(func(mask): return _standard[mask] != DEAD)
	if live.is_empty():
		return true
	if mine <= 0 and theirs <= 0:
		return mover_wins(live)
	if live.size() == 1:
		# Turning a lone board turns the arrows with it.
		live[0] = _standard[live[0]]
	live.sort()
	var key := [live, mine, theirs, ends_turn]
	if _solved_arrows.has(key):
		return _solved_arrows[key]
	if depth <= 0 or _work <= 0:
		_guessed = true
		return mover_wins(live)
	var guess_key := [key, depth]
	if _guesses.has(guess_key):
		_guessed = true
		return _guesses[guess_key]
	_work -= 1
	var moves := _moves(live)
	if mine > 0:
		for direction in GameLogic.SHIFT_DIRECTIONS:
			moves.append([direction])
	var outer := _guessed
	var guessed := false
	var wins := false
	for move in moves:
		_guessed = false
		wins = _wins_by(live, move, mine, theirs, ends_turn, depth - 1)
		if wins:
			# This one move is all the answer rests on.
			guessed = _guessed
			break
		guessed = guessed or _guessed
	if guessed:
		_guesses[guess_key] = wins
	else:
		_solved_arrows[key] = wins
	_guessed = outer or guessed
	return wins

# Every live board slid one step; dead ones stay put.
static func _slide(masks: Array, direction: String) -> Array:
	return masks.map(func(mask): return mask if _standard[mask] == DEAD else _slid[direction][mask])

static func _search(live: Array) -> bool:
	for i in range(live.size()):
		for result in _next[live[i]]:
			var after: Array = live.duplicate()
			if result == DEAD:
				after.remove_at(i)
			else:
				after[i] = result
			if not mover_wins(after):
				return true
	return false

# The marks on each of the game's boards, as a mask apiece.
static func board_masks(board: Array, boards: int) -> Array:
	var masks: Array = []
	for at in range(boards):
		var mask := 0
		for cell in range(9):
			if int(board[GameLogic.notakto_cell(at, cell, boards)]) != 0:
				mask |= 1 << cell
		masks.append(mask)
	return masks

# Every legal placement, as [board, cell]. A shift is just [direction].
static func _moves(masks: Array) -> Array:
	_prepare()
	var out: Array = []
	for at in range(masks.size()):
		if _standard[masks[at]] == DEAD:
			continue
		for cell in range(9):
			if not int(masks[at]) & (1 << cell):
				out.append([at, cell])
	return out

static func _after(masks: Array, move: Array) -> Array:
	if move.size() == 1:
		return _slide(masks, move[0])
	var after: Array = masks.duplicate()
	after[move[0]] = int(after[move[0]]) | (1 << int(move[1]))
	return after

static func _winning_moves(masks: Array) -> Array:
	return _moves(masks).filter(func(move): return not mover_wins(_after(masks, move)))

static func _all_dead(masks: Array) -> bool:
	return masks.all(func(mask): return _standard[mask] == DEAD)

static func _place(moves: Array, boards: int, rng: RandomNumberGenerator) -> Dictionary:
	var move: Array = moves[rng.randi_range(0, moves.size() - 1)]
	if move.size() == 1:
		return {"type": "shift", "dir": move[0]}
	return {"type": "place", "index": GameLogic.notakto_cell(move[0], move[1], boards)}

# Work out the tables, once.
static func _prepare() -> void:
	if not _standard.is_empty():
		return
	var lines: Array = GameLogic.generate_win_lines(3, 3, 3, false).map(func(line):
		return (1 << int(line[0])) | (1 << int(line[1])) | (1 << int(line[2])))
	var table: Array = []
	for mask in range(512):
		if lines.any(func(line): return mask & line == line):
			table.append(DEAD)
			continue
		var least := mask
		var turned := mask
		for turn in range(8):
			# Four quarter turns, then the same again mirrored.
			turned = _remap(turned, func(r, c): return c * 3 + 2 - r)
			if turn == 3:
				turned = _remap(turned, func(r, c): return r * 3 + 2 - c)
			least = mini(least, turned)
		table.append(least)
	for mask in range(512):
		if table[mask] != mask:
			continue
		var results: Dictionary = {}
		for cell in range(9):
			if not mask & (1 << cell):
				results[table[mask | (1 << cell)]] = true
		_next[mask] = results.keys()
	for direction in GameLogic.SHIFT_DIRECTIONS:
		_slid[direction] = range(512).map(func(mask):
			var board: Array = range(9).map(func(cell): return 1 if mask & (1 << cell) else 0)
			return board_masks(GameLogic.shift_board(board, 3, 3, direction), 1)[0])
	_standard = table

static func _remap(mask: int, to: Callable) -> int:
	var out := 0
	for cell in range(9):
		if mask & (1 << cell):
			out |= 1 << int(to.call(cell / 3, cell % 3))
	return out

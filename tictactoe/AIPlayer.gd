extends RefCounted
class_name AIPlayer

# The computer opponent. Pure and stateless like GameLogic: `choose_move`
# takes a snapshot of the round and returns the move it wants to make. Main.gd
# then carries that move out through the same handlers a human click uses, so
# the computer can't do anything a player couldn't.
#
# How it thinks
# -------------
# It lists every legal move: placing on any empty cell, or pressing an arrow
# while it has uses left. It plays each one out on a copy of the board through
# GameLogic.resolve_round (the same rulebook the game uses) and scores the
# result:
#
#   - A move that wins the round beats everything, and one that hands the
#     opponent the round loses to everything.
#   - Otherwise it adds the points the move banks, subtracts any points it
#     gives away (a shift can complete the opponent's shapes too), subtracts
#     what the opponent could bank with their best reply, and adds a small
#     "potential" term for shapes that are part-filled and still open.
#
# Difficulty changes how much of that it looks at and how much noise it adds
# to its choice:
#   EASY   — greedy. It chases its own shapes, notices your threats only about
#            half the time, and plays loosely, so it misses blocks.
#   MEDIUM — always looks one reply ahead at where you could place, so it
#            blocks reliably. It doesn't anticipate your arrows.
#   HARD   — also sees your arrow replies, sets up double threats, and plays
#            with almost no noise.

const EASY := 1
const MEDIUM := 2
const HARD := 3

const NAMES := {EASY: "Easy", MEDIUM: "Medium", HARD: "Hard"}

# Per-difficulty knobs.
#   watch         — chance, per turn, that it looks at your replies at all
#   threat        — how heavily the points your best reply would bank count
#   shift_replies — whether it also checks your arrow presses as replies
#   forks         — whether it rewards setting up two threats at once
#   noise         — random jitter added to each move's score
const PROFILES := {
	EASY: {"watch": 0.5, "threat": 0.6, "shift_replies": false, "forks": false, "noise": 6.0},
	MEDIUM: {"watch": 1.0, "threat": 1.0, "shift_replies": false, "forks": false, "noise": 1.5},
	HARD: {"watch": 1.0, "threat": 1.1, "shift_replies": true, "forks": true, "noise": 0.25},
}

# Score scale. One banked point is worth POINT_WEIGHT; the rest is relative
# to that.
const WIN_SCORE := 100000.0
const REPLY_WIN_PENALTY := 50000.0
const POINT_WEIGHT := 10.0
# Arrow uses are scarce and a shift shoves your own pieces around too, so
# pressing one has to buy something.
const SHIFT_COST := 3.0
# Two places to complete a shape next turn means one of them can't be blocked.
const FORK_BONUS := 12.0
# A ★ cell hands the placer an extra arrow use.
const BONUS_CELL_VALUE := 2.0
# A mark on a fire tile is only there for a while.
const FIRE_COST := 3.0
# The Thief's steal is once a round, so it should be saved for a moment that
# matters (stopping a threat, finishing a shape) rather than spent on turn 2.
const STEAL_COST := 15.0
# How much an opponent's part-built shape counts against the AI, relative to
# one of its own.
const DEFENSE_WEIGHT := 0.8

# On big boards most empty cells are nowhere near the action and not worth
# simulating. Above this many cells, only cells near existing marks (and any
# cell that completes or blocks a shape) are considered.
const PRUNE_ABOVE_CELLS := 36
const NEAR_RADIUS := 2
# patterns x candidate moves above which HARD stops checking arrow replies
# and double threats, so a huge custom board doesn't stall the game.
const DEEP_WORK_LIMIT := 40000

# Pick a move. `state` holds:
#   board, cols, rows   — the board, row-major, 0 = empty
#   patterns            — the round's win conditions (GameLogic patterns)
#   claimed             — player -> claim record (GameLogic.is_banked), this round
#   round_points        — player -> points banked this round
#   points_mode, target — the round rule, as GameLogic.resolve_round takes it
#   player              — the side the AI plays (1 or 2)
#   shifts_left         — player -> arrow uses left
#   arrows_end_turn     — whether pressing an arrow ends the turn
#   difficulty          — EASY, MEDIUM or HARD
#   bonus_cells         — (optional) indices of still-armed ★ cells
#   wrap_players        — (optional) players whose pieces wrap around the
#                         edge when shifted (GameLogic.shift_board)
#   tiles               — (optional) the board's terrain (GameLogic.TILE_*);
#                         closed cells are never played, slides follow the
#                         terrain, and a trap costs the placer a point
#   fires               — (optional) the pieces on fire tiles and how long they
#                         have (see GameLogic.tend_fires)
#   gravity             — (optional) marks fall down to rest (the Gravity boss
#                         rule): only resting cells are played, and only
#                         those count as the opponent's threats
#   steals_left         — (optional) steals the AI may still make this round
#                         (the Thief rival): turning one of the opponent's
#                         marks into its own, instead of placing
#   notakto_boards      — (optional) how many boards a game of Notakto is on;
#                         NotaktoAI picks the move
#   shift_cost          — (optional) what an arrow press costs it, in place
#                         of SHIFT_COST (the Shifter rival presses freely)
#
# Returns {"type": "place", "index": int}, {"type": "shift", "dir": String},
# {"type": "steal", "index": int}, or {} when there is no legal move. `rng` supplies the noise, so a seeded RNG
# makes the AI repeatable.
static func choose_move(state: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# Without a pause it never waits, so the answer comes straight back. It
	# goes through a Callable because GDScript won't call a function with an
	# `await` in it any other way unless this one waits too.
	return think_move.call(state, rng, Callable())

# choose_move, but a big board can take seconds to think about, so this stops
# for breath: `pause` is awaited between one candidate and the next, and can
# let the game draw a frame. It returns false to give up (the board has been
# replaced), and then the answer is {}. The answer is otherwise the same as
# choose_move's.
static func think_move(state: Dictionary, rng: RandomNumberGenerator, pause: Callable) -> Dictionary:
	if int(state.get("notakto_boards", 0)) > 0:
		return await NotaktoAI.think_move(state, rng, pause)
	var moves := legal_moves(state)
	if moves.is_empty():
		return {}
	var difficulty := int(state.get("difficulty", MEDIUM))
	var profile: Dictionary = PROFILES.get(difficulty, PROFILES[MEDIUM])
	var deep: bool = (
		(state["patterns"] as Array).size() * moves.size() <= DEEP_WORK_LIMIT)
	var watching: bool = rng.randf() < float(profile["watch"])
	var survey := Survey.new()
	if not await survey.prepare(state, pause):
		return {}

	var best_move: Dictionary = {}
	var best_score := -INF
	for move in moves:
		if pause.is_valid() and not await pause.call():
			return {}
		var score := score_move(state, move, profile, watching, deep, survey)
		score += rng.randf_range(-1.0, 1.0) * float(profile["noise"])
		if score > best_score:
			best_score = score
			best_move = move
	return best_move

# ---------------------------------------------------------------------------
# Items
# ---------------------------------------------------------------------------

# How much better an item has to leave things before it's worth using up:
# more than a point's worth, so it's kept for a threat, a win or a good score.
const ITEM_COST := 14.0
# How often each difficulty thinks to look at its items on a turn.
const ITEM_CHANCE := {EASY: 0.35, MEDIUM: 0.85, HARD: 1.0}
# How many of the uses that look best get played out in full.
const ITEM_SHORTLIST := 4
# On a big board all that would hold the game up, so past this many patterns x
# moves it plays out fewer, less deeply, and only looks at as many uses as fit
# in ITEM_WORK (patterns x uses), picked at random.
const ITEM_DEEP_WORK := 3000
const ITEM_SHORTLIST_BIG := 2
const ITEM_WORK := 12000
# And past this many cells it goes by how the board looks alone.
const ITEM_PLAY_OUT_CELLS := 64

# The item to use before moving, if any: `items` is id -> how many it holds.
# Returns {} to keep them, or {"id", "index", "from", "dir"} as
# RunController._play_item takes them. A Double Move also has "then", the
# first of the two cells it had in mind.
#
# Each use is played out on a copy of the round, then judged by the best move
# it leaves; it has to beat the best move without it by ITEM_COST.
#
# `pause` is as in think_move; without one the answer comes straight back.
static func think_item(
		state: Dictionary, items: Dictionary, rng: RandomNumberGenerator, pause: Callable) -> Dictionary:
	var difficulty := int(state.get("difficulty", MEDIUM))
	if items.is_empty() or rng.randf() >= float(ITEM_CHANCE.get(difficulty, 1.0)):
		return {}
	var profile: Dictionary = PROFILES.get(difficulty, PROFILES[MEDIUM])
	var patterns := (state["patterns"] as Array).size()
	var big := patterns * _candidate_cells(state).size() > ITEM_DEEP_WORK
	var me := int(state["player"])
	var huge := (state["board"] as Array).size() > ITEM_PLAY_OUT_CELLS
	var without := potential(state["board"], state["patterns"], state["claimed"], me) if huge \
		else await _best_value(state, profile, not big, pause)
	if without >= WIN_SCORE:
		return {}
	var looks: Array = []
	var uses := _item_uses(state, items)
	var most := maxi(12, ITEM_WORK / maxi(1, patterns))
	for n in range(mini(most, uses.size())):
		if pause.is_valid() and not await pause.call():
			return {}
		if uses.size() > most:
			var pick := rng.randi_range(n, uses.size() - 1)
			var swapped: Dictionary = uses[n]
			uses[n] = uses[pick]
			uses[pick] = swapped
		var use: Dictionary = uses[n]
		var after := _after_item(state, use)
		var winner := int(after["winner"])
		if winner == me:
			return use
		if winner != 0:
			continue
		var banked := _banked(state, after["state"])
		looks.append({"use": use, "state": after["state"], "banked": banked,
			"look": banked + potential(after["state"]["board"], state["patterns"], after["state"]["claimed"], me)})
	looks.sort_custom(func(a, b): return a["look"] > b["look"])
	var best: Dictionary = {}
	var best_value := without + ITEM_COST
	for entry in looks.slice(0, ITEM_SHORTLIST_BIG if big else ITEM_SHORTLIST):
		if pause.is_valid() and not await pause.call():
			return {}
		var value: float = entry["look"]
		if not huge:
			value = entry["banked"] + await _best_value(entry["state"], profile, not big, pause)
		if value > best_value:
			best_value = value
			best = entry["use"]
	# The last look may have been cut short.
	if pause.is_valid() and not await pause.call():
		return {}
	return best

# Points the player has gained on their opponent between two states, as a score.
static func _banked(before: Dictionary, after: Dictionary) -> float:
	var me := int(before["player"])
	var gain := 0
	for player in [me, 3 - me]:
		var points := int(after["round_points"].get(player, 0)) - int(before["round_points"].get(player, 0))
		gain += points if player == me else -points
	return float(gain) * POINT_WEIGHT

# The score of the best move there is. Cut short, it means nothing: whoever asked
# has to ask `pause` again before using it.
static func _best_value(state: Dictionary, profile: Dictionary, deep: bool, pause: Callable) -> float:
	var best := -INF
	var survey := Survey.new()
	if not await survey.prepare(state, pause):
		return 0.0
	for move in legal_moves(state):
		if pause.is_valid() and not await pause.call():
			return 0.0
		best = maxf(best, score_move(state, move, profile, true, deep, survey))
	return best if best > -INF else 0.0

# Every use of the items held that would change something.
static func _item_uses(state: Dictionary, items: Dictionary) -> Array:
	var board: Array = state["board"]
	var cols := int(state["cols"])
	var rows := int(state["rows"])
	var me := int(state["player"])
	var mine: Array = []
	var theirs: Array = []
	for i in range(board.size()):
		if int(board[i]) == me:
			mine.append(i)
		elif int(board[i]) != 0:
			theirs.append(i)
	var out: Array = []
	for id in items:
		if int(items[id]) <= 0:
			continue
		match String(id):
			"eraser", "convert":
				for i in theirs:
					out.append({"id": id, "index": i})
			"swap":
				for from in mine:
					for i in theirs:
						out.append({"id": id, "index": i, "from": from})
			"pin":
				for i in mine:
					if GameLogic.tile_at(_tiles(state), i) == "":
						out.append({"id": id, "index": i})
			"rotate":
				if cols == rows:
					out.append({"id": id})
			"nudge":
				# Any open cell in a row or column stands for the whole of it.
				for dir in GameLogic.SHIFT_DIRECTIONS:
					for line in GameLogic.shift_lines(cols, rows, dir):
						for i in line:
							if GameLogic.is_open(_tiles(state), i):
								if GameLogic.shift_board(board, cols, rows, dir, _wraps(state), _tiles(state), i) != board:
									out.append({"id": id, "index": i, "dir": dir})
								break
			"double_move":
				for i in _candidate_cells(state):
					out.append({"id": id, "then": i})
	return out

# The round once `use` has been played: {"winner", "state"}.
static func _after_item(state: Dictionary, use: Dictionary) -> Dictionary:
	var me := int(state["player"])
	var cols := int(state["cols"])
	var rows := int(state["rows"])
	var index := int(use.get("index", -1))
	var before: Array = state["board"]
	var board: Array = before.duplicate()
	var tiles := _tiles(state)
	var points: Dictionary = state["round_points"]
	# Where marks went, so what they've been paid for goes with them.
	var moved: Dictionary = {}
	match String(use["id"]):
		"eraser":
			board[index] = 0
		"convert":
			board[index] = me
		"swap":
			board[int(use["from"])] = 3 - me
			board[index] = me
			moved = {int(use["from"]): index, index: int(use["from"])}
		"pin":
			tiles = tiles.duplicate()
			if tiles.is_empty():
				tiles.resize(board.size())
				tiles.fill("")
			tiles[index] = GameLogic.TILE_BOLT
		"rotate":
			board = GameLogic.rotate_board(board, cols, tiles)
			moved = BoardMotion.moved_cells(BoardMotion.rotate_moves(before, cols, tiles))
		"nudge":
			board = GameLogic.shift_board(board, cols, rows, String(use["dir"]), _wraps(state), tiles, index)
			moved = BoardMotion.moved_cells(BoardMotion.shift_moves(
				before, cols, rows, String(use["dir"]), _wraps(state), tiles, index))
		"double_move":
			index = int(use["then"])
			board[index] = me
			if GameLogic.tile_at(tiles, index) == GameLogic.TILE_TRAP:
				points = points.duplicate()
				points[3 - me] = int(points.get(3 - me, 0)) + 1
	var result: Dictionary = GameLogic.resolve_round(
		board, state["patterns"], GameLogic.carry_claims(state["claimed"], moved), points,
		bool(state["points_mode"]), state["target"], me, tiles, _arrows(state, state.get("shifts_left", {}), me))
	var after := state.duplicate()
	after["board"] = board
	after["tiles"] = tiles
	after["claimed"] = result["claimed"]
	after["round_points"] = result["points"]
	return {"winner": int(result["winner"]), "state": after}

# Every move worth considering: each empty cell, plus each arrow that would
# actually change the board, while the player has arrow uses left. On boards
# bigger than PRUNE_ABOVE_CELLS, far-off empty cells are left out (see
# `_candidate_cells`).
static func legal_moves(state: Dictionary) -> Array:
	var board: Array = state["board"]
	var cols := int(state["cols"])
	var rows := int(state["rows"])
	var me := int(state["player"])
	var moves: Array = []
	if bool(state.get("gravity", false)):
		# Under gravity a placement comes to rest where it falls; offer each
		# resting cell once.
		var resting: Dictionary = {}
		for i in _candidate_cells(state):
			var landing := GameLogic.drop_cell(board, cols, rows, int(i), _tiles(state))
			if landing >= 0:
				resting[landing] = true
		for i in resting:
			moves.append({"type": "place", "index": int(i)})
	else:
		for i in _candidate_cells(state):
			moves.append({"type": "place", "index": i})
	if int(state.get("steals_left", 0)) > 0:
		for i in range(board.size()):
			if int(board[i]) == 3 - me:
				moves.append({"type": "steal", "index": i})
	var shifts_left: Dictionary = state.get("shifts_left", {})
	if int(shifts_left.get(me, 0)) > 0:
		for direction in GameLogic.SHIFT_DIRECTIONS:
			# An arrow that moves nothing would just burn a use.
			if GameLogic.shift_board(board, cols, rows, direction, _wraps(state), _tiles(state)) != board:
				moves.append({"type": "shift", "dir": direction})
	return moves

# How good `move` looks for the AI. See the header comment for the terms.
# `watching` says whether to consider the opponent's reply at all this turn,
# and `deep` whether the board is small enough for the expensive checks.
# `survey` (of this same `state`) only makes it quicker.
static func score_move(
		state: Dictionary,
		move: Dictionary,
		profile: Dictionary,
		watching: bool = true,
		deep: bool = true,
		survey: Survey = null) -> float:
	var me := int(state["player"])
	var opp := 3 - me
	var patterns: Array = state["patterns"]
	var round_points: Dictionary = state["round_points"]
	var is_shift: bool = String(move.get("type", "")) == "shift"
	var is_place: bool = String(move.get("type", "")) == "place"

	# With "arrows end turn" off, or on a full board the other side can't open,
	# an arrow press leaves the AI on move.
	var ends_turn: bool = not is_shift or (bool(state.get("arrows_end_turn", true))
		and not GameLogic.arrow_keeps_turn(state["board"], _tiles(state), state.get("shifts_left", {}), me))

	var after := apply_move(state, move)
	var quick: bool = survey != null and is_place and survey.covers(int(move["index"]))
	# Pieces whose time on a fire tile is up go as the turn ends, once the move
	# has been scored.
	var burnt := _burnt(state, move, after) if ends_turn else []
	if not burnt.is_empty():
		quick = false
	# A trap hands the opponent a point before the board is scored, which
	# can be the point that wins it for them.
	var points_in: Dictionary = round_points
	if is_place and GameLogic.tile_at(_tiles(state), int(move["index"])) == GameLogic.TILE_TRAP:
		points_in = round_points.duplicate()
		points_in[opp] = int(points_in.get(opp, 0)) + 1
	# Arrow uses once the move is made: a press spends one, a ★ earns one.
	var left: Dictionary = (state.get("shifts_left", {}) as Dictionary).duplicate()
	if is_shift:
		left[me] = int(left.get(me, 0)) - 1
	elif is_place and (state.get("bonus_cells", []) as Array).has(int(move["index"])):
		left[me] = int(left.get(me, 0)) + 1
	var arrows := _arrows(state, left, opp if ends_turn else me)
	arrows["opening"] = not burnt.is_empty()
	var result: Dictionary = {
		"winner": 0, "turn": 0, "claimed": state["claimed"],
		"points": {1: int(round_points.get(1, 0)), 2: int(round_points.get(2, 0))},
	} if quick else GameLogic.resolve_round(
		after, patterns,
		_shifted_claims(state, state["board"], state["claimed"], String(move["dir"])) if is_shift else state["claimed"],
		points_in, bool(state["points_mode"]), state["target"], me, _tiles(state), arrows)
	for cell in burnt:
		after[cell] = 0
	var winner := int(result["winner"])
	if winner == me:
		return WIN_SCORE
	if winner == opp:
		return -WIN_SCORE
	# What the move costs in itself: an arrow use, or the round's one steal.
	var shift_cost := 0.0
	if is_shift:
		shift_cost = float(state.get("shift_cost", SHIFT_COST))
	elif String(move.get("type", "")) == "steal":
		shift_cost = STEAL_COST
	if winner == -1:
		# A draw: better than losing, worse than anything still in play that
		# banks points.
		return -shift_cost

	var points: Dictionary = result["points"]
	var claimed_after: Dictionary = result["claimed"]
	var score := 0.0
	score += float(int(points[me]) - int(round_points.get(me, 0))) * POINT_WEIGHT
	score -= float(int(points[opp]) - int(round_points.get(opp, 0))) * POINT_WEIGHT
	score += survey.potential_after(int(move["index"])) if quick else potential(after, patterns, claimed_after, me)
	score -= shift_cost
	if is_place and (state.get("bonus_cells", []) as Array).has(int(move["index"])):
		score += BONUS_CELL_VALUE
	if is_place and GameLogic.tile_at(_tiles(state), int(move["index"])) == GameLogic.TILE_FIRE:
		score -= FIRE_COST

	# While the AI is still on move there's no reply to fear yet.
	var opp_moves_next := ends_turn
	# A full board may skip a side.
	if int(result["turn"]) != 0:
		opp_moves_next = int(result["turn"]) == opp
	var reply := {"gain": 0, "wins": false}
	if opp_moves_next and watching:
		var use_shifts: bool = bool(profile["shift_replies"]) and deep
		var threats := survey.their_threats_after(int(move["index"])) if quick \
			else threat_cells(after, patterns, claimed_after, opp)
		reply = best_reply(state, after, claimed_after, points, opp, use_shifts, threats)
		if bool(reply["wins"]):
			score -= REPLY_WIN_PENALTY
		score -= float(reply["gain"]) * POINT_WEIGHT * float(profile["threat"])

	if bool(profile["forks"]) and deep and not bool(reply["wins"]):
		var forks := survey.my_threats_after(int(move["index"])) if quick \
			else threat_cells(after, patterns, claimed_after, me)
		if _playable(state, after, forks).size() >= 2:
			score += FORK_BONUS
	return score

# The cells whose pieces burn up as `move` ends the turn, leaving `after`.
static func _burnt(state: Dictionary, move: Dictionary, after: Array) -> Array:
	var fires: Dictionary = state.get("fires", {})
	if fires.is_empty():
		return []
	if String(move.get("type", "")) == "shift":
		fires = GameLogic.carry_fires(fires, BoardMotion.moved_cells(BoardMotion.shift_moves(
			state["board"], int(state["cols"]), int(state["rows"]), String(move["dir"]), _wraps(state), _tiles(state))))
	return GameLogic.tend_fires(after, _tiles(state), fires)["burnt"]

# The board after `move`, as a new array.
static func apply_move(state: Dictionary, move: Dictionary) -> Array:
	var board: Array = state["board"]
	if String(move.get("type", "")) == "shift":
		return GameLogic.shift_board(
			board, int(state["cols"]), int(state["rows"]), String(move["dir"]),
			_wraps(state), _tiles(state))
	# A placement or a steal: the cell becomes the player's.
	var after: Array = board.duplicate()
	after[int(move["index"])] = int(state["player"])
	return after

# The claim records once `board` has shifted: they follow the marks.
static func _shifted_claims(state: Dictionary, board: Array, claimed: Dictionary, direction: String) -> Dictionary:
	return GameLogic.carry_claims(claimed, BoardMotion.moved_cells(BoardMotion.shift_moves(
		board, int(state["cols"]), int(state["rows"]), direction, _wraps(state), _tiles(state))))

# The opponent's best answer to `board`, where `points` and `claimed` are the
# round state after the AI's move. Returns {"gain": int, "wins": bool}: the
# most points one reply could bank them, and whether any reply wins the round.
# Placements are always checked; arrow presses only when `use_shifts` is set
# and the opponent has uses left. `open_threats` is threat_cells for the opponent
# on that board, if it's already known.
static func best_reply(
		state: Dictionary,
		board: Array,
		claimed: Dictionary,
		points: Dictionary,
		opp: int,
		use_shifts: bool,
		open_threats: Variant = null) -> Dictionary:
	var me := 3 - opp
	var patterns: Array = state["patterns"]
	var points_mode := bool(state["points_mode"])
	var target: Variant = state["target"]

	var threats := _playable(state, board,
		open_threats if open_threats != null else threat_cells(board, patterns, claimed, opp))
	var gain := 0
	for cell in threats:
		gain = maxi(gain, int(threats[cell]))
	var wins := false
	if points_mode:
		wins = gain > 0 and int(points.get(opp, 0)) + gain >= GameLogic.target_of(target, opp)
	else:
		# In classic mode completing anything takes the round.
		wins = not threats.is_empty()

	# On the very last empty cell the full-board rule decides the round on
	# points, which a threat count can't see, so play that one out exactly.
	var tiles := _tiles(state)
	var open_empty: Array = []
	for i in range(board.size()):
		if int(board[i]) == 0 and GameLogic.is_open(tiles, i):
			open_empty.append(i)
	if bool(state.get("gravity", false)):
		open_empty = GameLogic.landing_cells(board, int(state["cols"]), int(state["rows"]), tiles)
	if not wins and open_empty.size() == 1:
		var last: Array = board.duplicate()
		last[int(open_empty[0])] = opp
		var r: Dictionary = GameLogic.resolve_round(
			last, patterns, claimed, points, points_mode, target, opp, tiles,
			_arrows(state, state.get("shifts_left", {}), me))
		wins = int(r["winner"]) == opp

	var shifts_left: Dictionary = state.get("shifts_left", {})
	if use_shifts and not wins and int(shifts_left.get(opp, 0)) > 0:
		var cols := int(state["cols"])
		var rows := int(state["rows"])
		for direction in GameLogic.SHIFT_DIRECTIONS:
			var shifted := GameLogic.shift_board(board, cols, rows, direction, _wraps(state), tiles)
			if shifted == board:
				continue
			var r: Dictionary = GameLogic.resolve_round(
				shifted, patterns, _shifted_claims(state, board, claimed, direction),
				points, points_mode, target, opp, tiles,
				_arrows(state, {me: int(shifts_left.get(me, 0)), opp: int(shifts_left.get(opp, 0)) - 1}, me))
			if int(r["winner"]) == opp:
				wins = true
				break
			var net: int = (int(r["points"][opp]) - int(points.get(opp, 0))) \
				- (int(r["points"][me]) - int(points.get(me, 0)))
			gain = maxi(gain, net)
	return {"gain": gain, "wins": wins}

# Empty cells where `player` placing a mark would complete a shape they haven't
# banked yet, as cell -> points that placement would bank. Shapes that share a
# claim key (the side-squares family) count once per cell, at their best value.
# Shapes that belong to the other player are ignored.
static func threat_cells(board: Array, patterns: Array, claimed: Dictionary, player: int) -> Dictionary:
	var owned := _claims(claimed, player)
	var per_cell: Dictionary = {}
	for pattern in patterns:
		var empty_cell := -1
		var open := true
		# Straight to the cells: calling a function for each of thousands of
		# shapes is most of the time this takes.
		for idx in (pattern["cells"] if pattern is Dictionary else pattern):
			var v: int = board[idx]
			if v == player:
				continue
			if v == 0 and empty_cell == -1:
				empty_cell = int(idx)
				continue
			# A second empty cell, or an enemy mark: not one move away.
			open = false
			break
		if not open or empty_cell == -1 or not _scores_for(pattern, player):
			continue
		var key := GameLogic.pattern_claim_key(pattern)
		if GameLogic.is_banked(owned, pattern):
			continue
		var bucket: Dictionary = per_cell.get_or_add(empty_cell, {})
		bucket[key] = maxi(int(bucket.get(key, 0)), GameLogic.pattern_points(pattern))
	var out: Dictionary = {}
	for cell in per_cell:
		var total := 0
		for key in per_cell[cell]:
			total += int(per_cell[cell][key])
		out[cell] = total
	return out

# How promising the board is for `me`: for every shape that's still open
# (marks from only one side, not yet complete, not yet banked), its points
# times the square of how full it is. Our shapes add, the opponent's subtract.
# An open shape still needs a mark, so one that has paid and been broken up
# counts again (GameLogic.is_banked).
# Squaring makes one nearly-done shape worth more than several barely started.
# Shapes sharing a claim key count once, at their best. A shape only counts
# for the side that can score it, so the AI doesn't chase or block shapes
# that would pay nobody.
static func potential(board: Array, patterns: Array, claimed: Dictionary, me: int) -> float:
	var opp := 3 - me
	var mine_claimed := _claims(claimed, me)
	var theirs_claimed := _claims(claimed, opp)
	var best_mine: Dictionary = {}
	var best_theirs: Dictionary = {}
	for pattern in patterns:
		# Straight to the cells, as in threat_cells.
		var cells: Array = pattern["cells"] if pattern is Dictionary else pattern
		var mine := 0
		var theirs := 0
		for idx in cells:
			var v: int = board[idx]
			if v == me:
				mine += 1
			elif v != 0:
				theirs += 1
		# Nobody's yet, or neither side's any more.
		if (mine > 0) == (theirs > 0):
			continue
		var size := cells.size()
		if mine == size or theirs == size:
			continue
		var key := GameLogic.pattern_claim_key(pattern)
		var pts := float(GameLogic.pattern_points(pattern))
		if mine > 0 and _scores_for(pattern, me) and not GameLogic.is_banked(mine_claimed, pattern):
			var value := pts * pow(float(mine) / size, 2)
			best_mine[key] = maxf(float(best_mine.get(key, 0.0)), value)
		elif theirs > 0 and _scores_for(pattern, opp) and not GameLogic.is_banked(theirs_claimed, pattern):
			var value := pts * pow(float(theirs) / size, 2)
			best_theirs[key] = maxf(float(best_theirs.get(key, 0.0)), value)
	var total := 0.0
	for key in best_mine:
		total += float(best_mine[key])
	for key in best_theirs:
		total -= float(best_theirs[key]) * DEFENSE_WEIGHT
	return total

# A board looked over once, so that scoring each placement on it only takes
# another look at the shapes through that cell. A big board has thousands of
# shapes and only a few hundred through any one cell, so this is most of what
# keeps the computer quick there.
#
# It only knows about placements that complete nothing, which is nearly all of
# them: `covers` says which, and the rest are played out in full.
class Survey:
	var _usable := false
	var _me := 0
	var _board: Array = []
	var _claimed: Dictionary = {}
	var _tiles_here: Array = []
	# Per shape: its cells, claim key, points, whose it is, the shape itself, and how
	# many of its cells each side has marked.
	var _cells: Array = []
	var _keys: Array = []
	var _points: Array = []
	var _only: Array = []
	var _patterns: Array = []
	var _mine: Array = []
	var _theirs: Array = []
	# Cell -> the shapes through it.
	var _through: Array = []
	# What `potential` adds up, for me and for them: claim key -> {value: how
	# many shapes have it}. The best value for each key is the one that counts.
	var _values: Array = [{}, {}]
	var _potential := 0.0
	var _my_threats: Dictionary = {}
	var _their_threats: Dictionary = {}

	# Look over `state`. False if `pause` (see think_move) gave up.
	func prepare(state: Dictionary, pause: Callable) -> bool:
		var board: Array = state["board"]
		var claimed: Dictionary = state["claimed"]
		_me = int(state["player"])
		_board = board
		_claimed = claimed
		_tiles_here = AIPlayer._tiles(state)
		_patterns = state["patterns"]
		var open := 0
		for i in range(board.size()):
			_through.append([])
			if int(board[i]) == 0 and GameLogic.is_open(_tiles_here, i):
				open += 1
		# With the board about to fill up the full-board rules come in, and a
		# board with something still to be banked isn't settled.
		var now: Dictionary = GameLogic.resolve_round(board, _patterns, claimed, state["round_points"],
			bool(state["points_mode"]), state["target"], _me, _tiles_here)
		if open < 2 or int(now["winner"]) != 0 or not (now["awarded"] as Array).is_empty() \
				or now["claimed"] != claimed:
			return true
		for p in range(_patterns.size()):
			if p % 500 == 0 and pause.is_valid() and not await pause.call():
				return false
			var pattern: Variant = _patterns[p]
			var cells: Array = GameLogic.pattern_cells(pattern)
			var mine := 0
			var theirs := 0
			for idx in cells:
				_through[idx].append(p)
				var v := int(board[idx])
				if v == _me:
					mine += 1
				elif v != 0:
					theirs += 1
			_cells.append(cells)
			_keys.append(GameLogic.pattern_claim_key(pattern))
			_points.append(float(GameLogic.pattern_points(pattern)))
			_only.append(GameLogic.pattern_player(pattern))
			_mine.append(mine)
			_theirs.append(theirs)
			_count(_values, p, _value(p, mine, theirs), 1)
		if pause.is_valid() and not await pause.call():
			return false
		_potential = AIPlayer.potential(board, _patterns, claimed, _me)
		_my_threats = AIPlayer.threat_cells(board, _patterns, claimed, _me)
		_their_threats = AIPlayer.threat_cells(board, _patterns, claimed, 3 - _me)
		_usable = true
		return true

	# Whether the functions below hold for placing on `cell`: it completes
	# nothing, and isn't a trap.
	func covers(cell: int) -> bool:
		if not _usable or GameLogic.tile_at(_tiles_here, cell) == GameLogic.TILE_TRAP:
			return false
		for p in _through[cell]:
			if _mine[p] == _cells[p].size() - 1 and (_only[p] == 0 or _only[p] == _me):
				return false
		return true

	# `potential` after placing on `cell`.
	func potential_after(cell: int) -> float:
		var changes: Array = [{}, {}]
		for p in _through[cell]:
			var before := _value(p, _mine[p], _theirs[p])
			var after := _value(p, _mine[p] + 1, _theirs[p])
			if before != after:
				_count(changes, p, before, -1)
				_count(changes, p, after, 1)
		var total := _potential
		for side in [0, 1]:
			for key in changes[side]:
				var counts: Dictionary = _values[side].get(key, {})
				var gain := _best(counts, changes[side][key]) - _best(counts, {})
				total += gain if side == 0 else -gain * DEFENSE_WEIGHT
		return total

	# threat_cells for the opponent after I place on `cell`: it can only take
	# one away.
	func their_threats_after(cell: int) -> Dictionary:
		if not _their_threats.has(cell):
			return _their_threats
		var out := _their_threats.duplicate()
		out.erase(cell)
		return out

	# The cells of threat_cells for me after I place on `cell`. Only the cells are
	# right, not what they're worth.
	func my_threats_after(cell: int) -> Dictionary:
		var out := _my_threats.duplicate()
		out.erase(cell)
		for p in _through[cell]:
			if _theirs[p] != 0 or _mine[p] + 2 != _cells[p].size() or not _scores(p, _me):
				continue
			for idx in _cells[p]:
				# The one cell left: not this one, and not marked already.
				if idx != cell and int(_board[idx]) == 0:
					out[idx] = 0
		return out

	# Whether `player` could still be paid for shape `p`.
	func _scores(p: int, player: int) -> bool:
		if _only[p] != 0 and _only[p] != player:
			return false
		var owned := AIPlayer._claims(_claimed, player)
		return owned.is_empty() or not GameLogic.is_banked(owned, _patterns[p])

	# What shape `p` adds to `potential` with this many of its cells marked by
	# each side: above 0 for me, below for them.
	func _value(p: int, mine: int, theirs: int) -> float:
		var size: int = _cells[p].size()
		if (mine > 0) == (theirs > 0) or mine == size or theirs == size:
			return 0.0
		if not _scores(p, _me if mine > 0 else 3 - _me):
			return 0.0
		return _points[p] * pow(float(mine) / size, 2) if mine > 0 else -_points[p] * pow(float(theirs) / size, 2)

	# Add `by` to how many shapes with shape `p`'s claim key have `value`.
	func _count(into: Array, p: int, value: float, by: int) -> void:
		if value == 0.0:
			return
		var counts: Dictionary = into[0 if value > 0.0 else 1].get_or_add(_keys[p], {})
		counts[absf(value)] = int(counts.get(absf(value), 0)) + by

	# The highest value in `counts` with `changes` made to it, or 0.
	func _best(counts: Dictionary, changes: Dictionary) -> float:
		var best := 0.0
		for value in counts:
			if value > best and counts[value] + int(changes.get(value, 0)) > 0:
				best = value
		for value in changes:
			if value > best and changes[value] > 0:
				best = value
		return best

# True when `player` can complete `pattern`: it's either side's, or theirs.
static func _scores_for(pattern: Variant, player: int) -> bool:
	var only := GameLogic.pattern_player(pattern)
	return only == 0 or only == player

# Narrow a threat_cells result to the cells a mark can actually be placed on
# now: all of them normally, only resting cells under gravity.
static func _playable(state: Dictionary, board: Array, threats: Dictionary) -> Dictionary:
	if not bool(state.get("gravity", false)):
		return threats
	var out: Dictionary = {}
	for cell in threats:
		if GameLogic.drop_cell(board, int(state["cols"]), int(state["rows"]), int(cell), _tiles(state)) == int(cell):
			out[cell] = threats[cell]
	return out

# The board's terrain, or an empty Array for a plain board.
static func _tiles(state: Dictionary) -> Array:
	var tiles: Variant = state.get("tiles", [])
	return tiles if tiles is Array else []

# The players whose pieces wrap around the edge when shifted.
static func _wraps(state: Dictionary) -> Array:
	var wraps: Variant = state.get("wrap_players", [])
	return wraps if wraps is Array else []

# What GameLogic.resolve_round needs to see whether a full board plays on.
static func _arrows(state: Dictionary, shifts_left: Dictionary, next: int) -> Dictionary:
	return {
		"shifts_left": shifts_left, "cols": int(state["cols"]), "rows": int(state["rows"]),
		"next": next, "wrap": _wraps(state),
	}

# One player's claim record, or an empty one if it's missing.
static func _claims(claimed: Dictionary, player: int) -> Dictionary:
	var owned: Variant = claimed.get(player, {})
	return owned if typeof(owned) == TYPE_DICTIONARY else {}

# Empty cells worth simulating: never a closed tile (wall, pit, gap). Every
# playable empty cell on a small board; on a big one, only those within
# NEAR_RADIUS of a mark, plus any cell that would complete a shape for either
# side (so distant corners and edges aren't missed), plus the center on an
# empty board.
static func _candidate_cells(state: Dictionary) -> Array:
	var board: Array = state["board"]
	var cols := int(state["cols"])
	var rows := int(state["rows"])
	var tiles := _tiles(state)
	var empties: Array = []
	for i in range(board.size()):
		if int(board[i]) == 0 and GameLogic.is_open(tiles, i):
			empties.append(i)
	if board.size() <= PRUNE_ABOVE_CELLS:
		return empties

	var keep: Dictionary = {}
	var any_mark := false
	for i in range(board.size()):
		if int(board[i]) == 0:
			continue
		any_mark = true
		var r0 := i / cols
		var c0 := i % cols
		for r in range(maxi(0, r0 - NEAR_RADIUS), mini(rows, r0 + NEAR_RADIUS + 1)):
			for c in range(maxi(0, c0 - NEAR_RADIUS), mini(cols, c0 + NEAR_RADIUS + 1)):
				var j := r * cols + c
				if int(board[j]) == 0:
					keep[j] = true
	if not any_mark:
		var center := (rows / 2) * cols + cols / 2
		return [center] if empties.has(center) else empties
	for player in [1, 2]:
		for cell in threat_cells(board, state["patterns"], state["claimed"], player):
			keep[cell] = true
	var out: Array = []
	for i in empties:
		if keep.has(i):
			out.append(i)
	# Everything near the marks can be walls and holes; then look further.
	return empties if out.is_empty() else out

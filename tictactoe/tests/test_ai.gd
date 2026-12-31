extends RefCounted

# Unit tests for AIPlayer.gd, the computer opponent. Pure like
# test_game_logic.gd: they hand AIPlayer.choose_move a board and check the
# move it picks. No scene tree is needed.
#
# Where a test asks "does it always do X", it tries several RNG seeds, since
# every difficulty adds some noise to its choices.

var failures: Array = []

const SEEDS := [1, 2, 3, 4, 5, 6, 7, 8]

func run_all() -> Array:
	failures = []
	test_every_level_takes_an_immediate_win()
	test_medium_and_hard_block_an_immediate_loss()
	test_win_beats_block()
	test_blocks_in_classic_mode_too()
	test_uses_an_arrow_when_only_an_arrow_wins()
	test_paid_marks_earn_nothing_by_sliding()
	test_no_arrow_moves_without_uses()
	test_no_arrow_moves_that_change_nothing()
	test_only_empty_cells_are_offered()
	test_same_seed_same_move()
	test_threat_cells()
	test_big_board_prunes_far_cells()
	test_hard_beats_easy()
	# Runs: each side scores its own shapes, and Wraparound
	test_ignores_shapes_the_other_side_cant_score()
	test_blocks_only_shapes_you_can_score()
	test_simulates_wraparound()
	# Terrain
	test_never_plays_on_closed_cells()
	test_never_stuck_among_closed_cells()
	test_avoids_a_trap_that_loses()
	test_avoids_traps_without_a_reason()
	test_simulates_terrain_in_slides()
	test_sees_what_is_about_to_burn()
	test_prefers_ground_that_isnt_on_fire()
	# Rivals and boss rules
	test_gravity_only_offers_resting_cells()
	test_gravity_ignores_floating_threats()
	test_thief_steals_to_break_a_fork()
	test_thief_saves_its_steal_otherwise()
	test_cheaper_arrows_for_the_shifter()
	test_notakto_is_solved()
	test_notakto_hard_never_slips()
	test_notakto_moves_are_legal()
	test_notakto_arrows_match_brute_force()
	test_notakto_plays_out_with_arrows()
	test_pausing_does_not_change_the_answer()
	test_giving_up_part_way()
	test_a_survey_scores_the_same()
	return failures

# ---------------------------------------------------------------------------
# Tactics
# ---------------------------------------------------------------------------

# O has 3 and 4 in the middle row, so 5 wins. Even Easy never misses that.
func test_every_level_takes_an_immediate_win() -> void:
	var board := [1, 0, 1, 2, 2, 0, 1, 0, 0]
	for level in [AIPlayer.EASY, AIPlayer.MEDIUM, AIPlayer.HARD]:
		for s in SEEDS:
			var move := AIPlayer.choose_move(_state(board, level), _rng(s))
			_expect_place(move, 5, "level %d seed %d should complete the middle row" % [level, s])

# X has 0 and 1, so O must stop the top row. O has no win of its own here.
# Taking 2 does it, and so does sliding the board up (which pushes both X
# marks off the edge), so the test checks the outcome rather than the cell.
func test_medium_and_hard_block_an_immediate_loss() -> void:
	var board := [1, 1, 0, 0, 2, 0, 0, 0, 0]
	for level in [AIPlayer.MEDIUM, AIPlayer.HARD]:
		for s in SEEDS:
			var state := _state(board, level)
			var move := AIPlayer.choose_move(state, _rng(s))
			_expect_no_winning_reply(state, move,
				"level %d seed %d should stop the top row" % [level, s])

# Both sides are one away; winning now beats blocking.
func test_win_beats_block() -> void:
	# X threatens 2 (top row), O can win at 5 (middle row).
	var board := [1, 1, 0, 2, 2, 0, 1, 0, 0]
	for s in SEEDS:
		var move := AIPlayer.choose_move(_state(board, AIPlayer.HARD), _rng(s))
		_expect_place(move, 5, "seed %d should take the win rather than block" % s)

func test_blocks_in_classic_mode_too() -> void:
	var board := [1, 1, 0, 0, 2, 0, 0, 0, 0]
	var state := _state(board, AIPlayer.MEDIUM)
	state["points_mode"] = false
	for s in SEEDS:
		_expect_no_winning_reply(state, AIPlayer.choose_move(state, _rng(s)),
			"seed %d should block in classic mode" % s)

# O's corner is bolted down. No placement completes anything, but sliding the
# other two up next to it does.
func test_uses_an_arrow_when_only_an_arrow_wins() -> void:
	var state := _state([2, 0, 0, 1, 2, 2, 0, 0, 1], AIPlayer.MEDIUM)
	state["tiles"] = ["bolt", "", "", "", "", "", "", "", ""]
	state["target"] = 3
	for s in SEEDS:
		_expect_eq(AIPlayer.choose_move(state, _rng(s)), {"type": "shift", "dir": "up"}, "seed %d should press up" % s)

# A row that has paid is worth nothing slid somewhere else, and the computer
# knows it, for its own arrows and for yours.
func test_paid_marks_earn_nothing_by_sliding() -> void:
	var state := _state([0, 0, 0, 2, 2, 2, 1, 0, 1], AIPlayer.MEDIUM)
	state["target"] = 6
	state["round_points"] = {1: 0, 2: 3}
	state["claimed"] = {1: {}, 2: {"line": {"marks": {3: true, 4: true, 5: true}}}}
	var up := AIPlayer.score_move(state, {"type": "shift", "dir": "up"}, AIPlayer.PROFILES[AIPlayer.HARD])
	_expect_true(up < AIPlayer.WIN_SCORE, "sliding the paid row shouldn't look like a win")
	var reply := AIPlayer.best_reply(state, state["board"], state["claimed"], state["round_points"], 2, true)
	_expect_false(bool(reply["wins"]), "nor like a threat")

func test_no_arrow_moves_without_uses() -> void:
	var state := _state([1, 0, 0, 0, 2, 0, 0, 0, 0], AIPlayer.HARD)
	state["shifts_left"] = {1: 3, 2: 0}
	for move in AIPlayer.legal_moves(state):
		_expect_eq(String(move["type"]), "place", "with no arrow uses only placements are legal")

# On an empty board every arrow is a no-op, so none should be offered.
func test_no_arrow_moves_that_change_nothing() -> void:
	var state := _state([0, 0, 0, 0, 0, 0, 0, 0, 0], AIPlayer.HARD)
	for move in AIPlayer.legal_moves(state):
		_expect_eq(String(move["type"]), "place", "an arrow on an empty board changes nothing")

func test_only_empty_cells_are_offered() -> void:
	var board := [1, 2, 1, 0, 2, 0, 0, 1, 0]
	for move in AIPlayer.legal_moves(_state(board, AIPlayer.HARD)):
		if String(move["type"]) == "place":
			_expect_eq(int(board[int(move["index"])]), 0,
				"cell %d is taken and shouldn't be offered" % int(move["index"]))

# The noise comes from the RNG passed in, so a seeded RNG repeats itself.
# That's what makes a run seed replay the same computer play.
func test_same_seed_same_move() -> void:
	var board := [0, 0, 0, 0, 1, 0, 0, 0, 0]
	for s in SEEDS:
		var a := AIPlayer.choose_move(_state(board, AIPlayer.EASY), _rng(s))
		var b := AIPlayer.choose_move(_state(board, AIPlayer.EASY), _rng(s))
		_expect_eq(str(a), str(b), "seed %d should choose the same move twice" % s)

# ---------------------------------------------------------------------------
# Helpers it's built from
# ---------------------------------------------------------------------------

func test_threat_cells() -> void:
	# X: 0, 1 (top row needs 2) and 3 (left column 0, 3 needs 6).
	var board := [1, 1, 0, 1, 2, 0, 0, 0, 2]
	var threats := AIPlayer.threat_cells(board, _lines_3x3(), {1: {}, 2: {}}, 1)
	_expect_eq(threats.get(2, 0), 3, "2 should complete X's top row")
	_expect_eq(threats.get(6, 0), 3, "6 should complete X's left column")
	_expect_eq(threats.size(), 2, "X should have exactly two winning cells")
	# Marks that have paid still threaten a line a new mark would finish.
	var paid := AIPlayer.threat_cells(board, _lines_3x3(), {1: {"line": {"marks": {0: true, 1: true}}}, 2: {}}, 1)
	_expect_eq(paid.get(2, 0), 3, "rebuilding a paid row with a new mark is a threat again")

# On a 12x12 board the AI only looks near the marks, not at all 143 cells.
func test_big_board_prunes_far_cells() -> void:
	var board: Array = []
	board.resize(144)
	board.fill(0)
	board[5 * 12 + 5] = 1
	var patterns := GameLogic.build_patterns(12, 12, 5, {"line": {"enabled": true, "points": 3}})
	var state := _state(board, AIPlayer.HARD)
	state["cols"] = 12
	state["rows"] = 12
	state["patterns"] = patterns
	var places := 0
	for move in AIPlayer.legal_moves(state):
		if String(move["type"]) == "place":
			places += 1
	# A 5x5 window around the mark, less the mark itself.
	_expect_eq(places, 24, "only cells within two of the mark should be considered")

# ---------------------------------------------------------------------------
# Runs: per-side shapes and Wraparound
# ---------------------------------------------------------------------------

# If only O scores lines, X two-in-a-row is no threat at all.
func test_ignores_shapes_the_other_side_cant_score() -> void:
	var o_lines := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}}, 2)
	var board := [1, 1, 0, 0, 2, 0, 0, 0, 0]
	_expect_eq(AIPlayer.threat_cells(board, o_lines, {1: {}, 2: {}}, 1).size(), 0,
		"X can't threaten with shapes that only O scores")
	# And X's marks in those lines count as blocks, not as X's progress.
	var p_with := AIPlayer.potential(board, o_lines, {1: {}, 2: {}}, 2)
	var p_without := AIPlayer.potential([0, 0, 0, 0, 2, 0, 0, 0, 0], o_lines, {1: {}, 2: {}}, 2)
	_expect_true(p_with < p_without,
		"X's marks should only hurt O by blocking (%.2f vs %.2f)" % [p_with, p_without])

# X scores lines, O scores only corners: O must still stop X's row, and it
# shouldn't bother "blocking" corners, which X can't score.
func test_blocks_only_shapes_you_can_score() -> void:
	var patterns: Array = GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}}, 1)
	patterns.append_array(GameLogic.build_patterns(3, 3, 3, {"corners": {"enabled": true, "points": 2}}, 2))
	var board := [1, 1, 0, 0, 2, 0, 0, 0, 0]
	var state := _state(board, AIPlayer.MEDIUM)
	state["patterns"] = patterns
	state["shifts_left"] = {1: 0, 2: 0}
	for s in SEEDS:
		_expect_place(AIPlayer.choose_move(state, _rng(s)), 2,
			"seed %d should block X's row even though O scores different shapes" % s)

# With Wraparound, an arrow press keeps the wrapping side's pieces on the
# board, and the AI's look-ahead has to see that.
func test_simulates_wraparound() -> void:
	var state := _state([2, 0, 0, 0, 0, 0, 2, 0, 0], AIPlayer.MEDIUM)
	state["wrap_players"] = [2]
	var after := AIPlayer.apply_move(state, {"type": "shift", "dir": "left"})
	_expect_eq(after.count(2), 2, "O's wrapping pieces should survive a shift off the edge")
	_expect_eq(int(after[2]), 2, "the top-left piece should come back top-right")
	state["wrap_players"] = []
	_expect_eq(AIPlayer.apply_move(state, {"type": "shift", "dir": "left"}).count(2), 0,
		"without Wraparound the same pieces fall off")

# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------

func test_never_plays_on_closed_cells() -> void:
	var state := _state([0, 0, 0, 0, 1, 0, 0, 0, 0], AIPlayer.HARD)
	state["tiles"] = ["wall", "", "pit", "", "", "", "void", "", ""]
	for move in AIPlayer.legal_moves(state):
		if String(move["type"]) == "place":
			_expect_true(int(move["index"]) not in [0, 2, 6],
				"cell %d is closed and shouldn't be offered" % int(move["index"]))

# On a big board only cells near a mark are considered. If those are all walls,
# it has to look further rather than have no move.
func test_never_stuck_among_closed_cells() -> void:
	var board := []
	board.resize(144)
	board.fill(0)
	board[0] = 1
	var tiles := []
	tiles.resize(144)
	tiles.fill("")
	for r in range(3):
		for c in range(3):
			if r + c > 0:
				tiles[r * 12 + c] = "wall"
	var state := _state(board, AIPlayer.MEDIUM)
	state.merge({"cols": 12, "rows": 12, "tiles": tiles, "shifts_left": {1: 0, 2: 0},
		"patterns": GameLogic.build_patterns(12, 12, 5, {"line": {"enabled": true, "points": 3}})}, true)
	if AIPlayer.choose_move(state, _rng(1)).is_empty():
		failures.append("the AI should find a move past the walls")

# X is one point from the target. Every free cell but one is a trap, and
# stepping on a trap would hand X the round.
func test_avoids_a_trap_that_loses() -> void:
	var state := _state([1, 2, 1, 0, 0, 0, 0, 0, 0], AIPlayer.EASY)
	state["round_points"] = {1: 2, 2: 0}
	state["tiles"] = ["", "", "", "trap", "trap", "trap", "trap", "", "trap"]
	state["shifts_left"] = {1: 0, 2: 0}
	for s in SEEDS:
		_expect_place(AIPlayer.choose_move(state, _rng(s)), 7,
			"seed %d should stay off the traps when one would lose the round" % s)

# With nothing at stake a trap still costs a point, so Hard steps around it.
func test_avoids_traps_without_a_reason() -> void:
	var state := _state([1, 0, 0, 0, 0, 0, 0, 0, 0], AIPlayer.HARD)
	state["target"] = 99
	state["tiles"] = ["", "trap", "trap", "trap", "trap", "trap", "trap", "trap", ""]
	state["shifts_left"] = {1: 0, 2: 0}
	for s in SEEDS:
		_expect_place(AIPlayer.choose_move(state, _rng(s)), 8,
			"seed %d should take the one cell that isn't a trap" % s)

# X threatens the top row, but one of its marks burns up as this turn ends, so
# O is free to build its own instead of blocking.
func test_sees_what_is_about_to_burn() -> void:
	var state := _state([1, 1, 0, 0, 0, 0, 0, 0, 0], AIPlayer.HARD)
	state["tiles"] = ["fire", "", "", "", "", "", "", "", ""]
	state["shifts_left"] = {1: 0, 2: 0}
	var elsewhere := {"type": "place", "index": 4}
	var profile: Dictionary = AIPlayer.PROFILES[AIPlayer.HARD]
	state["fires"] = {0: [3, 1]}
	var threatened := AIPlayer.score_move(state, elsewhere, profile)
	state["fires"] = {0: [1, 1]}
	_expect_true(AIPlayer.score_move(state, elsewhere, profile) > threatened + AIPlayer.POINT_WEIGHT,
		"a threat that's about to burn up isn't one")

func test_prefers_ground_that_isnt_on_fire() -> void:
	var state := _state([1, 0, 0, 0, 0, 0, 0, 0, 0], AIPlayer.HARD)
	state["target"] = 99
	state["shifts_left"] = {1: 0, 2: 0}
	var profile: Dictionary = AIPlayer.PROFILES[AIPlayer.HARD]
	var move := {"type": "place", "index": 4}
	var plain := AIPlayer.score_move(state, move, profile)
	state["tiles"] = ["", "", "", "", "fire", "", "", "", ""]
	_expect_true(AIPlayer.score_move(state, move, profile) < plain, "a fire tile should be worth less")

func test_simulates_terrain_in_slides() -> void:
	var state := _state([0, 2, 0, 0, 0, 0, 0, 0, 0], AIPlayer.MEDIUM)
	state["tiles"] = ["pit", "", "", "", "", "", "", "", ""]
	var after := AIPlayer.apply_move(state, {"type": "shift", "dir": "left"})
	_expect_eq(after.count(2), 0, "the AI's look-ahead should see O slide into the pit")

# ---------------------------------------------------------------------------
# Rivals and boss rules
# ---------------------------------------------------------------------------

func test_gravity_only_offers_resting_cells() -> void:
	var state := _state([0, 0, 0, 0, 0, 0, 1, 0, 0], AIPlayer.HARD)
	state["gravity"] = true
	var places: Array = []
	for move in AIPlayer.legal_moves(state):
		if String(move["type"]) == "place":
			places.append(int(move["index"]))
	places.sort()
	_expect_eq(str(places), str([3, 7, 8]), "under gravity only resting cells can be played")

# X has 0 and 1, but 2 is floating (nothing under it), so X can't take it
# next turn: under gravity that's no threat yet.
func test_gravity_ignores_floating_threats() -> void:
	var board := [1, 1, 0, 2, 2, 0, 1, 2, 0]
	var state := _state(board, AIPlayer.MEDIUM)
	var claimed := {1: {}, 2: {}}
	var points := {1: 0, 2: 0}
	_expect_true(bool(AIPlayer.best_reply(state, board, claimed, points, 1, false)["wins"]),
		"without gravity, X can win at 2")
	state["gravity"] = true
	_expect_false(bool(AIPlayer.best_reply(state, board, claimed, points, 1, false)["wins"]),
		"with gravity, 2 is out of X's reach for now")

# X threatens both the top row (at 2) and the left column (at 6), and one
# placement can't stop both. A steal can: taking X's corner breaks both
# threats, and taking 3 even completes O's own middle row. Either way the
# Thief should reach for its steal, and come out of it safe.
func test_thief_steals_to_break_a_fork() -> void:
	var state := _state([1, 1, 0, 1, 2, 2, 0, 0, 0], AIPlayer.MEDIUM)
	state["steals_left"] = 1
	state["shifts_left"] = {1: 0, 2: 0}
	for s in SEEDS:
		var move := AIPlayer.choose_move(state, _rng(s))
		_expect_eq(String(move.get("type", "")), "steal", "seed %d should steal its way out of the fork" % s)
		var after := AIPlayer.apply_move(state, move)
		var won := int(GameLogic.resolve_round(after, state["patterns"], state["claimed"],
			state["round_points"], true, 3, 2)["winner"]) == 2
		_expect_true(won or AIPlayer.threat_cells(after, state["patterns"], state["claimed"], 1).is_empty(),
			"seed %d's steal (%s) should win or leave X no winning cell" % [s, str(move)])

# With nothing at stake the steal is worth keeping for later.
func test_thief_saves_its_steal_otherwise() -> void:
	var state := _state([1, 0, 0, 0, 0, 0, 0, 0, 0], AIPlayer.HARD)
	state["steals_left"] = 1
	for s in SEEDS:
		_expect_true(String(AIPlayer.choose_move(state, _rng(s))["type"]) != "steal",
			"seed %d shouldn't spend the steal on the opening move" % s)

func test_cheaper_arrows_for_the_shifter() -> void:
	var state := _state([1, 0, 0, 0, 2, 0, 0, 0, 0], AIPlayer.MEDIUM)
	var shift := {"type": "shift", "dir": "down"}
	var normal := AIPlayer.score_move(state, shift, AIPlayer.PROFILES[AIPlayer.MEDIUM])
	state["shift_cost"] = 1.5
	var cheap := AIPlayer.score_move(state, shift, AIPlayer.PROFILES[AIPlayer.MEDIUM])
	_expect_eq(snappedf(cheap - normal, 0.01), AIPlayer.SHIFT_COST - 1.5,
		"a cheaper arrow should score that much higher")

# ---------------------------------------------------------------------------
# Strength
# ---------------------------------------------------------------------------

# Hard as O should beat Easy as X most of the time, despite X moving first.
# The seeds are fixed, so this is deterministic. It's the 4x4 board as runs
# play it, 4 in a row: with 3 in a row, moving first is worth too much for ten
# games to show who's stronger (over 300, Hard won under 70%; here, about 90%).
func test_hard_beats_easy() -> void:
	var patterns := GameLogic.build_patterns(4, 4, 4, {
		"line": {"enabled": true, "points": 3},
		"square": {"enabled": true, "points": 2},
		"diamond": {"enabled": true, "points": 2},
	})
	var hard_wins := 0
	var games := 10
	for g in range(games):
		if _play_out(4, 4, patterns, 6, AIPlayer.EASY, AIPlayer.HARD, 100 + g) == 2:
			hard_wins += 1
	_expect_true(hard_wins >= 8,
		"Hard should win at least 8 of %d games against Easy, won %d" % [games, hard_wins])

# Play a points-mode round between two AIs, following the same move rules as
# Main.gd. Returns the winner (1, 2, or -1 for a draw).
func _play_out(cols: int, rows: int, patterns: Array, target: int,
		x_level: int, o_level: int, seed_value: int) -> int:
	var board: Array = []
	board.resize(cols * rows)
	board.fill(0)
	var claimed := {1: {}, 2: {}}
	var points := {1: 0, 2: 0}
	var shifts := {1: 3, 2: 3}
	var rng := _rng(seed_value)
	var mover := 1
	for _turn in range(200):
		var move := AIPlayer.choose_move({
			"board": board, "cols": cols, "rows": rows, "patterns": patterns,
			"claimed": claimed, "round_points": points, "points_mode": true,
			"target": target, "player": mover, "shifts_left": shifts,
			"arrows_end_turn": true,
			"difficulty": x_level if mover == 1 else o_level,
		}, rng)
		if String(move["type"]) == "shift":
			shifts[mover] -= 1
			var trips := BoardMotion.shift_moves(board, cols, rows, String(move["dir"]))
			board = BoardMotion.board_after(trips, board.size())
			claimed = GameLogic.carry_claims(claimed, BoardMotion.moved_cells(trips))
		else:
			board[int(move["index"])] = mover
		var r := GameLogic.resolve_round(board, patterns, claimed, points, true, target, mover, [],
			{"shifts_left": shifts, "cols": cols, "rows": rows, "next": 3 - mover})
		points = r["points"]
		claimed = r["claimed"]
		if int(r["winner"]) != 0:
			return int(r["winner"])
		mover = int(r["turn"]) if int(r["turn"]) != 0 else 3 - mover
	failures.append("an AI-vs-AI game ran 200 turns without finishing")
	return 0

# ---------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------

func _lines_3x3() -> Array:
	return GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})

# A 3x3, lines-only, points-mode round with O (2) to move and a target of 3,
# so completing any line wins.
func _state(board: Array, level: int) -> Dictionary:
	return {
		"board": board,
		"cols": 3,
		"rows": 3,
		"patterns": _lines_3x3(),
		"claimed": {1: {}, 2: {}},
		"round_points": {1: 0, 2: 0},
		"points_mode": true,
		"target": 3,
		"player": 2,
		"shifts_left": {1: 3, 2: 3},
		"arrows_end_turn": true,
		"difficulty": level,
	}

func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

# After O plays `move`, X (1) must have no placement that completes a line.
func _expect_no_winning_reply(state: Dictionary, move: Dictionary, msg: String) -> void:
	if move.is_empty():
		failures.append("%s (no move chosen)" % msg)
		return
	var after := AIPlayer.apply_move(state, move)
	var threats := AIPlayer.threat_cells(after, state["patterns"], state["claimed"], 1)
	if not threats.is_empty():
		failures.append("%s (after %s, X can still win at %s)" % [msg, str(move), str(threats.keys())])

# ---------------------------------------------------------------------------
# Notakto
# ---------------------------------------------------------------------------

# Known results: the first player wins on an odd number of boards, and on one
# board only by opening in the center.
func test_notakto_is_solved() -> void:
	for boards in [1, 2, 3]:
		var empty: Array = []
		empty.resize(boards)
		empty.fill(0)
		if NotaktoAI.mover_wins(empty) != (boards % 2 == 1):
			failures.append("Notakto on %d boards has the wrong winner" % boards)
	for cell in range(9):
		if NotaktoAI.mover_wins([1 << cell]) != (cell != 4):
			failures.append("opening Notakto on cell %d has the wrong result" % cell)

# From a won start, Hard beats anyone; so does Hard going second on two boards.
func test_notakto_hard_never_slips() -> void:
	for boards in [1, 2, 3]:
		var hard := 1 if boards % 2 == 1 else 2
		for other in [AIPlayer.EASY, AIPlayer.MEDIUM, AIPlayer.HARD]:
			for s in SEEDS:
				var levels := {hard: AIPlayer.HARD, 3 - hard: other}
				if _play_notakto(boards, levels, _rng(s)) != hard:
					failures.append("Hard lost Notakto on %d boards to level %d, seed %d" % [boards, other, s])

# Plays a game out and returns the winner, checking every move on the way.
func _play_notakto(boards: int, levels: Dictionary, rng: RandomNumberGenerator, arrows: int = 0) -> int:
	var tiles := GameLogic.notakto_tiles(boards)
	var patterns := GameLogic.apply_tiles(GameLogic.build_patterns(
		GameLogic.notakto_cols(boards), 3, 3, {"line": {"enabled": true, "points": 3}}), tiles)
	var board: Array = []
	board.resize(tiles.size())
	board.fill(0)
	var left := {1: arrows, 2: arrows}
	var player := 1
	while true:
		var move := AIPlayer.choose_move(
			{"board": board, "notakto_boards": boards, "difficulty": levels[player],
				"player": player, "shifts_left": left, "arrows_end_turn": true}, rng)
		if move.get("type", "") == "shift":
			var ground := GameLogic.notakto_slide_tiles(tiles, GameLogic.notakto_dead(board, patterns, boards).keys(), boards)
			var slid := GameLogic.shift_board(board, GameLogic.notakto_cols(boards), 3, move["dir"], [], ground)
			if left[player] < 1 or slid == board:
				failures.append("a pointless or unpaid Notakto shift")
				return 0
			left[player] -= 1
			board = slid
			player = 3 - player
			continue
		var index := int(move.get("index", -1))
		if index < 0 or board[index] != 0 or not GameLogic.is_open(tiles, index) \
				or GameLogic.notakto_dead(board, patterns, boards).has(GameLogic.notakto_board_of(index, boards)):
			failures.append("an illegal Notakto move: %s" % str(move))
			return 0
		board[index] = 1
		var winner := int(GameLogic.resolve_notakto(board, patterns, boards, player)["winner"])
		if winner != 0:
			return winner
		player = 3 - player
	return 0

# Easy and Medium lose some, but never pick a move they can't make.
func test_notakto_moves_are_legal() -> void:
	for s in SEEDS:
		for boards in [1, 2, 3]:
			_play_notakto(boards, {1: AIPlayer.EASY, 2: AIPlayer.MEDIUM}, _rng(s))

# On one board with an arrow each, Hard finds the win wherever a plain search
# of the real rules says there is one.
func test_notakto_arrows_match_brute_force() -> void:
	var patterns := _notakto_lines()
	for ends_turn in [true, false]:
		var known: Dictionary = {}
		for mask in range(0, 512, 5):
			var board: Array = range(9).map(func(i): return 1 if mask & (1 << i) else 0)
			if not GameLogic.notakto_dead(board, patterns, 1).is_empty():
				continue
			for left in [{1: 1, 2: 1}, {1: 0, 2: 1}, {1: 1, 2: 0}]:
				if not _brute_wins(board, left, 1, ends_turn, patterns, known):
					continue
				var move := AIPlayer.choose_move({"board": board, "notakto_boards": 1, "player": 1,
					"difficulty": AIPlayer.HARD, "shifts_left": left, "arrows_end_turn": ends_turn}, _rng(mask))
				if not _brute_wins_by(board, move, left, 1, ends_turn, patterns, known):
					failures.append("Hard missed a win: %s, arrows %s, ends turn %s, played %s" % [
						str(board), str(left), ends_turn, str(move)])

func _notakto_lines() -> Array:
	return GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})

func _brute_wins(board: Array, left: Dictionary, player: int, ends_turn: bool, patterns: Array, known: Dictionary) -> bool:
	var key := str([board, left[1], left[2], player])
	if not known.has(key):
		var moves: Array = range(9).filter(func(i): return board[i] == 0).map(func(i): return {"type": "place", "index": i})
		if left[player] > 0:
			for direction in GameLogic.SHIFT_DIRECTIONS:
				moves.append({"type": "shift", "dir": direction})
		known[key] = moves.any(func(move): return _brute_wins_by(board, move, left, player, ends_turn, patterns, known))
	return known[key]

func _brute_wins_by(board: Array, move: Dictionary, left: Dictionary, player: int, ends_turn: bool, patterns: Array, known: Dictionary) -> bool:
	if move["type"] == "shift":
		var fewer := left.duplicate()
		fewer[player] -= 1
		var slid := GameLogic.shift_board(board, 3, 3, move["dir"])
		if not ends_turn:
			return _brute_wins(slid, fewer, player, ends_turn, patterns, known)
		return not _brute_wins(slid, fewer, 3 - player, ends_turn, patterns, known)
	var after := board.duplicate()
	after[move["index"]] = 1
	if int(GameLogic.resolve_notakto(after, patterns, 1, player)["winner"]) != 0:
		return false
	return not _brute_wins(after, left, 3 - player, ends_turn, patterns, known)

# On every number of boards, games with arrows stay legal and reach an end.
# Hard comes out well ahead of Easy going first or second.
func test_notakto_plays_out_with_arrows() -> void:
	var won := 0
	var games := 0
	for boards in [1, 2, 3]:
		for s in [1, 2]:
			for hard in [1, 2]:
				games += 1
				var winner := _play_notakto(boards, {hard: AIPlayer.HARD, 3 - hard: AIPlayer.EASY}, _rng(s), 2)
				won += 1 if winner == hard else 0
	if won < games - 2:
		failures.append("Hard won only %d of %d Notakto games with arrows" % [won, games])

func _expect_place(move: Dictionary, index: int, msg: String) -> void:
	if String(move.get("type", "")) != "place" or int(move.get("index", -1)) != index:
		failures.append("%s (expected place at %d, got %s)" % [msg, index, str(move)])

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)

# A mid-game board for each way of thinking: AIPlayer's and Notakto's, with and
# without arrows.
func _thinking_states() -> Array:
	var arrows := _state([1, 0, 0, 0, 2, 0, 0, 0, 1], AIPlayer.HARD)
	arrows["shifts_left"] = {1: 2, 2: 2}
	var notakto := {"board": [1, 0, 0, 0, 0, 0, 0, 0, 0], "notakto_boards": 1, "player": 2,
		"difficulty": AIPlayer.HARD, "shifts_left": {1: 0, 2: 0}, "arrows_end_turn": true}
	var sliding := notakto.duplicate()
	sliding["shifts_left"] = {1: 1, 2: 1}
	return [arrows, notakto, sliding]

func test_pausing_does_not_change_the_answer() -> void:
	var pauses := [0]
	var pause := func() -> bool:
		pauses[0] += 1
		return true
	for state in _thinking_states():
		for s in SEEDS:
			var before: int = pauses[0]
			_expect_eq(AIPlayer.think_move.call(state, _rng(s), pause), AIPlayer.choose_move(state, _rng(s)),
				"seed %d: pausing shouldn't change the move" % s)
			_expect_true(pauses[0] > before, "it should have paused")
	var items := {"eraser": 1, "convert": 1, "double_move": 1}
	var state: Dictionary = _thinking_states()[0]
	for s in SEEDS:
		_expect_eq(AIPlayer.think_item.call(state, items, _rng(s), pause),
			AIPlayer.think_item.call(state, items, _rng(s), Callable()),
			"seed %d: pausing shouldn't change the item" % s)

# Told to stop at any pause, it has no move and no item.
func test_giving_up_part_way() -> void:
	for at in [1, 2, 4]:
		var left := [0]
		var pause := func() -> bool:
			left[0] -= 1
			return left[0] > 0
		for state in _thinking_states():
			left[0] = at
			_expect_eq(AIPlayer.think_move.call(state, _rng(1), pause), {}, "given up at pause %d" % at)
		left[0] = at
		_expect_eq(AIPlayer.think_item.call(_thinking_states()[0], {"convert": 1}, _rng(1), pause), {},
			"no item when given up at pause %d" % at)

# The shortcut for big boards has to agree with playing each move out: on random
# boards, with shared claim keys, shapes only one side scores, and terrain.
func test_a_survey_scores_the_same() -> void:
	var quick := 0
	for s in range(24):
		var rng := _rng(s)
		var config := {"line": {"enabled": true, "points": 3}}
		for kind in ["square", "corners", "edges", "l_shape", "knight"]:
			config[kind] = {"enabled": rng.randf() < 0.5, "points": rng.randi_range(1, 4), "count": 3}
		var patterns := GameLogic.build_patterns(4, 4, 3, config, 1) + GameLogic.build_patterns(4, 4, 3, config, 2) \
			if s % 2 == 0 else GameLogic.build_patterns(4, 4, 3, config)
		var tiles := GameLogic.scatter_tiles(16, {"wall": 1, "trap": 1, "gold": 1}, rng) if s % 3 == 0 else []
		patterns = GameLogic.apply_tiles(patterns, tiles)
		var state := _state([], AIPlayer.HARD)
		var board: Array = []
		board.resize(16)
		board.fill(0)
		var side := 1
		state.merge({"board": board, "cols": 4, "rows": 4, "patterns": patterns, "tiles": tiles, "target": 99,
			"claimed": {1: {}, 2: {}}, "round_points": {1: 0, 2: 0}, "gravity": s % 5 == 0,
			"shifts_left": {1: 1, 2: 1}}, true)
		for turn in range(rng.randi_range(2, 10)):
			var i := rng.randi_range(0, 15)
			if board[i] != 0 or not GameLogic.is_open(tiles, i):
				continue
			board[i] = side
			var result := GameLogic.resolve_round(
				board, patterns, state["claimed"], state["round_points"], true, 99, side, tiles)
			state["claimed"] = result["claimed"]
			state["round_points"] = result["points"]
			side = 3 - side
		state["player"] = side
		var survey := AIPlayer.Survey.new()
		survey.prepare.call(state, Callable())
		for move in AIPlayer.legal_moves(state):
			if String(move["type"]) != "place" or not survey.covers(int(move["index"])):
				continue
			quick += 1
			var full := AIPlayer.score_move(state, move, AIPlayer.PROFILES[AIPlayer.HARD])
			var short := AIPlayer.score_move(state, move, AIPlayer.PROFILES[AIPlayer.HARD], true, true, survey)
			_expect_true(absf(full - short) < 0.0001, "seed %d, %s: %f in full, %f surveyed" % [s, move, full, short])
	_expect_true(quick > 50, "the shortcut should have been used: %d" % quick)

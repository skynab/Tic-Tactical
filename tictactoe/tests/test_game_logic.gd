extends RefCounted

# Unit tests for GameLogic.gd. Each test appends a human-readable failure
# message to `failures` when an assertion doesn't hold; an empty list means
# everything passed. The tests stay pure — they only call GameLogic's static
# methods, so no scene tree or nodes are needed.

var failures: Array = []

func run_all() -> Array:
	failures = []
	test_daily_puzzles()
	test_uneven_targets()
	test_win_lines_3x3()
	test_win_lines_4x4_with_squares_and_diamonds()
	test_win_lines_mnk_5x5_k3()
	test_win_lines_rectangular_3x4_k3()
	test_win_lines_k_too_large_returns_empty()
	test_corner_indices_square()
	test_corner_indices_rectangular()
	test_check_winner_row()
	test_check_winner_column()
	test_check_winner_diagonal()
	test_check_winner_draw()
	test_check_winner_in_progress()
	test_check_winner_4x4_square()
	test_check_winner_4x4_diamond()
	# Scored win patterns
	test_edge_indices()
	test_edge_indices_tiny_board()
	test_combination_count()
	test_combinations()
	test_make_pattern_shape()
	test_make_pattern_id_is_order_independent()
	test_line_patterns_carry_points()
	test_corners_patterns()
	test_edge_patterns_3x3()
	test_edge_patterns_availability()
	test_edge_patterns_unavailable_returns_empty()
	test_square_and_diamond_patterns()
	test_build_patterns_honors_config()
	test_build_patterns_defaults_to_disabled()
	test_build_patterns_dedupes_identical_shapes()
	test_pattern_accessors_handle_bare_arrays()
	test_pattern_owner()
	test_is_board_full()
	test_check_winner_accepts_scored_patterns()
	test_completed_patterns()
	test_collect_unclaimed_basic()
	test_collect_unclaimed_dedupes_shared_claim_key()
	test_collect_unclaimed_skips_already_claimed()
	test_collect_unclaimed_is_per_player()
	test_collect_unclaimed_prefers_higher_points_per_key()
	test_total_points()
	# Shared rulebook (used by Main.gd and the computer opponent)
	test_shift_board_each_direction()
	test_shift_board_leaves_input_alone()
	test_shift_board_one_line()
	test_resolve_round_points_mode_banks_and_continues()
	test_resolve_round_points_mode_target_wins()
	test_resolve_round_both_hit_target_tie_goes_to_mover()
	test_resolve_round_full_board_goes_to_points_leader()
	test_resolve_round_classic_prefers_best_pattern()
	test_resolve_round_does_not_modify_inputs()
	# Run additions: reward shapes, per-player shapes, Wraparound, Rotate
	test_reward_shape_counts()
	test_overlapping_reward_shapes_pay_once()
	test_separate_reward_shapes_each_pay()
	test_rebuilt_shapes_pay_again()
	test_score_once_pays_each_place_once()
	test_score_once_side_squares()
	test_sliding_a_paid_shape_pays_nothing()
	test_sliding_into_a_new_shape_pays()
	test_leftover_marks_dont_pay_on_their_own()
	test_full_board_plays_on_while_arrows_are_left()
	test_build_patterns_includes_reward_shapes()
	test_knight_shape()
	test_player_tagged_patterns_only_complete_for_their_owner()
	test_shift_board_wraparound()
	test_rotate_board()
	# Terrain tiles
	test_shift_stops_at_walls()
	test_shift_into_pits_and_gaps()
	test_ice_keeps_pieces_sliding()
	test_bolted_pieces_hold()
	test_wraparound_needs_room()
	test_apply_tiles()
	test_board_full_ignores_closed_cells()
	test_rotate_loses_pieces_on_closed_cells()
	# Rival and boss-rule helpers
	test_mirror_cell()
	test_drop_cell()
	test_landing_cells()
	test_is_diagonal_line()
	test_drop_blocked()
	# BoardMotion: the trips the board's animations and arrow preview draw
	test_board_motion_matches_shift_board()
	test_board_motion_trips()
	test_board_motion_wraparound()
	test_drop_path_matches_drop_cell()
	test_rotate_moves_match_rotate_board()
	test_scatter_tiles()
	test_notakto_boards_side_by_side()
	test_notakto_verdicts()
	test_notakto_slides()
	return failures

# ---------------------------------------------------------------------------
# generate_win_lines
# ---------------------------------------------------------------------------

# Classic 3x3: 3 rows + 3 cols + 2 diagonals = 8 winning lines.
# Each daily puzzle's solution scores its goal with the last move and not before,
# whichever way it's turned. (That no other does better is find_puzzles.gd's job.)
func test_daily_puzzles() -> void:
	for at in range(DailyPuzzles.LIST.size()):
		for way in range(DailyPuzzles.TURNS):
			var puzzle := DailyPuzzles.turned(DailyPuzzles.LIST[at], way)
			var size := Puzzles.cols(puzzle)
			var tiles := Puzzles.tiles_of(puzzle)
			var patterns := GameLogic.apply_tiles(GameLogic.build_patterns(size, size, puzzle["k"], Puzzles.config_of(puzzle), 1), tiles)
			var board := Puzzles.board_of(puzzle)
			var ok: bool = GameLogic.completed_patterns(board, patterns).is_empty() and puzzle["solution"].size() == puzzle["moves"]
			var arrows := 0
			var state := {"claimed": {1: {}, 2: {}}, "points": {1: 0, 2: 0}}
			for move in puzzle["solution"]:
				ok = ok and state["points"][1] < puzzle["goal"]
				if move is String:
					arrows += 1
					state["claimed"] = GameLogic.carry_claims(state["claimed"], BoardMotion.moved_cells(
						BoardMotion.shift_moves(board, size, size, move, [], tiles)))
					board = GameLogic.shift_board(board, size, size, move, [], tiles)
				else:
					ok = ok and board[move] == 0 and GameLogic.is_open(tiles, move)
					board[move] = 1
				state = GameLogic.resolve_round(board, patterns, state["claimed"], state["points"], true, 999, 1, tiles)
			_expect_true(ok and state["points"][1] == puzzle["goal"] and arrows > 0 and arrows <= puzzle["arrows"],
				"daily puzzle %d, turned %d, should come to %d, not %d" % [at, way, puzzle["goal"], state["points"][1]])
	_expect_eq(DailyPuzzles.for_day("2027-01-01"), DailyPuzzles.for_day("2027-01-01"), "a day's puzzle stays the same")
	_expect_true(DailyPuzzles.for_day("2027-01-01")["board"] != DailyPuzzles.for_day("2027-01-02")["board"], "and the next day's is another")
	_expect_eq(DailyPuzzles.LIST[0].get("name", ""), "", "turning one leaves the list alone")

func test_win_lines_3x3() -> void:
	var lines := GameLogic.generate_win_lines(3, 3, 3, false)
	_expect_eq(lines.size(), 8, "3x3 should produce 8 winning lines")
	# Spot-check the two main diagonals are present.
	_expect_contains(lines, [0, 4, 8], "3x3 main diagonal missing")
	_expect_contains(lines, [2, 4, 6], "3x3 anti-diagonal missing")

# 4x4 preset with k=4 plus squares and diamonds:
#   4 rows + 4 cols + 2 main diagonals + 9 2x2 squares + 4 diamonds = 23 lines.
func test_win_lines_4x4_with_squares_and_diamonds() -> void:
	var lines := GameLogic.generate_win_lines(4, 4, 4, true)
	_expect_eq(lines.size(), 23, "4x4 with squares+diamonds should produce 23 lines")
	# Top-left 2x2 square.
	_expect_contains(lines, [0, 1, 4, 5], "4x4 top-left 2x2 square missing")
	# Diamond around center cell (1, 1) = index 5.
	_expect_contains(lines, [1, 4, 6, 9], "4x4 diamond around index 5 missing")

# 5x5 MNK with k=3: lots of short lines. Just sanity check nonzero + some
# specific entries to guard against accidental regressions.
func test_win_lines_mnk_5x5_k3() -> void:
	var lines := GameLogic.generate_win_lines(5, 5, 3, false)
	# 5 rows * 3 horizontal windows = 15
	# 5 cols * 3 vertical windows = 15
	# 3 * 3 = 9 down-right diagonals, same for down-left = 18
	# Total: 48.
	_expect_eq(lines.size(), 48, "5x5 k=3 should produce 48 winning lines")
	# First row's left window: [0, 1, 2].
	_expect_contains(lines, [0, 1, 2], "5x5 k=3 first-row window missing")

# Rectangular 3 cols x 4 rows with k=3: verifies the generator handles
# non-square boards without special-casing.
func test_win_lines_rectangular_3x4_k3() -> void:
	var lines := GameLogic.generate_win_lines(3, 4, 3, false)
	# rows=4, cols=3:
	#   horizontal: rows(4) * (cols-k+1=1) = 4
	#   vertical:   (rows-k+1=2) * cols(3) = 6
	#   down-right: (rows-k+1=2) * (cols-k+1=1) = 2
	#   down-left:  (rows-k+1=2) * (cols-k+1=1) = 2
	# Total: 14.
	_expect_eq(lines.size(), 14, "3x4 k=3 should produce 14 winning lines")

# When k exceeds both dimensions the result should be empty — there are no
# possible winning lines.
func test_win_lines_k_too_large_returns_empty() -> void:
	var lines := GameLogic.generate_win_lines(3, 3, 4, false)
	_expect_eq(lines.size(), 0, "k > max dim should yield no lines")

# ---------------------------------------------------------------------------
# corner_indices
# ---------------------------------------------------------------------------

func test_corner_indices_square() -> void:
	_expect_array_eq(GameLogic.corner_indices(3, 3), [0, 2, 6, 8], "3x3 corners wrong")
	_expect_array_eq(GameLogic.corner_indices(4, 4), [0, 3, 12, 15], "4x4 corners wrong")

# Rectangular board: cols=5, rows=3 → top row = [0..4], bottom row = [10..14].
func test_corner_indices_rectangular() -> void:
	_expect_array_eq(GameLogic.corner_indices(5, 3), [0, 4, 10, 14], "5x3 corners wrong")

# ---------------------------------------------------------------------------
# check_winner
# ---------------------------------------------------------------------------

# Returns a fresh empty 3x3 board (9 zeros).
func _empty_3x3() -> Array:
	return [0, 0, 0, 0, 0, 0, 0, 0, 0]

# X takes the top row.
func test_check_winner_row() -> void:
	var board := _empty_3x3()
	board[0] = 1; board[1] = 1; board[2] = 1
	var lines := GameLogic.generate_win_lines(3, 3, 3, false)
	_expect_eq(GameLogic.check_winner(board, lines), 1, "row win should return 1 (X)")

# O takes the left column.
func test_check_winner_column() -> void:
	var board := _empty_3x3()
	board[0] = 2; board[3] = 2; board[6] = 2
	var lines := GameLogic.generate_win_lines(3, 3, 3, false)
	_expect_eq(GameLogic.check_winner(board, lines), 2, "column win should return 2 (O)")

# X takes the main diagonal.
func test_check_winner_diagonal() -> void:
	var board := _empty_3x3()
	board[0] = 1; board[4] = 1; board[8] = 1
	var lines := GameLogic.generate_win_lines(3, 3, 3, false)
	_expect_eq(GameLogic.check_winner(board, lines), 1, "diagonal win should return 1 (X)")

# Full board with no winner → draw (-1).
func test_check_winner_draw() -> void:
	# X O X
	# X O O
	# O X X   — no 3-in-a-row anywhere.
	var board := [1, 2, 1, 1, 2, 2, 2, 1, 1]
	var lines := GameLogic.generate_win_lines(3, 3, 3, false)
	_expect_eq(GameLogic.check_winner(board, lines), -1, "full board with no winner should be a draw")

# Board in progress (has empties, no winner) → 0.
func test_check_winner_in_progress() -> void:
	var board := _empty_3x3()
	board[0] = 1; board[4] = 2
	var lines := GameLogic.generate_win_lines(3, 3, 3, false)
	_expect_eq(GameLogic.check_winner(board, lines), 0, "in-progress board should return 0")

# 4x4 square win: X occupies the top-left 2x2.
func test_check_winner_4x4_square() -> void:
	var board: Array = []
	board.resize(16)
	for i in range(16):
		board[i] = 0
	board[0] = 1; board[1] = 1; board[4] = 1; board[5] = 1
	var lines := GameLogic.generate_win_lines(4, 4, 4, true)
	_expect_eq(GameLogic.check_winner(board, lines), 1, "4x4 2x2-square win should return 1 (X)")

# 4x4 diamond win: O on the four neighbors of center cell (1, 1) = index 5.
# Neighbors: above=1, left=4, right=6, below=9.
func test_check_winner_4x4_diamond() -> void:
	var board: Array = []
	board.resize(16)
	for i in range(16):
		board[i] = 0
	board[1] = 2; board[4] = 2; board[6] = 2; board[9] = 2
	var lines := GameLogic.generate_win_lines(4, 4, 4, true)
	_expect_eq(GameLogic.check_winner(board, lines), 2, "4x4 diamond win should return 2 (O)")

# ---------------------------------------------------------------------------
# Scored win patterns — cell sets carrying a point value, plus the claim
# bookkeeping that stops a player from farming the same shape twice.
# ---------------------------------------------------------------------------

# Non-corner border cells. 3x3 → the four edge midpoints; 4x4 → eight cells.
func test_edge_indices() -> void:
	_expect_array_eq(GameLogic.edge_indices(3, 3), [1, 3, 5, 7], "3x3 edge cells wrong")
	_expect_array_eq(
		GameLogic.edge_indices(4, 4), [1, 2, 4, 7, 8, 11, 13, 14], "4x4 edge cells wrong")
	# Rectangular: cols=5, rows=3. Top row 1,2,3; middle 5,9; bottom 11,12,13.
	_expect_array_eq(
		GameLogic.edge_indices(5, 3), [1, 2, 3, 5, 9, 11, 12, 13], "5x3 edge cells wrong")

# A 2x2 board is all corners, so there are no side squares at all.
func test_edge_indices_tiny_board() -> void:
	_expect_eq(GameLogic.edge_indices(2, 2).size(), 0, "2x2 should have no edge cells")

func test_combination_count() -> void:
	_expect_eq(GameLogic.combination_count(4, 3), 4, "C(4,3) should be 4")
	_expect_eq(GameLogic.combination_count(8, 3), 56, "C(8,3) should be 56")
	_expect_eq(GameLogic.combination_count(5, 0), 1, "C(5,0) should be 1")
	_expect_eq(GameLogic.combination_count(5, 5), 1, "C(5,5) should be 1")
	_expect_eq(GameLogic.combination_count(3, 4), 0, "C(3,4) should be 0")
	_expect_eq(GameLogic.combination_count(40, 8), 76904685, "C(40,8) wrong")

func test_combinations() -> void:
	var combos := GameLogic.combinations([1, 3, 5, 7], 3)
	_expect_eq(combos.size(), 4, "4 choose 3 should give 4 combinations")
	_expect_contains(combos, [1, 3, 5], "combination [1,3,5] missing")
	_expect_contains(combos, [1, 3, 7], "combination [1,3,7] missing")
	_expect_contains(combos, [1, 5, 7], "combination [1,5,7] missing")
	_expect_contains(combos, [3, 5, 7], "combination [3,5,7] missing")
	# Edge cases: k=0 yields one empty subset, k>n yields nothing.
	_expect_eq(GameLogic.combinations([1, 2], 0).size(), 1, "k=0 should give one empty subset")
	_expect_eq(GameLogic.combinations([1, 2], 3).size(), 0, "k>n should give no subsets")

func test_make_pattern_shape() -> void:
	var pattern := GameLogic.make_pattern(GameLogic.KIND_CORNERS, [0, 2, 6, 8], 2)
	_expect_eq(String(pattern["kind"]), GameLogic.KIND_CORNERS, "pattern kind wrong")
	_expect_array_eq(pattern["cells"], [0, 2, 6, 8], "pattern cells wrong")
	_expect_eq(int(pattern["points"]), 2, "pattern points wrong")
	_expect_eq(String(pattern["id"]), "corners:0,2,6,8", "pattern id wrong")
	# With no explicit claim key, a pattern claims under its own id.
	_expect_eq(String(pattern["claim"]), "corners:0,2,6,8", "pattern claim key should default to id")
	_expect_eq(GameLogic.pattern_name(pattern), "Four corners", "pattern name wrong")

# Ids are built from sorted cells, so the same shape described in a different
# order produces the same id — that's what makes claim tracking reliable.
func test_make_pattern_id_is_order_independent() -> void:
	var a := GameLogic.make_pattern(GameLogic.KIND_LINE, [2, 4, 6], 3)
	var b := GameLogic.make_pattern(GameLogic.KIND_LINE, [6, 4, 2], 3)
	_expect_eq(String(a["id"]), String(b["id"]), "reordered cells should give the same id")

func test_line_patterns_carry_points() -> void:
	var patterns := GameLogic.line_patterns(3, 3, 3, 7)
	_expect_eq(patterns.size(), 8, "3x3 k=3 should give 8 line patterns")
	for pattern in patterns:
		if GameLogic.pattern_points(pattern) != 7:
			failures.append("line pattern should be worth 7, got %d"
				% GameLogic.pattern_points(pattern))
			return

func test_corners_patterns() -> void:
	var patterns := GameLogic.corners_patterns(3, 3, 2)
	_expect_eq(patterns.size(), 1, "corners should produce exactly one pattern")
	_expect_array_eq(GameLogic.pattern_cells(patterns[0]), [0, 2, 6, 8], "corners cells wrong")
	_expect_eq(GameLogic.pattern_points(patterns[0]), 2, "corners points wrong")

# "Any 3 of the side squares" on a 3x3: the four 3-subsets of [1,3,5,7].
# All of them share one claim key so the condition pays once per round.
func test_edge_patterns_3x3() -> void:
	var patterns := GameLogic.edge_patterns(3, 3, 3, 1)
	_expect_eq(patterns.size(), 4, "3x3 'any 3 sides' should give 4 patterns")
	_expect_contains(_cells_of(patterns), [1, 3, 5], "edge subset [1,3,5] missing")
	for pattern in patterns:
		if GameLogic.pattern_claim_key(pattern) != GameLogic.KIND_EDGES:
			failures.append("edge patterns should share the '%s' claim key, got '%s'"
				% [GameLogic.KIND_EDGES, GameLogic.pattern_claim_key(pattern)])
			return

func test_edge_patterns_availability() -> void:
	_expect_eq(GameLogic.edge_patterns_available(3, 3, 3), true, "3x3 any-3 should be available")
	# A 3x3 has only four edge cells, so "any 5" is impossible.
	_expect_eq(GameLogic.edge_patterns_available(3, 3, 5), false, "3x3 any-5 should be unavailable")
	# 12x12 has 40 edge cells; C(40,8) is ~77 million, way over the cap.
	_expect_eq(
		GameLogic.edge_patterns_available(12, 12, 8), false, "12x12 any-8 should exceed the cap")
	_expect_eq(GameLogic.edge_combination_count(4, 4, 3), 56, "4x4 any-3 should be 56 combinations")

func test_edge_patterns_unavailable_returns_empty() -> void:
	_expect_eq(GameLogic.edge_patterns(3, 3, 5, 1).size(), 0, "impossible count should give no patterns")
	_expect_eq(GameLogic.edge_patterns(12, 12, 8, 1).size(), 0, "over-cap count should give no patterns")

func test_square_and_diamond_patterns() -> void:
	_expect_eq(GameLogic.square_patterns(4, 4, 2).size(), 9, "4x4 should have 9 2x2 squares")
	_expect_eq(GameLogic.diamond_patterns(4, 4, 2).size(), 4, "4x4 should have 4 diamonds")
	# A 3x3 has exactly one interior cell, so exactly one diamond.
	_expect_eq(GameLogic.diamond_patterns(3, 3, 2).size(), 1, "3x3 should have 1 diamond")
	_expect_eq(GameLogic.diamond_patterns(2, 2, 2).size(), 0, "2x2 should have no diamonds")

func test_build_patterns_honors_config() -> void:
	# Lines only — same count as the classic 3x3 line set.
	var lines_only := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_LINE: {"enabled": true, "points": 3},
	})
	_expect_eq(lines_only.size(), 8, "lines-only 3x3 should give 8 patterns")

	# Lines + corners + any-3-sides = 8 + 1 + 4 = 13.
	var mixed := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_LINE: {"enabled": true, "points": 3},
		GameLogic.KIND_CORNERS: {"enabled": true, "points": 2},
		GameLogic.KIND_EDGES: {"enabled": true, "points": 1, "count": 3},
	})
	_expect_eq(mixed.size(), 13, "lines+corners+sides 3x3 should give 13 patterns")

	# Point values come from the config, per kind.
	var by_kind: Dictionary = {}
	for pattern in mixed:
		by_kind[String(pattern["kind"])] = GameLogic.pattern_points(pattern)
	_expect_eq(by_kind.get(GameLogic.KIND_LINE, 0), 3, "line points should be 3")
	_expect_eq(by_kind.get(GameLogic.KIND_CORNERS, 0), 2, "corners points should be 2")
	_expect_eq(by_kind.get(GameLogic.KIND_EDGES, 0), 1, "edges points should be 1")

# Kinds absent from the config, or present but not enabled, contribute nothing.
func test_build_patterns_defaults_to_disabled() -> void:
	_expect_eq(GameLogic.build_patterns(3, 3, 3, {}).size(), 0, "empty config should give no patterns")
	var disabled := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_LINE: {"enabled": false, "points": 3},
		GameLogic.KIND_CORNERS: {"enabled": false, "points": 2},
	})
	_expect_eq(disabled.size(), 0, "all-disabled config should give no patterns")

# k=1 makes the line generator emit each single cell four times over (once per
# direction). build_patterns collapses them by id, so a 3x3 yields 9, not 36.
func test_build_patterns_dedupes_identical_shapes() -> void:
	_expect_eq(GameLogic.generate_win_lines(3, 3, 1, false).size(), 36,
		"k=1 generator should emit one line per cell per direction")
	var patterns := GameLogic.build_patterns(3, 3, 1, {
		GameLogic.KIND_LINE: {"enabled": true, "points": 1},
	})
	_expect_eq(patterns.size(), 9, "k=1 should collapse to one pattern per cell")

# The accessors tolerate the older bare-index-array shape, which is what keeps
# check_winner working when handed generate_win_lines output directly.
func test_pattern_accessors_handle_bare_arrays() -> void:
	_expect_array_eq(GameLogic.pattern_cells([0, 1, 2]), [0, 1, 2], "bare array cells wrong")
	_expect_eq(GameLogic.pattern_points([0, 1, 2]), 0, "bare array should be worth 0 points")
	_expect_eq(GameLogic.pattern_id([0, 1, 2]), "0,1,2", "bare array id wrong")
	_expect_eq(GameLogic.pattern_claim_key([0, 1, 2]), "0,1,2", "bare array claim key wrong")

func test_pattern_owner() -> void:
	var board := _empty_3x3()
	var pattern := GameLogic.make_pattern(GameLogic.KIND_CORNERS, [0, 2, 6, 8], 2)
	_expect_eq(GameLogic.pattern_owner(board, pattern), 0, "empty board should have no owner")
	board[0] = 1; board[2] = 1; board[6] = 1
	_expect_eq(GameLogic.pattern_owner(board, pattern), 0, "partial pattern should have no owner")
	board[8] = 1
	_expect_eq(GameLogic.pattern_owner(board, pattern), 1, "completed pattern should be owned by X")
	board[8] = 2
	_expect_eq(GameLogic.pattern_owner(board, pattern), 0, "mixed marks should have no owner")

func test_is_board_full() -> void:
	_expect_eq(GameLogic.is_board_full(_empty_3x3()), false, "empty board is not full")
	_expect_eq(GameLogic.is_board_full([1, 2, 1, 1, 2, 2, 2, 1, 1]), true, "filled board is full")

# check_winner works the same whether it's handed scored patterns or bare
# lines, and an optional condition (corners) can win the round on its own.
func test_check_winner_accepts_scored_patterns() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_LINE: {"enabled": true, "points": 3},
		GameLogic.KIND_CORNERS: {"enabled": true, "points": 2},
	})
	var board := _empty_3x3()
	board[0] = 2; board[2] = 2; board[6] = 2; board[8] = 2
	_expect_eq(GameLogic.check_winner(board, patterns), 2, "four corners should win for O")
	_expect_eq(GameLogic.check_winner(_empty_3x3(), patterns), 0, "empty board should be in progress")

func test_completed_patterns() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_LINE: {"enabled": true, "points": 3},
		GameLogic.KIND_CORNERS: {"enabled": true, "points": 2},
	})
	var board := _empty_3x3()
	# X takes the top row; that completes one line and nothing else.
	board[0] = 1; board[1] = 1; board[2] = 1
	var completed := GameLogic.completed_patterns(board, patterns)
	_expect_eq(completed.size(), 1, "top row should complete exactly one pattern")
	_expect_eq(int(completed[0]["player"]), 1, "top-row pattern should belong to X")
	_expect_eq(GameLogic.pattern_points(completed[0]["pattern"]), 3, "top row should be worth 3")

func test_collect_unclaimed_basic() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_CORNERS: {"enabled": true, "points": 2},
	})
	var board := _empty_3x3()
	board[0] = 1; board[2] = 1; board[6] = 1; board[8] = 1
	var unclaimed := GameLogic.collect_unclaimed(board, patterns, {1: {}, 2: {}})
	_expect_eq(unclaimed.size(), 1, "four corners should be one unclaimed entry")
	_expect_eq(int(unclaimed[0]["player"]), 1, "corners should belong to X")

# Holding all four side squares completes four different 3-subsets, but that's
# one achievement — the shared claim key collapses them into a single payout.
func test_collect_unclaimed_dedupes_shared_claim_key() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_EDGES: {"enabled": true, "points": 1, "count": 3},
	})
	var board := _empty_3x3()
	board[1] = 1; board[3] = 1; board[5] = 1; board[7] = 1
	var unclaimed := GameLogic.collect_unclaimed(board, patterns, {1: {}, 2: {}})
	_expect_eq(unclaimed.size(), 1, "all four sides should pay out once, not four times")
	_expect_eq(GameLogic.total_points(unclaimed, 1), 1, "all four sides should be worth 1 point")

func test_collect_unclaimed_skips_already_claimed() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_EDGES: {"enabled": true, "points": 1, "count": 3},
	})
	var board := _empty_3x3()
	board[1] = 1; board[3] = 1; board[5] = 1
	var claimed := _empty_claims()
	GameLogic.bank(claimed[1], patterns[0])
	_expect_eq(GameLogic.collect_unclaimed(board, patterns, claimed).size(), 0,
		"a banked claim key should not pay again")

# One player's claim must not block the other's.
func test_collect_unclaimed_is_per_player() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		GameLogic.KIND_EDGES: {"enabled": true, "points": 1, "count": 3},
	})
	var board := _empty_3x3()
	board[1] = 2; board[3] = 2; board[5] = 2
	var claimed := _empty_claims()
	GameLogic.bank(claimed[1], patterns[0])
	var unclaimed := GameLogic.collect_unclaimed(board, patterns, claimed)
	_expect_eq(unclaimed.size(), 1, "X's claim should not block O")
	_expect_eq(int(unclaimed[0]["player"]), 2, "the unclaimed entry should belong to O")

# When several patterns share a claim key and complete together, the entry
# that survives dedup is the highest-paying one.
func test_collect_unclaimed_prefers_higher_points_per_key() -> void:
	var patterns := [
		GameLogic.make_pattern(GameLogic.KIND_EDGES, [1, 3], 1, GameLogic.KIND_EDGES),
		GameLogic.make_pattern(GameLogic.KIND_EDGES, [3, 5], 4, GameLogic.KIND_EDGES),
	]
	var board := _empty_3x3()
	board[1] = 1; board[3] = 1; board[5] = 1
	var unclaimed := GameLogic.collect_unclaimed(board, patterns, {1: {}, 2: {}})
	_expect_eq(unclaimed.size(), 1, "shared claim key should give one entry")
	_expect_eq(GameLogic.pattern_points(unclaimed[0]["pattern"]), 4,
		"the higher-paying pattern should win the dedup")

func test_total_points() -> void:
	var entries := [
		{"player": 1, "pattern": GameLogic.make_pattern(GameLogic.KIND_LINE, [0, 1, 2], 3)},
		{"player": 1, "pattern": GameLogic.make_pattern(GameLogic.KIND_CORNERS, [0, 2, 6, 8], 2)},
		{"player": 2, "pattern": GameLogic.make_pattern(GameLogic.KIND_EDGES, [1, 3, 5], 1)},
	]
	_expect_eq(GameLogic.total_points(entries, 1), 5, "X should total 5 points")
	_expect_eq(GameLogic.total_points(entries, 2), 1, "O should total 1 point")
	_expect_eq(GameLogic.total_points([], 1), 0, "no entries should total 0")

# ---------------------------------------------------------------------------
# shift_board
# ---------------------------------------------------------------------------

# A 3-wide, 2-tall board so rows and columns can't be mixed up:
#   1 2 0
#   0 1 2
# The Nudge item: only the row (left/right) or column (up/down) through one
# cell slides; every other piece stays where it is.
func test_shift_board_one_line() -> void:
	var board := [1, 0, 0,
				  2, 1, 0,
				  0, 2, 0]
	_expect_eq(str(GameLogic.shift_board(board, 3, 3, "right", [], [], 4)),
		str([1, 0, 0, 0, 2, 1, 0, 2, 0]), "only the middle row slides right")
	_expect_eq(str(GameLogic.shift_board(board, 3, 3, "down", [], [], 1)),
		str([1, 0, 0, 2, 0, 0, 0, 1, 0]), "only the middle column slides down (O falls off)")
	_expect_eq(str(GameLogic.shift_board(board, 3, 3, "left", [1], [], 0)),
		str([0, 0, 1, 2, 1, 0, 0, 2, 0]), "Wraparound still works on the one line")
	_expect_eq(str(GameLogic.shift_board(board, 3, 3, "right", [], [], -1)),
		str(GameLogic.shift_board(board, 3, 3, "right")), "-1 is the whole board, as before")

func test_shift_board_each_direction() -> void:
	var board := [1, 2, 0, 0, 1, 2]
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "up"), [0, 1, 2, 0, 0, 0],
		"shift up should drop the top row and empty the bottom")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "down"), [0, 0, 0, 1, 2, 0],
		"shift down should drop the bottom row and empty the top")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "left"), [2, 0, 0, 1, 2, 0],
		"shift left should drop the left column and empty the right")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "right"), [0, 1, 2, 0, 0, 1],
		"shift right should drop the right column and empty the left")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "sideways"), board,
		"an unknown direction should leave the board as it was")

func test_shift_board_leaves_input_alone() -> void:
	var board := [1, 2, 0, 0, 1, 2]
	GameLogic.shift_board(board, 3, 2, "left")
	_expect_array_eq(board, [1, 2, 0, 0, 1, 2], "shift_board must not modify its input")

# ---------------------------------------------------------------------------
# resolve_round
# ---------------------------------------------------------------------------

# Lines worth 3 and corners worth 2 on a 3x3.
func _scored_3x3() -> Array:
	return GameLogic.build_patterns(3, 3, 3, {
		"line": {"enabled": true, "points": 3},
		"corners": {"enabled": true, "points": 2},
	})

func _empty_claims() -> Dictionary:
	return {1: {}, 2: {}}

func test_resolve_round_points_mode_banks_and_continues() -> void:
	# X holds the top row; nothing else is complete.
	var board := [1, 1, 1, 2, 2, 0, 0, 0, 0]
	var r := GameLogic.resolve_round(board, _scored_3x3(), _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
	_expect_eq(r["winner"], 0, "the round should go on below the target")
	_expect_eq(r["points"][1], 3, "the row should bank 3 points")
	_expect_eq(r["awarded"].size(), 1, "one condition should have paid out")
	_expect_eq(r["claimed"][1].size(), 1, "the row should now be claimed by X")

func test_resolve_round_points_mode_target_wins() -> void:
	var board := [1, 1, 1, 2, 2, 0, 0, 0, 0]
	var r := GameLogic.resolve_round(board, _scored_3x3(), _empty_claims(), {1: 0, 2: 0}, true, 3, 1)
	_expect_eq(r["winner"], 1, "reaching the target should take the round")

# One shift can push both players over the target at once; equal totals go to
# whoever made the move.
func test_resolve_round_both_hit_target_tie_goes_to_mover() -> void:
	# X has the top row, O the bottom row, both unbanked.
	var board := [1, 1, 1, 0, 0, 0, 2, 2, 2]
	var patterns := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})
	var r := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 0, 2: 0}, true, 3, 2)
	_expect_eq(r["winner"], 2, "a dead-even double hit should go to the mover")
	var r2 := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 2, 2: 0}, true, 3, 2)
	_expect_eq(r2["winner"], 1, "with unequal totals the higher one should win")

func test_resolve_round_full_board_goes_to_points_leader() -> void:
	# A full board with no line for anyone.
	var board := [1, 2, 1, 1, 2, 2, 2, 1, 1]
	var patterns := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})
	var r := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 0, 2: 3}, true, 99, 1)
	_expect_eq(r["winner"], 2, "a full board should go to whoever banked more")
	var even := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 3, 2: 3}, true, 99, 1)
	_expect_eq(even["winner"], -1, "a full board on equal points should be a draw")
	var classic := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 0, 2: 3}, false, 99, 1)
	_expect_eq(classic["winner"], -1, "in classic mode a full board is always a draw")

# Classic mode credits the most valuable of several completed conditions.
func test_resolve_round_classic_prefers_best_pattern() -> void:
	# O holds all four corners and the left column; corners are worth more here.
	var board := [2, 1, 2, 2, 1, 0, 2, 0, 2]
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		"line": {"enabled": true, "points": 1},
		"corners": {"enabled": true, "points": 5},
	})
	var r := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 0, 2: 0}, false, 99, 2)
	_expect_eq(r["winner"], 2, "O should take the round")
	_expect_eq(r["points"][2], 5, "the corners (5) should be credited over a line (1)")

func test_resolve_round_does_not_modify_inputs() -> void:
	var board := [1, 1, 1, 2, 2, 0, 0, 0, 0]
	var claimed := _empty_claims()
	var points := {1: 0, 2: 0}
	GameLogic.resolve_round(board, _scored_3x3(), claimed, points, true, 99, 1)
	_expect_eq(claimed[1].size(), 0, "resolve_round must not bank into the caller's claims")
	_expect_eq(points[1], 0, "resolve_round must not add to the caller's points")

# ---------------------------------------------------------------------------
# Reward shapes and per-player shapes (runs)
# ---------------------------------------------------------------------------

# Every rotation and mirror image of each shape, at every position.
func test_reward_shape_counts() -> void:
	var offsets: Dictionary = GameLogic.SHAPE_OFFSETS
	# An L has 8 orientations (4 turns x 2 mirrors), each fitting a 3x3 in 2
	# places; a T has 4 orientations, also 2 places each.
	_expect_eq(GameLogic.shape_cells(3, 3, offsets[GameLogic.KIND_L]).size(), 16, "L shapes on a 3x3")
	_expect_eq(GameLogic.shape_cells(3, 3, offsets[GameLogic.KIND_T]).size(), 8, "T shapes on a 3x3")
	# X cross and ring look the same every way up, and fill a 3x3 exactly.
	_expect_eq(GameLogic.shape_cells(3, 3, offsets[GameLogic.KIND_X]).size(), 1, "X crosses on a 3x3")
	_expect_eq(GameLogic.shape_cells(3, 3, offsets[GameLogic.KIND_RING]).size(), 1, "rings on a 3x3")
	_expect_eq(GameLogic.shape_cells(4, 4, offsets[GameLogic.KIND_RING]).size(), 4, "rings on a 4x4")
	_expect_array_eq(GameLogic.shape_cells(3, 3, offsets[GameLogic.KIND_RING])[0],
		[0, 1, 2, 3, 5, 6, 7, 8], "the ring is the eight cells around the center")
	# Nothing fits a board smaller than the shape.
	_expect_eq(GameLogic.shape_cells(3, 2, offsets[GameLogic.KIND_X]).size(), 0, "no X cross fits a 3x2")

# Knight's move: three marks, each a knight's jump from the last. It has 4
# orientations (its mirror image is one of its turns), each needing a 3x3.
func test_knight_shape() -> void:
	var offsets: Array = GameLogic.SHAPE_OFFSETS[GameLogic.KIND_KNIGHT]
	var on_3x3 := GameLogic.shape_cells(3, 3, offsets)
	_expect_eq(on_3x3.size(), 4, "knight's moves on a 3x3")
	_expect_eq(GameLogic.shape_cells(4, 4, offsets).size(), 16, "knight's moves on a 4x4")
	_expect_eq(GameLogic.shape_cells(2, 3, offsets).size(), 0, "no knight's move fits a 2x3")
	for expected in [[0, 5, 6], [2, 3, 8], [0, 2, 7], [1, 6, 8]]:
		_expect_contains(on_3x3, expected, "the knight's moves on a 3x3 should include %s" % str(expected))
	for cells in on_3x3:
		_expect_false(cells.has(4), "a knight's move never uses the center of its 3x3")
		# Some ordering of the three cells is a chain of knight's jumps.
		var jumps := 0
		for i in range(3):
			for j in range(i + 1, 3):
				var dr := absi(int(cells[i]) / 3 - int(cells[j]) / 3)
				var dc := absi(int(cells[i]) % 3 - int(cells[j]) % 3)
				if (dr == 1 and dc == 2) or (dr == 2 and dc == 1):
					jumps += 1
		_expect_eq(jumps, 2, "%s should be two knight's jumps" % str(cells))
	# It scores like the other reward shapes.
	var patterns := GameLogic.build_patterns(3, 3, 3, {"knight": {"enabled": true, "points": 2}}, 1)
	var board := [1, 0, 0, 0, 2, 1, 1, 2, 0]
	var r := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
	_expect_eq(int(r["points"][1]), 2, "X's knight's move should pay 2")
	_expect_eq(GameLogic.pattern_name(r["awarded"][0]["pattern"]), "Knight's move", "it should be named")

# Overlapping L's on a crowded board are one achievement, not dozens.
func test_overlapping_reward_shapes_pay_once() -> void:
	var patterns := GameLogic.reward_shape_patterns(GameLogic.KIND_L, 3, 3, 2)
	for pattern in patterns:
		_expect_eq(GameLogic.pattern_claim_key(pattern), GameLogic.KIND_L,
			"every L should share one claim key")
	# X fills the whole left column and bottom row: several L's at once.
	var board := [1, 0, 0, 1, 0, 0, 1, 1, 1]
	var paid := GameLogic.collect_unclaimed(board, patterns, {1: {}, 2: {}})
	_expect_eq(paid.size(), 1, "several L's completed at once should pay once")

# A second L pays when it shares no cells with the first, whether they come one
# after the other or together; one that overlaps a paid L doesn't.
func test_separate_reward_shapes_each_pay() -> void:
	for kind in GameLogic.SHAPE_OFFSETS:
		_expect_true(GameLogic.reward_shape_patterns(kind, 3, 3, 2)[0]["separate"], "%s should pay per copy" % kind)
	var patterns := GameLogic.reward_shape_patterns(GameLogic.KIND_L, 4, 4, 2)
	var one := [
		1, 0, 0, 0,
		1, 0, 0, 0,
		1, 1, 0, 0,
		0, 0, 0, 0]
	var first := GameLogic.resolve_round(one, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
	_expect_eq(int(first["points"][1]), 2, "the first L should pay")
	# Slid right one cell, it still covers a cell it was paid for.
	var slid := GameLogic.shift_board(one, 4, 4, "right")
	slid = GameLogic.shift_board(slid, 4, 4, "left")
	_expect_eq(GameLogic.collect_unclaimed(slid, patterns, first["claimed"]).size(), 0, "the same L shouldn't pay twice")
	var bigger := one.duplicate()
	bigger[1] = 1
	_expect_eq(GameLogic.collect_unclaimed(bigger, patterns, first["claimed"]).size(), 0, "an overlapping L shouldn't pay")
	var two := one.duplicate()
	for idx in [2, 3, 7, 11]:
		two[idx] = 1
	var second := GameLogic.resolve_round(two, patterns, first["claimed"], first["points"], true, 99, 1)
	_expect_eq(int(second["points"][1]), 4, "a separate second L should pay too")
	var both := GameLogic.resolve_round(two, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
	_expect_eq(int(both["points"][1]), 4, "two separate L's at once should both pay")

# A shape that paid and was then broken up pays again when a new mark finishes
# it in the same place, but not while held.
func test_rebuilt_shapes_pay_again() -> void:
	for kind in ["square", "l_shape"]:
		var patterns := GameLogic.build_patterns(4, 4, 4, {kind: {"enabled": true, "points": 2}}, 1)
		var whole := [
			1, 1, 0, 0,
			1, 0 if kind == "l_shape" else 1, 0, 0,
			1 if kind == "l_shape" else 0, 0, 0, 0,
			0, 0, 0, 0]
		var broken := whole.duplicate()
		broken[1] = 0
		var paid := GameLogic.resolve_round(whole, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
		_expect_eq(int(paid["points"][1]), 2, "%s should pay" % kind)
		var again := GameLogic.resolve_round(whole, patterns, paid["claimed"], paid["points"], true, 99, 1)
		_expect_eq(int(again["points"][1]), 2, "%s still held shouldn't pay again" % kind)
		var gone := GameLogic.resolve_round(broken, patterns, paid["claimed"], paid["points"], true, 99, 2)
		_expect_eq(int(AIPlayer.threat_cells(broken, patterns, gone["claimed"], 1).get(1, 0)), 2,
			"the computer should see that rebuilding the %s would pay" % kind)
		var rebuilt := GameLogic.resolve_round(whole, patterns, gone["claimed"], gone["points"], true, 99, 1)
		_expect_eq(int(rebuilt["points"][1]), 4, "%s rebuilt with a new mark should pay again" % kind)

# Under score_once the same squares never pay a player twice, but other squares,
# and the other player, still do.
func test_score_once_pays_each_place_once() -> void:
	for kind in ["square", "l_shape"]:
		var patterns := GameLogic.build_patterns(4, 4, 4, {kind: {"enabled": true, "points": 2}})
		GameLogic.score_once(patterns)
		var whole := [
			1, 1, 0, 0,
			1, 0 if kind == "l_shape" else 1, 0, 0,
			1 if kind == "l_shape" else 0, 0, 0, 0,
			0, 0, 0, 0]
		var broken := whole.duplicate()
		broken[1] = 0
		var r := GameLogic.resolve_round(whole, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
		_expect_eq(int(r["points"][1]), 2, "%s should pay the first time" % kind)
		_expect_false(GameLogic.has_paid_here(r["claimed"][1], patterns[0]) and kind == "l_shape", "a standing copy is what's in the way")
		r = GameLogic.resolve_round(broken, patterns, GameLogic.carry_claims(r["claimed"], {1: -1}), r["points"], true, 99, 2)
		_expect_false(AIPlayer.threat_cells(broken, patterns, r["claimed"], 1).has(1),
			"the computer should see that rebuilding the %s pays nothing" % kind)
		var again := GameLogic.resolve_round(whole, patterns, r["claimed"], r["points"], true, 99, 1)
		_expect_eq(int(again["points"][1]), 2, "%s rebuilt in the same squares shouldn't pay" % kind)
		# All new marks, one column across.
		var beside := GameLogic.shift_board(whole, 4, 4, "right")
		r = GameLogic.resolve_round([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], patterns, r["claimed"], r["points"], true, 99, 2)
		_expect_eq(int(GameLogic.resolve_round(beside, patterns, r["claimed"], r["points"], true, 99, 1)["points"][1]), 4,
			"%s in other squares should pay" % kind)
		var theirs: Array = whole.map(func(mark): return 2 if mark == 1 else 0)
		_expect_eq(int(GameLogic.resolve_round(theirs, patterns, r["claimed"], r["points"], true, 99, 2)["points"][2]), 2,
			"the other player can still score the %s there" % kind)

# All four sides are four side-squares patterns but one payout, so winning a
# side back can't pay through one of the other three.
func test_score_once_side_squares() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {"edges": {"enabled": true, "points": 1, "count": 3}})
	GameLogic.score_once(patterns)
	var all := [0, 1, 0, 1, 0, 1, 0, 1, 0]
	var r := GameLogic.resolve_round(all, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
	for lost in [1, 3, 5, 7]:
		var less := all.duplicate()
		less[lost] = 0
		r = GameLogic.resolve_round(less, patterns, r["claimed"], r["points"], true, 99, 2)
		r = GameLogic.resolve_round(all, patterns, r["claimed"], r["points"], true, 99, 1)
	_expect_eq(int(r["points"][1]), 1, "the side squares should have paid once")

# Slide `board` each way in turn, resolving after each, and return the points X
# has after every step.
func _slide_and_score(board: Array, size: int, patterns: Array, directions: Array, tiles: Array = []) -> Array:
	var r := GameLogic.resolve_round(board, patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1, tiles)
	var out := [int(r["points"][1])]
	for direction in directions:
		var trips := BoardMotion.shift_moves(board, size, size, direction, [], tiles)
		board = BoardMotion.board_after(trips, board.size())
		r = GameLogic.resolve_round(board, patterns, GameLogic.carry_claims(r["claimed"], BoardMotion.moved_cells(trips)),
			r["points"], true, 99, 1, tiles)
		out.append(int(r["points"][1]))
	return out

# However far a paid shape slides, the same marks never pay for it twice.
func test_sliding_a_paid_shape_pays_nothing() -> void:
	var boards := {
		"line": [0, 1, 2, 3], "square": [0, 1, 6, 7], "diamond": [1, 6, 8, 13], "l_shape": [0, 6, 12, 13], "ring": [0, 1, 2, 6, 8, 12, 13, 14],
	}
	for kind in boards:
		var patterns := GameLogic.build_patterns(6, 6, 4, {kind: {"enabled": true, "points": 2}})
		var board: Array = []
		board.resize(36)
		board.fill(0)
		for idx in boards[kind]:
			board[idx] = 1
		_expect_eq(_slide_and_score(board, 6, patterns, ["down", "down", "down", "right", "up", "left"]), [2, 2, 2, 2, 2, 2, 2],
			"%s should pay once" % kind)

func test_sliding_into_a_new_shape_pays() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})
	_expect_eq(_slide_and_score([1, 0, 0, 0, 1, 1, 0, 0, 0], 3, patterns, ["up"], ["bolt", "", "", "", "", "", "", "", ""]), [0, 3],
		"marks an arrow brings together for the first time should pay")
	# Two of the marks have paid as part of the row; the third hasn't.
	var paid := _empty_claims()
	GameLogic.bank(paid[1], GameLogic.make_pattern("line", [0, 1, 2], 3))
	_expect_eq(GameLogic.collect_unclaimed([1, 1, 1, 1, 0, 0, 1, 0, 0], patterns, paid).size(), 1,
		"a line crossing a paid one has new marks in it")

# The fourth side held was part of an unpaid finished shape: breaking up the
# paid one mustn't make it pay without a new mark.
func test_leftover_marks_dont_pay_on_their_own() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {"edges": {"enabled": true, "points": 1, "count": 3}})
	var r := GameLogic.resolve_round([0, 1, 0, 1, 0, 1, 0, 1, 0], patterns, _empty_claims(), {1: 0, 2: 0}, true, 99, 1)
	r = GameLogic.resolve_round([0, 0, 0, 1, 0, 1, 0, 1, 0], patterns, r["claimed"], r["points"], true, 99, 2)
	_expect_eq(int(r["points"][1]), 1, "losing a side shouldn't pay")
	r = GameLogic.resolve_round([0, 1, 0, 1, 0, 1, 0, 1, 0], patterns, r["claimed"], r["points"], true, 99, 1)
	_expect_eq(int(r["points"][1]), 2, "but winning it back with a new mark should")

func test_full_board_plays_on_while_arrows_are_left() -> void:
	var board := [1, 2, 1, 1, 2, 2, 2, 1, 1]
	var turn := func(points: Dictionary, x_arrows: int, o_arrows: int, next: int) -> Array:
		var r := GameLogic.resolve_round(board, [], _empty_claims(), points, true, 99, 1, [], {
			"shifts_left": {1: x_arrows, 2: o_arrows}, "cols": 3, "rows": 3, "next": next})
		return [int(r["winner"]), int(r["turn"])]
	_expect_eq(turn.call({1: 3, 2: 0}, 0, 2, 2), [0, 2], "O is behind and has arrows: O plays on")
	_expect_eq(turn.call({1: 3, 2: 0}, 2, 1, 1), [0, 2], "X is ahead, so it waits for O to use its arrows")
	_expect_eq(turn.call({1: 3, 2: 0}, 2, 0, 1), [1, 0], "only the leader has arrows: the leader wins")
	_expect_eq(turn.call({1: 1, 2: 1}, 1, 0, 2), [0, 1], "level, and only X has arrows: X plays on")
	_expect_eq(turn.call({1: 1, 2: 1}, 0, 0, 2), [-1, 0], "level with no arrows left is a draw")
	var stuck := GameLogic.resolve_round([1, 2], [], _empty_claims(), {1: 0, 2: 0}, true, 99, 1, ["bolt", "bolt"], {
		"shifts_left": {1: 3, 2: 3}, "cols": 2, "rows": 1, "next": 2})
	_expect_eq(int(stuck["winner"]), -1, "arrows that can't move anything don't keep the round going")

func test_build_patterns_includes_reward_shapes() -> void:
	var patterns := GameLogic.build_patterns(3, 3, 3, {
		"x_cross": {"enabled": true, "points": 3},
		"ring": {"enabled": false, "points": 4},
	})
	_expect_eq(patterns.size(), 1, "only the enabled reward shape should be built")
	_expect_eq(String(patterns[0]["kind"]), GameLogic.KIND_X, "it should be the X cross")
	_expect_eq(GameLogic.pattern_name(patterns[0]), "X cross", "reward shapes have display names")

# In a run each side scores its own shapes: a pattern tagged for O is never
# X's, however X fills it.
func test_player_tagged_patterns_only_complete_for_their_owner() -> void:
	var o_lines := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}}, 2)
	for pattern in o_lines:
		_expect_eq(GameLogic.pattern_player(pattern), 2, "every pattern should be tagged for O")
	var x_row := [1, 1, 1, 0, 0, 0, 0, 0, 0]
	var o_row := [2, 2, 2, 0, 0, 0, 0, 0, 0]
	_expect_eq(GameLogic.pattern_owner(x_row, o_lines[0]), 0, "X filling O's line shouldn't own it")
	_expect_eq(GameLogic.pattern_owner(o_row, o_lines[0]), 2, "O filling its own line should own it")
	_expect_eq(GameLogic.collect_unclaimed(x_row, o_lines, {1: {}, 2: {}}).size(), 0,
		"X shouldn't be paid for O's shapes")
	var untagged := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})
	_expect_eq(GameLogic.pattern_player(untagged[0]), 0, "free-play patterns belong to either side")

# The Wraparound relic: X's pieces come back on the far edge, O's still fall off.
#   1 2 0
#   2 0 1
func test_shift_board_wraparound() -> void:
	var board := [1, 2, 0, 2, 0, 1]
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "left", [1]), [2, 0, 1, 0, 1, 0],
		"X's piece pushed off the left edge should reappear on the right; O's should fall off")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "right", [1]), [0, 1, 2, 1, 2, 0],
		"X's piece pushed off the right edge should reappear on the left")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "up", [1]), [2, 0, 1, 1, 0, 0],
		"X's piece pushed off the top should reappear at the bottom")
	_expect_array_eq(GameLogic.shift_board(board, 3, 2, "down", [1]), [0, 0, 1, 1, 2, 0],
		"X's piece pushed off the bottom should reappear at the top")

# The Rotate item: a quarter turn clockwise.
#   1 2 0      0 0 1
#   0 0 0  ->  0 0 2
#   0 0 0      0 0 0
func test_rotate_board() -> void:
	var board := [1, 2, 0, 0, 0, 0, 0, 0, 0]
	_expect_array_eq(GameLogic.rotate_board(board, 3), [0, 0, 1, 0, 0, 2, 0, 0, 0],
		"the top row should become the right-hand column")
	var turned := board
	for i in range(4):
		turned = GameLogic.rotate_board(turned, 3)
	_expect_array_eq(turned, board, "four quarter turns should come back to the start")

# ---------------------------------------------------------------------------
# Terrain tiles
# ---------------------------------------------------------------------------
# These use one-row boards (4 wide, 1 tall), so each case is a single line of
# cells sliding left or right.

func test_shift_stops_at_walls() -> void:
	var walled := ["", "", "wall", ""]
	_expect_array_eq(GameLogic.shift_board([0, 1, 0, 2], 4, 1, "left", [], walled), [1, 0, 0, 2],
		"X slides left as usual; O stops against the wall")
	# A piece held up by the wall holds up the piece behind it too.
	_expect_array_eq(GameLogic.shift_board([0, 1, 2, 0], 4, 1, "left", [], ["wall", "", "", ""]),
		[0, 1, 2, 0], "a blocked piece should block the one behind it")

func test_shift_into_pits_and_gaps() -> void:
	_expect_array_eq(GameLogic.shift_board([0, 0, 1, 2], 4, 1, "left", [], ["", "pit", "", ""]),
		[0, 0, 2, 0], "X slides into the pit and is lost; O moves up behind it")
	_expect_array_eq(GameLogic.shift_board([0, 0, 1, 0], 4, 1, "left", [], ["", "void", "", ""]),
		[0, 0, 0, 0], "a gap swallows a piece like the edge does")

func test_ice_keeps_pieces_sliding() -> void:
	_expect_array_eq(GameLogic.shift_board([0, 0, 0, 1], 4, 1, "left", [], ["", "ice", "ice", ""]),
		[1, 0, 0, 0], "a piece should keep sliding across ice until plain ground")
	_expect_array_eq(GameLogic.shift_board([0, 1, 0, 0], 4, 1, "left", [], ["ice", "", "", ""]),
		[0, 0, 0, 0], "ice at the edge slides a piece right off")
	_expect_array_eq(GameLogic.shift_board([2, 0, 0, 1], 4, 1, "left", [], ["bolt", "ice", "ice", ""]),
		[2, 1, 0, 0], "a sliding piece stops behind another piece")

func test_bolted_pieces_hold() -> void:
	var bolted := ["", "bolt", "", ""]
	_expect_array_eq(GameLogic.shift_board([0, 1, 2, 0], 4, 1, "left", [], bolted), [0, 1, 2, 0],
		"the bolted piece stays, and the one behind it can't pass")
	_expect_array_eq(GameLogic.shift_board([0, 1, 2, 0], 4, 1, "right", [], bolted), [0, 1, 0, 2],
		"the bolted piece stays while the other moves away")

# Wraparound brings a piece back on the far edge only when there's room.
func test_wraparound_needs_room() -> void:
	_expect_array_eq(GameLogic.shift_board([1, 0, 0, 0], 4, 1, "left", [1], ["", "", "", "wall"]),
		[0, 0, 0, 0], "a wall on the far edge leaves the wrapping piece nowhere to go")
	_expect_array_eq(GameLogic.shift_board([1, 0, 0, 2], 4, 1, "left", [1], ["", "", "", "bolt"]),
		[0, 0, 0, 2], "a bolted piece on the far edge leaves no room either")

# 3x3 lines with a pit in the middle and gold in the top-left corner.
func test_apply_tiles() -> void:
	var tiles := ["gold", "", "", "", "pit", "", "", "", ""]
	var lines := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})
	var fitted := GameLogic.apply_tiles(lines, tiles)
	# The middle row, middle column and both diagonals all cross the pit.
	_expect_eq(fitted.size(), 4, "lines through the pit should be dropped")
	for pattern in fitted:
		var expected := 4 if GameLogic.pattern_cells(pattern).has(0) else 3
		_expect_eq(GameLogic.pattern_points(pattern), expected,
			"%s should be worth %d" % [str(GameLogic.pattern_cells(pattern)), expected])
	_expect_eq(GameLogic.pattern_points(lines[0]), 3, "apply_tiles must not change its input")
	_expect_eq(GameLogic.apply_tiles(lines, []).size(), lines.size(), "no terrain changes nothing")

func test_board_full_ignores_closed_cells() -> void:
	var tiles := ["", "wall", "", "pit"]
	_expect_true(GameLogic.is_board_full([1, 0, 2, 0], tiles), "only walls and pits are empty: full")
	_expect_false(GameLogic.is_board_full([1, 0, 0, 0], tiles), "an open empty cell: not full")
	# And so a round on a board like that still ends.
	var r := GameLogic.resolve_round([1, 0, 2, 0], [], {1: {}, 2: {}}, {1: 2, 2: 1}, true, 99, 1, tiles)
	_expect_eq(r["winner"], 1, "a full board with walls should go to whoever leads on points")

func test_rotate_loses_pieces_on_closed_cells() -> void:
	# X in the top-left would turn into the top-right, which is a wall.
	var tiles := ["", "", "wall", "", "", "", "", "", ""]
	var turned := GameLogic.rotate_board([1, 0, 0, 0, 0, 0, 0, 0, 0], 3, tiles)
	_expect_eq(turned.count(1), 0, "a piece turned onto a wall should be lost")

# ---------------------------------------------------------------------------
# Rival and boss-rule helpers
# ---------------------------------------------------------------------------

func test_mirror_cell() -> void:
	_expect_eq(GameLogic.mirror_cell(0, 3, 3), 8, "top-left mirrors to bottom-right")
	_expect_eq(GameLogic.mirror_cell(4, 3, 3), 4, "the center of a 3x3 is its own mirror")
	_expect_eq(GameLogic.mirror_cell(1, 4, 4), 14, "on a 4x4, cell 1 mirrors to 14")

# A 3x3 column-by-column: Gravity marks fall until they land on something.
func test_drop_cell() -> void:
	var board := [0, 0, 0, 0, 0, 0, 0, 0, 0]
	_expect_eq(GameLogic.drop_cell(board, 3, 3, 0, []), 6, "an empty column drops to the bottom")
	board[7] = 1
	_expect_eq(GameLogic.drop_cell(board, 3, 3, 1, []), 4, "a mark lands on the one below it")
	_expect_eq(GameLogic.drop_cell(board, 3, 3, 7, []), -1, "a taken cell can't be dropped from")
	var walled := ["", "", "", "", "", "wall", "", "", ""]
	_expect_eq(GameLogic.drop_cell(board, 3, 3, 2, walled), 2, "a mark rests on a wall")
	var holed := ["", "", "", "", "", "", "", "", "pit"]
	_expect_eq(GameLogic.drop_cell([0, 0, 0, 0, 0, 0, 0, 0, 0], 3, 3, 2, holed), -1,
		"a mark that would fall into a pit can't be placed")

func test_landing_cells() -> void:
	var board := [0, 0, 0, 0, 0, 0, 1, 0, 0]
	var landing := GameLogic.landing_cells(board, 3, 3, [])
	landing.sort()
	_expect_array_eq(landing, [3, 7, 8], "only resting cells can be landed on")

func test_is_diagonal_line() -> void:
	var lines := GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}})
	var diagonals := 0
	for pattern in lines:
		if GameLogic.is_diagonal_line(pattern, 3):
			diagonals += 1
	_expect_eq(diagonals, 2, "a 3x3 has exactly two diagonal lines")
	var corners := GameLogic.build_patterns(3, 3, 3, {"corners": {"enabled": true, "points": 2}})
	_expect_false(GameLogic.is_diagonal_line(corners[0], 3), "only lines can be diagonal lines")

# Closing In raises walls mid-round: patterns through them go, nothing else
# changes (gold isn't added twice).
func test_drop_blocked() -> void:
	var tiles := ["gold", "", "", "", "", "", "", "", ""]
	var lines := GameLogic.apply_tiles(
		GameLogic.build_patterns(3, 3, 3, {"line": {"enabled": true, "points": 3}}), tiles)
	tiles[4] = "wall"
	var kept := GameLogic.drop_blocked(lines, tiles)
	_expect_eq(kept.size(), 4, "the four lines through the new wall should go")
	for pattern in kept:
		var expected := 4 if GameLogic.pattern_cells(pattern).has(0) else 3
		_expect_eq(GameLogic.pattern_points(pattern), expected, "points should be left as they were")
	_expect_eq(GameLogic.drop_blocked(lines, []).size(), lines.size(), "no terrain drops nothing")

# ---------------------------------------------------------------------------
# BoardMotion
# ---------------------------------------------------------------------------
# BoardMotion follows the slide rules one piece at a time so the board can
# animate each trip. GameLogic stays the authority on where pieces end up, so
# these check the two never disagree.

# Random boards and terrain, every direction, with and without Wraparound:
# applying the trips must give exactly GameLogic.shift_board's board, with
# one trip per piece.
func test_board_motion_matches_shift_board() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var kinds := ["", "", "", "", "wall", "pit", "void", "ice", "ice", "bolt", "gold"]
	for n in range(300):
		var cols := rng.randi_range(1, 5)
		var rows := rng.randi_range(1, 5)
		var tiles: Array = []
		var board: Array = []
		for i in range(cols * rows):
			tiles.append(kinds[rng.randi_range(0, kinds.size() - 1)] if n % 4 != 0 else "")
			board.append(rng.randi_range(0, 2) if GameLogic.is_open(tiles, i) else 0)
		var wraps: Array = [[], [1], [1, 2]][n % 3]
		for dir in GameLogic.SHIFT_DIRECTIONS:
			var trips := BoardMotion.shift_moves(board, cols, rows, dir, wraps, tiles)
			var expected := GameLogic.shift_board(board, cols, rows, dir, wraps, tiles)
			var got := BoardMotion.board_after(trips, board.size())
			if not _array_equal(got, expected):
				failures.append("trips disagree with shift_board on %dx%d %s board=%s tiles=%s wrap=%s: got %s, expected %s"
					% [cols, rows, dir, str(board), str(tiles), str(wraps), str(got), str(expected)])
				return
			var pieces := 0
			for p in board:
				if int(p) != 0:
					pieces += 1
			if trips.size() != pieces:
				failures.append("one trip per piece expected (%d pieces, %d trips)" % [pieces, trips.size()])
				return
			# And a Nudge's one-line shift, through a random cell.
			var only := rng.randi_range(0, board.size() - 1)
			trips = BoardMotion.shift_moves(board, cols, rows, dir, wraps, tiles, only)
			expected = GameLogic.shift_board(board, cols, rows, dir, wraps, tiles, only)
			got = BoardMotion.board_after(trips, board.size())
			if not _array_equal(got, expected) or trips.size() != pieces:
				failures.append("one-line trips disagree with shift_board on %dx%d %s through %d board=%s tiles=%s wrap=%s: got %s, expected %s (%d trips, %d pieces)"
					% [cols, rows, dir, only, str(board), str(tiles), str(wraps), str(got), str(expected), trips.size(), pieces])
				return

# What a trip records, on one-row boards like the terrain tests above.
func test_board_motion_trips() -> void:
	var by_from := func(trips: Array, from: int) -> Dictionary:
		for trip in trips:
			if int(trip["from"]) == from:
				return trip
		return {}
	# Ice: one slide, two cells further.
	var trips := BoardMotion.shift_moves([0, 0, 0, 1], 4, 1, "left", [], ["", "ice", "ice", ""])
	var ice: Dictionary = by_from.call(trips, 3)
	_expect_eq(ice["fate"], BoardMotion.FATE_MOVE, "the piece on the ice should move")
	_expect_array_eq(ice["path"], [2, 1, 0], "it should pass over both ice cells to the edge")
	_expect_eq(ice["to"], 0, "and stop on plain ground")
	# A pit: the trip ends in it, and the piece behind moves up.
	trips = BoardMotion.shift_moves([0, 0, 1, 2], 4, 1, "left", [], ["", "pit", "", ""])
	var fell: Dictionary = by_from.call(trips, 2)
	_expect_eq(fell["fate"], BoardMotion.FATE_FELL, "X should fall in")
	_expect_array_eq(fell["path"], [1], "into the pit next to it")
	_expect_eq(fell["to"], -1, "and be gone")
	_expect_eq(by_from.call(trips, 3)["to"], 2, "O should move up behind it")
	# Off the edge.
	trips = BoardMotion.shift_moves([1, 0, 0, 0], 4, 1, "left")
	var off: Dictionary = by_from.call(trips, 0)
	_expect_eq(off["fate"], BoardMotion.FATE_OFF, "a piece on the leading edge goes off")
	_expect_eq(off["exit"], 0, "from the edge cell it was on")
	_expect_eq(BoardMotion.beyond(0, 4, "left"), Vector2i(-1, 0), "one step past the left edge")
	# Blocked by a wall, and bolted down: both stay.
	trips = BoardMotion.shift_moves([0, 1, 2, 0], 4, 1, "left", [], ["wall", "", "", ""])
	_expect_eq(by_from.call(trips, 1)["fate"], BoardMotion.FATE_STAY, "a piece against a wall stays")
	_expect_eq(by_from.call(trips, 2)["fate"], BoardMotion.FATE_STAY, "and so does the one behind it")
	trips = BoardMotion.shift_moves([0, 1, 0, 0], 4, 1, "left", [], ["", "bolt", "", ""])
	_expect_eq(by_from.call(trips, 1)["fate"], BoardMotion.FATE_STAY, "a bolted piece stays")
	_expect_array_eq(by_from.call(trips, 1)["path"], [], "and goes nowhere")

func test_board_motion_wraparound() -> void:
	var trips := BoardMotion.shift_moves([1, 2, 0, 0], 4, 1, "left", [1])
	var wrapped: Dictionary = trips[0]
	_expect_eq(wrapped["fate"], BoardMotion.FATE_WRAP, "X should wrap")
	_expect_eq(wrapped["exit"], 0, "leaving from the left edge")
	_expect_eq(wrapped["to"], 3, "and coming back on the right")
	# No room on the far edge: it's lost like any other piece.
	trips = BoardMotion.shift_moves([1, 0, 0, 0], 4, 1, "left", [1], ["", "", "", "wall"])
	_expect_eq(trips[0]["fate"], BoardMotion.FATE_OFF, "with a wall on the far edge it's just lost")
	_expect_eq(trips[0]["to"], -1, "and gone")

# Gravity drops: the trip ends where GameLogic.drop_cell says, or in a hole.
func test_drop_path_matches_drop_cell() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var kinds := ["", "", "", "wall", "pit", "void", "ice"]
	for n in range(200):
		var cols := rng.randi_range(1, 5)
		var rows := rng.randi_range(1, 5)
		var tiles: Array = []
		var board: Array = []
		for i in range(cols * rows):
			tiles.append(kinds[rng.randi_range(0, kinds.size() - 1)])
			board.append(rng.randi_range(0, 2) if rng.randf() < 0.3 and GameLogic.is_open(tiles, i) else 0)
		for i in range(board.size()):
			var expected := GameLogic.drop_cell(board, cols, rows, i, tiles)
			var drop := BoardMotion.drop_path(board, cols, rows, i, tiles)
			if drop.is_empty():
				if expected != -1 or (int(board[i]) == 0 and GameLogic.is_open(tiles, i)):
					failures.append("drop_path refused cell %d that drop_cell allows (board=%s tiles=%s)" % [i, str(board), str(tiles)])
					return
				continue
			if int(drop["to"]) != expected:
				failures.append("drop_path ends at %d, drop_cell at %d (cell %d, board=%s tiles=%s)"
					% [int(drop["to"]), expected, i, str(board), str(tiles)])
				return
			if int(drop["to"]) < 0 and GameLogic.is_open(tiles, int(drop["path"][-1])):
				failures.append("a drop lost in a hole should end on the hole (cell %d)" % i)
				return
	var straight := BoardMotion.drop_path([0, 0, 0, 0, 0, 0, 0, 0, 0], 3, 3, 1)
	_expect_array_eq(straight["path"], [4, 7], "a mark falls through every empty cell below it")
	_expect_eq(straight["to"], 7, "to the bottom")

func test_rotate_moves_match_rotate_board() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for n in range(100):
		var size := rng.randi_range(1, 5)
		var tiles: Array = []
		var board: Array = []
		for i in range(size * size):
			tiles.append(["", "", "", "wall", "pit"][rng.randi_range(0, 4)])
			board.append(rng.randi_range(0, 2) if GameLogic.is_open(tiles, i) else 0)
		var got := BoardMotion.board_after(BoardMotion.rotate_moves(board, size, tiles), board.size())
		var expected := GameLogic.rotate_board(board, size, tiles)
		if not _array_equal(got, expected):
			failures.append("rotate trips disagree with rotate_board: board=%s tiles=%s got %s expected %s"
				% [str(board), str(tiles), str(got), str(expected)])
			return

# ---------------------------------------------------------------------------
# Tiny assertion helpers — each records a failure instead of aborting so one
# bad test doesn't mask others.
# ---------------------------------------------------------------------------

# Strip a pattern list down to plain cell arrays so _expect_contains can be
# used against it.
func _cells_of(patterns: Array) -> Array:
	var out: Array = []
	for pattern in patterns:
		out.append(GameLogic.pattern_cells(pattern))
	return out

# Three boards in one 11x3 grid: every line stays on its own board.
func test_notakto_boards_side_by_side() -> void:
	for boards in [1, 2, 3]:
		var patterns := _notakto_patterns(boards)
		_expect_eq(patterns.size(), 8 * boards, "%d boards should have 8 lines each" % boards)
		for pattern in patterns:
			var on: Dictionary = {}
			for idx in GameLogic.pattern_cells(pattern):
				on[GameLogic.notakto_board_of(idx, boards)] = true
			_expect_eq(on.size(), 1, "a line should stay on one board")
			_expect_eq(on.has(-1), false, "and off the gaps")
		for at in range(boards):
			for cell in range(9):
				_expect_eq(GameLogic.notakto_board_of(GameLogic.notakto_cell(at, cell, boards), boards), at,
					"cell %d of board %d of %d" % [cell, at, boards])

func test_notakto_verdicts() -> void:
	var patterns := _notakto_patterns(2)
	var board: Array = []
	board.resize(21)
	board.fill(0)
	for cell in [0, 1, 2]:
		board[GameLogic.notakto_cell(0, cell, 2)] = 1
	_expect_eq(GameLogic.notakto_dead(board, patterns, 2).keys(), [0], "the first board should be dead")
	_expect_eq(GameLogic.resolve_notakto(board, patterns, 2, 1)["winner"], 0, "play goes on while a board lives")
	for cell in [0, 4, 8]:
		board[GameLogic.notakto_cell(1, cell, 2)] = 1
	for mover in [1, 2]:
		_expect_eq(GameLogic.resolve_notakto(board, patterns, 2, mover)["winner"], 3 - mover,
			"whoever kills the last board loses")

# An arrow moves the live boards, loses what leaves them, and never the dead.
func test_notakto_slides() -> void:
	var board: Array = []
	board.resize(21)
	board.fill(0)
	for idx in [0, 1, 2, 8, 4, 13]:  # board 0's top row and middle; board 1's corner and right side
		board[idx] = 1
	var tiles := GameLogic.notakto_slide_tiles(GameLogic.notakto_tiles(2), [0], 2)
	var after := GameLogic.shift_board(board, 7, 3, "right", [], tiles)
	var marks: Array = range(21).filter(func(i): return after[i] == 1)
	_expect_eq(marks, [0, 1, 2, 5, 8], "only the live board should slide, losing its right side")
	after = GameLogic.shift_board(board, 7, 3, "right", [], GameLogic.notakto_tiles(2))
	marks = range(21).filter(func(i): return after[i] == 1)
	_expect_eq(marks, [1, 2, 5, 9], "marks pushed into the gap are lost, not passed on")
	# No slide finishes a line.
	var patterns := _notakto_patterns(1)
	for mask in range(512):
		var one: Array = range(9).map(func(i): return 1 if mask & (1 << i) else 0)
		if not GameLogic.notakto_dead(one, patterns, 1).is_empty():
			continue
		for direction in GameLogic.SHIFT_DIRECTIONS:
			_expect_eq(GameLogic.notakto_dead(GameLogic.shift_board(one, 3, 3, direction), patterns, 1), {},
				"sliding %s %s shouldn't make a line" % [str(one), direction])

func _notakto_patterns(boards: int) -> Array:
	return GameLogic.apply_tiles(
		GameLogic.build_patterns(GameLogic.notakto_cols(boards), 3, 3, {"line": {"enabled": true, "points": 3}}),
		GameLogic.notakto_tiles(boards))

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)

func _expect_array_eq(actual: Array, expected: Array, msg: String) -> void:
	if actual.size() != expected.size():
		failures.append("%s (size mismatch: expected %d, got %d; expected=%s actual=%s)"
			% [msg, expected.size(), actual.size(), str(expected), str(actual)])
		return
	for i in range(expected.size()):
		if actual[i] != expected[i]:
			failures.append("%s (index %d: expected %s, got %s; full expected=%s actual=%s)"
				% [msg, i, str(expected[i]), str(actual[i]), str(expected), str(actual)])
			return

func _expect_contains(lines: Array, line: Array, msg: String) -> void:
	for candidate in lines:
		if _array_equal(candidate, line):
			return
	failures.append("%s (did not find %s)" % [msg, str(line)])

func _array_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i] != b[i]:
			return false
	return true

# ---------------------------------------------------------------------------
# Scattered tiles (free play)
# ---------------------------------------------------------------------------

func test_scatter_tiles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var before := rng.state
	if not GameLogic.scatter_tiles(9, {"ice": 0}, rng).is_empty() or rng.state != before:
		failures.append("asking for no tiles should give a plain board and roll nothing")
	var tiles := GameLogic.scatter_tiles(25, {"ice": 3, "wall": 2}, rng)
	if tiles.size() != 25 or tiles.count("ice") != 3 or tiles.count("wall") != 2 or tiles.count("") != 20:
		failures.append("the scatter should hold what was asked for, got %s" % [tiles])
	# Closed tiles stop at a third of the board; the rest stop when it's full.
	tiles = GameLogic.scatter_tiles(9, {"pit": 40, "void": 40, "gold": 40}, rng)
	if tiles.size() != 9 or tiles.count("pit") + tiles.count("void") != 3 or tiles.count("gold") != 6:
		failures.append("too many tiles should be cut to fit, got %s" % [tiles])
	rng.seed = 9
	var once := GameLogic.scatter_tiles(16, {"trap": 4}, rng)
	rng.seed = 9
	if GameLogic.scatter_tiles(16, {"trap": 4}, rng) != once:
		failures.append("the same seed should scatter the same tiles")

# One side can need fewer points than the other.
func test_uneven_targets() -> void:
	var need := {1: 6, 2: 4}
	_expect_eq(GameLogic.points_leader({1: 5, 2: 3}, need, 1), 0, "neither is there yet")
	_expect_eq(GameLogic.points_leader({1: 5, 2: 4}, need, 1), 2, "4 is enough for O, though X has more")
	_expect_eq(GameLogic.points_leader({1: 6, 2: 3}, need, 2), 1, "X needs 6")
	_expect_eq(GameLogic.points_leader({1: 4, 2: 0}, 4, 1), 1, "a plain number is for both")

extends RefCounted

# Unit tests for RunState.gd: the run's rules (hearts, advancing, replays),
# its seeds, and a sanity check on the round ladder itself. Pure; no scene
# tree needed. tests/test_main_scene.gd covers running a run through the UI.

var failures: Array = []

func run_all() -> Array:
	failures = []
	test_new_run_starts_fresh()
	test_win_moves_to_the_next_round()
	test_loss_costs_a_heart_and_replays()
	test_running_out_of_hearts_ends_the_run()
	test_draw_replays_for_free()
	test_winning_every_round_wins_the_run()
	test_results_after_the_run_ends_change_nothing()
	test_round_seeds_are_stable_and_distinct()
	test_parse_seed()
	test_random_seed_is_six_digits()
	test_ladder_rounds_are_playable()
	test_describe_mentions_the_essentials()
	return failures

func test_new_run_starts_fresh() -> void:
	var run := RunState.new(42)
	_expect_eq(run.run_seed, 42, "the run should keep its seed")
	_expect_eq(run.hearts, RunState.STARTING_HEARTS, "a run should start with full hearts")
	_expect_eq(run.round_number(), 1, "a run should start on round 1")
	_expect_false(run.is_over(), "a new run shouldn't be over")
	_expect_eq(run.last_outcome, "", "no outcome before any round is played")

func test_win_moves_to_the_next_round() -> void:
	var run := RunState.new(1)
	_expect_eq(run.record_result(RunState.PLAYER), RunState.ROUND_WON, "a win should report ROUND_WON")
	_expect_eq(run.round_number(), 2, "a win should move on to round 2")
	_expect_eq(run.attempt, 0, "a new round starts on its first attempt")
	_expect_eq(run.hearts, RunState.STARTING_HEARTS, "a win shouldn't cost hearts")
	_expect_eq(run.last_round()["name"], RunState.ROUNDS[0]["name"],
		"the result screen should name the round just won")

func test_loss_costs_a_heart_and_replays() -> void:
	var run := RunState.new(1)
	_expect_eq(run.record_result(RunState.COMPUTER), RunState.ROUND_LOST, "a loss should report ROUND_LOST")
	_expect_eq(run.hearts, RunState.STARTING_HEARTS - 1, "a loss should cost one heart")
	_expect_eq(run.round_number(), 1, "a loss should replay the same round")
	_expect_eq(run.attempt, 1, "the replay is the round's second attempt")

func test_running_out_of_hearts_ends_the_run() -> void:
	var run := RunState.new(1)
	for i in range(RunState.STARTING_HEARTS - 1):
		run.record_result(RunState.COMPUTER)
	_expect_false(run.is_over(), "one heart left should still be in the game")
	_expect_eq(run.record_result(RunState.COMPUTER), RunState.RUN_LOST, "the last heart lost should end the run")
	_expect_true(run.is_lost(), "the run should be lost")
	_expect_true(run.is_over(), "a lost run is over")

func test_draw_replays_for_free() -> void:
	var run := RunState.new(1)
	_expect_eq(run.record_result(-1), RunState.ROUND_DRAWN, "a draw should report ROUND_DRAWN")
	_expect_eq(run.hearts, RunState.STARTING_HEARTS, "a draw shouldn't cost hearts")
	_expect_eq(run.round_number(), 1, "a draw should replay the same round")
	_expect_eq(run.attempt, 1, "the replay is a new attempt, with a new seed")

func test_winning_every_round_wins_the_run() -> void:
	var run := RunState.new(1)
	var outcome := ""
	for i in range(run.round_count()):
		outcome = run.record_result(RunState.PLAYER)
	_expect_eq(outcome, RunState.RUN_WON, "winning the last round should win the run")
	_expect_true(run.is_won(), "the run should be won")
	_expect_eq(run.round_number(), run.round_count(), "round number should stop at the last round")
	_expect_eq(run.current_round()["name"], RunState.ROUNDS[-1]["name"],
		"current_round should stay on the last round once the run is won")

func test_results_after_the_run_ends_change_nothing() -> void:
	var run := RunState.new(1)
	for i in range(RunState.STARTING_HEARTS):
		run.record_result(RunState.COMPUTER)
	run.record_result(RunState.PLAYER)
	_expect_eq(run.round_number(), 1, "a finished run shouldn't advance")
	_expect_eq(run.last_outcome, RunState.RUN_LOST, "a finished run keeps its final outcome")

# Same run seed, same round, same attempt: same seed. Change any of them and
# the seed changes.
func test_round_seeds_are_stable_and_distinct() -> void:
	var a := RunState.new(1234)
	var b := RunState.new(1234)
	_expect_eq(a.round_seed(), b.round_seed(), "the same run seed should give the same round seed")
	var first := a.round_seed()
	a.record_result(-1)
	_expect_true(a.round_seed() != first, "a replay should get a fresh seed")
	b.record_result(RunState.PLAYER)
	_expect_true(b.round_seed() != first, "the next round should get its own seed")
	_expect_true(RunState.new(1235).round_seed() != first, "a different run seed should differ")

func test_parse_seed() -> void:
	_expect_eq(RunState.parse_seed(""), 0, "blank should mean a random seed")
	_expect_eq(RunState.parse_seed("   "), 0, "whitespace should mean a random seed")
	_expect_eq(RunState.parse_seed(" 482113 "), 482113, "digits should be used as typed")
	_expect_eq(RunState.parse_seed("-7"), 7, "a negative number should be made positive")
	var word := RunState.parse_seed("tactical")
	_expect_true(word > 0, "a word should still give a usable seed")
	_expect_eq(RunState.parse_seed("tactical"), word, "the same word should give the same seed")

func test_random_seed_is_six_digits() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in range(20):
		var s := RunState.random_seed(rng)
		_expect_true(s >= 100000 and s <= 999999, "random seeds should be six digits, got %d" % s)

# Every round has to be something Main.gd can actually set up. The board goes
# through the MNK spinboxes in the New Game dialog, which clamp to their
# ranges, so a round outside them would silently play on a different board.
func test_ladder_rounds_are_playable() -> void:
	_expect_true(RunState.ROUNDS.size() >= 2, "a run needs more than one round")
	var known_kinds := GameLogic.KIND_NAMES.keys()
	for spec in RunState.ROUNDS:
		var round_name := String(spec.get("name", "?"))
		var cols := int(spec["cols"])
		var rows := int(spec["rows"])
		var k := int(spec["k"])
		_expect_true(cols >= 3 and cols <= 12 and rows >= 3 and rows <= 12,
			"%s: board %dx%d is outside the 3-12 the dialog allows" % [round_name, cols, rows])
		_expect_true(k >= 3 and k <= 10 and k <= maxi(cols, rows),
			"%s: %d in a row can't be played on %dx%d" % [round_name, k, cols, rows])
		_expect_true(int(spec["target"]) >= 1, "%s: needs a positive points target" % round_name)
		_expect_true(int(spec["ai"]) in [AIPlayer.EASY, AIPlayer.MEDIUM, AIPlayer.HARD],
			"%s: unknown computer level %s" % [round_name, str(spec["ai"])])
		_expect_true(int(spec["player_arrows"]) >= 0 and int(spec["enemy_arrows"]) >= 0,
			"%s: arrow counts can't be negative" % round_name)
		_expect_true(String(spec["bonus"]) in ["off", "corners", "random"],
			"%s: unknown ★ placement %s" % [round_name, str(spec["bonus"])])
		var shapes: Dictionary = spec["shapes"]
		_expect_true(not shapes.is_empty(), "%s: needs at least one scoring shape" % round_name)
		for kind in shapes:
			_expect_true(known_kinds.has(kind), "%s: unknown shape %s" % [round_name, str(kind)])
		# And the shapes have to exist on that board, or the round can't be won.
		var config := {}
		for kind in shapes:
			config[kind] = {"enabled": true, "points": int(shapes[kind])}
		_expect_true(not GameLogic.build_patterns(cols, rows, k, config).is_empty(),
			"%s: its shapes produce no win conditions on %dx%d" % [round_name, cols, rows])

func test_describe_mentions_the_essentials() -> void:
	var text := RunState.describe(RunState.ROUNDS[1])
	var spec: Dictionary = RunState.ROUNDS[1]
	_expect_true(text.contains("%dx%d" % [int(spec["cols"]), int(spec["rows"])]),
		"the description should give the board size: %s" % text)
	_expect_true(text.contains("first to %d" % int(spec["target"])),
		"the description should give the target: %s" % text)
	_expect_true(text.contains(String(AIPlayer.NAMES[int(spec["ai"])])),
		"the description should name the computer's level: %s" % text)

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)

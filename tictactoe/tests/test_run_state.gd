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
	# Your build and rewards
	test_a_run_starts_with_lines_only()
	test_a_win_offers_three_different_rewards()
	test_offers_are_seeded()
	test_taking_offers()
	test_offers_skip_what_you_already_have()
	test_heart_reward_caps_at_max()
	test_lucky_charm_saves_one_heart()
	test_shape_configs_for_each_side()
	test_quiver_adds_an_arrow()
	test_items_are_spent()
	test_every_reward_can_be_described()
	# Terrain
	test_plain_rounds_have_no_terrain()
	test_round_terrain_counts_and_map()
	test_round_terrain_is_seeded()
	test_terrain_summary()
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
		# A map has to fit the board, in characters the legend knows.
		var map: Array = spec.get("map", [])
		if not map.is_empty():
			_expect_eq(map.size(), rows, "%s: the map should have one row per board row" % round_name)
			for line in map:
				_expect_eq(String(line).length(), cols, "%s: map rows should be %d wide" % [round_name, cols])
				for ch in String(line):
					_expect_true(RunState.MAP_LEGEND.has(ch), "%s: unknown map character '%s'" % [round_name, ch])
		var scatter: Dictionary = spec.get("terrain", {})
		for kind in scatter:
			_expect_true(GameLogic.TILE_NAMES.has(kind), "%s: unknown tile %s" % [round_name, str(kind)])
		# Whatever the terrain rolls, the computer must still have shapes to
		# score (or it could never win), and so must you with lines alone.
		for seed_value in range(1, 21):
			var tiles := RunState.new(seed_value).round_tiles(spec)
			_expect_true(not GameLogic.apply_tiles(GameLogic.build_patterns(cols, rows, k, config), tiles).is_empty(),
				"%s: seed %d's terrain leaves the computer nothing to score" % [round_name, seed_value])
			var lines := GameLogic.build_patterns(cols, rows, k, {"line": {"enabled": true, "points": 3}})
			_expect_true(not GameLogic.apply_tiles(lines, tiles).is_empty(),
				"%s: seed %d's terrain leaves no line to make" % [round_name, seed_value])

func test_describe_mentions_the_essentials() -> void:
	var text := RunState.new(1).describe(RunState.ROUNDS[1])
	var spec: Dictionary = RunState.ROUNDS[1]
	_expect_true(text.contains("%dx%d" % [int(spec["cols"]), int(spec["rows"])]),
		"the description should give the board size: %s" % text)
	_expect_true(text.contains("first to %d" % int(spec["target"])),
		"the description should give the target: %s" % text)
	_expect_true(text.contains(String(AIPlayer.NAMES[int(spec["ai"])])),
		"the description should name the computer's level: %s" % text)

# ---------------------------------------------------------------------------
# Your build and rewards
# ---------------------------------------------------------------------------

func test_a_run_starts_with_lines_only() -> void:
	var run := RunState.new(1)
	_expect_eq(run.shapes.keys(), [GameLogic.KIND_LINE], "a run should start scoring lines only")
	_expect_eq(run.relics.size(), 0, "a run should start with no relics")
	_expect_eq(run.items.size(), 0, "a run should start with no items")
	_expect_eq(run.offers.size(), 0, "nothing is on offer before a round is won")

# One from each slot: a shape, a relic, and an item (hearts are full, so no
# heart offer).
func test_a_win_offers_three_different_rewards() -> void:
	var run := RunState.new(1)
	run.record_result(RunState.PLAYER)
	_expect_eq(run.offers.size(), RunState.OFFER_COUNT, "a win should put three rewards on offer")
	_expect_eq(String(run.offers[0]["type"]), "shape", "with one shape, the first offer is a new shape")
	_expect_eq(String(run.offers[1]["type"]), "relic", "the second offer is a relic")
	_expect_eq(String(run.offers[2]["type"]), "item", "at full hearts the third offer is an item")
	# A loss or a draw offers nothing.
	var lost := RunState.new(1)
	lost.record_result(RunState.COMPUTER)
	_expect_eq(lost.offers.size(), 0, "a loss shouldn't offer rewards")
	# Nor does winning the whole run: there's nothing left to spend them on.
	var won := RunState.new(1)
	for i in range(won.round_count()):
		won.record_result(RunState.PLAYER)
		if not won.is_won():
			won.skip_offers()
	_expect_eq(won.offers.size(), 0, "winning the run shouldn't offer rewards")

func test_offers_are_seeded() -> void:
	var a := RunState.new(4321)
	var b := RunState.new(4321)
	a.record_result(RunState.PLAYER)
	b.record_result(RunState.PLAYER)
	_expect_eq(str(a.offers), str(b.offers), "the same seed should offer the same rewards")

func test_taking_offers() -> void:
	var run := RunState.new(1)
	run.record_result(RunState.PLAYER)
	var shape_kind := String(run.offers[0]["kind"])
	_expect_true(run.take_offer(0), "taking a listed offer should work")
	_expect_true(run.shapes.has(shape_kind), "the shape taken should now be scored")
	_expect_eq(run.offers.size(), 0, "taking one offer clears the rest")
	_expect_false(run.take_offer(0), "there's nothing left to take")

	run.apply_reward({"type": "relic", "id": "momentum"})
	_expect_true(run.has_relic("momentum"), "a relic reward should be held")
	run.apply_reward({"type": "relic", "id": "momentum"})
	_expect_eq(run.relics.count("momentum"), 1, "a relic can only be held once")
	run.apply_reward({"type": "item", "id": "eraser"})
	run.apply_reward({"type": "item", "id": "eraser"})
	_expect_eq(run.item_count("eraser"), 2, "items stack")
	run.apply_reward({"type": "upgrade", "kind": GameLogic.KIND_LINE})
	_expect_eq(int(run.shapes[GameLogic.KIND_LINE]), 1, "an upgrade adds a point to the shape")
	run.apply_reward({"type": "upgrade", "kind": GameLogic.KIND_RING})
	_expect_false(run.shapes.has(GameLogic.KIND_RING), "an upgrade can't add a shape you don't have")

# Once you have every shape and relic, those slots offer upgrades instead,
# never a repeat of something you hold.
func test_offers_skip_what_you_already_have() -> void:
	var run := RunState.new(7)
	for kind in RunState.SHAPE_REWARDS:
		run.shapes[kind] = 0
	for id in RunState.RELICS:
		run.relics.append(id)
	run.record_result(RunState.PLAYER)
	_expect_eq(run.offers.size(), RunState.OFFER_COUNT, "there should still be three offers")
	_expect_eq(String(run.offers[0]["type"]), "upgrade", "with every shape, slot 1 should be an upgrade")
	_expect_eq(String(run.offers[1]["type"]), "upgrade", "with every relic, slot 2 should be an upgrade")
	_expect_true(str(run.offers[0]) != str(run.offers[1]), "the two upgrades should be for different shapes")

func test_heart_reward_caps_at_max() -> void:
	var run := RunState.new(1)
	run.record_result(RunState.COMPUTER)
	run.apply_reward({"type": "heart"})
	_expect_eq(run.hearts, run.max_hearts, "a heart reward should restore a lost heart")
	run.apply_reward({"type": "heart"})
	_expect_eq(run.hearts, run.max_hearts, "a heart reward can't go past the maximum")

func test_lucky_charm_saves_one_heart() -> void:
	var run := RunState.new(1)
	run.apply_reward({"type": "relic", "id": "lucky_charm"})
	_expect_eq(run.record_result(RunState.COMPUTER), RunState.ROUND_LOST, "the round is still lost")
	_expect_eq(run.hearts, RunState.STARTING_HEARTS, "the charm should absorb the heart")
	_expect_true(run.heart_saved, "the run should say the charm saved a heart")
	_expect_false(run.has_relic("lucky_charm"), "the charm is used up")
	run.record_result(RunState.COMPUTER)
	_expect_eq(run.hearts, RunState.STARTING_HEARTS - 1, "the next loss costs a heart as usual")
	_expect_false(run.heart_saved, "and says so")

# Your shapes take the round's value for that shape (lines are worth more on
# 4-in-a-row boards) plus upgrades; the computer's are exactly the round's.
func test_shape_configs_for_each_side() -> void:
	var run := RunState.new(1)
	var round4: Dictionary = RunState.ROUNDS[3]
	run.apply_reward({"type": "shape", "kind": GameLogic.KIND_L})
	run.apply_reward({"type": "upgrade", "kind": GameLogic.KIND_LINE})
	var mine := run.player_shape_config(round4)
	_expect_eq(int(mine[GameLogic.KIND_LINE]["points"]), int(round4["shapes"]["line"]) + 1,
		"your line should be worth the round's value plus the upgrade")
	_expect_eq(int(mine[GameLogic.KIND_L]["points"]), int(GameLogic.DEFAULT_POINTS[GameLogic.KIND_L]),
		"a shape the round doesn't list should be worth its default")
	var theirs := RunState.enemy_shape_config(round4)
	_expect_eq(theirs.size(), (round4["shapes"] as Dictionary).size(), "the computer scores the round's shapes")
	_expect_true(run.player_shapes_text(round4).contains("L shape"), "the run bar text should list your shapes")

func test_quiver_adds_an_arrow() -> void:
	var run := RunState.new(1)
	var spec: Dictionary = RunState.ROUNDS[0]
	var base := run.player_arrows(spec)
	run.apply_reward({"type": "relic", "id": "quiver"})
	_expect_eq(run.player_arrows(spec), base + 1, "the Quiver should add an arrow use")

func test_items_are_spent() -> void:
	var run := RunState.new(1)
	_expect_false(run.use_item("eraser"), "you can't use an item you don't have")
	run.apply_reward({"type": "item", "id": "eraser"})
	_expect_true(run.use_item("eraser"), "using a held item should work")
	_expect_eq(run.item_count("eraser"), 0, "using the last one leaves none")
	_expect_false(run.items.has("eraser"), "an item you have none of drops off the list")

func test_every_reward_can_be_described() -> void:
	var run := RunState.new(1)
	var spec: Dictionary = RunState.ROUNDS[1]
	var rewards: Array = [{"type": "heart"}]
	for kind in RunState.SHAPE_REWARDS:
		rewards.append({"type": "shape", "kind": kind})
		rewards.append({"type": "upgrade", "kind": kind})
	for id in RunState.RELICS:
		rewards.append({"type": "relic", "id": id})
	for id in RunState.ITEMS:
		rewards.append({"type": "item", "id": id})
	for reward in rewards:
		_expect_true(RunState.reward_title(reward) not in ["", "?"], "no title for %s" % str(reward))
		_expect_true(run.reward_text(reward, spec) != "", "no description for %s" % str(reward))

# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------

func _round_named(name_part: String) -> Dictionary:
	for spec in RunState.ROUNDS:
		if String(spec["name"]).contains(name_part):
			return spec
	failures.append("no round named like %s" % name_part)
	return RunState.ROUNDS[0]

func test_plain_rounds_have_no_terrain() -> void:
	var run := RunState.new(1)
	_expect_eq(run.round_tiles(RunState.ROUNDS[0]).size(), 0, "the warm-up is a plain board")

# Every scattered tile lands on its own plain cell, and the map's cells keep
# what the map says.
func test_round_terrain_counts_and_map() -> void:
	var spec := {
		"cols": 4, "rows": 4, "k": 3,
		"map": ["....", ". ..", "....", "...#"],
		"terrain": {"ice": 3, "gold": 2},
	}
	for seed_value in [1, 2, 3, 4, 5]:
		var tiles := RunState.new(seed_value).round_tiles(spec)
		_expect_eq(tiles.size(), 16, "one tile entry per cell")
		_expect_eq(tiles[5], GameLogic.TILE_VOID, "the map's space should be a gap")
		_expect_eq(tiles[15], GameLogic.TILE_WALL, "the map's # should be a wall")
		_expect_eq(tiles.count(GameLogic.TILE_ICE), 3, "three ice should be scattered")
		_expect_eq(tiles.count(GameLogic.TILE_GOLD), 2, "two gold should be scattered")

func test_round_terrain_is_seeded() -> void:
	var spec := _round_named("Ice Rink")
	var a := RunState.new(77)
	var b := RunState.new(77)
	_expect_eq(str(a.round_tiles(spec)), str(b.round_tiles(spec)), "the same seed lays the same terrain")
	var layouts: Dictionary = {}
	for attempt in range(6):
		layouts[str(a.round_tiles(spec))] = true
		a.attempt += 1
	_expect_true(layouts.size() > 1, "replays should get a fresh scatter")

func test_terrain_summary() -> void:
	var text := RunState.terrain_summary({"map": [".. ..", "#...."], "terrain": {"gold": 2, "trap": 1}})
	_expect_eq(text, "1 gap, 1 wall, 2 gold, 1 trap", "the summary should count map and scatter")
	_expect_eq(RunState.terrain_summary({}), "", "a plain board has no summary")
	var run := RunState.new(1)
	_expect_true(run.describe(_round_named("Donut")).contains("Terrain: 1 gap, 2 gold"),
		"the round preview should mention its terrain: %s" % run.describe(_round_named("Donut")))

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)

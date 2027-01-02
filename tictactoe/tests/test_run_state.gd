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
	test_four_by_four_rounds_use_the_four_by_four_rules()
	test_every_reward_shape_has_a_card()
	# Terrain
	test_plain_rounds_have_no_terrain()
	test_round_terrain_counts_and_map()
	test_round_terrain_is_seeded()
	test_terrain_summary()
	# Rivals, boss rules, curses
	test_rivals_and_boss_rules_are_dealt()
	test_twists_are_seeded()
	test_describe_mentions_the_twists()
	test_twins_and_shifter_numbers()
	test_curses()
	test_bargains()
	# The map and economy
	test_boards_are_dealt()
	test_newer_relics()
	test_newer_events()
	test_the_exile()
	test_map_layout()
	test_roads_branch()
	test_wins_pay_coins()
	test_knight_is_cheap_in_runs()
	test_loss_damage_scales()
	test_forks_and_stops()
	test_elites()
	test_shops()
	test_events()
	test_new_events()
	test_event_choices_can_all_be_made()
	test_run_relics()
	test_bosses()
	test_rests()
	# Characters, tiers, locks, score, daily
	test_characters()
	test_tiers()
	test_locked_content_never_turns_up()
	test_run_stats()
	test_score()
	test_daily_seed()
	test_new_rivals_and_boss_rules()
	test_new_relics_and_characters()
	test_computer_extra_shapes()
	# Past the boss
	test_going_on_past_the_boss()
	test_endless_rounds_get_harder()
	test_endless_rounds_know_their_place()
	test_endless_stretches_follow_on()
	test_endless_runs_are_seeded_and_saved()
	return failures

# A won run, as the boss leaves it.
func _won_run(run_seed: int, options: Dictionary = {}) -> RunState:
	var run := RunState.new(run_seed, options)
	while not run.is_over():
		_win_fight(run)
	return run

# Win the next fight and go down the road to the one after, by any stop but an elite.
func _win_fight(run: RunState) -> void:
	run.record_result(RunState.PLAYER, 2)
	run.skip_offers()
	for j in run.open_stops():
		if String(run.fork_nodes()[j]["type"]) != "elite":
			run.choose_node(j)
			run.finish_node()
			return

func test_going_on_past_the_boss() -> void:
	var run := RunState.new(3)
	_expect_false(run.go_on(), "a run has to be won first")
	run = _won_run(3)
	_expect_eq(run.last_outcome, RunState.RUN_WON, "beating the boss wins the run")
	_expect_eq(run.map.size(), RunState.ROUNDS.size() * 2 - 1, "with nothing past it yet")
	var score := run.score()
	var coins := run.coins
	run.hearts = 4
	score -= 10 * (run.max_hearts - 4)
	_expect_true(run.go_on(), "it can go on")
	_expect_true(run.is_won() and not run.is_over(), "still won, but not over")
	_expect_eq(run.coins, coins + RunState.COIN_BASE + 1, "the boss pays by the margin it was beaten by")
	_expect_false(run.offers.is_empty(), "and there's a reward")
	_expect_true(run.at_fork() and run.open_stops().size() == RunState.LANES, "and a fork, open to all")
	_expect_eq([run.hearts, run.endless_wins()], [4, 0], "hearts are as they were")
	_expect_false(run.go_on(), "once is enough")
	run.skip_offers()
	run.choose_node(0)
	run.finish_node()
	run.record_result(RunState.COMPUTER, 0)
	_expect_eq([run.last_outcome, run.hearts, run.attempt], [RunState.ROUND_LOST, 3, 1], "a loss costs hearts and is played again")
	_win_fight(run)
	_expect_eq([run.last_outcome, run.endless_wins()], [RunState.ROUND_WON, 1], "a win counts")
	_expect_eq(run.score(), score, "the score stays what the run was won with")
	_expect_eq(run.furthest_round(), RunState.ROUNDS.size(), "and so does the furthest round")
	run.record_result(RunState.COMPUTER, 9)
	_expect_eq(run.last_outcome, RunState.RUN_LOST, "out of hearts ends it")
	_expect_true(run.is_over() and run.is_won(), "over, but still won")
	_expect_eq(run.endless_wins(), 1, "as far as it got")
	_expect_false(_won_run(3, {"daily": "2027-01-01"}).go_on(), "a daily run stops at the boss")

func test_endless_rounds_get_harder() -> void:
	var boards: Array = ([RunState.ROUNDS[-2]] + RunState.OTHER_ROUNDS[RunState.ROUNDS.size() - 2]).map(func(s): return s["name"])
	var bosses: Array = ([RunState.ROUNDS[-1]] + RunState.OTHER_BOSSES).map(func(s): return s["name"])
	boards.sort()
	for s in range(1, 21):
		var run := RunState.new(s)
		var met: Array = [run.round_spec(RunState.ROUNDS.size() - 1)["name"]]
		for stretch in range(1, 9):
			var rounds := EndlessRounds.rounds(s, stretch, 5, run.boss)
			_expect_eq(rounds.size(), EndlessRounds.STRETCH, "a stretch is this long")
			var names: Array = rounds.slice(0, -1).map(func(spec): return spec["name"])
			names.sort()
			_expect_eq(names, boards, "every round 4 board, once")
			met.append(rounds[-1]["name"])
			for spec in rounds:
				var base: Dictionary = {}
				for other in _every_round():
					if other["name"] == spec["name"]:
						base = other
				_expect_eq(int(spec["target"]), mini(9 + stretch, 14), "your target goes up, to a point")
				_expect_eq(RunState.computer_target(spec), 9, "the computer's doesn't")
				_expect_eq(int(spec["head_marks"]), int(spec["index"]) - 4, "it starts with one more mark each fight")
				_expect_eq(int(spec["enemy_arrows"]) - int(base["enemy_arrows"]), mini(stretch - 1, 2), "its arrows do")
				var tiles := func(of: Dictionary) -> int: return RunState.terrain_counts(of).values().reduce(func(a, b): return a + b, 0)
				_expect_eq(tiles.call(spec) - tiles.call(base), mini(stretch - 1, 3), "and the hazards")
		for from in [0, 4]:
			var seen: Dictionary = {}
			for name in met.slice(from, from + 4):
				seen[name] = true
			_expect_eq(seen.size(), bosses.size(), "every boss comes before any is back: %s" % str(met))
		var rules: Dictionary = {}
		var first := String(run.boss_rules[RunState.ROUNDS.size() - 1])
		for stretch in range(1, RunState.BOSS_RULES.size()):
			rules[EndlessRounds.boss_rule(s, stretch, first)] = true
		_expect_true(rules.size() == RunState.BOSS_RULES.size() - 1 and not rules.has(first), "and so does every boss rule")
	_expect_eq(int(RunState.ROUNDS[-1]["target"]), 9, "the ladder's own rounds are left alone")

# The boards come round again, so a round can't be told by its name.
func test_endless_rounds_know_their_place() -> void:
	var run := _won_run(8)
	run.go_on()
	_expect_eq(run.round_seed() == _won_run(8).round_seed(), true, "the dice are the seed's")
	for n in range(9):
		run.skip_offers()
		var picked := -1
		for j in run.open_stops():
			if String(run.fork_nodes()[j]["type"]) != "elite":
				picked = j
		run.choose_node(picked)
		run.finish_node()
		var at := RunState.ROUNDS.size() + n
		var spec := run.current_round()
		_expect_eq(RunState._index_of(spec), at, "fight %d knows where it is" % at)
		if n % EndlessRounds.STRETCH == EndlessRounds.STRETCH - 1:
			_expect_eq([run.rival_for(spec), run.boss_rule_for(spec) != ""], ["", true], "a boss has a rule and no rival")
		else:
			_expect_eq(run.rival_for(spec), run.map[run.layer]["rivals"][picked], "the rival is your lane's")
			_expect_eq(run.boss_rule_for(spec), "", "with no boss rule")
		run.relics = ["stubborn"]
		var usual := run.player_arrows(spec)
		run.attempt = 1
		_expect_eq(run.player_arrows(spec), usual + RunState.STUBBORN_ARROWS, "a replay is this round's own")
		run.record_result(RunState.PLAYER, 2)

func test_endless_stretches_follow_on() -> void:
	for s in range(1, 31):
		var run := _won_run(s, {"tier": s % RunState.TIERS.size()})
		run.go_on()
		for n in range(2 * EndlessRounds.STRETCH):
			_expect_eq(run.layer, 2 * run.round_index - 1, "on the fork after the fight")
			_expect_eq(run.map[run.layer]["kind"], "fork", "which is a fork")
			var nodes: Array = run.fork_nodes()
			_expect_eq(nodes.size(), RunState.LANES, "with a stop in each lane")
			var ways: Array = run.open_stops().filter(func(j): return nodes[j]["type"] != "elite")
			_expect_false(ways.is_empty(), "an elite is never forced on you")
			if n % EndlessRounds.STRETCH == EndlessRounds.STRETCH - 1:
				_expect_eq(nodes[1]["type"], "rest", "a rest before the boss")
			for node in nodes:
				if node["type"] == "elite":
					var before := run.round_spec(run.round_index - 1)
					_expect_eq(node["spec"]["name"], "Elite: %s" % before["name"], "an elite is a rematch")
					_expect_eq(int(node["spec"]["target"]), int(before["target"]) + RunState.ELITE_TARGET_BONUS, "needing more of you")
					_expect_eq(RunState.computer_target(node["spec"]), RunState.computer_target(before), "but no more of the computer")
					_expect_eq(run.boss_rule_for(node["spec"]), "", "with no boss rule")
			run.skip_offers()
			run.choose_node(ways[0])
			run.finish_node()
			_expect_eq(int(run.map[run.layer]["round"]), run.round_index, "the road leads to the next fight")
			_expect_false(run.describe(run.current_round()).is_empty(), "which can be described")
			_expect_eq(run.round_tiles(run.current_round()).size(), 25, "and laid out")
			run.record_result(RunState.PLAYER, 3)
		_expect_eq(run.endless_rounds.size(), 3 * EndlessRounds.STRETCH, "a third stretch is ready")
		_expect_eq(run.road().size(), run.map.size(), "the map can be drawn")

func test_endless_runs_are_seeded_and_saved() -> void:
	var run := _won_run(21)
	run.go_on()
	var twin := RunState.from_save(_won_run(21).to_save())
	_expect_true(twin.go_on(), "a won run can go on after a restart")
	_expect_eq(twin.to_save(), run.to_save(), "a seed goes on the same way")
	for n in range(6):
		for each in [run, twin]:
			each.skip_offers()
			each.choose_node(1)
			each.finish_node()
			each.record_result(RunState.PLAYER, 2)
		twin = RunState.from_save(bytes_to_var(var_to_bytes(twin.to_save())))
	_expect_eq(twin.to_save(), run.to_save(), "saved and loaded between every fight or not")
	# A run from before there was anything past the boss.
	var old := RunState.new(4).to_save()
	for field in ["last_margin", "endless", "endless_rounds", "won_score"]:
		old.erase(field)
	var back := RunState.from_save(old)
	_expect_true(back != null, "an older save still loads")
	while not back.is_over():
		_win_fight(back)
	_expect_true(back.go_on(), "and can go on once it's won")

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
	_expect_eq(run.current_round()["name"], run.round_spec(RunState.ROUNDS.size() - 1)["name"],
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
func _every_round() -> Array:
	var out: Array = (RunState.ROUNDS + RunState.OTHER_BOSSES).duplicate()
	for i in RunState.OTHER_ROUNDS:
		out.append_array(RunState.OTHER_ROUNDS[i])
	return out

func test_ladder_rounds_are_playable() -> void:
	_expect_true(RunState.ROUNDS.size() >= 2, "a run needs more than one round")
	var known_kinds := GameLogic.KIND_NAMES.keys()
	for spec in _every_round():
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
	_expect_true(text.contains("First to %d" % int(spec["target"])),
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

# A reward card draws its shape on a 3x3 (Main.PATTERN_DIAGRAMS). For the
# run's own shapes the drawing has to be a real placement of the shape, or
# the card would show something that doesn't score.
func test_every_reward_shape_has_a_card() -> void:
	for kind in RunState.SHAPE_REWARDS:
		_expect_true(GameLogic.KIND_NAMES.has(kind), "%s has no name" % kind)
		_expect_true(GameLogic.DEFAULT_POINTS.has(kind), "%s has no points" % kind)
		_expect_true(Main.PATTERN_DIAGRAMS.has(kind), "%s has no diagram for its card" % kind)
		if not GameLogic.SHAPE_OFFSETS.has(kind) or not Main.PATTERN_DIAGRAMS.has(kind):
			continue
		var drawn: Array = Main.PATTERN_DIAGRAMS[kind].duplicate()
		drawn.sort()
		var real := false
		for cells in GameLogic.shape_cells(3, 3, GameLogic.SHAPE_OFFSETS[kind]):
			var sorted_cells: Array = cells.duplicate()
			sorted_cells.sort()
			if sorted_cells == drawn:
				real = true
		_expect_true(real, "%s's card draws %s, which isn't that shape" % [kind, str(drawn)])

# A 4x4 round plays 4 in a row, and shares squares and diamonds with a build
# that only has lines (which can hardly score there alone).
func test_four_by_four_rounds_use_the_four_by_four_rules() -> void:
	var seen := 0
	for spec in RunState.ROUNDS:
		if int(spec["cols"]) != 4 or int(spec["rows"]) != 4:
			continue
		seen += 1
		var name := String(spec["name"])
		_expect_eq(int(spec["k"]), 4, "%s: a line on a 4x4 is 4 in a row" % name)
		var run := RunState.new(1)
		var mine := run.player_shape_config(spec)
		_expect_eq(mine.keys(), ["line", "square", "diamond"], "%s: what a new build scores" % name)
		_expect_eq(int(mine["square"]["points"]), 2, "%s: a shared square pays the board's value" % name)
		_expect_true(run.describe(spec).contains("You score these here too: 2x2 square, Diamond"),
			"%s: the preview should say what's shared: %s" % [name, run.describe(spec)])
		# Having the shape yourself still counts for something, upgrades included.
		run.shapes["square"] = 1
		_expect_eq(int(run.player_shape_config(spec)["square"]["points"]), 4,
			"%s: a square of your own pays 2, +1 upgrade, +1 shared" % name)
		_expect_true(run.reward_text({"type": "shape", "kind": "diamond"}, spec).contains("pays 3 there"),
			"%s: the reward card should say so" % name)
	_expect_eq(seen, 2, "the ladder has two 4x4 rounds")
	var boss: Dictionary = RunState.ROUNDS[-1]
	_expect_eq(RunState.new(1).player_shape_config(boss).keys(), ["line"], "other boards share nothing")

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

# ---------------------------------------------------------------------------
# Rivals, boss rules, curses
# ---------------------------------------------------------------------------

func test_rivals_and_boss_rules_are_dealt() -> void:
	var run := RunState.new(5)
	var dealt: Array = []
	for i in range(RunState.ROUNDS.size()):
		var spec: Dictionary = RunState.ROUNDS[i]
		_expect_eq(run.rival_for(spec), "", "%s: nobody's waiting until you pick a road" % spec["name"])
		var here: Array = run.map[2 * i].get("rivals", [])
		if String(spec.get("rival", "")) == "random":
			_expect_eq(here.size(), RunState.LANES, "%s should have a rival in each lane" % spec["name"])
			var unique: Dictionary = {}
			for r in here:
				_expect_true(RunState.RIVALS.has(r), "%s's rivals should be real" % spec["name"])
				_expect_false(dealt.has(r), "%s shouldn't repeat a rival from the fight before" % spec["name"])
				unique[r] = true
			_expect_eq(unique.size(), here.size(), "and all different")
			dealt = here
		else:
			_expect_eq(here, [], "%s shouldn't get a rival" % spec["name"])
		if String(spec.get("boss_rule", "")) == "random":
			_expect_true(RunState.BOSS_RULES.has(run.boss_rule_for(spec)), "%s should get a boss rule" % spec["name"])

func test_twists_are_seeded() -> void:
	_expect_eq(str(RunState.new(42).map), str(RunState.new(42).map), "the same seed deals the same rivals")
	var deals: Dictionary = {}
	for s in range(1, 11):
		deals[str(RunState.new(s).map) + str(RunState.new(s).boss_rules)] = true
	_expect_true(deals.size() > 1, "different seeds should deal different twists")

func test_describe_mentions_the_twists() -> void:
	var run := RunState.new(5)
	var mid: Dictionary = RunState.ROUNDS[1]
	_expect_true(run.describe(mid).contains("depends on the road"), "before you pick, the preview should say it's open")
	_win(run)
	run.choose_node(0)
	var rival: String = run.rival_for(mid)
	_expect_true(run.describe(mid).contains(String(RunState.RIVALS[rival]["name"])),
		"the preview should name the rival: %s" % run.describe(mid))
	var boss: Dictionary = RunState.ROUNDS[-1]
	var rule: String = run.boss_rule_for(boss)
	_expect_true(run.describe(boss).contains(String(RunState.BOSS_RULES[rule]["name"])),
		"the preview should name the boss rule: %s" % run.describe(boss))

func test_twins_and_shifter_numbers() -> void:
	var run := RunState.new(1)
	var spec: Dictionary = RunState.ROUNDS[1]
	run.rivals[1] = "twins"
	_expect_eq(int(run.computer_shape_config(spec)["line"]["points"]), int(spec["shapes"]["line"]), "the Twins' shapes pay in full")
	run.rivals[1] = "shifter"
	_expect_eq(run.enemy_arrows(spec), RunState.SHIFTER_ARROWS, "the Shifter carries extra arrows")
	run.rivals[1] = "thief"
	_expect_eq(run.enemy_arrows(spec), 0, "the Thief carries no arrows")
	run.rivals[1] = "mirror"
	_expect_eq(run.enemy_arrows(spec), int(spec["enemy_arrows"]) + RunState.MIRROR_ARROWS, "the Mirror carries one more")
	run.rivals[1] = "shifter"
	_expect_eq(int(run.computer_shape_config(spec)["line"]["points"]), int(spec["shapes"]["line"]), "the Shifter's shapes pay in full")

func test_curses() -> void:
	var run := RunState.new(1)
	var spec: Dictionary = RunState.ROUNDS[0]
	var arrows := run.player_arrows(spec)
	run.add_curse("short_quiver")
	_expect_eq(run.player_arrows(spec), arrows - 1, "Short Quiver costs an arrow use")
	run.add_curse("short_quiver")
	_expect_eq(run.curses.count("short_quiver"), 1, "a curse is only taken once")
	run.add_curse("brittle")
	_expect_true(run.max_hearts < RunState.STARTING_HEARTS, "Brittle Heart lowers the maximum")
	_expect_true(run.hearts <= run.max_hearts, "hearts can't sit above the new maximum")
	var frail := RunState.new(1)
	frail.max_hearts = 1
	frail.hearts = 1
	frail.add_curse("brittle")
	_expect_eq(frail.hearts, 1, "Brittle Heart never takes your last heart")

# Bargains start turning up from the third reward screen, and taking one
# gives both rewards and the curse.
func test_bargains() -> void:
	var early := RunState.new(1)
	early.record_result(RunState.PLAYER)
	for offer in early.offers:
		_expect_true(String(offer["type"]) != "bargain", "no bargain on the first reward screen")
	var seen := false
	for s in range(1, 41):
		var run := RunState.new(s)
		run.record_result(RunState.PLAYER)
		run.skip_offers()
		run.record_result(RunState.PLAYER)
		for i in range(run.offers.size()):
			if String(run.offers[i]["type"]) != "bargain":
				continue
			seen = true
			var bargain: Dictionary = run.offers[i]
			var curse := String(bargain["curse"])
			_expect_true(run.reward_text(bargain, RunState.ROUNDS[2]).contains(String(RunState.CURSES[curse]["name"])),
				"a bargain should name its curse")
			var shapes_before := run.shapes.size() + run.relics.size() + run.items.size()
			run.take_offer(i)
			_expect_true(run.has_curse(curse), "taking a bargain should bring its curse")
			_expect_true(run.shapes.size() + run.relics.size() + run.items.size() + run.shapes.values().reduce(func(a, b): return a + b, 0) > shapes_before,
				"taking a bargain should bring its rewards")
	_expect_true(seen, "over 40 seeds a bargain should turn up at least once")

# ---------------------------------------------------------------------------
# The map and economy
# ---------------------------------------------------------------------------

# Win the current fight and land at the fork after it.
func _win(run: RunState, margin: int = 0) -> void:
	run.record_result(RunState.PLAYER, margin)
	run.skip_offers()

func test_map_layout() -> void:
	var run := RunState.new(3)
	_expect_eq(run.map.size(), RunState.ROUNDS.size() * 2 - 1, "a fork between each pair of fights")
	var events: Array = []
	for i in range(run.map.size()):
		var layer: Dictionary = run.map[i]
		_expect_eq(String(layer["kind"]), "fight" if i % 2 == 0 else "fork", "layer %d's kind" % i)
		if i % 2 == 0:
			_expect_eq(int(layer["round"]), i / 2, "layer %d should be fight %d" % [i, i / 2 + 1])
			continue
		var fork: Array = RunState.FORKS[i / 2]
		var nodes: Array = layer["nodes"]
		_expect_eq(nodes.size(), RunState.LANES, "fork %d should have a stop in each lane" % (i / 2))
		var kinds: Array = []
		for node in nodes:
			kinds.append(String(node["type"]))
			if String(node["type"]) == "event":
				events.append(String(node["event"]))
			if String(node["type"]) == "elite":
				var spec: Dictionary = node["spec"]
				_expect_true(String(spec["name"]).begins_with("Elite: "), "an elite is named as one")
				_expect_eq(int(spec["ai"]), AIPlayer.HARD, "an elite plays Hard")
				_expect_eq(int(spec["terrain"]["fire"]), RunState.ELITE_FIRES, "an elite's board has fires")
				_expect_true(RunState.RIVALS.has(String(spec["rival_id"])), "an elite has a rival")
		if fork.has("elite"):
			_expect_true(kinds.has("elite"), "fork %d should always offer its elite" % (i / 2))
	var unique: Dictionary = {}
	for e in events:
		unique[e] = true
	_expect_eq(unique.size(), events.size(), "no event should turn up twice in a run")
	_expect_eq(str(RunState.new(3).map), str(run.map), "the same seed lays out the same road")

# Every road, on a lot of seeds: the first fork is wide open, and after it you
# mostly keep to your lane, with a way round an elite and a way to rest before
# the boss.
func test_roads_branch() -> void:
	for s in range(1, 41):
		var run := RunState.new(s)
		var narrowed := false
		for k in range(RunState.ROUNDS.size() - 1):
			_win(run)
			var open := run.open_stops()
			if k == 0:
				_expect_eq(open.size(), RunState.LANES, "seed %d: the first fork goes everywhere" % s)
			else:
				var ways: Array = run.map[run.layer]["from"]
				var last := k == RunState.ROUNDS.size() - 2
				_expect_eq(ways.reduce(func(sum, way): return sum + way.size(), 0), RunState.LANES + (2 if last else 1),
					"seed %d: fork %d has few ways across" % [s, k])
				for lane in range(RunState.LANES):
					_expect_true(ways[lane].has(lane), "seed %d: you can always keep to your lane" % s)
					if run.fork_nodes()[lane]["type"] == "elite":
						_expect_eq(ways[lane].size(), 2, "seed %d: an elite has a way round it" % s)
				_expect_true(open.size() <= 2, "seed %d: after the first, you can't get to every stop" % s)
				narrowed = true
				for lane in range(RunState.LANES):
					if not open.has(lane):
						_expect_eq(run.choose_node(lane), {}, "seed %d: a stop you can't reach can't be picked" % s)
						_expect_false(run.road()[run.layer].has(lane), "and it isn't on your road")
			_expect_true(open.any(func(j): return run.fork_nodes()[j]["type"] != "elite"), "seed %d: an elite is never forced on you" % s)
			if k == RunState.ROUNDS.size() - 2:
				_expect_true(open.any(func(j): return run.fork_nodes()[j]["type"] == "rest"), "seed %d: you can always rest before the boss" % s)
			var pick: int = open[s % open.size()]
			var ahead: Dictionary = run.map[run.layer + 1]
			run.choose_node(pick)
			run.finish_node()
			if ahead.has("rivals"):
				_expect_eq(run.rival_for(RunState.ROUNDS[k + 1]), ahead["rivals"][pick], "seed %d: your lane decides the rival" % s)
		_expect_true(narrowed and run.layer == run.map.size() - 1, "seed %d: every road ends at the boss" % s)

func test_wins_pay_coins() -> void:
	var run := RunState.new(1)
	run.record_result(RunState.PLAYER, 3)
	_expect_eq(run.last_coins, RunState.COIN_BASE + 1, "a win pays the base plus half the margin")
	_expect_eq(run.coins, RunState.COINS_START + RunState.COIN_BASE + 1, "and it's banked")
	var rout := RunState.new(1)
	rout.record_result(RunState.PLAYER, 30)
	_expect_eq(rout.last_coins, RunState.COIN_BASE + RunState.COIN_MARGIN_MAX, "a blowout's margin is capped")

# A knight's move is cheap in a run, but keeps its usual value elsewhere.
func test_knight_is_cheap_in_runs() -> void:
	for spec in RunState.ROUNDS:
		_expect_eq(RunState.base_points(spec, GameLogic.KIND_KNIGHT), 1, "a knight's move pays 1 in %s" % spec["name"])
	_expect_eq(int(GameLogic.DEFAULT_POINTS[GameLogic.KIND_KNIGHT]), 3, "and 3 in an ordinary game")

func test_loss_damage_scales() -> void:
	_expect_eq(RunState.loss_damage(0), 1, "a dead-even loss costs 1")
	_expect_eq(RunState.loss_damage(1), 1, "a near miss costs 1")
	_expect_eq(RunState.loss_damage(3), 2, "losing by 3 costs 2")
	_expect_eq(RunState.loss_damage(99), RunState.MAX_LOSS_DAMAGE, "a blowout costs the most, no more")
	var run := RunState.new(1)
	run.record_result(RunState.COMPUTER, 6)
	_expect_eq(run.hearts, RunState.STARTING_HEARTS - RunState.loss_damage(6), "a loss costs its damage in hearts")

func test_forks_and_stops() -> void:
	var run := RunState.new(1)
	_expect_false(run.at_fork(), "the run starts with a fight, not a fork")
	_win(run)
	_expect_true(run.at_fork(), "a win leads to the fork after it")
	var shop_at := -1
	var nodes := run.fork_nodes()
	for j in range(nodes.size()):
		if String(nodes[j]["type"]) == "shop":
			shop_at = j
	_expect_true(shop_at >= 0, "the first fork always has a shop")
	run.choose_node(shop_at)
	_expect_false(run.shop.is_empty(), "entering a shop stocks it")
	_expect_false(run.at_fork(), "once picked, the fork is behind you")
	run.finish_node()
	_expect_eq(String(run.current_round()["name"]), String(run.round_spec(1)["name"]), "then on to fight 2")
	_expect_eq(run.layer, 2, "which is the map's third layer")

# Elites: fork 2 (after fight 2) always has one.
func _at_elite_fork(seed_value: int) -> RunState:
	var run := RunState.new(seed_value)
	_win(run)
	run.choose_node(0)
	run.finish_node()
	_win(run)
	# Whichever lane that was, let it lead to the elite.
	run.map[run.layer].erase("from")
	return run

func _elite_index(run: RunState) -> int:
	var nodes := run.fork_nodes()
	for j in range(nodes.size()):
		if String(nodes[j]["type"]) == "elite":
			return j
	return -1

func test_elites() -> void:
	var run := _at_elite_fork(2)
	var e := _elite_index(run)
	_expect_true(e >= 0, "fork 2 should offer an elite")
	run.choose_node(e)
	_expect_true(run.in_elite, "picking the elite starts it")
	var spec := run.current_round()
	_expect_true(String(spec["name"]).begins_with("Elite: "), "the round being played is the elite")
	_expect_eq(int(spec["target"]), int(run.round_spec(1)["target"]) + RunState.ELITE_TARGET_BONUS,
		"an elite is a harder rematch of the fight before it")
	var coins := run.coins
	_expect_eq(run.record_result(RunState.PLAYER, 2), RunState.ELITE_WON, "beating it is an elite win")
	_expect_eq(run.coins - coins, 2 * (RunState.COIN_BASE + 1), "an elite pays double")
	_expect_eq(run.picks_left, 2, "and lets you take two rewards")
	run.take_offer(0)
	_expect_eq(run.offers.size(), RunState.OFFER_COUNT - 1, "after the first pick the rest stay up")
	run.take_offer(0)
	_expect_eq(run.offers.size(), 0, "after the second they're gone")
	run.finish_node()
	_expect_false(run.in_elite, "then the elite's over")
	_expect_eq(String(run.current_round()["name"]), String(run.round_spec(2)["name"]), "and fight 3 is next")

	var lost := _at_elite_fork(2)
	lost.choose_node(_elite_index(lost))
	_expect_eq(lost.record_result(RunState.COMPUTER, 0), RunState.ELITE_LOST, "losing it is an elite loss")
	_expect_true(lost.hearts < RunState.STARTING_HEARTS, "which still costs hearts")
	_expect_eq(lost.offers.size(), 0, "and pays nothing")
	lost.finish_node()
	_expect_eq(String(lost.current_round()["name"]), String(lost.round_spec(2)["name"]),
		"an elite isn't replayed: on to fight 3")

func test_shops() -> void:
	var run := RunState.new(4)
	_win(run)
	var nodes := run.fork_nodes()
	for j in range(nodes.size()):
		if String(nodes[j]["type"]) == "shop":
			run.choose_node(j)
	var kinds: Array = []
	for slot in run.shop:
		kinds.append(String(slot["reward"]["type"]))
		_expect_eq(int(slot["price"]), int(RunState.PRICES[String(slot["reward"]["type"])]), "slots are priced by kind")
	for kind in ["shape", "upgrade", "relic", "item"]:
		_expect_true(kinds.has(kind), "a shop should sell a %s" % kind)
	_expect_false(kinds.has("heart"), "no healing on sale at full hearts")
	run.coins = 0
	_expect_false(run.buy(0), "you can't buy without the coins")
	run.coins = 100
	_expect_true(run.buy(0), "you can with them")
	_expect_eq(run.coins, 100 - int(run.shop[0]["price"]), "buying spends the price")
	_expect_false(run.buy(0), "each slot sells once")
	# Hurt and cursed: healing and a curse lift turn up.
	var worn := RunState.new(4)
	worn.hearts = 5
	worn.add_curse("brittle")
	_win(worn)
	for j in range(worn.fork_nodes().size()):
		if String(worn.fork_nodes()[j]["type"]) == "shop":
			worn.choose_node(j)
	var lift := -1
	var heal := -1
	for i in range(worn.shop.size()):
		match String(worn.shop[i]["reward"]["type"]):
			"cleanse":
				lift = i
			"heart":
				heal = i
	_expect_true(heal >= 0, "a hurt player should be offered healing")
	_expect_true(lift >= 0, "a cursed player should be offered a curse lift")
	worn.coins = 100
	var max_before := worn.max_hearts
	worn.buy(lift)
	_expect_false(worn.has_curse("brittle"), "the lift should remove the curse")
	_expect_eq(worn.max_hearts, max_before + RunState.BRITTLE_LOSS, "lifting Brittle Heart gives the maximum back")

func test_new_events() -> void:
	var run := RunState.new(1)
	run.coins = 10
	run.resolve_event("smith", 0)
	_expect_eq([run.coins, int(run.shapes["line"])], [7, 1], "the smith sharpens your lines for 3 coins")
	run.resolve_event("smith", 1)
	_expect_eq([run.coins, int(run.shapes["line"])], [0, 2], "or everything for 7")
	_expect_false(run.event_choice_open("fountain", 0), "an empty purse buys no wish")
	run.hearts = 2
	run.coins = 5
	run.resolve_event("fountain", 0)
	_expect_eq([run.coins, run.hearts], [0, run.max_hearts], "the fountain takes every coin and heals you")
	run.coins = 5
	_expect_false(run.event_choice_open("fountain", 1), "with no curse there's nothing to lift")
	run.add_curse("crooked")
	run.resolve_event("fountain", 1)
	_expect_eq([run.coins, run.curses], [2, []], "3 coins lift a curse")
	_expect_false(run.event_choice_open("pawnbroker", 0) or run.event_choice_open("pawnbroker", 1), "nothing to pawn")
	run.apply_reward({"type": "relic", "id": "quiver"})
	run.apply_reward({"type": "relic", "id": "anchor"})
	run.apply_reward({"type": "item", "id": "swap"})
	run.resolve_event("pawnbroker", 0)
	_expect_eq([run.coins, run.relics], [12, ["quiver"]], "the newest relic sells for 10")
	run.resolve_event("pawnbroker", 1)
	_expect_eq([run.coins, run.items], [16, {}], "and an item for 4")
	_expect_false(run.event_choice_open("wanderer", 0), "you need an item to give")
	run.apply_reward({"type": "item", "id": "swap"})
	run.resolve_event("wanderer", 0)
	_expect_eq([run.items.size(), run.shapes.size()], [0, 2], "the wanderer trades an item for a shape")
	var old: String = run.shapes.keys()[-1]
	run.resolve_event("shapeshifter", 0)
	_expect_false(run.shapes.has(old), "the shapeshifter takes your newest shape")
	_expect_eq(int(run.shapes[run.shapes.keys()[-1]]), 2, "for one worth 2 more")
	_expect_false(RunState.new(1).event_choice_open("shapeshifter", 0), "but never your lines")
	var won := 0
	for s in range(1, 41):
		var brave := RunState.new(s)
		brave.resolve_event("trial", 0)
		won += brave.relics.size()
		_expect_eq(brave.hearts, brave.max_hearts - (0 if brave.relics.size() == 1 else 2), "the trial gives a relic or costs 2 hearts")
	_expect_true(won >= 10 and won <= 30, "at about even odds: %d of 40" % won)

# Whatever state you're in, a choice that's open can be taken, never costs more
# than you have, and there's always one that's open.
func test_event_choices_can_all_be_made() -> void:
	for id in RunState.EVENTS:
		var choices: Array = RunState.EVENTS[id]["choices"]
		for rich in [false, true]:
			var open := 0
			for c in range(choices.size()):
				var run := RunState.new(3)
				if rich:
					run.coins = 20
					run.add_curse("crooked")
					run.apply_reward({"type": "relic", "id": "anchor"})
					for n in range(2):
						run.apply_reward({"type": "item", "id": "pin"})
					run.apply_reward({"type": "shape", "kind": "square"})
					run.hearts -= 1
				else:
					run.coins = 0
					run.hearts = 1
				if not run.event_choice_open(id, c):
					_expect_false(rich, "%s, choice %d should be open with plenty in hand" % [id, c])
					continue
				open += 1
				_expect_true(run.resolve_event(id, c) != "", "%s, choice %d should say what happened" % [id, c])
				_expect_true(run.coins >= 0 and run.hearts >= 1 and run.shapes.has("line"), "%s, choice %d takes too much" % [id, c])
			_expect_true(open > 0, "%s should always leave a way out" % id)

func test_run_relics() -> void:
	var run := RunState.new(1)
	for id in ["purse", "bandage", "thick_skin", "tinkerer", "haggler"]:
		run.apply_reward({"type": "relic", "id": id})
	run.record_result(RunState.COMPUTER, 30)
	_expect_eq(run.hearts, run.max_hearts - 2, "Thick Skin takes 1 off a blowout")
	run.record_result(RunState.COMPUTER, 0)
	_expect_eq(run.hearts, run.max_hearts - 3, "but a near miss still costs 1")
	run.record_result(RunState.PLAYER, 2)
	_expect_eq(run.last_coins, RunState.COIN_BASE + 1 + RunState.PURSE_COINS, "Deep Pockets pays extra")
	_expect_eq(run.hearts, run.max_hearts - 2, "the Bandage gives a heart back")
	_expect_eq(run.items.size(), 0, "the Tinkerer finds nothing on the first win")
	_expect_eq(run.last_perks.size(), 1, "so only the Bandage is mentioned")
	var later := RunState.from_save(run.to_save())
	later.record_result(RunState.PLAYER, 2)
	_expect_eq(later.items.size(), 1, "but an item on the second, saved and loaded in between")
	_expect_eq(later.last_perks.size(), 2, "and the reward screen can say so")
	later.record_result(RunState.PLAYER, 2)
	_expect_eq(later.tinkering, 1, "then it starts over")
	run.skip_offers()
	for j in run.open_stops():
		if String(run.fork_nodes()[j]["type"]) == "shop":
			run.choose_node(j)
			break
	_expect_false(run.shop.is_empty(), "the first fork has a shop")
	for slot in run.shop:
		_expect_eq(int(slot["price"]), int(RunState.PRICES[slot["reward"]["type"]]) - 1, "the Haggler takes 1 off")

func test_bosses() -> void:
	var seen: Dictionary = {}
	var last := RunState.ROUNDS.size() - 1
	for s in range(1, 41):
		var run := RunState.new(s)
		var spec := run.round_spec(last)
		seen[spec["name"]] = int(seen.get(spec["name"], 0)) + 1
		_expect_eq(RunState.new(s).boss, run.boss, "a seed always has the same boss")
		_expect_true(run.boss_rule_for(spec) != "", "%s should get a boss rule" % spec["name"])
		var back := RunState.from_save(run.to_save())
		_expect_eq(back.boss, run.boss, "a saved run keeps its boss")
	_expect_eq(seen.size(), 1 + RunState.OTHER_BOSSES.size(), "every boss should turn up: %s" % str(seen))
	# A run from before there was a second boss.
	var warden := RunState.new(1)
	warden.boss = 1
	var old := warden.to_save()
	old.erase("boss")
	_expect_eq(RunState.from_save(old).round_spec(last)["name"], RunState.ROUNDS[last]["name"], "an older save meets the first boss")
	var tiles := warden.round_tiles(warden.round_spec(last))
	_expect_eq([tiles[0], tiles[12], tiles[24], tiles.count("trap")], ["bolt", "wall", "bolt", 1], "the Warden's yard is laid out")

func test_boards_are_dealt() -> void:
	var seen: Dictionary = {}
	for s in range(1, 61):
		var run := RunState.new(s)
		_expect_eq(RunState.new(s).boards, run.boards, "a seed always has the same boards")
		_expect_eq(RunState.from_save(run.to_save()).boards, run.boards, "a saved run keeps them")
		_expect_eq(run.round_spec(0)["name"], RunState.ROUNDS[0]["name"], "every run warms up the same way")
		for i in RunState.OTHER_ROUNDS:
			var spec := run.round_spec(i)
			seen[spec["name"]] = true
			_expect_eq(RunState._index_of(spec), i, "%s is round %d" % [spec["name"], i + 1])
		for layer in run.map:
			for node in layer.get("nodes", []):
				if node["type"] == "elite":
					var k := int((run.map.find(layer) - 1) / 2)
					_expect_eq(node["spec"]["name"], "Elite: %s" % run.round_spec(k)["name"], "an elite is a rematch")
					_expect_true(int(node["spec"]["terrain"]["fire"]) >= RunState.ELITE_FIRES, "with fires of its own")
	for i in RunState.OTHER_ROUNDS:
		for spec in [RunState.ROUNDS[i]] + RunState.OTHER_ROUNDS[i]:
			_expect_true(seen.has(spec["name"]), "%s should turn up" % spec["name"])
	var names := _every_round().map(func(spec): return spec["name"])
	for n in names:
		_expect_eq(names.count(n), 1, "only one round is called %s" % n)
	# A run from before there were any.
	var old := RunState.new(2).to_save()
	old.erase("boards")
	var back := RunState.from_save(old)
	for i in RunState.OTHER_ROUNDS:
		_expect_eq(back.round_spec(i)["name"], RunState.ROUNDS[i]["name"], "an older save plays the boards it had")

func test_newer_relics() -> void:
	var run := RunState.new(1)
	var spec := run.current_round()
	var usual := run.player_arrows(spec)
	run.relics = ["stubborn"]
	_expect_eq(run.player_arrows(spec), usual, "nothing extra the first time")
	run.record_result(RunState.COMPUTER, 1)
	_expect_eq(run.player_arrows(spec), usual + RunState.STUBBORN_ARROWS, "more arrows to play it again")
	_expect_eq(run.player_arrows(run.round_spec(1)), int(run.round_spec(1)["player_arrows"]), "but not for the next round")
	_win(run)
	_expect_eq(run.player_arrows(run.current_round()), int(run.current_round()["player_arrows"]), "even once you're there")
	run = _at_elite_fork(2)
	run.choose_node(_elite_index(run))
	run.relics = ["trophy"]
	run.hearts = 5
	run.record_result(RunState.PLAYER, 2)
	_expect_eq(run.hearts, 5 + RunState.TROPHY_HEAL, "the Trophy heals after an elite")
	run = RunState.new(1)
	run.relics = ["bedroll", "trophy"]
	run.hearts = 1
	_win(run)
	_expect_eq(run.hearts, 1, "and only then")
	run.take_rest(run.rest_options()[0])
	_expect_eq(run.hearts, 1 + RunState.REST_HEAL + RunState.BEDROLL_HEAL, "the Bedroll makes for a better rest")
	_expect_true(run.rest_options()[1]["label"].contains("+2"), "and training")
	run.take_rest(run.rest_options()[1])
	_expect_eq(run.shapes["line"], 2, "which adds 2")

func test_newer_events() -> void:
	var run := RunState.new(1)
	run.coins = 7
	run.hearts = 4
	run.resolve_event("herbalist", 0)
	_expect_eq([run.coins, run.max_hearts, run.hearts], [2, RunState.STARTING_HEARTS + 2, 6], "the Herbalist makes you tougher")
	run.resolve_event("herbalist", 1)
	_expect_eq([run.coins, run.hearts], [0, 8], "or patches you up")
	run.items = {"pin": 1}
	_expect_false(run.event_choice_open("collector", 0), "the Collector wants 2 items")
	run.items = {"pin": 1, "swap": 2}
	run.resolve_event("collector", 0)
	_expect_eq([run.items.values().reduce(func(a, b): return a + b, 0), run.relics.size()], [1, 1], "and gives a relic for them")
	run.resolve_event("library", 0)
	_expect_eq([run.hearts, run.shapes.size()], [6, 2], "a night's reading teaches a shape")
	var newest: String = run.shapes.keys()[-1]
	run.resolve_event("library", 1)
	_expect_eq(run.shapes[newest], 1, "and a page improves it")

func test_the_exile() -> void:
	var locked := ["lucky_charm", "star_map"]
	for s in range(1, 30):
		var run := RunState.new(s, {"character": "exile", "locked": locked})
		_expect_eq([run.relics.size(), run.curses.size()], [2, 1], "the Exile starts with 2 relics and a curse")
		_expect_true(run.relics[0] != run.relics[1], "two different ones")
		_expect_false(run.relics.any(func(id): return locked.has(id)), "none of them locked")
		_expect_eq(RunState.new(s, {"character": "exile", "locked": locked}).relics, run.relics, "the same for a seed")
	_expect_eq(RunState.new(4, {"character": "exile", "tier": 5}).curses.size(), 2, "the top tier adds its own curse")

func test_events() -> void:
	var run := RunState.new(1)
	run.coins = 2
	_expect_false(run.event_choice_open("dice", 0), "the dice need 4 coins")
	run.coins = 10
	run.resolve_event("dice", 0)
	_expect_true(run.coins in [6, 14], "the dice win or lose 4: %d" % run.coins)
	var coins := run.coins
	run.resolve_event("cache", 0)
	_expect_eq(run.coins, coins + 6, "the cache's coins")
	run.resolve_event("cache", 1)
	_expect_eq(run.items.size(), 1, "the cache's device is an item")
	run.resolve_event("dealer", 0)
	_expect_eq(run.relics.size(), 1, "the dealer hands over a relic")
	_expect_eq(run.curses.size(), 1, "and a curse")
	coins = run.coins
	run.resolve_event("idol", 0)
	_expect_eq(run.coins, coins + 12, "the idol's coins")
	_expect_eq(run.curses.size(), 2, "and its curse")
	var line_before := int(run.shapes[GameLogic.KIND_LINE])
	var hearts := run.hearts
	run.resolve_event("shrine", 0)
	_expect_eq(int(run.shapes[GameLogic.KIND_LINE]), line_before + 1, "the shrine sharpens every shape")
	_expect_eq(run.hearts, hearts - 3, "for 3 hearts")
	run.hearts = 3
	_expect_false(run.event_choice_open("shrine", 0), "the shrine won't take your last hearts")
	for id in RunState.EVENTS:
		_expect_eq(run.resolve_event(id, 1 if id != "cache" else 0) != "", true, "%s should say what happened" % id)

func test_rests() -> void:
	var run := RunState.new(1)
	run.hearts = 3
	var options := run.rest_options()
	_expect_eq(String(options[0]["action"]), "heal", "resting heals")
	run.take_rest(options[0])
	_expect_eq(run.hearts, 3 + RunState.REST_HEAL, "by REST_HEAL")
	run.take_rest(options[1])
	_expect_eq(int(run.shapes[GameLogic.KIND_LINE]), 1, "training adds a point to a shape")
	run.hearts = run.max_hearts
	run.take_rest(options[0])
	_expect_eq(run.hearts, run.max_hearts, "resting can't heal past the maximum")

# ---------------------------------------------------------------------------
# Characters, tiers, locks, score, daily
# ---------------------------------------------------------------------------

func test_characters() -> void:
	var architect := RunState.new(1, {"character": "architect"})
	for kind in ["line", "diamond", "square"]:
		_expect_true(architect.shapes.has(kind), "the Architect starts scoring %s" % kind)
	_expect_eq(architect.max_hearts, 8, "with 8 hearts")
	_expect_eq(architect.hearts, 8, "and they're full")
	_expect_eq(architect.shapes_taken, 0, "starting shapes aren't 'taken'")
	var gambler := RunState.new(1, {"character": "gambler"})
	_expect_eq(gambler.coins, 12, "the Gambler starts with 12 coins")
	_expect_true(gambler.has_perk("random_stars"), "and finds ★ cells everywhere")
	gambler.record_result(RunState.PLAYER, 0)
	_expect_eq(gambler.last_coins, RunState.COIN_BASE + RunState.COIN_BONUS, "and wins pay extra")
	_expect_eq(RunState.new(1, {"character": "nobody"}).character, "novice", "an unknown character is the Novice")
	_expect_eq(str(architect.map), str(RunState.new(1).map), "the character doesn't change the road")

func test_tiers() -> void:
	var base: Dictionary = RunState.ROUNDS[0]
	var one := RunState.new(1, {"tier": 1})
	_expect_eq(int(one.current_round()["ai"]), int(base["ai"]), "tier 1: the Warm-up stays gentle")
	one.record_result(RunState.PLAYER, 0)
	one.round_index = 1
	_expect_eq(int(one.current_round()["ai"]), int(RunState.ROUNDS[1]["ai"]) + 1,
		"but after it the computer plays a level smarter")
	_expect_eq(int(RunState.new(1, {"tier": 1}).current_round()["target"]), int(base["target"]), "but the target's the same")
	var two := RunState.new(1, {"tier": 2})
	_expect_eq(two.coins, 0, "tier 2: no starting coins")
	_expect_eq(RunState.new(1, {"tier": 2, "character": "gambler"}).coins, 6, "but the Gambler keeps half")
	two.record_result(RunState.PLAYER, 0)
	_expect_eq(two.last_coins, RunState.COIN_BASE - 1, "and wins pay 1 less")
	_expect_eq(RunState.new(1, {"tier": 3}).max_hearts, RunState.STARTING_HEARTS - 2, "tier 3: 2 fewer hearts")
	var four := RunState.new(1, {"tier": 4})
	_expect_eq(int(four.current_round()["target"]), int(base["target"]) + 1, "tier 4: your target's 1 higher")
	_expect_eq(RunState.computer_target(four.current_round()), int(base["target"]), "but not the computer's")
	_expect_eq(RunState.computer_target(base), int(base["target"]), "otherwise they're the same")
	_expect_true(four.describe(base).contains("You need %d" % (int(base["target"]) + 1)),
		"and round previews show the higher target")
	_expect_eq(RunState.new(1, {"tier": 5}).curses.size(), 1, "tier 5: you start with a curse")
	_expect_eq(RunState.new(1, {"tier": 99}).tier, RunState.TIERS.size() - 1, "tiers past the top are the top")
	_expect_eq(int(RunState.new(1).current_round()["ai"]), int(base["ai"]), "the standard tier changes nothing")

# Locked relics and shapes must stay out of offers, bargains and shops.
func test_locked_content_never_turns_up() -> void:
	var locked := ["lucky_charm", "first_strike", "ring", "x_cross"]
	for s in range(1, 31):
		var run := RunState.new(s, {"locked": locked})
		for step in range(3):
			run.record_result(RunState.PLAYER)
			for offer in run.offers:
				_expect_false(_mentions(offer, locked), "seed %d offered locked %s" % [s, str(offer)])
			run.skip_offers()
			for j in range(run.fork_nodes().size()):
				if String(run.fork_nodes()[j]["type"]) == "shop":
					run.choose_node(j)
					for slot in run.shop:
						_expect_false(_mentions(slot["reward"], locked), "seed %d's shop sold locked %s" % [s, str(slot["reward"])])
					break
			run.finish_node()
			run.resolve_event("dealer", 0)
		_expect_false(run.relics.has("lucky_charm") or run.relics.has("first_strike"), "seed %d's dealer gave a locked relic" % s)

func _mentions(reward: Dictionary, ids: Array) -> bool:
	if ids.has(String(reward.get("id", ""))) or ids.has(String(reward.get("kind", ""))):
		return true
	for part in reward.get("rewards", []):
		if _mentions(part, ids):
			return true
	return false

func test_run_stats() -> void:
	var run := RunState.new(1)
	run.apply_reward({"type": "shape", "kind": "l_shape"})
	run.apply_reward({"type": "shape", "kind": "l_shape"})
	run.apply_reward({"type": "upgrade", "kind": "line"})
	_expect_eq(run.shapes_taken, 1, "only a new shape counts as taken")
	run.record_result(RunState.PLAYER, 30)
	_expect_eq(run.max_coins, run.coins, "the most coins held follows a big win")
	run.coins = 0
	_expect_true(run.max_coins > 0, "and stays after spending")

func test_score() -> void:
	var run := RunState.new(1)
	run.record_result(RunState.PLAYER, 0)
	run.skip_offers()
	var expected := 100 * 1 + 10 * run.hearts + run.coins
	_expect_eq(run.score(), expected, "100 a round won, 10 a heart, plus coins")
	run.elites_beaten = 2
	_expect_eq(run.score(), expected + 100, "50 per elite beaten")
	var won := RunState.new(1)
	for i in range(won.round_count()):
		won.record_result(RunState.PLAYER)
		won.skip_offers()
	_expect_true(won.score() >= 500 + 100 * won.round_count(), "a won run adds 500")

func test_daily_seed() -> void:
	var a := RunState.daily_seed("2026-12-25")
	_expect_eq(a, RunState.daily_seed("2026-12-25"), "the same day, the same seed")
	_expect_true(a >= 100000 and a <= 999999, "six digits")
	_expect_true(a != RunState.daily_seed("2026-12-26"), "another day, another seed")
	_expect_true(RunState.today_key().length() == 10, "today's key is a YYYY-MM-DD date: %s" % RunState.today_key())

func test_computer_extra_shapes() -> void:
	var run := RunState.new(1)
	run.rivals.clear()
	_expect_eq(run.computer_extra_shapes(RunState.ROUNDS[0]), {"corners": 2}, "round 1 has the corners extra")
	_expect_eq(run.computer_extra_shapes(RunState.ROUNDS[1]), {}, "shared shapes aren't extra")
	run.apply_reward({"type": "shape", "kind": "corners"})
	_expect_eq(run.computer_extra_shapes(RunState.ROUNDS[0]), {}, "a shape you score too isn't extra")
	run.apply_reward({"type": "shape", "kind": "l_shape"})
	run.rivals[1] = "copycat"
	_expect_eq(run.computer_extra_shapes(RunState.ROUNDS[1]).keys(), ["l_shape"], "the Copycat's copy is extra, though you score it")

func test_new_relics_and_characters() -> void:
	var run := RunState.new(1)
	run.relics = ["whetstone", "phoenix", "piggy_bank"]
	run.apply_reward({"type": "shape", "kind": "ring"})
	_expect_eq(run.shapes["ring"], 1, "the Whetstone sharpens a new shape")
	run.hearts = 1
	run.record_result(RunState.COMPUTER, 9)
	_expect_eq([run.hearts, run.revived, run.last_outcome], [RunState.PHOENIX_HEARTS, true, RunState.ROUND_LOST], "the Phoenix Feather brings you back")
	_expect_false(run.has_relic("phoenix"), "once")
	run.hearts = 1
	run.record_result(RunState.COMPUTER, 9)
	_expect_eq(run.last_outcome, RunState.RUN_LOST, "and then it's over")
	for coins in [[4, 0], [11, 2], [90, RunState.PIGGY_MAX]]:
		run = RunState.new(1)
		run.relics = ["piggy_bank"]
		run.coins = coins[0]
		run.record_result(RunState.PLAYER, 1)
		_expect_eq(run.last_coins, RunState.COIN_BASE + coins[1], "the Piggy Bank on %d coins" % coins[0])
	var archer := RunState.new(1, {"character": "archer"})
	_expect_eq(archer.player_arrows(RunState.ROUNDS[0]), int(RunState.ROUNDS[0]["player_arrows"]) + 1, "the Archer's extra arrow")
	_expect_eq(archer.relics, ["momentum"], "and relic")
	var tinker := RunState.new(1, {"character": "tinker"})
	_expect_eq([tinker.relics, tinker.items], [["tinkerer"], {"eraser": 1}], "the Tinker's bag")
	tinker.use_item("eraser")
	_expect_eq(RunState.new(1, {"character": "tinker"}).items, {"eraser": 1}, "a fresh one each run")
	# A run saved before the Phoenix Feather.
	var old := tinker.to_save()
	old.erase("revived")
	old.erase("tinkering")
	_expect_true(RunState.from_save(old) != null, "an older save still loads")

func test_new_rivals_and_boss_rules() -> void:
	for id in ["copycat", "banker", "arsonist", "mason"]:
		_expect_true(RunState.RIVALS.has(id), "%s should be in the rival pool" % id)
	for id in ["closing", "sudden_death", "wildfire", "double_time"]:
		_expect_true(RunState.BOSS_RULES.has(id), "%s should be in the boss rule pool" % id)
	var run := RunState.new(1)
	var spec: Dictionary = RunState.ROUNDS[1]
	run.rivals[1] = "copycat"
	_expect_false(run.computer_shape_config(spec).has("l_shape"), "the Copycat copies nothing you haven't got")
	run.apply_reward({"type": "shape", "kind": "l_shape"})
	run.apply_reward({"type": "shape", "kind": "ring"})
	var config := run.computer_shape_config(spec)
	_expect_true(config.has("ring"), "it learns the newest shape you picked up")
	_expect_false(config.has("l_shape"), "but only the newest")
	_expect_eq(int(config["ring"]["points"]), RunState.base_points(spec, "ring"), "at the board's base value")
	run.shapes["ring"] = 3
	_expect_eq(int(run.computer_shape_config(spec)["ring"]["points"]), RunState.base_points(spec, "ring"),
		"your upgrades stay yours")

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)

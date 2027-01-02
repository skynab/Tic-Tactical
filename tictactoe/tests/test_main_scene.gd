extends RefCounted

# Integration tests that drive the real Main scene. Where test_game_logic.gd
# exercises the pure board math, these instantiate Main.tscn and play moves
# through it — which is what catches broken node paths in the scene/script
# wiring and mistakes in the turn/scoring flow that pure functions can't see.
#
# Each test builds its own fresh Main instance so nothing leaks between them.
# The run mode's script (RunController.gd, on the scene's RunMode node) is
# reached through `main.run_mode`; the board itself stays on `main`.

var failures: Array = []

# `root` is the SceneTree root supplied by run_tests.gd; instances have to be
# added to it for _ready to fire.
func run_all(root: Window) -> Array:
	failures = []
	# These tests start and finish runs, and the game saves runs to the
	# player's profile. Without the runner's throwaway profile they'd write
	# to the real one, so don't run them at all.
	if Profile.session_path() == Profile.DEFAULT_PATH:
		return ["the scene tests need run_tests.gd's throwaway profile (they'd write to the real one); not run"]
	test_scene_wiring(root)
	test_run_layer_lets_clicks_through(root)
	test_classic_line_win(root)
	test_classic_corners_win(root)
	test_classic_points_are_ignored_for_the_verdict(root)
	test_points_mode_accumulates_without_ending(root)
	test_points_mode_wins_on_target(root)
	test_points_mode_claim_blocks_refarming(root)
	test_rebuilt_pays_option(root)
	test_dialogs_let_the_window_close(root)
	test_paid_marks_stay_paid_however_they_move(root)
	test_square_rebuilt_after_a_shift_pays(root)
	test_shapes_built_off_a_four_in_a_row(root)
	test_unscored_shapes_say_why(root)
	test_moves_show_what_they_would_score(root)
	test_forecast_keeps_fog_and_separate_shapes(root)
	test_what_scored_is_shown(root)
	test_quake_keeps_the_score_note(root)
	test_full_board_waits_for_arrows(root)
	test_computer_plays_on_after_a_full_board(root)
	test_points_row_visibility_follows_win_mode(root)
	test_new_game_clears_round_points(root)
	test_empty_condition_set_falls_back_to_lines(root)
	test_unavailable_edges_condition_falls_back_to_lines(root)
	test_no_warning_for_a_sane_config(root)
	test_warning_when_board_has_too_few_edge_cells(root)
	test_warning_when_edge_combinations_exceed_the_cap(root)
	test_warning_when_nothing_is_ticked(root)
	test_four_by_four_preset_reseeds_squares_and_diamonds(root)
	test_config_dialog_fits_its_contents(root)
	test_a_finger_scrolls_from_anywhere(root)
	test_new_game_opens_on_the_preset(root)
	test_layout_fits_the_design_viewport(root)
	test_online_play_folds_away(root)
	test_stretch_settings_scale_the_ui(root)
	test_web_build_uses_the_compatibility_renderer(root)
	test_symbols_dont_need_system_fonts(root)
	test_clamped_window_size(root)
	test_win_condition_diagrams(root)
	test_diagrams_dim_when_condition_is_off(root)
	test_export_presets_match_the_build_workflow(root)
	test_the_page_can_be_installed(root)
	test_icon_shows_its_marks()
	test_placed_marks_keep_their_color(root)
	test_marks_scale_with_the_board(root)
	test_phone_shapes()
	test_cells_fill_the_room()
	test_phone_layout_fits_and_undoes(root)
	test_build_folds_on_a_short_phone(root)
	test_compact_layout_fits_a_full_run(root)
	test_side_panel_holds_a_full_run(root)
	test_text_is_big_enough(root)
	# Board animations and the arrow preview
	test_shifts_change_the_board_before_animating(root)
	test_animations_never_change_the_game(root)
	test_covered_cells_keep_their_state(root)
	test_new_game_drops_animations(root)
	test_arrow_hover_previews_the_shift(root)
	test_preview_ends_when_the_finger_lifts(root)
	test_preview_only_for_arrows_you_can_press(root)
	test_preview_uses_wraparound_and_terrain(root)
	test_preview_hides_fogged_marks(root)
	test_rules_and_items_animate(root)
	test_sound_button(root)
	test_effects_and_music_are_separate(root)
	test_music_follows_the_game(root)
	test_phone_buzzes(root)
	test_switching_language(root)
	test_translations_are_whole()
	test_settings_take_effect(root)
	test_settings_fit(root)
	test_size_button(root)
	test_no_arrows_leaves_more_room(root)
	test_holding_zooms_in(root)
	test_taps_between_squares(root)
	test_every_puzzle_can_be_solved(root)
	test_gamepad_plays_the_board(root)
	test_gamepad_reaches_everything(root)
	test_gamepad_in_dialogs(root)
	test_puzzle_mode(root)
	test_daily_puzzle(root)
	test_mark_colors_are_earned(root)
	test_riveter_and_star_map(root)
	test_achievements_are_earned(root)
	test_new_screens_fit(root)
	test_daily_result_can_be_copied(root)
	test_run_makes_room_on_a_phone(root)
	test_run_history_screen(root)
	test_bad_saved_settings(root)
	test_high_contrast_recolors_the_board(root)
	test_animations_off(root)
	test_scoring_shows_on_the_board(root)
	test_scoring_note_outlasts_the_computers_reply(root)
	test_scoring_keeps_fogged_marks_hidden(root)
	test_four_by_four_round_lines(root)
	# Computer opponent
	test_opponent_defaults_to_human(root)
	test_computer_replies_to_your_move(root)
	test_computer_blocks_in_the_real_game(root)
	test_clicks_are_ignored_on_the_computers_turn(root)
	test_connecting_switches_the_computer_off(root)
	# Online play
	test_codes_in_links()
	test_guest_catches_up_and_plays_along(root)
	test_observers_only_watch(root)
	test_moves_out_of_turn_are_refused(root)
	test_online_play_pauses_for_an_absent_player(root)
	test_snapshot_of_a_finished_round(root)
	test_bad_snapshots_are_refused(root)
	# Roguelike run
	test_starting_a_run_sets_up_round_one(root)
	test_winning_a_run_round_moves_on(root)
	test_losing_a_run_round_costs_a_heart(root)
	test_losing_every_heart_returns_to_free_play(root)
	test_abandoning_a_run_restores_free_play(root)
	test_leaving_a_finished_run_still_records_it(root)
	test_a_won_run_can_go_on(root)
	test_endless_screens(root)
	test_endless_head_marks(root)
	test_free_play_is_remembered(root)
	test_odd_saved_free_play_is_ignored(root)
	test_saves_stay_where_they_were()
	test_same_run_seed_same_board(root)
	test_layout_fits_during_a_run(root)
	test_a_run_round_plays_to_a_finish(root)
	# Run builds: per-side shapes, rewards, relics, items
	test_each_side_scores_its_own_shapes(root)
	test_taking_a_shape_reward_adds_it(root)
	test_reward_screen_fits(root)
	test_head_start_and_quiver(root)
	test_first_strike_places_two(root)
	test_momentum_refunds_a_scoring_arrow(root)
	test_wraparound_keeps_your_pieces(root)
	test_star_seeker_doubles_the_bonus(root)
	test_lucky_charm_in_the_result_screen(root)
	test_eraser_item(root)
	test_convert_item(root)
	test_double_move_item(root)
	test_rotate_item(root)
	test_pin_item(root)
	test_swap_item(root)
	test_anchor_relic(root)
	test_nudge_item(root)
	test_items_wait_for_your_turn(root)
	test_layout_fits_with_a_full_build(root)
	# Terrain
	test_free_play_has_no_terrain(root)
	test_free_play_scatters_tiles(root)
	test_scattered_tiles_leave_a_game(root)
	test_tile_warnings(root)
	test_free_play_tiles_sit_out_a_run(root)
	test_online_games_share_their_tiles(root)
	test_reward_shapes_in_free_play(root)
	test_powers_in_free_play(root)
	test_relic_powers_in_free_play(root)
	test_powers_against_the_computer(root)
	test_powers_sit_out_a_run(root)
	test_the_computer_uses_its_items(root)
	test_grudge(root)
	test_events_fit_the_screen(root)
	test_help_button_is_clear_of_the_run_bar(root)
	test_the_warden(root)
	test_help(root)
	test_powers_in_online_games(root)
	test_hosting_opens_a_connection(root)
	test_power_controls(root)
	test_presets_set_up_their_games(root)
	test_preset_follows_the_controls(root)
	test_presets_play_to_a_finish(root)
	test_playing_as_o(root)
	test_taking_turns_to_go_first(root)
	test_runs_ignore_your_side(root)
	test_second_side_gets_first_strike_too(root)
	test_undo_between_two_people(root)
	test_undo_against_the_computer(root)
	test_undo_puts_everything_back(root)
	test_undo_after_the_game_ends(root)
	test_no_undo_in_a_run_or_online(root)
	test_keys_play_the_board(root)
	test_keys_reach_the_arrows(root)
	test_keys_for_the_buttons(root)
	test_keys_leave_dialogs_and_text_alone(root)
	test_keys_skip_gaps(root)
	test_keys_use_items(root)
	test_keys_pick_a_stop(root)
	test_the_tutorial(root)
	test_leaving_the_tutorial_restores_the_game(root)
	test_the_tutorial_is_offered_once(root)
	test_the_tutorial_fits(root)
	test_thinking_is_spread_over_frames(root)
	test_new_game_while_thinking(root)
	test_the_donut_has_a_hole(root)
	test_gold_pays_extra(root)
	test_traps_go_off_once(root)
	test_fire_burns_after_four_turns(root)
	test_sliding_off_a_fire_saves_the_piece(root)
	test_fire_opens_a_full_board(root)
	test_undo_and_guests_keep_the_fires(root)
	test_terrain_shapes_slides_in_play(root)
	test_computer_stays_off_closed_cells(root)
	test_terrain_clears_after_the_run(root)
	test_layout_fits_with_every_tile(root)
	# Rivals, boss rules, curses
	test_mirror_rival(root)
	test_hoarder_rival(root)
	test_thief_rival(root)
	test_twins_rival(root)
	test_shifter_rival(root)
	test_gravity_boss_rule(root)
	test_fog_boss_rule(root)
	test_quake_boss_rule(root)
	test_curses_in_play(root)
	test_copycat_rival(root)
	test_extra_shapes_are_announced(root)
	test_free_play_lists_its_shapes(root)
	test_free_play_shapes_fit(root)
	test_shapes_are_centered(root)
	test_shapes_share_a_line(root)
	test_threat_warning_fits_the_boss(root)
	test_rivals_are_announced(root)
	test_every_rule_can_be_looked_up(root)
	test_everything_has_a_picture()
	test_pictures_show(root)
	test_pictures_fit_a_phone(root)
	test_compass_and_second_wind(root)
	test_arsonist_and_mason(root)
	test_double_time(root)
	test_run_info_can_be_hidden(root)
	test_a_round_survives_closing_the_game(root)
	test_every_run_screen_can_be_resumed(root)
	test_a_finished_run_is_not_saved(root)
	test_banker_rival(root)
	test_closing_in_boss_rule(root)
	test_wildfire_boss_rule(root)
	test_sudden_death_boss_rule(root)
	# The map and economy
	test_the_fork_shows_the_map(root)
	test_map_button_shows_the_road(root)
	test_shop_stop(root)
	test_event_stop(root)
	test_rest_stop(root)
	test_elite_stop(root)
	test_elite_loss_moves_on(root)
	test_blowouts_cost_more(root)
	test_map_fits_the_screen(root)
	# Progress between runs
	test_start_screen_with_a_fresh_profile(root)
	test_daily_run_option(root)
	test_starting_a_run_is_saved(root)
	test_a_finished_run_unlocks_and_saves(root)
	test_characters_from_the_start_screen(root)
	test_start_screen_fits(root)
	test_notakto_one_board(root)
	test_notakto_dead_boards_close(root)
	test_notakto_arrows(root)
	test_notakto_arrow_setting(root)
	test_notakto_against_the_computer(root)
	test_notakto_clears_and_restores_settings(root)
	test_notakto_over_a_run(root)
	test_notakto_online(root)
	test_notakto_fits_a_phone(root)
	return failures

# ---------------------------------------------------------------------------
# Scene wiring
# ---------------------------------------------------------------------------

# Every node the script reaches for has to exist, or _ready would have failed
# outright. This asserts the pieces the new win-condition UI depends on.
func test_scene_wiring(root: Window) -> void:
	var main := _make_main(root)
	_expect_eq(main.cells.size(), 9, "default board should have 9 cells")
	_expect_true(main.new_game.win_mode_option != null, "WinModeOption should be wired")
	_expect_true(main.new_game.points_target_spin != null, "PointsTargetSpinBox should be wired")
	_expect_true(main.points_row != null, "PointsRow should be wired")
	_expect_true(main.new_game.pattern_warn_label != null, "PatternWarnLabel should be wired")
	_expect_eq(main.new_game.pattern_controls.size(), GameLogic.KIND_NAMES.size(), "every pattern kind should have dialog controls")
	for kind in main.new_game.pattern_controls:
		var controls: Dictionary = main.new_game.pattern_controls[kind]
		_expect_true(controls.get("check") != null, "%s check box missing" % kind)
		_expect_true(controls.get("points") != null, "%s points spinbox missing" % kind)
	# Default rules are the classic game: lines only, first-condition-wins.
	_expect_eq(main.win_mode, main.WinMode.FIRST, "default win mode should be FIRST")
	_expect_eq(main.win_patterns.size(), 8, "default 3x3 should have the 8 classic lines")
	_free_main(root, main)

# The run's dialogs and map live on the RunMode node, a full-screen Control
# drawn over the board. If it ever took the mouse, the board would stop
# answering clicks in the real game, while every test here (which calls
# _on_cell_pressed directly) still passed. So: it must ignore the mouse, and
# outside a run nothing on it may be showing.
func test_run_layer_lets_clicks_through(root: Window) -> void:
	var main := _make_main(root)
	var layer: Control = main.get_node("RunMode")
	_expect_eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"the run layer sits over the board, so it has to let clicks through")
	for child in layer.get_children():
		if child is Control:
			_expect_false(child.visible, "%s shouldn't be showing outside a run" % child.name)
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Classic mode — the first completed condition takes the round
# ---------------------------------------------------------------------------

func test_classic_line_win(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.FIRST, 5, {"line": {"enabled": true, "points": 3}})
	# X: 0, 1, 2 (top row) against O: 3, 4.
	_play(main, [0, 3, 1, 4, 2])
	_expect_true(main.game_over, "top row should end the round")
	_expect_eq(main.scores[1], 1, "X should have taken the round")
	_free_main(root, main)

# With k-in-a-row switched off and "four corners" on, the corners alone decide
# the round — the point of making win conditions configurable.
func test_classic_corners_win(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.FIRST, 5, {
		"line": {"enabled": false, "points": 3},
		"corners": {"enabled": true, "points": 2},
	})
	_expect_eq(main.win_patterns.size(), 1, "corners-only should give exactly one pattern")
	# X: 0, 2, 6, 8 (the corners) against O: 1, 3, 4.
	_play(main, [0, 1, 2, 3, 6, 4, 8])
	_expect_true(main.game_over, "four corners should end the round")
	_expect_eq(main.scores[1], 1, "X should have taken the round on corners")
	_free_main(root, main)

# In classic mode points are still tracked for the status line, but they have
# no bearing on who wins — a 1-point condition ends the round just the same.
func test_classic_points_are_ignored_for_the_verdict(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.FIRST, 99, {
		"line": {"enabled": false, "points": 3},
		"corners": {"enabled": true, "points": 1},
	})
	_play(main, [0, 1, 2, 3, 6, 4, 8])
	_expect_true(main.game_over, "a 1-point condition should still end a classic round")
	_expect_eq(main.scores[1], 1, "X should have taken the round")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Points mode — conditions bank points and play continues
# ---------------------------------------------------------------------------

# The same corners that end a classic round only bank 2 points here, and with
# the target out of reach the round carries on.
func test_points_mode_accumulates_without_ending(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 99, {
		"line": {"enabled": true, "points": 3},
		"corners": {"enabled": true, "points": 2},
	})
	_play(main, [0, 1, 2, 3, 6, 4, 8])
	_expect_false(main.game_over, "round should continue while the target is out of reach")
	_expect_eq(main.round_points[1], 2, "X should have banked 2 points for the corners")
	_expect_eq(main.round_points[2], 0, "O should have banked nothing")
	_free_main(root, main)

func test_points_mode_wins_on_target(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 2, {
		"line": {"enabled": false, "points": 3},
		"corners": {"enabled": true, "points": 2},
	})
	_play(main, [0, 1, 2, 3, 6, 4, 8])
	_expect_true(main.game_over, "reaching the points target should end the round")
	_expect_eq(main.round_points[1], 2, "X should have banked exactly the target")
	_expect_eq(main.scores[1], 1, "X should have taken the round on points")
	_free_main(root, main)

# Godot ignores the window's X while an exclusive dialog is open. Ours aren't,
# and still keep clicks off the game behind them.
func test_dialogs_let_the_window_close(root: Window) -> void:
	var main := _make_main(root)
	var dialogs: Array = main.find_children("*", "AcceptDialog", true, false)
	dialogs.append_array(main.find_children("*", "AcceptDialog", true, true).filter(func(d): return not dialogs.has(d)))
	_expect_true(dialogs.size() >= 10, "the game's dialogs should all be found")
	var shade: Control = main.layout._shade
	for dialog in dialogs:
		_expect_false(shade.visible, "nothing should be in the way before %s opens" % dialog.name)
		main.layout.popup(dialog)
		_expect_false(dialog.exclusive, "%s shouldn't stop the window closing" % dialog.name)
		_expect_true(shade.visible, "%s should keep clicks off the game" % dialog.name)
		dialog.hide()
	_expect_false(shade.visible, "the game should take clicks again after")
	# One on top of another: only the newer takes input, till it goes.
	main.layout.popup(main.new_game.config_dialog)
	main.layout.popup(main.settings_dialog)
	_expect_true(main.new_game.config_dialog.gui_disable_input, "the dialog underneath should wait")
	_expect_false(main.settings_dialog.gui_disable_input, "the one on top shouldn't")
	main.settings_dialog.hide()
	_expect_false(main.new_game.config_dialog.gui_disable_input, "and then it's the first one's turn")
	_expect_true(shade.visible, "with the game still behind it")
	main.new_game.config_dialog.hide()
	_free_main(root, main)

# O holds a square on a full board, X's arrow pushes half of it off, and O fills
# it in again. Whether that pays is an option.
func test_rebuilt_pays_option(root: Window) -> void:
	for pays in [true, false]:
		var main := _make_main(root)
		main.new_game.rebuilt_pays_checkbox.button_pressed = pays
		_configure(main, main.WinMode.POINTS, 99, {"square": {"enabled": true, "points": 2}})
		_expect_eq(main.rebuilt_pays, pays, "starting a game should take the setting")
		_expect_eq(main._capture_settings()["rebuilt_pays"], pays, "and it should be kept with the rest")
		# O's square is on the left; the last empty square is X's to fill.
		main.board = [2, 2, 1, 2, 2, 1, 1, 0, 2]
		main._refresh_cells()
		main._resolve_board(false)
		_expect_eq(main.round_points[2], 2, "O's square should pay")
		main._on_cell_pressed(7)
		_expect_true(GameLogic.is_board_full(main.board), "the board should be full")
		_expect_eq(main.round_points[2], 2, "filling the board shouldn't pay O again")
		# Left pushes half the square off; right brings the rest back.
		main.current_player = 1
		main.shifts_left = {1: 9, 2: 9}
		main._on_shift("left")
		main._on_shift("right")
		_expect_eq(main.board.slice(0, 5), [0, 2, 1, 0, 2], "O's square should have lost its left half")
		main.current_player = 2
		main._on_cell_pressed(0)
		main.current_player = 2
		main._on_cell_pressed(3)
		_expect_eq(main.round_points[2], 4 if pays else 2, "a rebuilt square should%s pay again" % ("" if pays else "n't"))
		if not pays:
			_expect_true("already scored in these squares" in main.last_score_note, "and the status line should say why")
		# The host's setting goes to whoever joins.
		var guest := _make_main(root)
		guest.online._on_mp_message(_by_wire(main.online._snapshot()), true)
		_expect_eq(guest.rebuilt_pays, pays, "an online guest should play by the host's rule")
		_expect_eq(guest.win_patterns, main.win_patterns, "with the same shapes")
		_free_main(root, guest)
		_free_main(root, main)

# A line that has paid can be slid wherever you like without paying again.
func test_points_mode_claim_blocks_refarming(root: Window) -> void:
	var main := _make_main(root)
	# Arrows must not end the turn, so X can shift twice in a row.
	main.new_game.arrows_end_turn_checkbox.button_pressed = false
	_configure(main, main.WinMode.POINTS, 99, {"line": {"enabled": true, "points": 3}})
	main.board = [0, 0, 0, 1, 1, 1, 0, 0, 0]
	main._refresh_cells()
	main._resolve_board(false)
	_expect_eq(main.round_points[1], 3, "middle row should bank 3 points")
	for direction in ["up", "down", "down"]:
		main._on_shift(direction)
		_expect_eq(main.round_points[1], 3, "sliding the row %s should pay nothing" % direction)
	_free_main(root, main)

# Everything in a run that moves marks takes what they've been paid for along.
func test_paid_marks_stay_paid_however_they_move(root: Window) -> void:
	var main := _shape_round(root, 1)
	var run_mode: Node = main.run_mode
	for id in ["rotate", "nudge", "swap"]:
		run_mode.run.apply_reward({"type": "item", "id": id})
	main.tiles = []
	main.win_patterns = GameLogic.build_patterns(4, 4, 4, {"line": {"enabled": true, "points": 4}}, 1)
	main.board = [0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0]
	main._resolve_board(false)
	_expect_eq(main.round_points[1], 4, "the row should pay")
	run_mode.item_bar._on_item_pressed("rotate")
	_expect_eq(main.board, [0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0], "the row should now be a column")
	_expect_eq(main.round_points[1], 4, "turning it shouldn't pay again")
	run_mode._quake_dir = "left"
	run_mode._quake()
	_expect_eq(main.round_points[1], 4, "nor should a quake")
	# Swap a mark out of the column for one of O's, then nudge it back in line.
	main.board[2] = 2
	run_mode.item_bar._on_item_pressed("swap")
	main._on_cell_pressed(1)
	main._on_cell_pressed(2)
	_expect_eq([main.board[1], main.board[2]], [2, 1], "the marks should trade places")
	run_mode.item_bar._on_item_pressed("nudge")
	main._on_cell_pressed(2)
	main._on_shift("left")
	_expect_eq(main.board[1], 1, "the nudge should bring it back")
	_expect_eq(main.round_points[1], 4, "and the same four marks shouldn't pay again")
	_free_main(root, main)

# Your square pays, the opponent slides it away, and you build a new one in the
# same place: that one pays too.
func test_square_rebuilt_after_a_shift_pays(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 99, {"square": {"enabled": true, "points": 2}})
	main.shifts_left = {1: 3, 2: 3}
	main.board = [1, 1, 0, 1, 0, 0, 0, 0, 0]
	main._refresh_cells()
	main._on_cell_pressed(4)
	_expect_eq(main.round_points[1], 2, "the square should pay")
	main._on_shift("up")
	_expect_eq(main.board, [1, 1, 0, 0, 0, 0, 0, 0, 0], "O's arrow should break the square up")
	main._on_cell_pressed(3)
	main._on_cell_pressed(8)
	main._on_cell_pressed(4)
	_expect_eq(main.round_points[1], 4, "the rebuilt square should pay again")
	_free_main(root, main)

# A run on round `index` with a clear, plain board, holding the L shape.
func _shape_round(root: Window, index: int) -> Node:
	var main := _make_run_main(root, 77)
	main.run_mode.run.round_index = index
	main.run_mode.run.shapes["l_shape"] = 0
	main.run_mode._start_run_round()
	main.run_mode.boss_rule = ""
	main.run_mode.rival = ""
	main.points_target = 999
	main.run_mode.computer_target = 999
	main.bonus_armed.clear()
	main.ai_move_delay = 1000.0
	return main

# Marks that made a four in a row still count towards an L or a square, from
# any position along it.
func test_shapes_built_off_a_four_in_a_row(root: Window) -> void:
	for foot in range(4):
		var main := _shape_round(root, 1)
		main.board = [1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
		main._refresh_cells()
		main._on_cell_pressed(3)
		_expect_true(main.last_score_note.contains("In a row"), "the four in a row should score")
		main.current_player = 1
		main._on_cell_pressed(4 + foot)
		_expect_true(main.last_score_note.contains("L shape"), "an L off the four at %d should score: %s" % [foot, main.last_score_note])
		main.current_player = 1
		main._on_cell_pressed(4 + (foot + 1 if foot < 3 else 2))
		_expect_true(main.last_score_note.contains("2x2 square"), "a square off the four at %d should score: %s" % [foot, main.last_score_note])
		_free_main(root, main)

# A 2x3 block of X: two squares and an L pay, and the other L's in it don't.
func test_what_scored_is_shown(root: Window) -> void:
	var main := _make_main(root)
	_select_mnk(main, 4, 4, 4)
	for kind in main.new_game.pattern_controls:
		main.new_game.pattern_controls[kind]["check"].button_pressed = kind in ["square", "l_shape"]
	main.new_game.win_mode_option.select(main.new_game.win_mode_option.get_item_index(main.WinMode.POINTS))
	main.new_game.points_target_spin.value = 6
	main._on_restart_pressed()
	for index in [2, 5, 3, 13, 6, 14, 7, 15, 10, 12, 11]:
		main._on_cell_pressed(index)
	_expect_true(main.game_over, "two squares and an L make 6")
	_expect_eq(main.paid_shapes.map(func(paid): return paid["name"]).count("2x2 square"), 2, "two squares paid")
	_expect_eq(main.paid_shapes.map(func(paid): return paid["name"]).count("L shape"), 1, "and one L")
	_expect_true(main.status_label.text.begins_with("X wins 6–0: ") and main.status_label.text.contains("2x2 square +2 ×2")
		and main.status_label.text.contains("L shape +2"), "the result says what paid: %s" % main.status_label.text)
	# The board goes through them one at a time, once the last has been shown.
	for n in range(200):
		if main.board_fx._queue.is_empty() and main.board_fx._effects.is_empty():
			break
		main.board_fx._process(0.05)
	var seen: Array = []
	for n in range(4):
		seen.append(main.board_fx.recap_shape()["cells"])
		main.board_fx._process(BoardFX.RECAP_EACH)
	_expect_eq(seen.slice(0, 3), main.paid_shapes.map(func(paid): return paid["cells"]), "each gets its turn")
	_expect_eq(seen[3], seen[0], "and round again")
	main.run_mode.readout._show_rules()
	_expect_true(_rules_text(main).contains("6 points so far"), "Rules says where they came from: %s" % _rules_text(main))
	main.run_mode.readout.rules_dialog.hide()
	# Somebody joining, or coming back, is told as well.
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	guest.online._on_mp_message(_by_wire(main.online._snapshot()), true)
	_expect_eq(guest.paid_shapes.map(func(paid): return paid["cells"]), seen.slice(0, 3), "an online guest sees the same shapes")
	_expect_eq(guest._clean_paid([4, {"cells": [99, 1], "player": 7}]).size(), 1, "but not nonsense")
	_disconnect(guest)
	_free_main(root, guest)
	# They move with their marks, and are gone from the board when one is lost.
	main._on_undo_pressed()
	_expect_eq(main.paid_shapes.size(), 2 if main.round_points[1] == 4 else 1, "undo takes the last ones back")
	_expect_true(main.board_fx.recap_shape().is_empty(), "and stops the showing")
	var made: Array = main.paid_shapes[0]["at"].duplicate()
	var before: int = main.standing_shapes().size()
	_expect_true(before > 0, "they're still standing")
	main.shifts_left[main.current_player] = 3
	main._on_shift("left")
	_expect_eq(main.paid_shapes[0]["cells"], made.map(func(idx): return idx - 1), "a shape moves with its marks")
	_expect_eq(main.paid_shapes[0]["at"], made, "but was made where it was")
	main.carry_claims({main.paid_shapes[0]["cells"][0]: -1})
	_expect_eq(main.paid_shapes[0]["cells"], [], "and one that loses a mark is gone")
	_free_main(root, main)

func test_unscored_shapes_say_why(root: Window) -> void:
	# The Donut: squares are the computer's only, unless you've picked them up.
	var main := _shape_round(root, 3)
	_expect_true(main.run_mode.run.describe(main.run_mode.run.current_round()).contains("Only the computer scores: 2x2 square"),
		"the preview should say squares aren't yours")
	main.board[0] = 1; main.board[1] = 1; main.board[5] = 1
	main._refresh_cells()
	main._on_cell_pressed(6)
	_expect_eq(main.round_points[1], 0, "a square shouldn't pay you here")
	_expect_true(main.last_score_note.contains("2x2 square: not one of your shapes"), "and it should say why: %s" % main.last_score_note)
	_free_main(root, main)
	# An L that shares a mark with one that has paid.
	main = _shape_round(root, 3)
	main.board[0] = 1; main.board[5] = 1; main.board[10] = 1
	main._refresh_cells()
	main._on_cell_pressed(11)
	_expect_true(main.last_score_note.contains("L shape"), "the first L should pay: %s" % main.last_score_note)
	main.current_player = 1
	main._on_cell_pressed(1)
	_expect_true(main.last_score_note.contains("L shape: no points, it overlaps one already paid"), "the second should say why not: %s" % main.last_score_note)
	_free_main(root, main)

# Looking at a square or an arrow shows what it would score, and the move then
# does just that.
func test_moves_show_what_they_would_score(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 99, {"line": {"enabled": true, "points": 3}})
	main.bonus_armed.clear()
	main.shifts_left = {1: 9, 2: 9}
	main.board = [1, 1, 0, 0, 0, 0, 0, 2, 0]
	main._refresh_cells()
	main.cells[3].mouse_entered.emit()
	_expect_eq(main.board_fx.forecast().get("paid", []), [], "a square that finishes nothing shows nothing")
	main.cells[2].mouse_entered.emit()
	var paid: Array = main.board_fx.forecast()["paid"]
	_expect_eq(paid.size(), 1, "the square that finishes the row says so")
	_expect_eq([paid[0]["player"], paid[0]["points"], paid[0]["cells"]], [1, 3, [0, 1, 2]], "with its points and cells")
	_expect_eq(main.round_points[1], 0, "and looking scores nothing")
	main._on_cell_pressed(2)
	_expect_eq(main.round_points[1], 3, "placing there pays what it said")
	_expect_true(main.board_fx.forecast().is_empty(), "a taken square shows nothing")
	# Sliding the finished row down.
	main.current_player = 1
	main.shift_down_button.mouse_entered.emit()
	var unpaid: Dictionary = main.board_fx.forecast()["unpaid"]
	_expect_eq(main.board_fx.forecast()["paid"], [], "the same row pays nothing further down")
	_expect_eq(unpaid.get("cells", []), [3, 4, 5], "it's shown where it would be")
	_expect_true(String(unpaid.get("why", "")).contains("these marks already scored it"), "with the reason: %s" % unpaid)
	main._on_shift("down")
	_expect_eq(main.round_points[1], 3, "and pressing it pays nothing")
	_expect_true(main.last_score_note.contains("these marks already scored it"), "and says why: %s" % main.last_score_note)
	main.shift_down_button.mouse_exited.emit()
	# One new mark is enough.
	main.current_player = 1
	main.board = [0, 0, 0, 1, 1, 0, 0, 0, 0]
	main._refresh_cells()
	main._resolve_board(false)
	main.cells[5].mouse_entered.emit()
	_expect_eq(main.board_fx.forecast()["paid"].size(), 1, "a new mark makes the row pay again")
	main.cells[5].mouse_exited.emit()
	_expect_true(main.board_fx.forecast().is_empty(), "leaving the square takes it down")
	# The keyboard's cursor does the same as the mouse.
	main.keyboard._focus_cell(5)
	_expect_eq(main.board_fx.forecast()["paid"].size(), 1, "the keyboard shows it too")
	# When the first shape wins there's nothing to explain.
	_configure(main, main.WinMode.FIRST, 5, {"line": {"enabled": true, "points": 1}})
	main.board = [1, 1, 0, 0, 0, 0, 0, 0, 0]
	main._refresh_cells()
	main.cells[2].mouse_entered.emit()
	_expect_true(main.board_fx.forecast().is_empty(), "a classic game shows nothing")
	_free_main(root, main)

func test_forecast_keeps_fog_and_separate_shapes(root: Window) -> void:
	# An L that would touch one that has paid, and that L slid along whole.
	var main := _shape_round(root, 3)
	main.board[0] = 1; main.board[5] = 1; main.board[10] = 1
	main._refresh_cells()
	main._on_cell_pressed(11)
	main.current_player = 1
	main._update_shift_ui()
	main.cells[1].mouse_entered.emit()
	_expect_true(String(main.board_fx.forecast()["unpaid"].get("why", "")).contains("L shape: no points, it overlaps one already paid"),
		"a touching L should say so first: %s" % main.board_fx.forecast())
	main.shift_down_button.mouse_entered.emit()
	_expect_true(String(main.board_fx.forecast()["unpaid"].get("why", "")).contains("L shape: no points, these marks already scored it"),
		"the paid L slid down is the same L: %s" % main.board_fx.forecast())
	_free_main(root, main)
	# A hidden mark isn't given away.
	main = _with_twist(root, "", "fog")
	main.ai_move_delay = 60.0
	main.board[8] = 2
	main.board[0] = 1
	main._refresh_cells()
	main._update_status()
	main.cells[8].mouse_entered.emit()
	_expect_false(main.board_fx.forecast().is_empty(), "a fogged square with a mark looks the same as an empty one")
	_free_main(root, main)

# A Quake right after a move that scored adds to the note about it.
func test_quake_keeps_the_score_note(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.boss_rule = "quake"
	main.run_mode._quake_countdown = 1
	# Sideways breaks the row, so the lurch itself scores nothing.
	main.run_mode._quake_dir = "right"
	main.board = [0, 0, 0, 0, 2, 2, 0, 0, 0]
	main._refresh_cells()
	main.points_target = 99
	main.run_mode.computer_target = 99
	main.current_player = 2
	main._ai_acting = true
	main._on_cell_pressed(3)
	main._ai_acting = false
	_expect_true(main.last_score_note.contains("In a row") and main.last_score_note.contains("Quake"),
		"the note should have both the score and the Quake: %s" % main.last_score_note)
	_free_main(root, main)

# Filling the last cell doesn't end the round while a side that isn't ahead
# still has arrows; it ends once they're gone.
func test_full_board_waits_for_arrows(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 99, {"line": {"enabled": true, "points": 3}})
	main.bonus_armed.clear()
	main.board = [1, 2, 1, 1, 2, 2, 2, 1, 0]
	main._refresh_cells()
	main.shifts_left = {1: 0, 2: 1}
	main._on_cell_pressed(8)
	_expect_false(main.game_over, "O still has an arrow, so the round should go on")
	_expect_eq(main.current_player, 2, "it should be O's turn")
	_expect_true(main.status_label.text.contains("must press an arrow"), "the status should say what to do: %s" % main.status_label.text)
	_expect_false(main.shift_up_button.disabled, "O's arrows should be live")
	main._on_shift("left")
	_expect_false(main.game_over, "the arrow opened up cells, so play goes on")
	_expect_eq(main.current_player, 2, "with O still on turn: X had no arrow to open the board with")
	_expect_true(main.status_label.text.contains("X is out of arrows"), "and it says why: %s" % main.status_label.text)
	main._on_cell_pressed(main.board.find(0))
	_expect_eq(main.current_player, 1, "then it's X's turn as usual")
	# When both have arrows, pressing one costs the turn.
	main.board = [1, 2, 1, 1, 2, 2, 2, 1, 1]
	main._refresh_cells()
	main.shifts_left = {1: 1, 2: 1}
	main._on_shift("left")
	_expect_eq(main.current_player, 2, "with arrows on both sides the turn passes")
	# With nobody holding arrows the full board settles it.
	main.board = [1, 2, 1, 1, 2, 2, 2, 1, 0]
	main._refresh_cells()
	main.shifts_left = {1: 0, 2: 0}
	main.current_player = 1
	main._on_cell_pressed(8)
	_expect_true(main.game_over, "a full board with no arrows left should end the round")
	_free_main(root, main)

# The computer uses its arrows on a full board, and gets passed over when it
# has none but you do.
func test_computer_plays_on_after_a_full_board(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.bonus_armed.clear()
	main.points_target = 99
	main.run_mode.computer_target = 99
	main.board = [1, 2, 1, 1, 2, 2, 2, 1, 0]
	main._refresh_cells()
	main.shifts_left = {1: 0, 2: 1}
	main._on_cell_pressed(8)
	_expect_eq(main.shifts_left[2], 0, "the computer should press its arrow")
	_expect_false(main.game_over, "and the round should go on")
	_expect_eq(main.current_player, 1, "with you on turn")
	main.board = [1, 2, 1, 1, 2, 2, 2, 1, 0]
	main._refresh_cells()
	main.round_points = {1: 0, 2: 0}
	main.claimed_patterns = {1: {}, 2: {}}
	main.shifts_left = {1: 1, 2: 0}
	main._on_cell_pressed(8)
	_expect_false(main.game_over, "you have an arrow, so the round should go on")
	_expect_eq(main.current_player, 1, "the computer has nothing to play, so it's you again")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# UI state and New Game
# ---------------------------------------------------------------------------

# The points readout is meaningless in classic mode, so it stays hidden there.
func test_points_row_visibility_follows_win_mode(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.FIRST, 5, {"line": {"enabled": true, "points": 3}})
	_expect_false(main.points_row.visible, "points row should be hidden in classic mode")
	_configure(main, main.WinMode.POINTS, 5, {"line": {"enabled": true, "points": 3}})
	_expect_true(main.points_row.visible, "points row should be shown in points mode")
	_free_main(root, main)

# A new game has to wipe both the banked points and the claim record, or the
# next round would start with conditions already spent.
func test_new_game_clears_round_points(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 99, {
		"line": {"enabled": true, "points": 3},
		"corners": {"enabled": true, "points": 2},
	})
	_play(main, [0, 1, 2, 3, 6, 4, 8])
	_expect_eq(main.round_points[1], 2, "X should have banked the corners")
	main._on_restart_pressed()
	_expect_eq(main.round_points[1], 0, "new game should clear banked points")
	_expect_eq(main.claimed_patterns[1].size(), 0, "new game should clear the claim record")
	# And the corners must be scoreable all over again.
	_play(main, [0, 1, 2, 3, 6, 4, 8])
	_expect_eq(main.round_points[1], 2, "corners should pay again in a fresh round")
	_free_main(root, main)

# Unticking every condition would make the round unwinnable, so k-in-a-row is
# forced back on rather than handing the players a dead board.
func test_empty_condition_set_falls_back_to_lines(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.FIRST, 5, {
		"line": {"enabled": false, "points": 3},
		"corners": {"enabled": false, "points": 2},
		"edges": {"enabled": false, "points": 1, "count": 3},
		"square": {"enabled": false, "points": 2},
		"diamond": {"enabled": false, "points": 2},
	})
	_expect_eq(main.win_patterns.size(), 8, "an empty condition set should fall back to lines")
	_expect_true(
		bool(main.pattern_config["line"]["enabled"]), "the line condition should be forced back on")
	_free_main(root, main)

# Ticking a condition that can't produce any pattern on this board is the same
# as ticking nothing, so the line fallback has to kick in there too.
func test_unavailable_edges_condition_falls_back_to_lines(root: Window) -> void:
	var main := _make_main(root)
	# A 3x3 has only four non-corner edge cells, so "any 5" is unsatisfiable.
	_configure(main, main.WinMode.FIRST, 5, {
		"line": {"enabled": false, "points": 3},
		"edges": {"enabled": true, "points": 1, "count": 5},
	})
	_expect_eq(main.win_patterns.size(), 8, "an unsatisfiable condition should fall back to lines")
	_expect_true(
		bool(main.pattern_config["line"]["enabled"]), "the line condition should be forced back on")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Dialog validation warnings
# ---------------------------------------------------------------------------

func test_no_warning_for_a_sane_config(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 5, {
		"line": {"enabled": true, "points": 3},
		"edges": {"enabled": true, "points": 1, "count": 3},
	})
	_expect_eq(main.new_game._win_rule_warning(), "", "a workable config should warn about nothing")
	_free_main(root, main)

func test_warning_when_board_has_too_few_edge_cells(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.POINTS, 5, {
		"line": {"enabled": true, "points": 3},
		"edges": {"enabled": true, "points": 1, "count": 5},
	})
	var warning: String = main.new_game._win_rule_warning()
	_expect_true(warning.contains("never happen"),
		"should warn that 'any 5' is impossible on a 3x3, got: %s" % warning)
	# The live label is kept in step with it, not just the function.
	_expect_eq(main.new_game.pattern_warn_label.text, warning, "warning label should show the warning")
	_free_main(root, main)

# 12x12 has 40 non-corner edge cells; "any 8" of those is ~77 million
# combinations, so generation refuses and the dialog says so.
func test_warning_when_edge_combinations_exceed_the_cap(root: Window) -> void:
	var main := _make_main(root)
	_select_mnk(main, 12, 12, 5)
	_configure(main, main.WinMode.POINTS, 5, {
		"line": {"enabled": true, "points": 3},
		"edges": {"enabled": true, "points": 1, "count": 8},
	})
	var warning: String = main.new_game._win_rule_warning()
	_expect_true(warning.contains("limit"),
		"should warn that the combination count is over the cap, got: %s" % warning)
	# The board still works — lines are unaffected, the edges condition is just
	# dropped.
	_expect_true(main.win_patterns.size() > 0, "lines should still be generated")
	for pattern in main.win_patterns:
		if String(pattern["kind"]) == GameLogic.KIND_EDGES:
			failures.append("over-cap edges condition should have produced no patterns")
			break
	_free_main(root, main)

func test_warning_when_nothing_is_ticked(root: Window) -> void:
	var main := _make_main(root)
	for kind in main.new_game.pattern_controls:
		main.new_game.pattern_controls[kind]["check"].button_pressed = false
	var warning: String = main.new_game._win_rule_warning()
	_expect_true(warning.contains("No win condition"),
		"should warn when nothing is ticked, got: %s" % warning)
	_free_main(root, main)

# The 4x4 preset has always meant "lines plus 2x2 squares plus diamonds", so
# choosing it re-seeds those two checkboxes; the other modes clear them.
func test_four_by_four_preset_reseeds_squares_and_diamonds(root: Window) -> void:
	var main := _make_main(root)
	_select_grid_mode(main, main.GridMode.FOUR)
	_expect_true(bool(main.new_game.pattern_controls[GameLogic.KIND_SQUARE]["check"].button_pressed),
		"4x4 should switch the 2x2-square condition on")
	_expect_true(bool(main.new_game.pattern_controls[GameLogic.KIND_DIAMOND]["check"].button_pressed),
		"4x4 should switch the diamond condition on")
	main._on_restart_pressed()
	# 4 rows + 4 cols + 2 diagonals + 9 squares + 4 diamonds = 23.
	_expect_eq(main.win_patterns.size(), 23, "4x4 preset should give the classic 23 conditions")

	_select_grid_mode(main, main.GridMode.THREE)
	_expect_false(bool(main.new_game.pattern_controls[GameLogic.KIND_SQUARE]["check"].button_pressed),
		"3x3 should switch the 2x2-square condition back off")
	_expect_false(bool(main.new_game.pattern_controls[GameLogic.KIND_DIAMOND]["check"].button_pressed),
		"3x3 should switch the diamond condition back off")
	_free_main(root, main)

# The New Game dialog's window size is hand-set in the scene, so it needs a
# guard: big enough for the controls it holds (the win-condition grid made it
# considerably taller), and still small enough to fit the game's viewport.
func test_new_game_opens_on_the_preset(root: Window) -> void:
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		var main := _make_main(root)
		root.size = size
		main.layout.update()
		var box: Node = main.new_game.config_dialog.get_node("ConfigScroll/ConfigBox")
		main.new_game._on_new_game_pressed()
		_expect_true(main.new_game.preset_option.is_visible_in_tree() and main.new_game.more_button.is_visible_in_tree(), "the preset should show")
		_expect_true(main.new_game.opponent_option.is_visible_in_tree(), "and so should the opponent")
		for hidden in [box.get_node("Columns"), box.get_node("Powers"), main.new_game.powers_button]:
			_expect_false(hidden.visible, "%s should wait for More options" % hidden.name)
		var small: Vector2i = main.new_game.config_dialog.size
		_expect_true(small.x <= size.x and small.y <= size.y, "the short menu should fit %s, not %s" % [size, small])
		_expect_eq(main.new_game.preset_option.get_theme_font_size("font_size"), main.new_game.MENU_TEXT, "the short menu's text is large")
		var list: PopupMenu = main.new_game.preset_option.get_popup()
		_expect_eq(list.get_theme_font_size("font_size"), main.new_game.MENU_TEXT, "and its lists'")
		_expect_true(list.get_contents_minimum_size().y <= size.y and list.get_contents_minimum_size().x <= size.x,
			"the whole preset list should fit %s, not %s" % [size, list.get_contents_minimum_size()])
		main.new_game.more_button.button_pressed = true
		_expect_true(box.get_node("Columns").visible, "More options should show the settings")
		_expect_true(main.new_game.preset_option.get_theme_font_size("font_size") < main.new_game.MENU_TEXT, "at the normal size")
		_expect_eq(box.get_node("Powers").visible, main.layout.compact, "with the powers at the end on a phone")
		_expect_true(main.new_game.config_dialog.size.y > small.y, "and the dialog should grow")
		main.new_game.more_button.button_pressed = false
		_expect_false(box.get_node("Columns").visible, "Fewer options should put them away")
		# A preset is all it takes, and the next time it's back to just that.
		main.new_game.more_button.button_pressed = true
		_pick_preset(main, "Ice Rink")
		main.new_game.config_dialog.hide()
		main.new_game.config_dialog.confirmed.emit()
		_expect_true(main.tiles.has("ice"), "Start Game plays the preset")
		main.new_game._on_new_game_pressed()
		_expect_false(box.get_node("Columns").visible, "it should open on the preset every time")
		_free_main(root, main)
	root.size = Vector2i(_design_viewport())

# A finger going down on `at` in a window, moving by `by` and lifting,
# as the engine reports it.
func _drag_finger(window: Window, at: Vector2, by: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.device = InputEvent.DEVICE_ID_EMULATION
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = at
	window.push_input(press, true)
	if by != Vector2.ZERO:
		for n in [1, 2, 3, 4]:
			var move := InputEventMouseMotion.new()
			move.device = InputEvent.DEVICE_ID_EMULATION
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			move.position = at + by * n / 4.0
			move.relative = by / 4.0
			window.push_input(move, true)
	var lift: InputEventMouseButton = press.duplicate()
	lift.pressed = false
	lift.button_mask = 0
	lift.position = at + by
	window.push_input(lift, true)

func test_a_finger_scrolls_from_anywhere(root: Window) -> void:
	var main := _make_main(root)
	for scroll in [main.new_game.config_dialog.get_node("ConfigScroll"), main.run_mode.readout.rules_dialog.get_node("RulesScroll")]:
		_expect_eq(scroll.find_children("*", "TouchScroll", false, false).size(), 1, "%s should scroll by touch" % scroll.name)
	_free_main(root, main)
	# A list of its own, laid out by hand: nothing else is until the next frame.
	var scroll := ScrollContainer.new()
	var box := Control.new()
	box.custom_minimum_size = Vector2(150, 2000)
	scroll.add_child(box)
	var check := CheckBox.new()
	box.add_child(check)
	scroll.add_child(TouchScroll.new())
	root.add_child(scroll)
	scroll.size = Vector2(200, 400)
	box.size = Vector2(150, 2000)
	check.position = Vector2(20, 200)
	check.size = Vector2(100, 40)
	var bar := scroll.get_v_scroll_bar()
	bar.max_value = 2000
	bar.page = 400
	bar.visible = true
	_drag_finger(root, Vector2(60, 220), Vector2.ZERO)
	_expect_true(check.button_pressed, "a tap should tick the box")
	# The first of the drag's four steps only shows that it is one.
	_drag_finger(root, Vector2(60, 220), Vector2(0, -120))
	_expect_eq(scroll.scroll_vertical, 90, "dragging it should scroll the list")
	_expect_true(check.button_pressed, "and leave it alone")
	root.remove_child(scroll)
	scroll.free()

func test_config_dialog_fits_its_contents(root: Window) -> void:
	var main := _make_main(root)
	var dialog: Window = main.new_game.config_dialog
	# Measure it as the user sees it. popup_centered grows the window to its
	# contents minimum, so checking beforehand would test the scene's stored
	# size rather than the size actually shown.
	main.new_game._on_new_game_pressed()
	main.new_game.more_button.button_pressed = true
	# It scrolls when it has to, but on the design viewport it shouldn't.
	var scroll: ScrollContainer = dialog.get_node("ConfigScroll")
	var box: Control = scroll.get_node("ConfigBox")
	_expect_true(scroll.custom_minimum_size.y >= box.get_combined_minimum_size().y,
		"the config dialog needs %dpx for its controls but shows %d" % [
			int(box.get_combined_minimum_size().y), int(scroll.custom_minimum_size.y)])
	var needed: Vector2 = dialog.get_contents_minimum_size()
	_expect_true(float(dialog.size.x) >= needed.x,
		"config dialog is %dpx wide but needs %d" % [dialog.size.x, int(needed.x)])
	_expect_true(float(dialog.size.y) >= needed.y,
		"config dialog is %dpx tall but needs %d" % [dialog.size.y, int(needed.y)])

	# It's an embedded subwindow, so it has to fit the viewport it pops up in.
	var viewport_w := int(ProjectSettings.get_setting("display/window/size/viewport_width", 760))
	var viewport_h := int(ProjectSettings.get_setting("display/window/size/viewport_height", 1040))
	_expect_true(dialog.size.x <= viewport_w,
		"config dialog (%dpx) is wider than the %dpx viewport" % [dialog.size.x, viewport_w])
	_expect_true(dialog.size.y <= viewport_h,
		"config dialog (%dpx) is taller than the %dpx viewport" % [dialog.size.y, viewport_h])
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Scaling to different screens
# ---------------------------------------------------------------------------

# The whole scaling scheme rests on one invariant: the layout has to fit the
# design viewport in project.godot. The stretch mode guarantees the logical
# viewport never shrinks below that size, so if the content fits here it fits
# at every window size — and if it doesn't, controls run off the bottom on
# every screen. That's exactly how the bottom row went missing once, so this
# test fails if the layout outgrows the design size again (add a row, bump the
# viewport height to match).
func test_online_play_folds_away(root: Window) -> void:
	var main := _make_main(root)
	var row: Control = main.get_node("%MPRow")
	_expect_false(row.visible or main.online.mp_status_label.visible, "online play should start closed")
	main.online.mp_toggle.button_pressed = true
	_expect_true(row.visible and main.online.mp_status_label.visible, "the chevron should open it")
	_expect_true(main.online.mp_toggle.text.begins_with("▼"), "and point down")
	# An open section still steps aside for a run, and comes back open.
	main.run_mode.start_run(1)
	_expect_false(row.visible or main.online.mp_status_label.visible or main.online.mp_toggle.visible, "a run should hide all of it")
	main.run_mode.end_run()
	_expect_true(row.visible, "and it should come back as it was")
	main.online.mp_toggle.button_pressed = false
	_expect_false(row.visible or main.online.mp_status_label.visible, "the chevron should close it again")
	main.online._on_mp_disconnected("Opponent left.")
	_expect_true(main.online.mp_status_label.visible, "a dropped game should open it to say why")
	_free_main(root, main)

func test_layout_fits_the_design_viewport(root: Window) -> void:
	var main := _make_main(root)
	main.online.mp_toggle.button_pressed = true  # the tallest free play gets
	var vbox: Control = main.get_node("VBox")
	var needed: Vector2 = vbox.get_combined_minimum_size()
	var design := _design_viewport()
	# The VBox is inset from the viewport edges; count that against the budget.
	var inset := 16.0
	_expect_true(needed.y + inset <= design.y,
		"layout needs %dpx of height (+%d inset) but the design viewport is only %d — "
		% [int(needed.y), int(inset), int(design.y)]
		+ "raise display/window/size/viewport_height in project.godot")
	_expect_true(needed.x + inset <= design.x,
		"layout needs %dpx of width (+%d inset) but the design viewport is only %d"
		% [int(needed.x), int(inset), int(design.x)])
	_free_main(root, main)

# The stretch settings are what make the UI scale with the window instead of
# being clipped by it. They're invisible in the scene tree and easy to drop, so
# assert them directly: without canvas_items the UI doesn't scale at all, and
# without "expand" the viewport can shrink below the design size and clip.
# Browsers have no Vulkan, so a web build on the desktop's Forward+ renderer
# would export fine and then not start. Godot 4.6 already defaults web builds
# to Compatibility, which is why project.godot doesn't set it (the editor only
# saves settings that differ from the default, and drops the line if added).
# This checks what the setting resolves to, so a project override or a
# different engine default can't quietly break the web build.
func test_web_build_uses_the_compatibility_renderer(_root: Window) -> void:
	_expect_eq(
		String(ProjectSettings.get_setting("rendering/renderer/rendering_method.web", "")),
		"gl_compatibility",
		"web builds must use the Compatibility renderer (rendering/renderer/rendering_method.web)")

func test_stretch_settings_scale_the_ui(_root: Window) -> void:
	_expect_eq(
		String(ProjectSettings.get_setting("display/window/stretch/mode", "disabled")),
		"canvas_items",
		"display/window/stretch/mode must be canvas_items or the UI won't scale to the window")
	_expect_eq(
		String(ProjectSettings.get_setting("display/window/stretch/aspect", "ignore")),
		"expand",
		"display/window/stretch/aspect must be expand or the viewport can clip the layout")

# The arithmetic behind shrinking the window onto a screen that can't fit it.
# Pure, so the awkward cases are checked without needing those screens.
func test_clamped_window_size(root: Window) -> void:
	var main := _make_main(root)
	var desired := Vector2i(720, 980)
	var decorations := Vector2i(16, 39)
	var margin := 24

	# Roomy screen: nothing to do.
	_expect_eq(main.clamped_window_size(desired, Vector2i(2560, 1400), decorations, margin),
		desired, "a screen with room should leave the window alone")

	# 1080p with a taskbar — the case that broke: 1040 usable, minus a 39px
	# title bar and margin, leaves 977, so the 980-tall window has to shrink.
	_expect_eq(main.clamped_window_size(desired, Vector2i(1920, 1040), decorations, margin),
		Vector2i(720, 977), "a 1080p desktop should shrink the window to fit")

	# A short laptop panel clamps height while leaving width alone.
	_expect_eq(main.clamped_window_size(desired, Vector2i(1366, 728), decorations, margin),
		Vector2i(720, 665), "a short screen should clamp the height")

	# Absurdly small screens stop at the minimum rather than shrinking to
	# nothing — better to overflow than to be unusable.
	var tiny: Vector2i = main.clamped_window_size(desired, Vector2i(320, 200), decorations, margin)
	_expect_eq(tiny, main.MIN_WINDOW_SIZE, "a tiny screen should floor at the minimum size")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Win-condition diagrams
# ---------------------------------------------------------------------------

# Every condition gets a diagram, each drawing a different shape. A diagram
# that silently ends up blank or duplicated is the kind of thing that looks
# fine in code and wrong on screen, so check the actual cell sets.
func test_win_condition_diagrams(root: Window) -> void:
	var main := _make_main(root)
	var seen: Dictionary = {}
	for kind in main.new_game.pattern_controls:
		var icon: Variant = main.new_game.pattern_controls[kind].get("icon", null)
		_expect_true(icon != null, "%s has no diagram" % kind)
		if icon == null:
			continue
		var cells: Array = icon.filled
		_expect_true(cells.size() >= 3, "%s diagram should mark at least 3 cells" % kind)
		# Every cell has to be on the 3x3 the diagram draws.
		for idx in cells:
			_expect_true(int(idx) >= 0 and int(idx) < 9,
				"%s diagram cell %s is off the 3x3" % [kind, str(idx)])
		var signature := "%s" % [cells]
		_expect_false(seen.has(signature),
			"%s draws the same shape as %s" % [kind, str(seen.get(signature, ""))])
		seen[signature] = kind
	_expect_eq(seen.size(), GameLogic.KIND_NAMES.size(), "all the conditions should draw a distinct shape")
	_free_main(root, main)

# An unticked condition's diagram is faded, so the grid can be read at a
# glance without checking each box.
func test_diagrams_dim_when_condition_is_off(root: Window) -> void:
	var main := _make_main(root)
	_configure(main, main.WinMode.FIRST, 5, {
		"line": {"enabled": true, "points": 3},
		"corners": {"enabled": false, "points": 2},
	})
	var lit: Control = main.new_game.pattern_controls[GameLogic.KIND_LINE]["icon"]
	var dim: Control = main.new_game.pattern_controls[GameLogic.KIND_CORNERS]["icon"]
	_expect_eq(lit.modulate.a, 1.0, "an enabled condition's diagram should be fully opaque")
	_expect_true(dim.modulate.a < 1.0, "a disabled condition's diagram should be faded")

	# Ticking it live brightens it without needing to start a game.
	main.new_game.pattern_controls[GameLogic.KIND_CORNERS]["check"].button_pressed = true
	_expect_eq(dim.modulate.a, 1.0, "ticking a condition should brighten its diagram")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Build configuration
# ---------------------------------------------------------------------------

# .github/workflows/build.yml exports by preset *name*. Opening Project >
# Export in the editor rewrites export_presets.cfg, and renaming or reordering
# a preset there would break the build with a confusing "no preset found"
# error long after the change. Pin the names here so it fails in the test suite
# instead, where the message says what happened.
# A browser has no system fonts to fall back on, so every symbol in the game's
# text has to be in a font the game ships.
func test_symbols_dont_need_system_fonts(root: Window) -> void:
	var main := _make_main(root)
	var font: Font = main.cells[0].get_theme_font("font")
	_expect_true(font.fallbacks.has(Main.SYMBOL_FONT), "the game's font should fall back to the bundled one")
	var in_quotes := RegEx.create_from_string("\"[^\"]*\"")
	var checked := {}
	for file in ["Main.tscn", "Main.gd", "RunController.gd", "RunItems.gd", "RunReadout.gd", "BetweenFights.gd",
			"NewGameDialog.gd", "OnlinePlay.gd", "RunState.gd", "BoardFX.gd", "Cell.gd", "GameLogic.gd", "Profile.gd"]:
		for found in in_quotes.search_all(FileAccess.get_file_as_string("res://" + file)):
			for ch in found.get_string():
				if ch.unicode_at(0) > 126 and not checked.has(ch):
					checked[ch] = true
					_expect_true(Main.SYMBOL_FONT.has_char(ch.unicode_at(0)), "%s uses %s, which the bundled font lacks" % [file, ch])
	_expect_true(checked.has("▲") and checked.has("★") and checked.has("♥"), "the check should have found the symbols")
	_free_main(root, main)

func test_export_presets_match_the_build_workflow(_root: Window) -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load("res://export_presets.cfg")
	if err != OK:
		failures.append(
			"export_presets.cfg is missing or unreadable (error %d) — the build workflow "
			% err + "has nothing to export with")
		return
	var names: Array = []
	for section in cfg.get_sections():
		# Preset headers are "preset.N"; their settings live in "preset.N.options".
		if section.begins_with("preset.") and not section.ends_with(".options"):
			names.append(String(cfg.get_value(section, "name", "")))
	for expected in ["Windows Desktop", "Linux", "Web", "macOS"]:
		_expect_true(names.has(expected),
			"build.yml exports a preset named \"%s\" but export_presets.cfg has %s"
			% [expected, str(names)])

# A phone only offers to install the page with these, and a wrong path to an icon
# is only a warning in the export.
func test_the_page_can_be_installed(_root: Window) -> void:
	var cfg := ConfigFile.new()
	cfg.load("res://export_presets.cfg")
	for section in cfg.get_sections():
		if cfg.get_value(section.trim_suffix(".options"), "name", "") != "Web" or not section.ends_with(".options"):
			continue
		_expect_true(cfg.get_value(section, "progressive_web_app/enabled", false), "the web build should be an app")
		_expect_false(cfg.get_value(section, "progressive_web_app/ensure_cross_origin_isolation_headers", true),
			"without threads it needs no isolation")
		for size in [144, 180, 512]:
			var path := String(cfg.get_value(section, "progressive_web_app/icon_%dx%d" % [size, size], ""))
			var image := Image.load_from_file(path) if FileAccess.file_exists(path) else null
			_expect_true(image != null and image.get_size() == Vector2i(size, size), "it needs a %d icon at %s" % [size, path])

# The Windows .exe gets its icon from icon.svg. Godot leaves out any text in an
# SVG, so the marks have to be drawn as shapes.
func test_icon_shows_its_marks() -> void:
	var image := (load("res://icon.svg") as Texture2D).get_image()
	for at in [Vector2i(24, 24), Vector2i(104, 104)]:
		_expect_true(image.get_pixelv(at).is_equal_approx(Color("66ccff")), "the icon should have an X at %s" % at)

# A placed mark disables its cell, and a disabled button draws its text in
# the theme's grey unless told otherwise. X should stay blue and O orange.
func test_placed_marks_keep_their_color(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [4, 0])
	var x_cell: Button = main.cells[4]
	var o_cell: Button = main.cells[0]
	_expect_true(x_cell.disabled, "a placed mark should disable its cell")
	_expect_eq(x_cell.get_theme_color("font_disabled_color"), x_cell.color_x,
		"a placed X should still draw in X's color")
	_expect_eq(o_cell.get_theme_color("font_disabled_color"), o_cell.color_o,
		"a placed O should still draw in O's color")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Board animations and the arrow preview
# ---------------------------------------------------------------------------
# BoardFX only ever shows a change after the game has made it. These check
# the board is final the moment a handler returns, that playing the
# animations out changes nothing, and that the preview is the real shift.

# Play the board's animations to the end, as frames would.
func _finish_animations(main: Node) -> void:
	for i in range(200):
		if not main.board_fx.is_playing():
			break
		main.board_fx._process(0.05)

func _any_covered(main: Node) -> bool:
	for cell in main.cells:
		if cell.is_covered():
			return true
	return false

func test_shifts_change_the_board_before_animating(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4])
	main._on_shift("right")
	_expect_eq(str(main.board), str([0, 1, 0, 0, 0, 2, 0, 0, 0]), "the board should already be shifted")
	_expect_true(main.board_fx.is_playing(), "and the slide should be playing over it")
	_expect_true(main.board_fx.queued_kinds().has("shift"), "as a shift: %s" % str(main.board_fx.queued_kinds()))
	for i in range(main.cells.size()):
		_expect_eq(main.cells[i].text, ["", "X", "O"][int(main.board[i])], "cell %d should already show the new board" % i)
	_expect_eq(main.current_player, 2, "and the turn already passed to O (X's arrow ended X's turn)")
	_free_main(root, main)

func test_animations_never_change_the_game(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4, 8])
	main._on_shift("left")
	var board := str(main.board)
	var player: int = main.current_player
	var arrows := str(main.shifts_left)
	_expect_true(_any_covered(main), "marks should be covered while the pieces are drawn moving")
	_finish_animations(main)
	_expect_false(main.board_fx.is_playing(), "the animations should finish")
	_expect_false(_any_covered(main), "and uncover every cell")
	_expect_eq(str(main.board), board, "playing them out shouldn't touch the board")
	_expect_eq(main.current_player, player, "or the turn")
	_expect_eq(str(main.shifts_left), arrows, "or the arrows")
	_free_main(root, main)

# A cover hides a mark only visually: the text, its color and the disabled
# state are what the game set.
func test_covered_cells_keep_their_state(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [4])
	var cell: Button = main.cells[4]
	_expect_true(cell.is_covered(), "the new mark is covered while it's stamped down")
	_expect_eq(cell.text, "X", "but its text is the mark")
	_expect_eq(cell.get_theme_color("font_disabled_color"), cell.color_x, "in X's color")
	_expect_true(cell.disabled, "and it's still taken")
	_free_main(root, main)

func test_new_game_drops_animations(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4])
	main._on_shift("down")
	main._on_restart_pressed()
	_expect_false(main.board_fx.is_playing(), "a new board should drop the old board's animations")
	_expect_false(_any_covered(main), "and its covers")
	_free_main(root, main)

func test_arrow_hover_previews_the_shift(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4, 2])
	main.shift_right_button.mouse_entered.emit()
	_expect_true(main.board_fx.has_preview(), "hovering an arrow should preview it")
	_expect_eq(str(main.board_fx.preview_board()),
		str(GameLogic.shift_board(main.board, 3, 3, "right", main.run_mode.wrap_players(), main.tiles)),
		"the preview should be the shift itself")
	_expect_eq(str(main.board), str([1, 0, 1, 0, 2, 0, 0, 0, 0]), "previewing changes nothing")
	# Still hovering after a move: the preview follows the board.
	main._on_cell_pressed(8)
	_expect_eq(str(main.board_fx.preview_board()),
		str(GameLogic.shift_board(main.board, 3, 3, "right", [], [])), "the preview should follow the board")
	main.shift_right_button.mouse_exited.emit()
	_expect_false(main.board_fx.has_preview(), "leaving the arrow takes the preview down")
	_free_main(root, main)

# On a phone the emulated mouse stays on the arrow after a tap, with no
# mouse_exited: the preview must not come back on the next turn.
func test_preview_ends_when_the_finger_lifts(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4, 2])
	var tap := InputEventMouseButton.new()
	tap.device = InputEvent.DEVICE_ID_EMULATION
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	main._input(tap)
	main.shift_right_button.mouse_entered.emit()
	_expect_true(main.board_fx.has_preview(), "holding a finger on an arrow should preview it")
	tap.pressed = false
	main._input(tap)
	main._on_shift("right")
	_expect_false(main.board_fx.has_preview(), "lifting the finger takes the preview down")
	main._on_cell_pressed(main.board.find(0))
	_expect_false(main.board_fx.has_preview(), "and it stays down on the next turn")
	tap.pressed = true
	main._input(tap)
	_expect_true(main.board_fx.has_preview(), "touching the same arrow again previews it again")
	tap.pressed = false
	main._input(tap)
	main._input(InputEventMouseMotion.new())
	_expect_true(main.board_fx.has_preview(), "a real mouse on the arrow still previews")
	_free_main(root, main)

# Press and let go of a key, as the window would report it.
func _key(root: Window, code: Key, shift := false, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		root.push_input(event)

# Through Input, as a real pad's are: moving the focus in a dialog asks it what's held.
func _pad(button: JoyButton, release := true) -> void:
	for down in [true, false] if release else [true]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _stick(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func test_gamepad_plays_the_board(root: Window) -> void:
	var main := _make_main(root)
	_pad(JOY_BUTTON_A)
	_expect_true(main.cells[4].has_focus() and main.board[4] == 0, "the first press should only show the cursor")
	_pad(JOY_BUTTON_DPAD_LEFT)
	_pad(JOY_BUTTON_DPAD_UP)
	_expect_true(main.cells[0].has_focus(), "the D-pad should move it")
	_pad(JOY_BUTTON_A)
	_expect_eq(main.board[0], 1, "A should place a mark")
	_pad(JOY_BUTTON_X)
	_expect_eq(main.board[0], 0, "X should take it back")
	# Sticks: a push counts once, however it wobbles on the way.
	_stick(JOY_AXIS_LEFT_X, 0.3)
	_expect_true(main.cells[0].has_focus(), "a small lean does nothing")
	for value in [0.7, 0.9, 1.0]:
		_stick(JOY_AXIS_LEFT_X, value)
	_expect_true(main.cells[1].has_focus(), "a push is one step")
	# Held, it goes on.
	main.gamepad._process(Gamepad.REPEAT_AFTER + 0.01)
	_expect_true(main.cells[2].has_focus(), "until it has been held a while")
	_stick(JOY_AXIS_LEFT_X, 0.0)
	main.gamepad._process(5.0)
	_expect_true(main.cells[2].has_focus(), "and letting go stops it")
	_pad(JOY_BUTTON_DPAD_LEFT, false)
	main.gamepad._process(Gamepad.REPEAT_AFTER + 0.01)
	_expect_true(main.cells[0].has_focus(), "the D-pad repeats as well")
	_pad(JOY_BUTTON_DPAD_LEFT)
	main.gamepad._process(5.0)
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_pad(JOY_BUTTON_A)
	# The right stick presses an arrow, once a push.
	var arrows: int = main.shifts_left[2]
	_stick(JOY_AXIS_RIGHT_Y, 0.8)
	_stick(JOY_AXIS_RIGHT_Y, 1.0)
	_expect_eq(main.shifts_left[2], arrows - 1, "the right stick should press an arrow, once")
	_stick(JOY_AXIS_RIGHT_Y, 0.0)
	_free_main(root, main)

func test_gamepad_reaches_everything(root: Window) -> void:
	var main := _make_main(root)
	_pad(JOY_BUTTON_A)
	var seen: Dictionary = {}
	var wanted: Array = main.gamepad._other_buttons()
	for button in [main.keyboard.new_game_button, main.run_mode.run_button, main.settings_button, main.help_button, main.sound_button]:
		_expect_true(wanted.has(button), "%s should be within reach" % button.name)
	for n in range(wanted.size()):
		_pad(JOY_BUTTON_RIGHT_SHOULDER)
		seen[root.gui_get_focus_owner()] = true
	_expect_eq(seen.size(), wanted.size(), "RB should get to every button")
	_expect_false(seen.keys().any(func(b): return main.cells.has(b)), "without going through the board")
	_expect_true(main.settings_button.focus_mode == Control.FOCUS_NONE, "a corner button only holds the focus while it's picked")
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	_expect_true(seen.has(root.gui_get_focus_owner()), "and LB back again")
	_pad(JOY_BUTTON_DPAD_UP)
	_expect_true(main.cells.has(root.gui_get_focus_owner()), "the D-pad should go back to the board")
	_pad(JOY_BUTTON_BACK)
	_expect_true(main.run_mode.readout.rules_dialog.visible, "Back is How to play outside a run")
	main.run_mode.readout.rules_dialog.hide()
	_free_main(root, main)
	# In a run: items, the map and Settings.
	main = _make_run_main(root, 3)
	main.run_mode.run.items = {"eraser": 1, "double_move": 1}
	main.run_mode.update_run_ui()
	_pad(JOY_BUTTON_Y)
	var items: Array = main.keyboard.item_buttons()
	_expect_true(items.size() == 2 and items[0].has_focus(), "Y should go to the items")
	_pad(JOY_BUTTON_Y)
	_expect_true(items.size() == 2 and items[1].has_focus(), "and through them")
	_pad(JOY_BUTTON_BACK)
	_expect_true(main.run_mode.between.map_overlay.visible, "Back should open the map in a run")
	_pad(JOY_BUTTON_B)
	_expect_false(main.run_mode.between.map_overlay.visible, "and B close it")
	_pad(JOY_BUTTON_START)
	_expect_true(main.settings_dialog.visible, "Start is Settings in a run")
	main.settings_dialog.hide()
	_free_main(root, main)

func test_gamepad_in_dialogs(root: Window) -> void:
	var main := _make_main(root)
	for action in Gamepad.ACTIONS:
		_expect_true(InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadButton), "%s needs its button" % action)
	_pad(JOY_BUTTON_A)
	_pad(JOY_BUTTON_START)
	_expect_true(main.new_game.config_dialog.visible, "Start should open New Game")
	main.gamepad._process(0.01)
	# Up from the buttons gets to the rest of it, one way or another.
	var from: Control = main.new_game.config_dialog.gui_get_focus_owner()
	_pad(JOY_BUTTON_DPAD_UP, false)
	main.gamepad._process(0.01)
	var to: Control = main.new_game.config_dialog.gui_get_focus_owner()
	_expect_true(to != null and to != from, "up should move the focus")
	main.gamepad._process(0.01)
	_expect_eq(main.new_game.config_dialog.gui_get_focus_owner(), to, "once a press")
	_pad(JOY_BUTTON_DPAD_UP)
	_stick(JOY_AXIS_RIGHT_X, 1.0)
	_expect_eq(main.shifts_left[1], 3, "the board takes nothing while it's up")
	# (Godot hides it a frame later.)
	var left := [false]
	main.new_game.config_dialog.canceled.connect(func(): left[0] = true)
	_pad(JOY_BUTTON_B)
	_expect_true(left[0], "B should cancel it")
	main.new_game.config_dialog.hide()
	main.gamepad._process(0.01)
	_stick(JOY_AXIS_RIGHT_X, 0.9)
	_expect_eq(main.shifts_left[1], 3, "nor from a stick still held when it closes")
	_stick(JOY_AXIS_RIGHT_X, 0.0)
	_stick(JOY_AXIS_RIGHT_X, 1.0)
	_expect_eq(main.shifts_left[1], 2, "but the next push counts")
	_stick(JOY_AXIS_RIGHT_X, 0.0)
	_free_main(root, main)

func test_keys_play_the_board(root: Window) -> void:
	var main := _make_main(root)
	_key(root, KEY_RIGHT)
	_expect_true(main.cells[4].has_focus(), "the first key should show the cursor in the middle")
	_key(root, KEY_LEFT)
	_key(root, KEY_UP)
	_expect_true(main.cells[0].has_focus(), "the arrow keys should move it")
	_expect_eq(main.board.count(0), 9, "and play nothing")
	_key(root, KEY_ENTER)
	_key(root, KEY_RIGHT)
	_key(root, KEY_SPACE)
	_expect_eq([main.board[0], main.board[1]], [1, 2], "Enter and Space should place a mark")
	_key(root, KEY_LEFT)
	_key(root, KEY_ENTER)
	_expect_eq([main.board[0], main.current_player], [1, 1], "a taken cell stays taken")
	_free_main(root, main)

func test_keys_reach_the_arrows(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4])
	for code in [KEY_UP, KEY_UP, KEY_UP]:
		_key(root, code)
	_expect_true(main.shift_up_button.has_focus() and main.board_fx.has_preview(), "past the edge is that arrow, previewed")
	_key(root, KEY_LEFT)
	_expect_true(main.shift_up_button.has_focus(), "sideways stays there")
	_key(root, KEY_DOWN)
	_expect_true(main.cells[1].has_focus(), "and back is the cell you left")
	_expect_false(main.board_fx.has_preview(), "without the preview")
	_key(root, KEY_UP)
	_key(root, KEY_ENTER)
	_expect_eq(str(main.board), str([0, 2, 0, 0, 0, 0, 0, 0, 0]), "Enter should press the arrow")
	_expect_eq(main.shifts_left[1], 3, "and use one up (the ★ had made it 4)")
	_key(root, KEY_DOWN, true)
	_expect_eq(str(main.board), str([0, 0, 0, 0, 2, 0, 0, 0, 0]), "Shift and an arrow key should press it right away")
	main.shifts_left = {1: 0, 2: 0}
	main._update_shift_ui()
	_key(root, KEY_DOWN, true)
	_expect_eq(main.board[4], 2, "but not with no arrows left")
	_free_main(root, main)

func test_keys_for_the_buttons(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4])
	_key(root, KEY_Z, false, true)
	_expect_eq(main.board[4], 0, "Ctrl+Z should undo")
	_key(root, KEY_U)
	_expect_eq(main.board[0], 0, "and so should U")
	_key(root, KEY_H)
	_expect_true(main.run_mode.readout.rules_dialog.visible, "H should open How to play")
	main.run_mode.readout.rules_dialog.hide()
	_key(root, KEY_N)
	_expect_true(main.new_game.config_dialog.visible, "N should open New Game")
	main.new_game.config_dialog.hide()
	_free_main(root, main)

func test_keys_leave_dialogs_and_text_alone(root: Window) -> void:
	var main := _make_main(root)
	main.new_game._on_new_game_pressed()
	_key(root, KEY_RIGHT, true)
	_key(root, KEY_H)
	_expect_eq(main.shifts_left[1], 3, "no shift behind a dialog")
	_expect_false(main.run_mode.readout.rules_dialog.visible, "and no second dialog")
	main.new_game.config_dialog.hide()
	main.online.mp_toggle.button_pressed = true
	main.online.mp_lobby_edit.grab_focus()
	_expect_true(main.online.mp_lobby_edit.has_focus(), "the code box should take the focus")
	_key(root, KEY_N)
	_expect_false(main.new_game.config_dialog.visible, "typing a code presses nothing")
	_free_main(root, main)

func test_keys_skip_gaps(root: Window) -> void:
	var main := _make_main(root)
	main.tiles = ["", "", "", "", GameLogic.TILE_VOID, "", "", "", ""]
	_key(root, KEY_RIGHT)
	_expect_true(main.keyboard.cursor != 4 and main.keyboard.cursor >= 0, "the cursor shouldn't start in a gap")
	main.cells[3].grab_focus()
	_key(root, KEY_RIGHT)
	_expect_true(main.cells[5].has_focus(), "and should step over one")
	_free_main(root, main)

func test_keys_use_items(root: Window) -> void:
	var main := _with_powers(root, {"eraser": 1})
	_play(main, [0, 4])
	_key(root, KEY_1)
	_expect_eq(main.run_mode.item_bar._targeting_item, "eraser", "1 should pick up the first item")
	_key(root, KEY_ESCAPE)
	_expect_eq(main.run_mode.item_bar._targeting_item, "", "Escape should put it away")
	_key(root, KEY_1)
	main.cells[4].grab_focus()
	_key(root, KEY_ENTER)
	_expect_eq(main.board[4], 0, "and Enter should use it on a cell")
	_free_main(root, main)

func test_keys_pick_a_stop(root: Window) -> void:
	var main := _make_main(root)
	var mode: Node = main.run_mode
	mode.start_run(5)
	mode.readout.threat_dialog.hide()
	mode.run.layer = 1
	mode.between._show_map(true)
	_key(root, KEY_RIGHT)
	var first: Control = root.gui_get_focus_owner()
	_expect_true(first != null and String(first.name).begins_with("MapStop"), "the arrow keys should pick out a stop")
	_key(root, KEY_ESCAPE)
	_expect_true(mode.between.map_overlay.visible, "Escape can't get you out of choosing")
	_key(root, KEY_ENTER)
	_expect_false(mode.between.map_overlay.visible, "Enter should go there")
	for dialog in [mode.between.node_dialog, mode.readout.threat_dialog]:
		dialog.hide()
	_key(root, KEY_M)
	_expect_true(mode.between.map_overlay.visible, "M should open the map")
	_key(root, KEY_ESCAPE)
	_expect_false(mode.between.map_overlay.visible, "and Escape should close it")
	mode.end_run()
	_free_main(root, main)

func test_preview_only_for_arrows_you_can_press(root: Window) -> void:
	var main := _make_main(root)
	main.shifts_left[1] = 0
	main._update_shift_ui()
	main.shift_up_button.mouse_entered.emit()
	_expect_false(main.board_fx.has_preview(), "no preview with no arrows left")
	main.shift_up_button.mouse_exited.emit()
	_select_opponent(main, main.Opponent.EASY)
	main.ai_move_delay = 60.0
	main._on_cell_pressed(4)
	main.shift_left_button.mouse_entered.emit()
	_expect_false(main.board_fx.has_preview(), "no preview on the computer's turn")
	_free_main(root, main)

func test_preview_uses_wraparound_and_terrain(root: Window) -> void:
	var main := _make_round2_main(root)
	main.run_mode.run.apply_reward({"type": "relic", "id": "wraparound"})
	main.ai_move_delay = 60.0
	_lay_terrain(main, {1: "ice", 2: "ice", 6: "pit", 13: "bolt"})
	main.board[0] = 1    # wraps round to the right edge
	main.board[3] = 1    # slides over the ice
	main.board[7] = 2    # falls into the pit
	main.board[13] = 2   # bolted
	main._refresh_cells()
	main._update_shift_ui()
	main.shift_left_button.mouse_entered.emit()
	var expected := GameLogic.shift_board(main.board, main.grid_cols, main.grid_rows, "left",
		main.run_mode.wrap_players(), main.tiles)
	_expect_eq(str(main.board_fx.preview_board()), str(expected), "the preview should slide as the terrain says")
	main._on_shift("left")
	_expect_eq(str(main.board), str(expected), "and the real shift should land where the preview said")
	_free_main(root, main)

# Under Fog the preview only knows what you can see, so it can't show where a
# hidden mark would go (or that one is there at all).
func test_preview_hides_fogged_marks(root: Window) -> void:
	var main := _with_twist(root, "", "fog")
	main.ai_move_delay = 60.0
	main.board[8] = 2
	main.board[0] = 1
	main._refresh_cells()
	main._update_status()
	main._update_shift_ui()
	_expect_true(main.cells[8].fogged, "the far O should be fogged")
	main.shift_down_button.mouse_entered.emit()
	_expect_true(main.board_fx.has_preview(), "the preview should still show")
	_expect_eq(main.board_fx.preview_board().count(2), 0, "but not the hidden O")
	_expect_true(main.run_mode.fog_hides(main.board, 8), "the animations hide it too")
	_expect_false(main.run_mode.fog_hides(main.board, 0), "never your own mark")
	# Shifting the hidden O off the bottom edge: not drawn, and not heard.
	main._on_shift("down")
	_expect_eq(main.board.count(2), 0, "the hidden O should have gone off the edge")
	var sounds: Array = main.board_fx._sounds_due.map(func(due): return String(due[1]))
	_expect_false(sounds.has("off") or sounds.has("fall"), "a hidden mark shouldn't make a sound going: %s" % str(sounds))
	for track in main.board_fx._queue[0]["tracks"]:
		if int(track["piece"]) == 2:
			_expect_false(bool(track["visible"]), "and shouldn't be drawn going")
	_free_main(root, main)

func test_rules_and_items_animate(root: Window) -> void:
	# Quake.
	var main := _with_twist(root, "", "quake")
	main.ai_move_delay = 60.0
	main.board[4] = 1
	main._refresh_cells()
	main.run_mode._quake_dir = "up"
	var before: Array = main.board.duplicate()
	main.run_mode._quake()
	_expect_eq(str(main.board), str(GameLogic.shift_board(before, 3, 3, "up")), "the quake should already have shifted")
	_expect_true(main.board_fx.queued_kinds().has("quake"), "and be shown: %s" % str(main.board_fx.queued_kinds()))
	_free_main(root, main)
	# Closing In.
	main = _with_twist(root, "", "closing")
	main.ai_move_delay = 60.0
	main.run_mode._close_in()
	_expect_eq(main.tiles.count(GameLogic.TILE_WALL), 1, "the wall should already be up")
	_expect_true(main.board_fx.queued_kinds().has("wall"), "and shown rising")
	_free_main(root, main)
	# Gravity, and a drop refused over a hole.
	main = _with_twist(root, "", "gravity")
	main.ai_move_delay = 60.0
	main._on_cell_pressed(1)
	_expect_eq(main.board[7], 1, "the mark should already be at the bottom")
	_expect_true(main.board_fx.queued_kinds().has("drop"), "and shown falling")
	_lay_terrain(main, {8: "pit"})
	main.current_player = 1
	var held: Array = main.board.duplicate()
	main._on_cell_pressed(2)
	_expect_eq(str(main.board), str(held), "a mark that would fall into the pit isn't placed")
	_expect_true(main.board_fx.queued_kinds().has("fail_drop"), "but it's shown falling in")
	_free_main(root, main)
	# Eraser, Convert and Rotate.
	main = _make_item_main(root, "eraser")
	var o := _o_cell(main)
	main.run_mode.item_bar._on_item_pressed("eraser")
	main._on_cell_pressed(o)
	_expect_eq(main.board[o], 0, "the mark should already be erased")
	_expect_true(main.board_fx.queued_kinds().has("erase"), "and shown rubbed out")
	_free_main(root, main)
	main = _make_item_main(root, "convert")
	o = _o_cell(main)
	main.run_mode.item_bar._on_item_pressed("convert")
	main._on_cell_pressed(o)
	_expect_eq(main.board[o], 1, "the mark should already be yours")
	_expect_true(main.board_fx.queued_kinds().has("flip"), "and shown turning over")
	_finish_animations(main)
	_expect_eq(main.board[o], 1, "and stay yours")
	_free_main(root, main)
	main = _make_item_main(root, "rotate")
	main.run_mode.item_bar._on_item_pressed("rotate")
	_expect_true(main.board_fx.queued_kinds().has("rotate"), "a rotation should be shown turning")
	_free_main(root, main)

# Put the profile's settings back as they start out, for the tests that follow.
func _reset_settings(main: Node) -> void:
	var fresh := Profile.new()
	for key in ["language", "sound", "muted", "volume", "music", "music_volume", "vibration", "animations", "ai_pause", "high_contrast", "marks", "hold_zoom", "big_board"]:
		main.run_mode.profile.set(key, fresh.get(key))
	main.run_mode.profile.save()
	main.settings_dialog.apply()

func test_settings_take_effect(root: Window) -> void:
	var main := _make_main(root)
	var dialog: SettingsDialog = main.settings_dialog
	main.settings_button.pressed.emit()
	_expect_true(dialog.visible, "the gear should open Settings")
	dialog.animation_option.select(2)
	dialog.animation_option.item_selected.emit(2)
	dialog.pause_option.select(2)
	dialog.pause_option.item_selected.emit(2)
	_expect_eq([main.board_fx.pace, main.ai_move_delay], [2.0, 1.2], "Fast animations and a long pause")
	dialog.sound_check.button_pressed = false
	_expect_true(main.sound_button.button_pressed, "the speaker stays on for the music")
	dialog.volume_slider.value = 0.5
	_expect_eq(main.board_fx.volume, 0.5, "the slider sets the volume")
	_expect_true(main.board_fx.sound_on, "and turns the sound back on")
	dialog.hide()
	_free_main(root, main)
	# Remembered, on the screen and in the game.
	main = load("res://Main.tscn").instantiate()
	root.add_child(main)
	_expect_eq([main.board_fx.pace, main.ai_move_delay, main.board_fx.volume], [2.0, 1.2, 0.5], "the choices should be remembered")
	main.settings_dialog.open()
	_expect_eq(main.settings_dialog.animation_option.selected, 2, "and shown")
	main.settings_dialog.hide()
	_reset_settings(main)
	_free_main(root, main)

func test_size_button(root: Window) -> void:
	var main := _make_main(root)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		# A new layout's text only knows its height once it has been laid out.
		main.size_button.button_pressed = true
		main.size_button.button_pressed = false
		for preset in ["Classic", "Five in a Row", "Minefield", "Notakto x3"]:
			_pick_preset(main, preset)
			main._on_restart_pressed()
			main.layout.fit()
			var before: float = main.cells[0].custom_minimum_size.y
			main.size_button.button_pressed = true
			var after: float = main.cells[0].custom_minimum_size.y
			_expect_true(after >= before, "%s at %s: squares went from %d to %d" % [preset, size, before, after])
			if preset == "Five in a Row":
				_expect_true(after >= before * 1.15, "Five in a Row at %s should grow: %d to %d" % [size, before, after])
			_expect_false(main.get_node("%ScoreContainer").visible, "the score makes way")
			_expect_true(main.get_node("VBox").get_combined_minimum_size().x <= size.x - 16, "%s should still fit across" % preset)
			for button in [main.undo_button, main.sound_button, main.settings_button, main.help_button, main.size_button]:
				_expect_true(button.is_visible_in_tree(), "%s should still be there" % button.name)
			main.size_button.button_pressed = false
			_expect_eq(main.cells[0].custom_minimum_size.y, before, "%s at %s should go back as it was" % [preset, size])
			_expect_true(main.get_node("%ScoreContainer").visible, "score and all")
	main.size_button.button_pressed = true
	_expect_true(Profile.open(main.run_mode.profile.path).big_board, "the choice should be remembered")
	main.size_button.button_pressed = false
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_no_arrows_leaves_more_room(root: Window) -> void:
	var main := _make_main(root)
	_expect_true(main.has_arrows() and main.shift_left_button.visible, "Classic has arrows")
	_pick_preset(main, "Five in a Row")
	main._on_restart_pressed()
	_expect_false(main.has_arrows() or main.shift_left_button.visible, "with no arrows to use or earn, there are none to show")
	main.max_shifts = 0
	main.bonus_mode = main.BonusMode.RANDOM
	_expect_true(main.has_arrows(), "but a ★ could earn some")
	_free_main(root, main)

# A finger held on a square, then slid by `by` and lifted.
func _hold_finger(main: Node, at: Vector2, by: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.device = InputEvent.DEVICE_ID_EMULATION
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	main.get_viewport().push_input(press, true)
	main.hold_zoom._process(HoldZoom.HOLD)
	var move := InputEventMouseMotion.new()
	move.device = InputEvent.DEVICE_ID_EMULATION
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = at + by
	main.get_viewport().push_input(move, true)
	var lift: InputEventMouseButton = press.duplicate()
	lift.pressed = false
	lift.position = at + by
	main.get_viewport().push_input(lift, true)

func test_holding_zooms_in(root: Window) -> void:
	var main := _make_main(root)
	_pick_preset(main, "Five in a Row")
	main._on_restart_pressed()
	# Laid out by hand: nothing else is until the next frame.
	main.grid_container.global_position = Vector2(500, 100)
	main.grid_container.size = Vector2(524, 524)
	for i in range(main.cells.size()):
		main.cells[i].global_position = Vector2(500 + 44 * (i % 12), 100 + 44 * (i / 12))
		main.cells[i].size = Vector2(40, 40)
	var zoom: HoldZoom = main.hold_zoom
	var at: Vector2 = main.cells[30].get_global_rect().get_center()
	_hold_finger(main, at, Vector2(44, 0))
	zoom._play(31)
	_expect_eq([main.board[30], main.board[31]], [0, 1], "it plays where the finger lifts, not where it landed")
	_expect_false(zoom.visible, "and the view closes")
	# From the gap between two squares as well.
	_hold_finger(main, at + Vector2(22, 0), Vector2(66, 0))
	zoom._play(32)
	_expect_eq(main.board[32], 2, "a hold can start between two squares")
	var held: Array = main.board.duplicate()
	zoom._finger = at
	_expect_eq(zoom.cell_at(at + Vector2(21, 0)), 30, "a gap belongs to the square beside it")
	_expect_eq(zoom.cell_at(Vector2(5, 5)), -1, "off the board is nowhere")
	zoom._play(-1)
	zoom._play(31)
	_expect_eq(main.board, held, "lifting off the board, or on a taken square, plays nothing")
	# Off in Settings, and on squares that are big enough already.
	var press := InputEventMouseButton.new()
	press.device = InputEvent.DEVICE_ID_EMULATION
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	main.settings_dialog.open()
	main.settings_dialog.zoom_check.button_pressed = false
	main.settings_dialog.hide()
	_expect_false(Profile.open(main.run_mode.profile.path).hold_zoom, "Settings remembers the choice")
	zoom.on_cell_input(press, main.cells[5])
	_expect_eq(zoom._state, HoldZoom.IDLE, "switched off, holding does nothing")
	main.run_mode.profile.hold_zoom = true
	main.cells[5].size = Vector2(120, 120)
	zoom.on_cell_input(press, main.cells[5])
	_expect_eq(zoom._state, HoldZoom.IDLE, "nor on a big square")
	_reset_settings(main)
	for finger in [Vector2(20, 30), Vector2(500, 300), Vector2(260, 850)]:
		var view := Rect2(HoldZoom._place(finger, Vector2(520, 860)), Vector2.ONE * HoldZoom.VIEW)
		_expect_true(Rect2(0, 0, 520, 860).encloses(view) and not view.has_point(finger), "the view should be on screen and clear of a finger at %s: %s" % [finger, view])
	_free_main(root, main)

# Press at `at`, slide by `slip` and let go, in one go.
func _tap(main: Node, at: Vector2, slip := Vector2.ZERO) -> void:
	for down in [true, false]:
		if not down:
			var move := InputEventMouseMotion.new()
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			move.position = at + slip
			main.get_viewport().push_input(move, true)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at if down else at + slip
		main.get_viewport().push_input(click, true)

func test_taps_between_squares(root: Window) -> void:
	var main := _make_main(root)
	# Laid out by hand: nothing else is until the next frame.
	main.grid_container.global_position = Vector2(500, 100)
	main.grid_container.size = Vector2(316, 316)
	for i in range(9):
		main.cells[i].set_size_px(100)
		main.cells[i].global_position = Vector2(500 + 108 * (i % 3), 100 + 108 * (i / 3))
		main.cells[i].size = Vector2(100, 100)
	_tap(main, Vector2(603, 150))
	_expect_eq(main.board, [1, 0, 0, 0, 0, 0, 0, 0, 0], "a tap in a gap plays the nearest square")
	_tap(main, Vector2(603, 150))
	_expect_eq(main.board, [1, 0, 0, 0, 0, 0, 0, 0, 0], "and nothing if that's taken, not the next one along")
	_tap(main, Vector2(605, 150))
	_expect_eq(main.board[1], 2, "past the middle of the gap it's the other square")
	_tap(main, Vector2(603, 260), Vector2(60, 0))
	_expect_eq(main.board[3], 0, "a slide isn't a tap")
	_tap(main, Vector2(590, 260), Vector2(13, 0))
	_expect_eq(main.board[3], 1, "a finger that rolls off its square into the gap still plays it")
	_tap(main, Vector2(590, 370), Vector2(20, 0))
	_expect_eq([main.board[6], main.board[7]], [0, 0], "but not once it's on another square")
	_lay_terrain(main, {4: "void"})
	_tap(main, Vector2(660, 203 + 3))
	_expect_eq(main.board[4], 0, "a gap in the board itself plays nothing")
	_free_main(root, main)

func test_every_puzzle_can_be_solved(root: Window) -> void:
	var main := _make_main(root)
	var names := {}
	for i in range(Puzzles.LIST.size()):
		var puzzle: Dictionary = Puzzles.LIST[i]
		var name_ := String(puzzle["name"])
		names[name_] = true
		main.puzzle.start(i)
		_expect_eq(puzzle["solution"].size(), puzzle["moves"], "%s: its solution takes every move" % name_)
		_expect_true(main.board == Puzzles.board_of(puzzle) and main.round_points[1] == 0, "%s: set up with nothing scored" % name_)
		for move in puzzle["solution"]:
			_expect_false(main.puzzle.is_solved(), "%s: not solved early" % name_)
			if move is String:
				main._on_shift(move)
			else:
				main._on_cell_pressed(int(move))
			_expect_true(main.current_player == 1, "%s: it's always your turn" % name_)
		_expect_true(main.puzzle.is_solved() and main.game_over, "%s: solved, with %d of %d" % [name_, main.round_points[1], puzzle["goal"]])
	_expect_eq(names.size(), Puzzles.LIST.size(), "every puzzle has a name of its own")
	_expect_eq(main.run_mode.profile.puzzles.size(), Puzzles.LIST.size(), "and they're all marked solved")
	_expect_true(main.run_mode.profile.achievements.has("all_puzzles"), "which earns the achievement")
	main.puzzle.stop()
	main.run_mode.profile.puzzles = []
	main.run_mode.profile.achievements = {}
	main.run_mode.profile.save()
	_free_main(root, main)

func test_puzzle_mode(root: Window) -> void:
	var main := _make_main(root)
	_pick_preset(main, "Ice Rink")
	main._on_restart_pressed()
	_play(main, [0])
	var was := [main.board.duplicate(), main.current_player, main.tiles.duplicate(), main.win_patterns.size()]
	main.new_game._on_new_game_pressed()
	_expect_true(main.new_game.puzzles_button.visible and not main.new_game.puzzles_button.disabled, "New Game offers the puzzles")
	main.new_game.puzzles_button.pressed.emit()
	_expect_true(main.puzzle.dialog.visible and not main.new_game.config_dialog.visible, "and opens their list")
	main.puzzle._on_picked(0)
	_expect_true(main.puzzle.panel.visible and not main.status_label.visible, "the panel takes the status line's place")
	_expect_true(main.get_node("%RestartButton").disabled and main.run_mode.run_button.disabled, "no other game can start")
	_expect_false(main.tutorial.can_start(), "nor the tutorial")
	_expect_false(main.online.mp_toggle.visible or main.get_node("%ScoreContainer").visible, "what a puzzle has no use for makes room")
	# Use up the moves without solving it.
	var puzzle: Dictionary = Puzzles.LIST[0]
	var free: Array = range(9).filter(func(i): return main.board[i] == 0)
	main._on_cell_pressed(free[0])
	main._on_cell_pressed(free[1])
	_expect_true(main.puzzle.blocks() and not main.puzzle.is_solved(), "two marks aren't the answer")
	var stuck: Array = main.board.duplicate()
	main._on_cell_pressed(free[2])
	main._on_shift("up")
	_expect_eq(main.board, stuck, "and with no moves left nothing can be played")
	main._on_undo_pressed()
	_expect_eq(main.puzzle.moves_left(), 1, "Undo gives a move back")
	# A hint starts it again once you've strayed.
	main.puzzle.show_hint()
	_expect_eq([main.board, main.puzzle.moves_left()], [Puzzles.board_of(puzzle), puzzle["moves"]], "a hint goes back to the start")
	main._on_shift(puzzle["solution"][0])
	_expect_eq(main.puzzle.moves_left(), 1, "an arrow is a move")
	main.puzzle.show_hint()
	_expect_eq(main.puzzle.moves_left(), 1, "a hint on the right road carries on from there")
	main._on_cell_pressed(puzzle["solution"][1])
	_expect_eq(main.puzzle.next_button.text, "Next", "solving it offers the next")
	main.puzzle.next_button.pressed.emit()
	_expect_eq(main.puzzle._at, 1, "which comes up")
	main.puzzle.stop()
	_expect_eq([main.board, main.current_player, main.tiles, main.win_patterns.size()], was, "leaving brings your own game back")
	_expect_true(main.online.mp_toggle.visible and main.get_node("%ScoreContainer").visible, "as do the score and online play")
	_expect_true(main.status_label.visible and main.turn_o_box.visible, "with everything back in its place")
	_expect_false(main.get_node("%RestartButton").disabled, "and New Game open")
	main.run_mode.profile.puzzles = []
	main.run_mode.profile.achievements = {}
	main.run_mode.profile.save()
	_free_main(root, main)

func _solve(main: Node, puzzle: Dictionary) -> void:
	for move in puzzle["solution"]:
		if move is String:
			main._on_shift(move)
		else:
			main._on_cell_pressed(int(move))

func test_daily_puzzle(root: Window) -> void:
	var main := _make_main(root)
	var profile: Profile = main.run_mode.profile
	profile.daily_puzzles = {}
	profile.puzzles = []
	main.puzzle.open_list()
	_expect_eq(main.puzzle.daily_button.text, "Today's puzzle", "the list offers today's")
	main.puzzle.daily_button.pressed.emit()
	var today := RunState.today_key()
	_expect_true(main.puzzle.active and main.board == Puzzles.board_of(DailyPuzzles.for_day(today)), "which comes up")
	_expect_true(main.puzzle.text_label.text.begins_with("Daily puzzle: "), "and says what it is: %s" % main.puzzle.text_label.text)
	main.puzzle.show_hint()
	_solve(main, DailyPuzzles.for_day(today))
	_expect_true(main.puzzle.is_solved() and profile.daily_puzzles.has(today), "solving it counts")
	_expect_eq(profile.puzzles, [], "but not toward the others")
	_expect_true(main.puzzle.text_label.text.contains("Streak: 1 day."), "the streak shows: %s" % main.puzzle.text_label.text)
	main.puzzle.next_button.pressed.emit()
	_expect_eq(main.puzzle._at, 0, "the first of the others is next")
	main.puzzle.open_list()
	_expect_true(main.puzzle.daily_button.text.contains("✓"), "the list ticks it off")
	main.puzzle.dialog.hide()
	# A week of them, with the days turned all sorts of ways.
	var day := today
	for n in range(6):
		day = Profile.day_before(day)
		main.puzzle.start_daily(day)
		_solve(main, DailyPuzzles.for_day(day))
		_expect_true(main.puzzle.is_solved(), "%s can be solved" % day)
	_expect_false(profile.achievements.has("puzzle_week"), "days filled in backwards make no streak of their own")
	main.puzzle.start_daily(today)
	_solve(main, DailyPuzzles.for_day(today))
	_expect_true(profile.achievements.has("puzzle_week"), "7 in a row earns the achievement")
	main.puzzle.stop()
	profile.daily_puzzles = {}
	profile.achievements = {}
	profile.save()
	_free_main(root, main)

func test_mark_colors_are_earned(root: Window) -> void:
	var main := _make_main(root)
	var profile: Profile = main.run_mode.profile
	profile.achievements = {}
	var dialog: SettingsDialog = main.settings_dialog
	dialog.open()
	_expect_true(dialog.marks_option.is_item_disabled(1) and not dialog.marks_option.is_item_disabled(0), "other colors start locked")
	_expect_true(dialog.marks_option.get_item_text(1).contains("3 achievements"), "and say what they take")
	dialog.hide()
	main.achievements.earn(["first_win", "triple"])
	_expect_eq(main.achievements._waiting, ["first_win", "triple"], "two achievements open nothing")
	main.achievements.earn(["arrow_win"])
	_expect_eq(main.achievements._waiting, ["first_win", "triple", "arrow_win", "meadow"], "the third does")
	main.achievements._show_note("meadow")
	_expect_true(main.achievements.note.text.contains("Meadow"), "and it's announced")
	dialog.open()
	_expect_false(dialog.marks_option.is_item_disabled(1), "then you can pick them")
	dialog.marks_option.select(1)
	dialog.marks_option.item_selected.emit(1)
	var cell: Button = main.cells[0]
	_expect_eq([profile.marks, cell.color_x], ["meadow", cell.PALETTES["meadow"][0]], "which changes the marks")
	dialog.contrast_check.button_pressed = true
	_expect_eq(cell.color_x, cell.PALETTES["contrast"][0], "high contrast goes over them")
	_expect_true(dialog.marks_option.disabled, "so there's nothing to pick")
	dialog.contrast_check.button_pressed = false
	_expect_eq(cell.color_x, cell.PALETTES["meadow"][0], "and they come back after")
	dialog.hide()
	profile.achievements = {}
	_reset_settings(main)
	_free_main(root, main)

func test_riveter_and_star_map(root: Window) -> void:
	var main := _with_twist(root, "riveter")
	_expect_eq(main.shifts_left[2], int(RunState.ROUNDS[0]["enemy_arrows"]) - 1, "the Riveter should carry an arrow fewer")
	main._on_cell_pressed(4)
	var theirs: int = main.board.find(2)
	_expect_eq(GameLogic.tile_at(main.tiles, theirs), "bolt", "the Riveter bolts its marks down")
	_expect_eq(GameLogic.tile_at(main.tiles, 4), "", "but not yours")
	main._on_shift("left")
	_expect_eq(main.board[theirs], 2, "so an arrow leaves it where it is")
	_replay_round(main)
	_expect_eq(main.run_mode._rivets_left, RunState.RIVETS, "a new round, a new lot of bolts")
	main.run_mode._rivets_left = 0
	main._on_cell_pressed(4)
	_expect_eq(main.tiles.count("bolt"), 0, "and once they're gone it bolts nothing")
	main.run_mode.run.relics = ["star_map"]
	_replay_round(main)
	_expect_eq(main.bonus_mode, main.BonusMode.RANDOM, "a Star Map puts ★ cells everywhere")
	_free_main(root, main)

func test_achievements_are_earned(root: Window) -> void:
	var main := _make_main(root)
	var profile: Profile = main.run_mode.profile
	profile.achievements = {}
	main._end_round(1)
	_expect_eq(profile.achievements, {}, "a game between two people earns nothing")
	main._on_restart_pressed()
	main.ai_level = main.Opponent.HARD
	main._undone = true
	main._end_round(1)
	_expect_eq(profile.achievements.keys(), ["first_win"], "beating the computer does")
	main.achievements._process(0.1)
	_expect_true(main.achievements.note.visible and main.achievements.note.text.contains("Off the Mark"), "and says so")
	main.achievements._process(10.0)
	_expect_false(main.achievements.note.visible, "for a while")
	main.run_mode._on_run_button_pressed()
	main.run_mode.history_button.pressed.emit()
	main.run_mode.history_dialog.find_child("AchievementsButton", true, false).pressed.emit()
	_expect_true(main.achievements.visible and not main.run_mode.history_dialog.visible, "History leads to the list")
	main.achievements.confirmed.emit()
	_expect_true(main.run_mode.history_dialog.visible and not main.achievements.visible, "and back")
	main.run_mode.history_dialog.hide()
	main.achievements.earn(["first_win"])
	main.achievements._process(0.1)
	_expect_false(main.achievements.note.visible, "but only once")
	profile.achievements = {}
	profile.save()
	_free_main(root, main)

func test_new_screens_fit(root: Window) -> void:
	var main := _make_main(root)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		main.new_game._on_new_game_pressed()
		var menu: Vector2 = main.new_game.config_dialog.get_contents_minimum_size()
		_expect_true(menu.x <= size.x and menu.y <= size.y, "New Game with its Puzzles button needs %s of %s" % [menu, size])
		main.new_game.config_dialog.hide()
		for dialog in [main.achievements, main.puzzle.dialog]:
			if dialog == main.achievements:
				dialog.open()
			else:
				main.puzzle.open_list()
			var needed: Vector2 = dialog.get_contents_minimum_size()
			_expect_true(needed.x <= size.x and needed.y <= size.y, "%s needs %s of %s" % [dialog.name, needed, size])
			dialog.hide()
		for i in range(Puzzles.LIST.size()):
			main.puzzle.start(i)
			main.layout.fit()
			var column: Vector2 = main.get_node("VBox").get_combined_minimum_size()
			_expect_true(column.y + 16 <= size.y and column.x + 16 <= size.x, "puzzle %d needs %s of %s" % [i + 1, column, size])
		for day in ["2027-01-01", "2027-01-02", "2027-01-03"]:
			main.puzzle.start_daily(day)
			main.layout.fit()
			var column: Vector2 = main.get_node("VBox").get_combined_minimum_size()
			_expect_true(column.y + 16 <= size.y and column.x + 16 <= size.x, "a daily puzzle needs %s of %s" % [column, size])
		main.puzzle.stop()
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_daily_result_can_be_copied(root: Window) -> void:
	var main := _make_main(root)
	var run_mode: Node = main.run_mode
	run_mode.run_result_delay = 0.0
	run_mode.start_run(5, {"daily": "2026-12-25"})
	run_mode.run.hearts = 1
	main._end_round(2)
	_expect_true(run_mode.run_result_dialog.visible and run_mode.run_copy_button.visible, "a finished daily run can be shared")
	run_mode.run_copy_button.pressed.emit()
	_expect_eq(run_mode.run_copy_button.text, "Copied", "and says when it's copied")
	run_mode._on_run_result_closed()
	run_mode.start_run(5)
	run_mode.run.hearts = 1
	main._end_round(2)
	_expect_false(run_mode.run_copy_button.visible, "an ordinary run has nothing to compare")
	run_mode._on_run_result_closed()
	run_mode.profile.daily = {}
	run_mode.profile.history = []
	run_mode.profile.save()
	_free_main(root, main)

# During a run a phone's buttons and bars make way for the board.
func test_run_makes_room_on_a_phone(root: Window) -> void:
	var before := root.size
	var main := _make_run_main(root, 1)
	var run_mode: Node = main.run_mode
	root.size = ScreenLayout.COMPACT_SIZE
	main.layout.update()
	main.layout.fit()
	var row: Node = main.get_node("%ButtonRow")
	_expect_eq([run_mode.readout.rules_button.get_parent(), run_mode.readout.info_button.get_parent()], [row, row], "Rules and Show info go along the bottom")
	_expect_false(main.get_node("%RestartButton").visible or main.get_node("%ResetScoresButton").visible, "in place of the buttons a run can't use")
	_expect_false(run_mode.item_bar.items_row.visible, "with no items there's no item bar")
	_expect_true(main.cells[0].custom_minimum_size.x >= 128, "so the first board fills the width: %s" % main.cells[0].custom_minimum_size)
	_expect_true(run_mode.run_row.get_combined_minimum_size().y >= ScreenLayout.TOUCH_HEIGHT, "the run bar is as tall as the corner buttons")
	run_mode.run.items = {"pin": 1}
	run_mode.update_run_ui()
	run_mode.run.items = {}
	run_mode.update_run_ui()
	_expect_true(run_mode.item_bar.items_row.visible, "using the last item mid-round doesn't move the board")
	run_mode.end_run()
	_expect_true(main.get_node("%RestartButton").visible and main.get_node("%ResetScoresButton").visible, "the buttons come back after the run")
	_expect_eq(run_mode.readout.rules_button.get_parent(), run_mode.run_row, "and the run's go back to its bar")
	root.size = before
	main.layout.update()
	_expect_eq(run_mode.readout.info_button.get_index() + 1, run_mode.run_rule_label.get_index(), "in their old order")
	_free_main(root, main)

func test_settings_fit(root: Window) -> void:
	var main := _make_main(root)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		main.settings_dialog.open()
		var needed: Vector2 = main.settings_dialog.get_contents_minimum_size()
		_expect_true(needed.x <= size.x and needed.y <= size.y, "Settings needs %s but the screen is %s" % [str(needed), str(size)])
		main.settings_dialog.hide()
		if main.layout.compact:
			# It shares the button row, which has to fit even at its longest.
			main.run_mode.run_button.text = "Continue Run"
			var row: Control = main.settings_button.get_parent()
			_expect_eq(row, main.sound_button.get_parent(), "the gear should be beside the speaker on a phone")
			_expect_true(row.get_combined_minimum_size().x <= ScreenLayout.COMPACT_SIZE.x - 2 * ScreenLayout.MARGIN, "and leave room for the other buttons")
			continue
		var gear: Rect2 = main.settings_button.get_global_rect()
		_expect_true(Rect2(Vector2.ZERO, main.size).encloses(gear), "the gear should be on screen at %s" % str(size))
		for button in [main.sound_button, main.help_button, main.undo_button]:
			_expect_false(gear.intersects(button.get_global_rect()), "and clear of %s" % button.name)
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_run_history_screen(root: Window) -> void:
	var main := _make_main(root)
	var run_mode: Node = main.run_mode
	var kept := [run_mode.profile.history, run_mode.profile.runs_finished]
	run_mode.profile.history = []
	run_mode.profile.runs_finished = 0
	var dialog: HistoryDialog = run_mode.history_dialog
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		run_mode._on_run_button_pressed()
		run_mode.run_seed_edit.text = "4321"
		run_mode.history_button.pressed.emit()
		_expect_true(dialog.visible and not run_mode.run_start_dialog.visible, "History takes Start a Run's place")
		var needed := dialog.get_contents_minimum_size()
		_expect_true(needed.x <= size.x and needed.y <= size.y, "History needs %s but the screen is %s" % [needed, size])
		dialog.confirmed.emit()
		_expect_true(run_mode.run_start_dialog.visible and not dialog.visible, "and Back returns to it")
		_expect_eq(run_mode.run_seed_edit.text, "4321", "as you left it")
		var start: Vector2 = run_mode.run_start_dialog.get_contents_minimum_size()
		_expect_true(start.x <= size.x, "Start a Run should still fit with the extra button: %s in %s" % [start, size])
		# At its longest: every tier's rules, and on a phone, wrapped.
		run_mode.run_tier_text.text = "Every fight's target is higher still. ".repeat(30)
		main.layout.popup(run_mode.run_start_dialog)
		start = run_mode.run_start_dialog.get_contents_minimum_size()
		_expect_true(start.y <= size.y, "and scroll, not run off the bottom: %s in %s" % [start, size])
		run_mode.run_start_dialog.hide()
		# Then again with plenty in it.
		for i in range(Profile.HISTORY_MAX):
			run_mode.profile.record_run(RunState.new(i + 1))
	run_mode.history_dialog.open()
	_expect_true(dialog.box.get_child_count() > Profile.HISTORY_MAX, "every run is listed")
	dialog.hide()
	run_mode.profile.history = kept[0]
	run_mode.profile.runs_finished = kept[1]
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_bad_saved_settings(root: Window) -> void:
	var main := _make_main(root)
	var profile: Profile = main.run_mode.profile
	profile.animations = "sideways"
	profile.ai_pause = ""
	profile.volume = 9.0
	profile.save()
	var back := Profile.open(profile.path)
	_expect_eq([back.animations, back.ai_pause, back.volume], ["normal", "normal", 1.0], "nonsense in the save becomes the usual")
	_reset_settings(main)
	_free_main(root, main)

func test_high_contrast_recolors_the_board(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 4])
	var usual: Color = main.cells[0].color_x
	main.show_palette("contrast")
	_expect_false(main.cells[0].color_x == usual, "the color should change")
	_expect_eq(main.cells[0].get_theme_color("font_disabled_color"), main.cells[0].color_x, "for marks already down")
	_expect_eq(main.cells[4].get_theme_color("font_disabled_color"), main.cells[4].color_o, "of both sides")
	_expect_eq(main.score_x.get_theme_color("font_color"), main.cells[0].color_x, "and for the scores")
	main._on_cell_pressed(1)
	_expect_eq(main.cells[1].get_theme_color("font_disabled_color"), main.cells[1].color_x, "and for new marks")
	main.show_palette("classic")
	_expect_eq(main.cells[0].get_theme_color("font_disabled_color"), usual, "and it goes back")
	_free_main(root, main)

func test_animations_off(root: Window) -> void:
	var main := _make_main(root)
	main.board_fx.pace = 0.0
	main._on_cell_pressed(0)
	main._on_shift("right")
	main.board_fx._process(0.001)
	_expect_false(main.board_fx.is_playing(), "nothing should be left moving after a frame")
	_expect_eq([main.board[0], main.board[1]], [0, 1], "and the moves still happen")
	_free_main(root, main)

func test_sound_button(root: Window) -> void:
	var main := _make_main(root)
	_expect_true(main.board_fx.sound_on, "sound starts on")
	main.sound_button.button_pressed = false
	_expect_false(main.board_fx.sound_on, "the Sound button turns it off")
	_expect_eq(main.sound_button.tooltip_text, "Sound is off", "and says so")
	_expect_true(Profile.open(main.run_mode.profile.path).muted, "and it stays off next time")
	main.sound_button.button_pressed = true
	var before := root.size
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		_expect_eq(main.sound_button.get_parent() == main, not main.layout.compact, "a screen corner, or the button row on a phone")
		if not main.layout.compact:
			_expect_eq(main.sound_button.get_global_rect().end, main.size - Vector2.ONE * ScreenLayout.MARGIN,
				"it should sit in the bottom right corner")
	root.size = before
	main.layout.update()
	for sound in BoardFX.SOUNDS:
		var stream: AudioStreamWAV = BoardFX.make_sound(sound)
		_expect_true(stream != null and stream.data.size() > 100, "the %s sound should synthesize" % sound)
	_free_main(root, main)

func test_effects_and_music_are_separate(root: Window) -> void:
	var main := _make_main(root)
	var dialog: SettingsDialog = main.settings_dialog
	var heard := func() -> Array: return [main.board_fx.sound_on, main.music.is_wanted(), main.sound_button.button_pressed]
	dialog.open()
	dialog.sound_check.button_pressed = false
	_expect_eq(heard.call(), [false, true, true], "music without effects")
	dialog.sound_check.button_pressed = true
	dialog.music_check.button_pressed = false
	_expect_eq(heard.call(), [true, false, true], "effects without music")
	dialog.hide()
	# The speaker silences it all, and brings back what there was.
	main.sound_button.button_pressed = false
	_expect_eq(heard.call(), [false, false, false], "the speaker turns everything off")
	main.sound_button.button_pressed = true
	_expect_eq(heard.call(), [true, false, true], "and only the effects back on")
	# From silence, Settings turns on just what you tick.
	main.sound_button.button_pressed = false
	dialog.open()
	_expect_eq([dialog.sound_check.button_pressed, dialog.music_check.button_pressed], [false, false], "Settings shows the silence")
	dialog.music_check.button_pressed = true
	_expect_eq(heard.call(), [false, true, true], "ticking the music brings back only the music")
	var saved := Profile.open(main.run_mode.profile.path)
	_expect_eq([saved.sound, saved.music, saved.muted], [false, true, false], "and that's remembered")
	dialog.music_check.button_pressed = false
	_expect_eq(heard.call(), [false, false, false], "with both off the speaker shows it")
	dialog.hide()
	main.sound_button.button_pressed = true
	_expect_eq(heard.call(), [true, true, true], "and then the speaker turns both on")
	# A profile from when the speaker's setting was the only one for effects.
	var cfg := ConfigFile.new()
	cfg.load(main.run_mode.profile.path)
	cfg.set_value(Profile.SECTION, "sound", false)
	cfg.erase_section_key(Profile.SECTION, "muted")
	var old_path := "user://test_old_sound_%d.cfg" % OS.get_process_id()
	cfg.save(old_path)
	var old := Profile.open(old_path)
	_expect_eq([old.muted, old.sound, old.music], [true, true, true], "an old profile with the speaker off is still silent")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))
	_reset_settings(main)
	_free_main(root, main)

func test_music_follows_the_game(root: Window) -> void:
	var main := _make_main(root)
	_expect_eq(main.music.pick(), "calm", "free play is calm")
	_expect_true(main.music.is_wanted(), "music starts on")
	main.sound_button.button_pressed = false
	_expect_false(main.music.is_wanted(), "the speaker silences it too")
	main.sound_button.button_pressed = true
	main.settings_dialog.open()
	main.settings_dialog.music_check.button_pressed = false
	_expect_false(main.music.is_wanted(), "Settings turns off the music")
	_expect_true(main.board_fx.sound_on, "and only that")
	_expect_false(Profile.open(main.run_mode.profile.path).music, "and it stays off next time")
	main.settings_dialog.music_slider.value = 0.4
	_expect_true(main.music.is_wanted() and main.music.volume == 0.4, "turning it up turns it back on")
	main.settings_dialog.hide()
	_reset_settings(main)
	_free_main(root, main)
	main = _make_run_main(root, 1)
	_expect_eq(main.music.pick(), "fight", "a run's round is a fight")
	main._end_round(RunState.PLAYER)
	_expect_eq(main.music.pick(), "calm", "choosing a reward is calm")
	_free_main(root, main)
	main = _make_run_main_at(root, 1, "Boss")
	_expect_eq(main.music.pick(), "boss", "the boss has its own")
	_free_main(root, main)
	for id in Music.TRACKS:
		var stream: AudioStreamWAV = load(Music.TRACKS[id])
		_expect_true(stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s should loop" % id)

func test_phone_buzzes(root: Window) -> void:
	var main := _make_main(root)
	_expect_true(main.settings_dialog.vibration_check == null, "no switch where nothing can buzz")
	main._on_cell_pressed(0)
	_expect_eq(main.board_fx.last_buzz, "", "and no buzz")
	main.board_fx.can_vibrate = true
	main._on_cell_pressed(1)
	_expect_eq(main.board_fx.last_buzz, "place", "a mark of yours buzzes")
	main.board_fx.last_buzz = ""
	main.board_fx.vibration = false
	main._on_cell_pressed(2)
	_expect_eq(main.board_fx.last_buzz, "", "unless it's turned off")
	for sound in BoardFX.BUZZES:
		_expect_true(BoardFX.SOUNDS.has(sound), "%s should be a sound" % sound)
	_free_main(root, main)

func test_switching_language(root: Window) -> void:
	var main := _make_main(root)
	var option: OptionButton = main.settings_dialog.language_option
	main.settings_dialog.open()
	var at: int = 1 + Lang.LANGUAGES.keys().find("ja")
	option.select(at)
	option.item_selected.emit(at)
	_expect_eq(main.status_label.text, "Xの番", "what's on screen should change at once")
	_expect_eq(main.shift_remaining_x.text, "Xの矢印: 3", "put-together text too")
	_expect_eq(main.tr("New Game"), "新しいゲーム", "and the buttons")
	_expect_eq(Profile.open(main.run_mode.profile.path).language, "ja", "and be remembered")
	# The order of the parts can differ, and an English plural drops out.
	_expect_eq(Lang.t("%s took this one: %s (%s left).", ["The Mirror", Lang.t("you lose %d heart%s", [2, "s"]), "♥ 8/10"]),
		"鏡に敗れました。ハートを2つ失いました（残り ♥ 8/10）。", "names should be translated in a sentence")
	_expect_eq(Lang.t("no such phrase, %d", 3), "no such phrase, 3", "English stands in for what's missing")
	main.settings_dialog.hide()
	_reset_settings(main)
	Lang.use("en")
	main.refresh_text()
	_expect_eq(main.status_label.text, "X's turn", "and it goes back")
	_free_main(root, main)

# Every language has every phrase the game shows, with its numbers and names in
# place, in letters the bundled fonts have.
func test_translations_are_whole() -> void:
	var phrases: Dictionary = {}
	# What the code puts through Lang.t, joined up where it's split over lines.
	var joined := RegEx.create_from_string("\"\\s*\\+\\s*\"")
	var spoken := RegEx.create_from_string("Lang\\.t\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	var set_text := RegEx.create_from_string("(?m)\\b(?:text|title|tooltip_text) = \"((?:[^\"\\\\]|\\\\.)*)\"")
	var letters := RegEx.create_from_string("[A-Za-z]{2}")
	for file in DirAccess.get_files_at("res://"):
		if not file.get_extension() in ["gd", "tscn"] or file == "Lang.gd":
			continue
		var source := joined.sub(FileAccess.get_file_as_string("res://" + file), "", true)
		for found in spoken.search_all(source) + set_text.search_all(source):
			phrases[found.get_string(1).c_unescape()] = file
	# And what the tables hold.
	for script in [GameLogic, GamePresets, Achievements, Puzzles, Profile, RunState, Tutorial]:
		_gather_phrases(script.get_script_constant_map(), phrases)
	for part in RunReadout.HELP:
		phrases[part[0]] = "help"
		phrases[part[1]] = "help"
	# Set in the scene to be laid out, and replaced before they're seen; and the
	# game's own name.
	for placeholder in ["Round 1/5: Warm-up", "Seed 0", "X's turn", "X arrows: 3", "O arrows: 3", "X points: 0 / 5",
			"O points: 0 / 5", "▶ Online play", "Tic-Tactical", "CPU", "Classic 4x4"]:
		phrases.erase(placeholder)
	_expect_true(phrases.size() > 500, "the check should have found the game's text (%d)" % phrases.size())
	var slot := RegEx.create_from_string("%[sd]")
	var filled := RegEx.create_from_string("\\{(\\d)\\}")
	var fonts: Array = [ThemeDB.fallback_font, Main.SYMBOL_FONT, Main.JAPANESE_FONT]
	for path in ProjectSettings.get_setting("internationalization/locale/translations"):
		var translation: Translation = load(path)
		for phrase in phrases:
			if letters.search(slot.sub(phrase, "", true)) != null:
				_expect_true(translation.get_message(phrase) != "", "%s has no \"%s\" (%s)" % [path, phrase.c_escape(), phrases[phrase]])
		for phrase in translation.get_message_list():
			var text := String(translation.get_message(phrase))
			for found in filled.search_all(text):
				_expect_true(int(found.get_string(1)) < slot.search_all(phrase).size(), "%s: %s has no such part" % [path, text])
			_expect_true(slot.search(text) == null, "%s: %s should use {0}, not %%s" % [path, text])
			for ch in text:
				if ch != "\n":
					_expect_true(fonts.any(func(font): return font.has_char(ch.unicode_at(0))), "%s uses %s, which no font has" % [path, ch])

# Every name, text and the like in a table, however deep.
func _gather_phrases(from: Variant, into: Dictionary) -> void:
	if from is Array:
		for item in from:
			_gather_phrases(item, into)
	elif from is Dictionary:
		for key in from:
			if from[key] is String and (key in ["name", "text", "title", "label", "goal", "ask", "done"]):
				into[from[key]] = "a table"
			elif str(key) == "choices":
				for choice in from[key]:
					into[choice] = "a table"
			elif key in ["TILE_NAMES", "TILE_TEXT", "KIND_NAMES"]:
				for id in from[key]:
					into[from[key][id]] = key
			else:
				_gather_phrases(from[key], into)

# Marks scale with their cell: full size on the familiar boards, smaller on
# big custom ones, where a full-size mark used to be clipped by its cell.
# The animation layer has to draw at the same size, or a moving piece would
# jump when it lands.
func test_marks_scale_with_the_board(root: Window) -> void:
	var main := _make_main(root)
	for mode in [main.GridMode.THREE, main.GridMode.FOUR]:
		_select_grid_mode(main, mode)
		main._on_restart_pressed()
		main._on_cell_pressed(0)
		var cell: Button = main.cells[0]
		_expect_eq(cell.get_theme_font_size("font_size"), cell.mark_font_for(int(cell.custom_minimum_size.x)),
			"a %dx%d board's marks should be sized for its cells" % [main.grid_cols, main.grid_rows])
	_select_mnk(main, 12, 12, 5)
	main._on_restart_pressed()
	main._on_cell_pressed(0)
	var small: Button = main.cells[0]
	var fs: int = small.get_theme_font_size("font_size")
	_expect_true(fs < small.MAX_MARK_FONT_SIZE, "a 12x12 board's marks should be smaller, got %d" % fs)
	var font: Font = small.get_theme_font("font")
	_expect_true(font.get_height(fs) <= small.custom_minimum_size.y,
		"a 12x12 mark (%dpx tall) should fit its %dpx cell" % [int(font.get_height(fs)), int(small.custom_minimum_size.y)])
	var geo: Dictionary = main.board_fx._geometry()
	_expect_eq(int(geo.get("fs", -1)), fs, "the animation layer should draw marks at the cells' size")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Phones
# ---------------------------------------------------------------------------

func test_phone_shapes() -> void:
	for size in [Vector2i(375, 812), Vector2i(390, 844), Vector2i(375, 560), Vector2i(768, 1024)]:
		_expect_true(ScreenLayout.is_phone_shape(size), "%s should get the compact layout" % str(size))
	for size in [Vector2i(1024, 768), Vector2i(1920, 1080), Vector2i(812, 375), Vector2i(0, 0)]:
		_expect_true(not ScreenLayout.is_phone_shape(size), "%s should get the wide layout" % str(size))

func test_cells_fill_the_room() -> void:
	_expect_eq(ScreenLayout.cell_size(Vector2(406, 900), 3, 3), 130, "a narrow screen should be filled across")
	_expect_eq(ScreenLayout.cell_size(Vector2(900, 406), 3, 3), 130, "a short screen should be filled down")
	_expect_eq(ScreenLayout.cell_size(Vector2(5000, 5000), 3, 3), ScreenLayout.MAX_CELL, "cells shouldn't grow without limit")
	_expect_eq(ScreenLayout.cell_size(Vector2(10, 10), 12, 12), ScreenLayout.MIN_CELL, "cells shouldn't vanish")

# On a phone-shaped screen nothing may be wider than the screen, and turning
# the phone back has to leave the desktop layout as it was.
func test_phone_layout_fits_and_undoes(root: Window) -> void:
	var before := root.size
	var main := _make_run_main(root, 1)
	var vbox: Control = main.get_node("VBox")
	main.layout.fit()
	var desktop := vbox.get_combined_minimum_size()
	var desktop_cell: Vector2 = main.cells[0].custom_minimum_size
	root.size = Vector2i(375, 812)
	main.layout.update()
	main.layout.fit()
	_expect_true(main.layout.compact, "a phone-shaped window should switch to the phone layout")
	for id in RunState.ITEMS:
		main.run_mode.run.apply_reward({"type": "item", "id": id})
	main.run_mode.update_run_ui()
	var phone := ScreenLayout.COMPACT_SIZE.x
	_expect_true(vbox.get_combined_minimum_size().x + 16.0 <= phone,
		"the phone layout needs %dpx of width but has %d" % [int(vbox.get_combined_minimum_size().x), phone])
	for dialog in main.find_children("*", "AcceptDialog", true, false):
		var needed: Vector2 = dialog.get_contents_minimum_size()
		_expect_true(needed.x <= phone, "%s needs %dpx of width on a phone" % [dialog.name, int(needed.x)])
	main.run_mode.run.items.clear()
	main.run_mode.update_run_ui()
	root.size = before
	main.layout.update()
	main.layout.fit()
	_expect_true(not main.layout.compact, "the desktop layout should come back")
	_expect_eq(main.cells[0].custom_minimum_size, desktop_cell, "the cells should go back to their desktop size")
	_expect_eq(vbox.get_combined_minimum_size().x, desktop.x, "the layout should go back to its desktop width")
	_free_main(root, main)

func _full_run(root: Window) -> Node:
	var main := _make_run_main(root, 1)
	for id in RunState.RELICS:
		main.run_mode.run.apply_reward({"type": "relic", "id": id})
	for id in RunState.ITEMS:
		main.run_mode.run.apply_reward({"type": "item", "id": id})
	_lay_terrain(main, {0: "wall", 1: "pit", 2: "ice", 3: "gold", 5: "trap", 6: "bolt"})
	main.run_mode.update_run_ui()
	return main

# The compact layout's own design size is the least height it ever gets.
func test_compact_layout_fits_a_full_run(root: Window) -> void:
	var before := root.size
	var main := _full_run(root)
	root.size = ScreenLayout.COMPACT_SIZE
	main.layout.update()
	main.layout.fit()
	_expect_true(main.layout.compact, "this should be the compact layout")
	var needed: Vector2 = main.get_node("VBox").get_combined_minimum_size() + Vector2(16, 16)
	_expect_true(needed.x <= ScreenLayout.COMPACT_SIZE.x and needed.y <= ScreenLayout.COMPACT_SIZE.y,
		"a full run needs %s but the compact layout has %s" % [str(needed), str(ScreenLayout.COMPACT_SIZE)])
	_expect_eq(main.get_node("VBox").get_children(), main.layout._rows, "the rows should be back in their order")
	root.size = before
	_free_main(root, main)

# In the wide layout the run readout is beside the board, so however long it
# gets the board keeps its size.
func test_side_panel_holds_a_full_run(root: Window) -> void:
	var main := _full_run(root)
	main.layout.fit()
	var side: Control = main.layout._side
	var design := _design_viewport()
	_expect_true(side.visible, "the wide layout should have its side panel")
	_expect_true(side.get_combined_minimum_size().y + 16.0 <= design.y, "the panel should fit the screen")
	_expect_true(side.get_combined_minimum_size().x <= ScreenLayout.SIDE_WIDTH,
		"the panel needs %d of width" % int(side.get_combined_minimum_size().x))
	_expect_true(main.cells[0].custom_minimum_size.x >= 160, "a 3x3 board should stay large")
	_free_main(root, main)

# Nothing in either layout is set smaller than this, before the window's scale.
func test_text_is_big_enough(root: Window) -> void:
	var before := root.size
	var main := _make_main(root)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		for control in main.find_children("*", "Control", true, false):
			if control is Label or control is Button or control is LineEdit:
				# The board's own marks and tags are sized to its cells.
				if main.grid_container.is_ancestor_of(control):
					continue
				var px: int = control.get_theme_font_size("font_size")
				_expect_true(px >= 15, "%s's text is only %dpx" % [control.name, px])
	root.size = before
	_free_main(root, main)

# When a run's build readout would squeeze the board, it folds behind the
# Show info button, and stays folded as the run bar refreshes.
func test_build_folds_on_a_short_phone(root: Window) -> void:
	var before := root.size
	var main := _make_run_main(root, 1)
	root.size = Vector2i(375, 560)
	main.layout.update()
	_select_mnk(main, 8, 8, 5)
	main.grid_cols = 8
	main.grid_rows = 8
	main._rebuild_board()
	_expect_true(main.layout.build_folded, "an 8x8 board on a short phone should fold the build readout")
	main.run_mode.update_run_ui()
	_expect_true(not main.run_mode.readout.run_build.visible, "the readout should stay folded on a refresh")
	_expect_eq(main.run_mode.readout.info_button.text, "Show info", "and the button should offer it")
	root.size = before
	main.layout.update()
	main.layout.fit()
	_expect_true(main.run_mode.readout.run_build.visible, "the readout should come back on a desktop screen")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Computer opponent
# ---------------------------------------------------------------------------

# Hot-seat stays the default, so the game plays as it always has until the
# player picks a computer opponent.
func test_opponent_defaults_to_human(root: Window) -> void:
	var main := _make_main(root)
	_expect_eq(main.ai_level, main.Opponent.HUMAN, "the default opponent should be a human")
	_expect_eq(main.new_game.opponent_option.get_selected_id(), main.Opponent.HUMAN,
		"the dialog should show a human opponent by default")
	_free_main(root, main)

func test_computer_replies_to_your_move(root: Window) -> void:
	var main := _make_main(root)
	_select_opponent(main, main.Opponent.MEDIUM)
	_expect_eq(main.ai_level, main.Opponent.MEDIUM, "New Game should apply the chosen opponent")
	main._on_cell_pressed(4)
	_expect_eq(main.board.count(1), 1, "X's mark should be on the board")
	_expect_eq(main.board.count(2), 1, "the computer should have answered with one O")
	_expect_eq(main.current_player, 1, "play should be back with X")
	_expect_eq(main.turn_o_label.text, "O (CPU)", "the O chip should say it's the computer")
	_free_main(root, main)

# Set up "X threatens the top row" by hand and hand the move to the computer.
func test_computer_blocks_in_the_real_game(root: Window) -> void:
	var main := _make_main(root)
	_select_opponent(main, main.Opponent.MEDIUM)
	# Arrows are spent, so placing on 2 is the only way to stop the row.
	main.shifts_left = {1: 0, 2: 0}
	main.board[0] = 1; main.board[1] = 1; main.board[4] = 2; main.board[8] = 1
	main._refresh_cells()
	main.current_player = 2
	main._maybe_schedule_ai()
	_expect_eq(main.board[2], 2, "the computer should block the top row at 2")
	_expect_eq(main.current_player, 1, "the computer's move should end its turn")
	_free_main(root, main)

# While the computer is thinking, the board and arrows are its, not yours.
func test_clicks_are_ignored_on_the_computers_turn(root: Window) -> void:
	var main := _make_main(root)
	# A long delay keeps the computer "thinking" for the rest of the test.
	main.ai_move_delay = 60.0
	_select_opponent(main, main.Opponent.EASY)
	main._on_cell_pressed(4)
	_expect_eq(main.current_player, 2, "it should be the computer's turn")
	_expect_true(main.status_label.text.contains("thinking"),
		"the status line should say the computer is thinking, got: %s" % main.status_label.text)
	main._on_cell_pressed(0)
	_expect_eq(main.board[0], 0, "a click on the computer's turn should be ignored")
	main._on_shift("left")
	_expect_eq(main.board[4], 1, "an arrow on the computer's turn should be ignored")
	_expect_true(main.shift_left_button.disabled, "arrows should be disabled on the computer's turn")
	_free_main(root, main)

# Online play is always person against person.
func test_connecting_switches_the_computer_off(root: Window) -> void:
	var main := _make_main(root)
	_select_opponent(main, main.Opponent.HARD)
	_connect_as(main, Multiplayer.GUEST)
	_expect_eq(main.ai_level, main.Opponent.HUMAN, "joining a room should switch the computer off")
	_expect_eq(main.new_game.opponent_option.get_selected_id(), main.Opponent.HUMAN,
		"the dialog should show a human opponent once connected")
	_expect_true(main.new_game.opponent_option.disabled, "the opponent can't be changed while connected")
	_expect_true(main.run_mode.run_button.disabled, "a run can't start while connected")
	main.online._on_mp_disconnected("test over")
	_expect_false(main.new_game.opponent_option.disabled, "the opponent can be changed again after leaving")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Online play
# ---------------------------------------------------------------------------
#
# The relay has its own tests. These stand in for it: they set what it would
# have told the Multiplayer autoload, and carry messages between boards.

# Everyone's here, and `main` is in the room as `role`.
func _connect_as(main: Main, role: String) -> void:
	Multiplayer.role = role
	Multiplayer.room_code = "ABC234"
	Multiplayer.state = Multiplayer.ConnState.IN_ROOM
	Multiplayer.host_here = true
	Multiplayer.guest_seat = "here"
	main.online._on_mp_joined()

func _disconnect(main: Main) -> void:
	Multiplayer._finish("test over")
	main.online._on_mp_disconnected("test over")

# What `data` looks like after a trip through the relay.
func _by_wire(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))

# A 3x3 points game as the host has it, part way through, with X to move.
func _host_mid_game(root: Window) -> Main:
	var host := _make_main(root)
	host.new_game.win_mode_option.select(host.new_game.win_mode_option.get_item_index(host.WinMode.POINTS))
	host.new_game.points_target_spin.value = 9
	_connect_as(host, Multiplayer.HOST)
	host.is_net_host = true
	host.online.mp_started = true
	host.multiplayer_enabled = true
	host._on_restart_pressed()
	for i in [0, 3, 1, 4, 2, 8]:  # X banks the top row
		host.applying_remote = true
		host._on_cell_pressed(i)
		host.applying_remote = false
	return host

func test_codes_in_links() -> void:
	for text in ["ABC234", " abc234 ", "#ABC234", "https://example.com/game/?x=1#abc234"]:
		_expect_eq(SessionLink.code_in(text), "ABC234", "the code in \"%s\"" % text)
	for text in ["", "#", "ABC23", "ABC2345", "ABC10O", "https://example.com/"]:
		_expect_eq(SessionLink.code_in(text), "", "no code in \"%s\"" % text)
	_expect_eq(SessionLink.code_in(SessionLink.link_to("ABC234")), "ABC234", "a link should lead back to its code")

func test_guest_catches_up_and_plays_along(root: Window) -> void:
	var host := _host_mid_game(root)
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	_expect_true(guest.mp_paused, "a guest should wait for the host's game")
	guest.online._on_mp_message(_by_wire(host.online._snapshot()), true)
	_expect_false(guest.mp_paused, "and then play")
	for step in ["at first", "after a move", "after an arrow"]:
		for field in ["board", "current_player", "shifts_left", "round_points", "claimed_patterns", "bonus_armed", "scores", "points_target", "win_patterns"]:
			if field == "bonus_armed":
				_expect_eq(_armed(guest), _armed(host), "the stars should match %s" % step)
			else:
				_expect_eq(guest.get(field), host.get(field), "%s should match %s" % [field, step])
		var move := {"t": "click", "i": 5} if step == "at first" else {"t": "shift", "d": "down"}
		move["g"] = host.mp_game
		var from_host := host.current_player == 1
		for main in [host, guest]:
			main.online._on_mp_message(_by_wire(move), from_host)
	_expect_eq(guest.board, host.board, "the boards should still match at the end")
	_disconnect(guest)
	_free_main(root, guest)
	_free_main(root, host)

func _armed(main: Main) -> Array:
	var armed: Array = main.bonus_armed.keys().filter(func(i): return main.bonus_armed[i])
	armed.sort()
	return armed

func test_observers_only_watch(root: Window) -> void:
	var host := _host_mid_game(root)
	var watcher := _make_main(root)
	_connect_as(watcher, Multiplayer.OBSERVER)
	watcher.online._on_mp_message(_by_wire(host.online._snapshot()), true)
	var before: Array = watcher.board.duplicate()
	watcher._on_cell_pressed(5)
	watcher._on_shift("down")
	_expect_eq(watcher.board, before, "an observer can't move for X")
	watcher.online._on_mp_message({"t": "click", "i": 5, "g": host.mp_game}, true)
	_expect_eq(watcher.board[5], 1, "an observer should see X's move")
	watcher._on_cell_pressed(6)
	_expect_eq(watcher.board[6], 0, "an observer can't move for O")
	_expect_true(watcher.shift_up_button.disabled, "an observer has no arrows")
	_expect_true(watcher.get_node("%RestartButton").disabled, "an observer can't start a game")
	_expect_true(watcher.online.mp_status_label.text.contains("watching"), "the status should say so")
	watcher.online._on_mp_message({"t": "click", "i": 6, "g": host.mp_game}, false)
	_expect_eq(watcher.board[6], 2, "an observer should see O's move")
	_disconnect(watcher)
	_free_main(root, watcher)
	_free_main(root, host)

func test_moves_out_of_turn_are_refused(root: Window) -> void:
	var host := _host_mid_game(root)
	host.online._on_mp_message({"t": "click", "i": 5, "g": host.mp_game}, false)
	_expect_eq(host.board[5], 0, "O can't move on X's turn")
	host._on_cell_pressed(5)
	_expect_eq(host.board[5], 1, "X can")
	host.online._on_mp_message({"t": "click", "i": 6, "g": host.mp_game - 1}, false)
	_expect_eq(host.board[6], 0, "a move from the last game doesn't count in this one")
	var game := host.mp_game
	host.online._on_mp_message({"t": "new_game", "g": 99}, false)
	_expect_true(host.mp_game == game and host.board[5] == 1, "a guest can't start a game")
	_disconnect(host)
	_free_main(root, host)

func test_online_play_pauses_for_an_absent_player(root: Window) -> void:
	var host := _host_mid_game(root)
	host.online.mp_toggle.button_pressed = false
	Multiplayer.guest_seat = "away"
	host.online._on_mp_presence_changed()
	host._on_cell_pressed(5)
	_expect_eq(host.board[5], 0, "moves should wait for O to come back")
	_expect_true(host.shift_up_button.disabled, "arrows too")
	_expect_true(host.online.mp_status_label.visible, "and the reason should be on show")
	Multiplayer.guest_seat = "here"
	host.online._on_mp_presence_changed()
	host._on_cell_pressed(5)
	_expect_eq(host.board[5], 1, "play should go on once O is back")
	_disconnect(host)
	_free_main(root, host)

func test_snapshot_of_a_finished_round(root: Window) -> void:
	var host := _make_main(root)
	for i in [0, 3, 1, 4, 2]:
		host._on_cell_pressed(i)
	_expect_true(host.game_over, "X should have won")
	var watcher := _make_main(root)
	_connect_as(watcher, Multiplayer.OBSERVER)
	watcher.online._on_mp_message(_by_wire(host.online._snapshot()), true)
	_expect_true(watcher.game_over, "the round should be over for a late observer too")
	_expect_eq(watcher.status_label.text, host.status_label.text, "with the same result on show")
	_expect_eq(watcher.score_x.text, "1", "and the win counted once")
	_disconnect(watcher)
	_free_main(root, watcher)
	_free_main(root, host)

func test_bad_snapshots_are_refused(root: Window) -> void:
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	var short := _by_wire(guest.online._snapshot())
	short["board"] = [1, 2]
	for data in [{"t": "snapshot"}, short]:
		guest.online._on_mp_message(data, true)
		_expect_true(guest.mp_paused, "a broken snapshot shouldn't start play")
	_disconnect(guest)
	_free_main(root, guest)

# ---------------------------------------------------------------------------
# Roguelike run
# ---------------------------------------------------------------------------

func test_starting_a_run_sets_up_round_one(root: Window) -> void:
	var main := _make_run_main(root, 12345)
	var spec: Dictionary = RunState.ROUNDS[0]
	_expect_true(main.run_mode.run != null, "a run should be in progress")
	_expect_eq(main.run_mode.run.run_seed, 12345, "the run should use the seed it was given")
	_expect_eq(main.grid_cols, int(spec["cols"]), "round 1's board width")
	_expect_eq(main.grid_rows, int(spec["rows"]), "round 1's board height")
	_expect_eq(main.win_length, int(spec["k"]), "round 1's line length")
	_expect_eq(main.win_mode, main.WinMode.POINTS, "run rounds are played to a points target")
	_expect_eq(main.points_target, int(spec["target"]), "round 1's points target")
	_expect_eq(main.ai_level, int(spec["ai"]), "round 1's computer level")
	_expect_eq(main.shifts_left[1], int(spec["player_arrows"]), "your arrows for round 1")
	_expect_eq(main.shifts_left[2], int(spec["enemy_arrows"]), "the computer's arrows for round 1")
	_expect_true(main.run_mode.run_row.visible, "the run bar should show during a run")
	_expect_true(main.run_mode.run_round_label.text.contains(String(spec["name"])),
		"the run bar should name the round, got: %s" % main.run_mode.run_round_label.text)
	_expect_true(main.run_mode.run_seed_label.text.contains("12345"), "the run bar should show the seed")
	_expect_false(main.online.mp_toggle.visible, "the online play chevron should hide during a run")
	_expect_false(main.get_node("%MPRow").visible, "multiplayer controls should hide during a run")
	_expect_true(main.get_node("%RestartButton").disabled, "New Game is locked during a run")
	_expect_true(main.get_node("%ResetScoresButton").disabled, "Reset Scores is locked during a run")
	_expect_eq(main.run_mode.run_button.text, "Abandon Run", "the run button should offer to abandon")
	_free_main(root, main)

# Winning a round mid-run goes to the reward screen; skipping it starts the
# next round with nothing added.
func test_winning_a_run_round_moves_on(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main._end_round(RunState.PLAYER)
	_expect_false(main.run_mode.run_result_dialog.visible, "a win mid-run shouldn't show the plain result screen")
	_expect_true(main.run_mode.between.reward_dialog.visible, "a win mid-run should show the reward screen")
	var next: Dictionary = RunState.ROUNDS[1]
	var words: Array = main.run_mode.between.reward_next.find_children("*", "Label", true, false).map(func(l): return l.text)
	_expect_true(String(words[0]).contains(String(next["name"])), "the reward screen should preview the next round")
	_expect_false(main.run_mode.between.reward_details.visible, "in icons to start with")
	main.run_mode.between.reward_next.find_child("RewardDetails", true, false).button_pressed = true
	_expect_true(main.run_mode.between.reward_details.visible, "with all of it in words behind Details")
	main.run_mode.between._skip_reward()
	_go_to_next_fight(main)
	_expect_eq(main.run_mode.run.round_number(), 2, "skipping the reward should start round 2")
	_expect_eq(main.run_mode.run.shapes.size(), 1, "skipping should add no shapes")
	_expect_eq(main.grid_cols, int(next["cols"]), "round 2's board should be set up")
	_expect_eq(main.ai_level, int(next["ai"]), "round 2's computer level should be set")
	_expect_false(main.game_over, "round 2 should be ready to play")
	_free_main(root, main)

func test_losing_a_run_round_costs_a_heart(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main._end_round(RunState.COMPUTER)
	_expect_eq(main.run_mode.run_result_dialog.title, "Round lost", "the result screen should say you lost")
	main.run_mode._on_run_result_closed()
	_expect_eq(main.run_mode.run.hearts, RunState.STARTING_HEARTS - 1, "a loss should cost a heart")
	_expect_eq(main.run_mode.run.round_number(), 1, "a loss should replay the round")
	_expect_true(main.run_mode.run_hearts_label.text.contains("%d/" % (RunState.STARTING_HEARTS - 1)),
		"the run bar should show the hearts left, got: %s" % main.run_mode.run_hearts_label.text)
	_expect_false(main.game_over, "the replay should be ready to play")
	_free_main(root, main)

# Losing the run puts back exactly the free-play game that was set up before.
func test_losing_every_heart_returns_to_free_play(root: Window) -> void:
	var main := _make_main(root)
	main.run_mode.run_result_delay = 0.0
	_select_grid_mode(main, main.GridMode.FOUR)
	_configure(main, main.WinMode.FIRST, 5, {"line": {"enabled": true, "points": 3}})
	main.run_mode.start_run(99)
	for i in range(RunState.STARTING_HEARTS):
		main._end_round(RunState.COMPUTER)
		main.run_mode._on_run_result_closed()
	_expect_true(main.run_mode.run == null, "running out of hearts should end the run")
	_expect_eq(main.grid_cols, 4, "the free-play 4x4 board should be back")
	_expect_eq(main.win_mode, main.WinMode.FIRST, "the free-play round rule should be back")
	_expect_eq(main.ai_level, main.Opponent.HUMAN, "the free-play opponent should be back")
	_expect_false(main.run_mode.run_row.visible, "the run bar should hide after the run")
	_expect_true(main.online.mp_toggle.visible, "the online play chevron should come back")
	_expect_false(main.get_node("%RestartButton").disabled, "New Game should unlock")
	_expect_eq(main.run_mode.run_button.text, "Start Run", "the run button should offer a new run")
	_free_main(root, main)

func test_abandoning_a_run_restores_free_play(root: Window) -> void:
	var main := _make_main(root)
	main.run_mode.run_result_delay = 0.0
	_select_opponent(main, main.Opponent.HARD)
	main.run_mode.start_run(5)
	main.run_mode.end_run()
	_expect_true(main.run_mode.run == null, "abandoning should end the run")
	_expect_eq(main.ai_level, main.Opponent.HARD, "the free-play opponent should be restored")
	_expect_eq(main.grid_cols, 3, "the free-play board should be restored")
	_expect_false(main.game_over, "a fresh free-play game should be ready")
	_free_main(root, main)

# A run that's over counts even if you leave before its result screen is up,
# and only counts once if you don't.
func test_leaving_a_finished_run_still_records_it(root: Window) -> void:
	for leave_early in [true, false]:
		var main := _fresh_profile_main(root)
		main.run_mode.run_result_delay = 60.0
		main.run_mode.start_run(5)
		main.run_mode.run.round_index = main.run_mode.run.round_count() - 1
		main._end_round(RunState.PLAYER)
		_expect_true(main.run_mode.run.is_won(), "beating the boss should win the run")
		if leave_early:
			main.run_mode.end_run()
		else:
			main.run_mode._show_run_result(main.run_mode._run_token)
			_expect_true(main.run_mode.run_result_dialog.dialog_text.contains("Score:"), "the result should still give the score")
			main.run_mode._on_run_result_closed()
		_free_main(root, main)
		var saved := Profile.open()
		_expect_eq(saved.runs_finished, 1, "the finished run should count once (left early: %s)" % leave_early)
		_expect_eq(saved.runs_won, 1, "and so should the win (left early: %s)" % leave_early)

# Beating the boss counts at once, and only once, however the run is left or
# picked up again from there.
func test_a_won_run_can_go_on(root: Window) -> void:
	for ending in ["finish", "stop", "lose"]:
		var main := _fresh_profile_main(root)
		main.run_mode.run_result_delay = 0.0
		main.run_mode.start_run(5)
		main.run_mode.run.round_index = main.run_mode.run.round_count() - 1
		main._end_round(RunState.PLAYER)
		_expect_eq(Profile.open().runs_won, 1, "the win is counted as the boss falls")
		var text: String = main.run_mode.run_result_dialog.dialog_text
		main = _reopen(root, main)
		main.run_mode.run_result_delay = 0.0
		_expect_true(main.run_mode.resume_run(), "the choice to go on survives a restart")
		_expect_true(main.run_mode._run_result_open, "on the result screen")
		_expect_eq(main.run_mode.run_result_dialog.dialog_text, text, "which says the same")
		_expect_true(main.run_mode.run_go_on_button.visible, "with Keep going on it")
		if ending == "finish":
			main.run_mode._on_run_result_closed()
		else:
			main.run_mode.run_go_on_button.pressed.emit()
			_expect_false(main.run_mode.run_result_dialog.visible, "which closes it")
			_expect_true(main.run_mode.between._reward_open, "going on starts with a reward")
			main = _reopen(root, main)
			main.run_mode.run_result_delay = 0.0
			_expect_true(main.run_mode.resume_run() and main.run_mode.between._reward_open, "which survives one too")
			main.run_mode.between._skip_reward()
			_pick(main, String(main.run_mode.run.fork_nodes()[0]["type"]))
			main.run_mode.between._on_node_left()
			_expect_eq([main.grid_cols, main.points_target], [5, 10], "then a harder round 4 board")
			_expect_eq(main.run_mode.rival, main.run_mode.run.map[main.run_mode.run.layer]["rivals"][0], "with the lane's rival")
			main._end_round(RunState.PLAYER)
			if ending == "lose":
				main.run_mode.between._skip_reward()
				_pick_plain_stop(main)
				main.run_mode.run.hearts = 1
				main._end_round(RunState.COMPUTER)
				_expect_eq(main.run_mode.run.last_outcome, RunState.RUN_LOST, "out of hearts")
				_expect_eq(Profile.open().best_endless, 1, "how far it got is kept at once")
				var over: String = main.run_mode.run_result_dialog.dialog_text
				for part in ["endless fight 2", "Fights won past the boss: 1 (your best yet).", "score of %d." % main.run_mode.run.won_score]:
					_expect_true(over.contains(part), "the result should say \"%s\": %s" % [part, over])
				_expect_false(main.run_mode.run_go_on_button.visible, "and there's no going on from it")
				main.run_mode._on_run_result_closed()
			else:
				main.run_mode.end_run()
		_expect_true(main.run_mode.run == null and not main.run_mode.profile.has_saved_run(), "%s: nothing's left to resume" % ending)
		_free_main(root, main)
		var saved := Profile.open()
		_expect_eq([saved.runs_finished, saved.runs_won, saved.win_streak], [1, 1, 1], "%s: the run counts once, as a win" % ending)
		_expect_eq([saved.best_endless, saved.history[0]["endless"]], [0, 0] if ending == "finish" else [1, 1], "%s: with the fights past the boss" % ending)

# Past the boss, every screen counts from there, and the map shows one stretch.
func test_endless_screens(root: Window) -> void:
	var main := _fresh_profile_main(root)
	var run_mode: RunController = main.run_mode
	var between: BetweenFights = run_mode.between
	run_mode.run_result_delay = 0.0
	# A daily run stops at the boss.
	run_mode.start_run(5, {"daily": RunState.today_key()})
	run_mode.run.round_index = run_mode.run.round_count() - 1
	main._end_round(RunState.PLAYER)
	_expect_false(run_mode.run_go_on_button.visible, "a daily run can't go on")
	_expect_eq(run_mode.run_result_dialog.ok_button_text, "Back to free play", "so it just ends")
	run_mode._on_run_result_closed()

	run_mode.start_run(5)
	var run: RunState = run_mode.run
	run.round_index = run.round_count() - 1
	main._end_round(RunState.PLAYER)
	run_mode.run_go_on_button.pressed.emit()
	_expect_eq(run_mode.run_button.text, "Finish Run", "stopping isn't giving up any more")
	for n in range(1, 2 * EndlessRounds.STRETCH + 1):
		var to_boss := n % EndlessRounds.STRETCH == 0
		var ahead := String(run.round_spec(RunState.ROUNDS.size() + n - 1)["name"])
		var heads: Array = between.reward_next.find_children("*", "Label", true, false).map(func(label): return label.text)
		_expect_true(heads.has("Next: %s (endless %d)" % [ahead, n]), "fight %d: the reward screen names it: %s" % [n, heads[0]])
		between._skip_reward()
		_expect_eq(between.map_hint.text.contains("last stop before the boss"), to_boss, "fight %d: the map says when it's the boss" % n)
		_expect_true(to_boss or between.map_hint.text.contains("endless fight %d, %s." % [n, ahead]), "fight %d: or which it is" % n)
		var road: Control = between.map_road
		_expect_eq(road.stops.size(), 2 * EndlessRounds.STRETCH + 1, "fight %d: the map is one stretch" % n)
		_expect_eq([road.stops[0][0].kind, road.stops[0][0].state], ["boss", "done"], "from the boss behind you")
		_expect_eq([road.stops[-1][0].kind, road.stops[-1][0].portrait], ["boss", run.boss_icon()], "to the one ahead")
		_expect_true(road.stops[2 * ((n - 1) % EndlessRounds.STRETCH) + 1].any(func(stop): return stop.state == "open"), "fight %d: with this fork's stops to pick" % n)
		for i in range(road.stops.size() - 1):
			for a in range(road.stops[i].size()):
				_expect_true(range(road.stops[i + 1].size()).any(func(b): return road._leads_on(i, a, b)), "every stop leads on")
		_pick_plain_stop(main)
		_expect_eq(run_mode.run_round_label.text, "Endless %d: %s" % [n, ahead], "the run bar counts past the boss")
		_expect_eq(run_mode.readout.threat_dialog.title, "Endless %d: %s" % [n, ahead], "and so does the announcement")
		_expect_eq(run_mode.boss_rule != "", to_boss, "fight %d: a boss brings its rule" % n)
		main._end_round(RunState.PLAYER)
	run_mode.run_button.pressed.emit()
	_expect_eq(run_mode.run_abandon_dialog.title, "Finish Run?", "the prompt is about finishing")
	_expect_true(run_mode.run_abandon_dialog.dialog_text.contains("past the boss: 8"), "and says how far you got")
	run_mode.run_abandon_dialog.hide()
	run_mode.end_run()
	var history: Dictionary = run_mode.profile.history[0]
	_expect_eq(HistoryDialog.run_lines(history)[0], "Won, then 8 more past the boss", "so does the history")
	_expect_true(HistoryDialog.stats_lines(run_mode.profile).has("Most fights won past the boss: 8"), "and its totals")
	run_mode.start_run(5)
	run_mode.run_button.pressed.emit()
	_expect_eq(run_mode.run_abandon_dialog.title, "Abandon Run?", "a new run is abandoned as ever")
	run_mode.run_abandon_dialog.hide()
	_free_main(root, main)

# The marks the computer starts with are fair: none makes a shape, floats, or
# sits on a tile, and there's always somewhere left to play.
func test_endless_head_marks(root: Window) -> void:
	var main := _fresh_profile_main(root)
	var run_mode: RunController = main.run_mode
	run_mode.run_result_delay = 0.0
	run_mode.start_run(5)
	var run: RunState = run_mode.run
	run.round_index = run.round_count() - 1
	main._end_round(RunState.PLAYER)
	run_mode.go_on()
	run_mode.between._skip_reward()
	_pick_plain_stop(main)
	_expect_eq(main.board.count(2), 1 + (1 if run_mode.rival == "hoarder" else 0), "the first fight past the boss starts with one")
	_expect_true(run_mode.readout.threat_dialog_text.text.contains("The computer starts with a mark on the board."), "and the announcement says so")
	_expect_eq([main.current_player, main.round_points[2]], [1, 0], "you still move first, with nothing scored")
	for rule in RunState.BOSS_RULES:
		run.boss_rules[run.round_index] = rule
		for marks in [3, 8, 40]:
			run.endless_rounds[0]["head_marks"] = marks
			_expect_true(run.describe(run.current_round()).contains("starts with %d marks" % marks), "Details says how many")
			for attempt in range(4):
				run.attempt = attempt
				run_mode._start_run_round(false)
				var what := "%s, %d marks" % [rule, marks]
				# (Under Gravity there may not be that much plain ground to rest on.)
				if marks == 3 and rule != "gravity":
					_expect_true(main.board.count(2) >= 3, "%s: they're all there" % what)
				_expect_true(GameLogic.completed_patterns(main.board, main.win_patterns).is_empty(), "%s: no shape is made yet" % what)
				var open := 0
				for i in range(main.board.size()):
					if int(main.board[i]) == 0:
						open += int(GameLogic.is_open(main.tiles, i))
						continue
					_expect_eq(GameLogic.tile_at(main.tiles, i), "", "%s: they're on plain ground" % what)
					if rule == "gravity":
						var below: int = i + main.grid_cols
						_expect_true(below >= main.board.size() or int(main.board[below]) != 0
							or not GameLogic.is_open(main.tiles, below), "%s: and none floats" % what)
				_expect_true(open > 0, "%s: there's room to play" % what)
	run_mode.end_run()
	_free_main(root, main)

# Take a stop on the road that isn't a fight, and leave it.
func _pick_plain_stop(main: Node) -> void:
	var run: RunState = main.run_mode.run
	for j in run.open_stops():
		var kind := String(run.fork_nodes()[j]["type"])
		if kind != "elite":
			main.run_mode.between._on_map_node_pressed(j)
			main.run_mode.between._on_node_left()
			return

# What Start Game set up is there after a restart, and a run doesn't change it.
func test_free_play_is_remembered(root: Window) -> void:
	for preset in GamePresets.LIST:
		var main := _fresh_profile_main(root)
		main.new_game._fill_dialog(main.new_game._preset_settings(preset))
		main.new_game.opponent_option.select(main.new_game.opponent_option.get_item_index(main.Opponent.MEDIUM))
		main.new_game.config_dialog.confirmed.emit()
		var set_up: Dictionary = main._capture_settings()
		main.run_mode.start_run(5)
		_free_main(root, main)
		var again := _make_main(root, true)
		_expect_eq(again._capture_settings(), set_up, "%s should come back after a restart" % preset["name"])
		_expect_eq(again.board.size(), again.grid_cols * again.grid_rows, "%s should have its board" % preset["name"])
		_free_main(root, again)

func test_odd_saved_free_play_is_ignored(root: Window) -> void:
	var main := _fresh_profile_main(root)
	var usual: Dictionary = main._capture_settings()
	main.run_mode.profile.free_play = {"grid_mode": 99, "rows": "four", "win_mode": -3, "ai_level": 42,
		"bonus_mode": null, "pattern_config": {"line": 7}, "max_shifts": 5, "extra": true}
	main.run_mode.profile.save()
	_free_main(root, main)
	var again := _make_main(root, true)
	var got: Dictionary = again._capture_settings()
	for key in ["grid_mode", "rows", "win_mode", "ai_level", "bonus_mode"]:
		_expect_eq(got[key], usual[key], "an odd %s should fall back to the default" % key)
	_expect_eq(got["max_shifts"], 5, "what's good should be kept")
	_expect_true(again._any_pattern_enabled(), "and the game should be winnable")
	_free_main(root, again)

# Godot names the save folder after the game unless told otherwise. Everyone's
# progress is in the folder from when it was called Tic Tac Toe.
func test_saves_stay_where_they_were() -> void:
	_expect_true(OS.get_user_data_dir().to_lower().ends_with("godot/app_userdata/tic tac toe"),
		"renaming the game mustn't move the saves: %s" % OS.get_user_data_dir())

# Round 2 rolls its ★ cells at random; the same run seed rolls the same ones.
func test_same_run_seed_same_board(root: Window) -> void:
	var layouts: Array = []
	for attempt in range(2):
		var main := _make_run_main(root, 2468)
		main._end_round(RunState.PLAYER)
		main.run_mode.between._skip_reward()
		_go_to_next_fight(main)
		var armed: Array = main.bonus_armed.keys()
		armed.sort()
		layouts.append(armed)
		_free_main(root, main)
	_expect_eq(str(layouts[1]), str(layouts[0]), "the same run seed should arm the same ★ cells")

# The run bar adds a row, so the layout has to fit the design viewport with
# it showing too.
func test_layout_fits_during_a_run(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.layout.fit()  # the game does this a frame later
	var needed: Vector2 = main.get_node("VBox").get_combined_minimum_size()
	var design := _design_viewport()
	_expect_true(needed.y + 16.0 <= design.y,
		"during a run the layout needs %dpx of height but the design viewport is %d"
		% [int(needed.y), int(design.y)])
	_free_main(root, main)

# Play a whole run round through the real scene: X is driven by a Hard AI
# standing in for the player, O by the game's own computer opponent. Checks
# that turns hand over, the round finishes, and the run records the result.
func test_a_run_round_plays_to_a_finish(root: Window) -> void:
	var main := _make_run_main(root, 777)
	var stand_in := RandomNumberGenerator.new()
	stand_in.seed = 1
	for _turn in range(100):
		if main.game_over:
			break
		_expect_eq(main.current_player, 1, "after each computer reply it should be X's turn")
		var move: Dictionary = AIPlayer.choose_move({
			"board": main.board, "cols": main.grid_cols, "rows": main.grid_rows,
			"patterns": main.win_patterns, "claimed": main.claimed_patterns,
			"round_points": main.round_points, "points_mode": true,
			"target": main.points_target, "player": 1, "shifts_left": main.shifts_left,
			"arrows_end_turn": main.arrows_end_turn, "difficulty": AIPlayer.HARD,
		}, stand_in)
		if String(move["type"]) == "shift":
			main._on_shift(String(move["dir"]))
		else:
			main._on_cell_pressed(int(move["index"]))
	_expect_true(main.game_over, "the round should finish")
	_expect_true(main.run_mode.run.last_outcome != "", "the run should have recorded the round")
	_expect_true(main.run_mode.run_result_dialog.visible or main.run_mode.between.reward_dialog.visible,
		"a result or reward screen should be showing")
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Run builds
# ---------------------------------------------------------------------------

# You start with lines; the computer scores its round's shapes.
func test_each_side_scores_its_own_shapes(root: Window) -> void:
	var main := _make_run_main(root, 1)
	var mine: Dictionary = {}
	var theirs: Dictionary = {}
	for pattern in main.win_patterns:
		var owner := GameLogic.pattern_player(pattern)
		_expect_true(owner == 1 or owner == 2, "every run pattern should belong to one side")
		if owner == 1:
			mine[String(pattern["kind"])] = true
		else:
			theirs[String(pattern["kind"])] = true
	_expect_eq(mine.keys(), [GameLogic.KIND_LINE], "you should score only lines at the start")
	var round_kinds: Array = (RunState.ROUNDS[0]["shapes"] as Dictionary).keys()
	round_kinds.sort()
	var their_kinds: Array = theirs.keys()
	their_kinds.sort()
	_expect_eq(their_kinds, round_kinds, "the computer should score its round's shapes")
	_expect_true(_shape_names(main.run_mode.readout.you_shapes).has("In a row"), "the run bar should list your shapes")
	main.run_mode.readout._show_rules()
	_expect_true(_rules_text(main).contains("Four corners"), "the Rules screen should list the computer's")
	_free_main(root, main)

func test_taking_a_shape_reward_adds_it(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main._end_round(RunState.PLAYER)
	_expect_eq(main.run_mode.between.reward_cards.get_child_count(), RunState.OFFER_COUNT, "one card per offer")
	var kind := String(main.run_mode.run.offers[0]["kind"])
	main.run_mode.between._take_reward(0)
	_go_to_next_fight(main)
	_expect_false(main.run_mode.between.reward_dialog.visible, "taking a reward should close the screen")
	_expect_eq(main.run_mode.run.round_number(), 2, "taking a reward should start the next round")
	var scored := false
	for pattern in main.win_patterns:
		if GameLogic.pattern_player(pattern) == 1 and String(pattern["kind"]) == kind:
			scored = true
			break
	_expect_true(scored, "round 2 should score the %s you took" % kind)
	_expect_true(_shape_names(main.run_mode.readout.you_shapes).has(String(GameLogic.KIND_NAMES[kind])),
		"the run bar should list the new shape, got: %s" % str(_shape_names(main.run_mode.readout.you_shapes)))
	_free_main(root, main)

func test_reward_screen_fits(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main._end_round(RunState.PLAYER)
	var dialog: Window = main.run_mode.between.reward_dialog
	var needed: Vector2 = dialog.get_contents_minimum_size()
	_expect_true(float(dialog.size.x) >= needed.x and float(dialog.size.y) >= needed.y,
		"the reward screen (%s) should be big enough for its cards (%s)" % [str(dialog.size), str(needed)])
	var design := _design_viewport()
	_expect_true(dialog.size.x <= design.x and dialog.size.y <= design.y,
		"the reward screen (%s) should fit the viewport" % str(dialog.size))
	_free_main(root, main)

# Relics that act when a round starts.
func test_head_start_and_quiver(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "relic", "id": "head_start"})
	main.run_mode.run.apply_reward({"type": "relic", "id": "quiver"})
	_replay_round(main)
	_expect_eq(main.round_points[1], 1, "Head Start should bank a point at the start")
	_expect_eq(main.round_points[2], 0, "the computer gets no head start")
	_expect_eq(main.shifts_left[1], int(RunState.ROUNDS[0]["player_arrows"]) + 1,
		"the Quiver should add an arrow use")
	_free_main(root, main)

func test_first_strike_places_two(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "relic", "id": "first_strike"})
	_replay_round(main)
	_expect_true(main.status_label.text.contains("place 2 marks"),
		"the status should say you place two, got: %s" % main.status_label.text)
	main._on_cell_pressed(0)
	_expect_eq(main.current_player, 1, "after the first mark it should still be your turn")
	_expect_eq(main.board.count(2), 0, "the computer shouldn't have moved yet")
	main._on_cell_pressed(8)
	_expect_eq(main.board.count(1), 2, "both marks should be down")
	_expect_eq(main.board.count(2), 1, "then the computer replies")
	_expect_eq(main.current_player, 1, "and it's your turn again")
	# Only the first turn gets it.
	var before: int = main.board.count(2)
	var empty: int = main.board.find(0)
	main._on_cell_pressed(empty)
	_expect_eq(main.board.count(2), before + 1, "later turns are one mark each")
	_free_main(root, main)

# Round 2's board (4x4, 4 in a row), with the target raised so one line
# doesn't end it.
func test_momentum_refunds_a_scoring_arrow(root: Window) -> void:
	var main := _make_round2_main(root)
	main.run_mode.run.apply_reward({"type": "relic", "id": "momentum"})
	main.ai_move_delay = 60.0
	main.points_target = 99
	# X holds row 1. Sliding it up lands it on a fresh line.
	for i in range(main.board.size()):
		main.board[i] = 0
	main.board[4] = 1; main.board[5] = 1; main.board[6] = 1; main.board[7] = 1
	main._refresh_cells()
	var arrows: int = main.shifts_left[1]
	main._on_shift("up")
	_expect_eq(main.round_points[1], 4, "the slid line should score")
	_expect_eq(main.shifts_left[1], arrows, "Momentum should give back the arrow that scored")
	# A shift that scores nothing costs the arrow as usual: sliding left pushes
	# one of the four off, leaving no line.
	main.current_player = 1
	main._on_shift("left")
	_expect_eq(main.shifts_left[1], arrows - 1, "an arrow that doesn't score is spent")
	_free_main(root, main)

func test_wraparound_keeps_your_pieces(root: Window) -> void:
	var main := _make_round2_main(root)
	main.run_mode.run.apply_reward({"type": "relic", "id": "wraparound"})
	main.ai_move_delay = 60.0
	for i in range(main.board.size()):
		main.board[i] = 0
	main.board[0] = 1   # row 0, left edge: X
	main.board[4] = 2   # row 1, left edge: O
	main._refresh_cells()
	main._on_shift("left")
	_expect_eq(main.board[3], 1, "your piece should wrap to the right edge")
	_expect_eq(main.board.count(2), 0, "the computer's piece should fall off as usual")
	_free_main(root, main)

func test_star_seeker_doubles_the_bonus(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "relic", "id": "star_seeker"})
	_replay_round(main)
	# Round 1 arms the four corners with a ★.
	var arrows: int = main.shifts_left[1]
	main.ai_move_delay = 60.0
	main._on_cell_pressed(0)
	_expect_eq(main.shifts_left[1], arrows + 2, "a ★ should give 2 arrows with Star Seeker")
	_free_main(root, main)

func test_lucky_charm_in_the_result_screen(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "relic", "id": "lucky_charm"})
	main._end_round(RunState.COMPUTER)
	_expect_eq(main.run_mode.run.hearts, RunState.STARTING_HEARTS, "the charm should save the heart")
	_expect_true(main.run_mode.run_result_dialog.dialog_text.contains("Lucky Charm"),
		"the result screen should say the charm saved you")
	_free_main(root, main)

func test_eraser_item(root: Window) -> void:
	var main := _make_item_main(root, "eraser")
	var layout_height: float = main.get_node("VBox").get_combined_minimum_size().y
	main.run_mode.item_bar._on_item_pressed("eraser")
	_expect_eq(main.run_mode.item_bar._targeting_item, "eraser", "the Eraser should wait for a target")
	_expect_true(main.status_label.text.contains("pick one of O's marks"),
		"the status should ask for a target, got: %s" % main.status_label.text)
	var target_cell: Button = main.cells[_o_cell(main)]
	_expect_false(target_cell.disabled, "O's mark should take the click")
	_expect_eq((target_cell.get_theme_stylebox("normal") as StyleBoxFlat).border_color, target_cell.color_o,
		"O's mark should be outlined as a target")
	main._on_cell_pressed(main.board.find(0))   # an empty cell isn't a target
	_expect_eq(main.run_mode.item_bar._targeting_item, "eraser", "clicking a non-target should keep waiting")
	main._on_cell_pressed(_o_cell(main))
	_expect_eq(main.board.count(2), 0, "the computer's mark should be gone")
	_expect_eq(main.current_player, 1, "using an item doesn't end your turn")
	_expect_eq(main.run_mode.run.item_count("eraser"), 0, "the Eraser should be used up")
	_expect_eq(main.run_mode.item_bar.items_row.get_child_count(), 0, "with no items left the bar should be empty")
	_expect_eq(main.get_node("VBox").get_combined_minimum_size().y, layout_height,
		"using up the last item shouldn't change the layout's height (the board would jump)")
	_free_main(root, main)

func test_convert_item(root: Window) -> void:
	var main := _make_item_main(root, "convert")
	var target := _o_cell(main)
	main.run_mode.item_bar._on_item_pressed("convert")
	main._on_cell_pressed(target)
	_expect_eq(main.board[target], 1, "the computer's mark should become yours")
	_expect_eq(main.current_player, 1, "using an item doesn't end your turn")
	_free_main(root, main)

func test_double_move_item(root: Window) -> void:
	var main := _make_item_main(root, "double_move")
	main.ai_move_delay = 0.0
	main.run_mode.item_bar._on_item_pressed("double_move")
	var o_marks: int = main.board.count(2)
	main._on_cell_pressed(main.board.find(0))
	_expect_eq(main.current_player, 1, "Double Move should leave you on turn after one mark")
	_expect_eq(main.board.count(2), o_marks, "the computer shouldn't have replied yet")
	main._on_cell_pressed(main.board.find(0))
	_expect_true(main.board.count(2) > o_marks or main.game_over,
		"after the second mark the turn should pass")
	_free_main(root, main)

func test_rotate_item(root: Window) -> void:
	var main := _make_item_main(root, "rotate")
	var before: Array = main.board.duplicate()
	main.run_mode.item_bar._on_item_pressed("rotate")
	_expect_eq(str(main.board), str(GameLogic.rotate_board(before, main.grid_cols)),
		"the board should turn a quarter clockwise")
	_expect_eq(main.current_player, 1, "using an item doesn't end your turn")
	_free_main(root, main)

# Pin bolts one of your marks on plain ground: an arrow press leaves it
# where it is, and the bolt is gone again next round.
func test_pin_item(root: Window) -> void:
	var main := _make_item_main(root, "pin")
	var x: int = main.board.find(1)
	var o := _o_cell(main)
	main.run_mode.item_bar._on_item_pressed("pin")
	_expect_true(main.status_label.text.contains("pick one of your marks"),
		"Pin should ask for one of your marks, got: %s" % main.status_label.text)
	var mine: Button = main.cells[x]
	_expect_false(mine.disabled, "your mark should take the click")
	_expect_eq((mine.get_theme_stylebox("normal") as StyleBoxFlat).border_color, mine.color_x,
		"your mark should be outlined in your color")
	_expect_true(main.cells[o].disabled, "O's mark isn't a target for Pin")
	main._on_cell_pressed(o)
	_expect_eq(main.run_mode.item_bar._targeting_item, "pin", "clicking O's mark should keep Pin waiting")
	main._on_cell_pressed(x)
	_expect_eq(GameLogic.tile_at(main.tiles, x), GameLogic.TILE_BOLT, "your mark should sit on a bolt")
	_expect_eq(main.cells[x].tile, GameLogic.TILE_BOLT, "and the cell should show it")
	_expect_eq(main.board[x], 1, "the mark itself stays")
	_expect_eq(main.run_mode.run.item_count("pin"), 0, "Pin should be used up")
	_expect_eq(main.current_player, 1, "using an item doesn't end your turn")
	_expect_true(main.board_fx.queued_kinds().has("pin"), "the bolt should be shown going down")
	# Shift away from the mark's side: everything else moves, it doesn't.
	var direction := "right" if x % main.grid_cols == 0 else "left"
	main.shifts_left[1] = 3
	main._on_shift(direction)
	_expect_eq(main.board[x], 1, "an arrow press shouldn't move a pinned mark")
	_replay_round(main)
	_expect_false(main.tiles.has(GameLogic.TILE_BOLT), "the bolt should be gone next round")
	_free_main(root, main)
	# Marks on terrain can't be pinned (the tile is already doing something).
	main = _make_item_main(root, "pin")
	x = main.board.find(1)
	_lay_terrain(main, {x: GameLogic.TILE_GOLD})
	_expect_false(main.run_mode.item_bar._item_usable("pin"), "a mark on gold can't be pinned")
	_free_main(root, main)

# Swap: one of your marks, then one of O's, and they trade places. Picking
# your mark again takes the pick back; cancelling keeps the item.
func test_swap_item(root: Window) -> void:
	var main := _make_item_main(root, "swap")
	var x: int = main.board.find(1)
	var o := _o_cell(main)
	main.run_mode.item_bar._on_item_pressed("swap")
	_expect_true(main.status_label.text.contains("pick one of your marks to trade"),
		"Swap should ask for your mark first, got: %s" % main.status_label.text)
	main._on_cell_pressed(o)
	_expect_eq(main.run_mode.item_bar._swap_from, -1, "O's mark can't be the first pick")
	main._on_cell_pressed(x)
	_expect_eq(main.run_mode.item_bar._swap_from, x, "your mark should be picked")
	_expect_true(main.status_label.text.contains("pick one of O's marks to trade with"),
		"then Swap should ask for O's mark, got: %s" % main.status_label.text)
	_expect_eq(main.run_mode.run.item_count("swap"), 1, "Swap isn't spent until it's done")
	_expect_false(main.cells[o].disabled, "O's mark should take the click now")
	main._on_cell_pressed(x)
	_expect_eq(main.run_mode.item_bar._swap_from, -1, "clicking your pick again should take it back")
	main._on_cell_pressed(x)
	main.run_mode.item_bar._on_item_pressed("swap")
	_expect_eq(main.run_mode.item_bar._targeting_item, "", "pressing Swap again should cancel it")
	_expect_eq(main.run_mode.item_bar._swap_from, -1, "and drop the pick")
	_expect_eq(main.board[x], 1, "a cancelled Swap moves nothing")
	_expect_eq(main.run_mode.run.item_count("swap"), 1, "and keeps the item")
	main.run_mode.item_bar._on_item_pressed("swap")
	main._on_cell_pressed(x)
	main._on_cell_pressed(o)
	_expect_eq(main.board[x], 2, "O's mark should now be where yours was")
	_expect_eq(main.board[o], 1, "and yours where O's was")
	_expect_eq(main.run_mode.run.item_count("swap"), 0, "Swap should be used up")
	_expect_eq(main.current_player, 1, "using an item doesn't end your turn")
	_expect_true(main.board_fx.queued_kinds().has("swap"), "the trade should be shown")
	_finish_animations(main)
	_expect_eq(main.board[o], 1, "and stay that way")
	_free_main(root, main)

# Nudge: pick a cell, and the next arrow slides only its row or column. It
# works with no arrows left and doesn't spend one; the preview shows just
# that line moving.
func test_nudge_item(root: Window) -> void:
	var main := _make_item_main(root, "nudge")
	main.board = [1, 0, 0,
				  2, 1, 0,
				  0, 2, 0]
	main._refresh_cells()
	main.shifts_left[1] = 0
	main._update_shift_ui()
	_expect_true(main.shift_right_button.disabled, "(no arrows left, so the arrows start off)")
	main.run_mode.item_bar._on_item_pressed("nudge")
	_expect_true(main.status_label.text.contains("pick a cell"),
		"Nudge should ask for a cell, got: %s" % main.status_label.text)
	_expect_true(main.shift_right_button.disabled, "the arrows wait for the cell")
	_expect_false(main.cells[5].disabled, "an empty cell can be picked")
	main._on_cell_pressed(4)
	_expect_eq(main.run_mode.nudge_cell(), 4, "the middle cell should be picked")
	_expect_true(main.status_label.text.contains("now press an arrow"),
		"then Nudge should ask for an arrow, got: %s" % main.status_label.text)
	_expect_false(main.shift_right_button.disabled, "the arrows should work with none left")
	var lit: Button = main.cells[3]
	_expect_eq((lit.get_theme_stylebox("normal") as StyleBoxFlat).border_color, lit.color_x,
		"the picked cell's row should be lit")
	_expect_false((main.cells[0].get_theme_stylebox("normal") as StyleBoxFlat).border_color == lit.color_x,
		"a cell off its row and column shouldn't be")
	main._on_arrow_hovered("right")
	_expect_eq(str(main.board_fx.preview_board()), str([1, 0, 0, 0, 2, 1, 0, 2, 0]),
		"the preview should slide only the middle row")
	for trip in main.board_fx._preview.get("trips", []):
		if String(trip["fate"]) != BoardMotion.FATE_STAY:
			_expect_eq(int(trip["from"]) / 3, 1, "the preview should draw trails only for the middle row")
	main._on_arrow_unhovered("right")
	main._on_shift("right")
	_expect_eq(str(main.board), str([1, 0, 0, 0, 2, 1, 0, 2, 0]), "only the middle row should slide")
	_expect_eq(main.run_mode.run.item_count("nudge"), 0, "Nudge should be used up")
	_expect_eq(main.shifts_left[1], 0, "and no arrow spent")
	_expect_eq(main.current_player, 1, "using an item doesn't end your turn")
	_expect_true(main.shift_right_button.disabled, "with the Nudge gone the arrows are off again")
	_expect_true(main.board_fx.queued_kinds().has("shift"), "the slide should be shown")
	_free_main(root, main)
	# Cancelling keeps the item and turns the arrows back off.
	main = _make_item_main(root, "nudge")
	main.shifts_left[1] = 0
	main._update_shift_ui()
	main.run_mode.item_bar._on_item_pressed("nudge")
	main._on_cell_pressed(4)
	main.run_mode.item_bar._on_item_pressed("nudge")
	_expect_eq(main.run_mode.nudge_cell(), -1, "pressing Nudge again should cancel it")
	_expect_true(main.shift_right_button.disabled, "and switch the arrows back off")
	_expect_eq(main.run_mode.run.item_count("nudge"), 1, "and keep the item")
	_free_main(root, main)

# Anchor bolts your first mark on plain ground each round, and only that one.
func test_anchor_relic(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "relic", "id": "anchor"})
	main.ai_move_delay = 60.0
	_lay_terrain(main, {4: GameLogic.TILE_GOLD})
	main._on_cell_pressed(4)
	_expect_eq(GameLogic.tile_at(main.tiles, 4), GameLogic.TILE_GOLD, "a mark on gold isn't bolted")
	main.current_player = 1
	main._on_cell_pressed(1)
	_expect_eq(GameLogic.tile_at(main.tiles, 1), GameLogic.TILE_BOLT, "the first mark on plain ground is")
	main.current_player = 1
	main._on_cell_pressed(3)
	_expect_eq(GameLogic.tile_at(main.tiles, 3), "", "but only the first")
	_expect_false(main.game_over, "(no line yet, so the round is still on)")
	_replay_round(main)
	main.ai_move_delay = 60.0
	main.current_player = 1
	main._on_cell_pressed(4)
	_expect_eq(GameLogic.tile_at(main.tiles, 4), GameLogic.TILE_BOLT, "a new round anchors again")
	_free_main(root, main)
	# Without the relic nothing is bolted.
	main = _make_run_main(root, 1)
	main.ai_move_delay = 60.0
	main._on_cell_pressed(4)
	_expect_false(main.tiles.has(GameLogic.TILE_BOLT), "no Anchor, no bolt")
	_free_main(root, main)

func test_items_wait_for_your_turn(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "item", "id": "rotate"})
	main.ai_move_delay = 60.0
	main._on_cell_pressed(4)
	_expect_eq(main.current_player, 2, "it should be the computer's turn")
	var button: Button = main.run_mode.item_bar.items_row.get_child(0)
	_expect_true(button.disabled, "items should be disabled on the computer's turn")
	main.run_mode.item_bar._on_item_pressed("rotate")
	_expect_eq(main.run_mode.run.item_count("rotate"), 1, "pressing an item on the computer's turn does nothing")
	_free_main(root, main)

# The run bar, build readout and item bar all show during a run; with a full
# build the layout still has to fit.
func test_layout_fits_with_a_full_build(root: Window) -> void:
	var main := _make_run_main(root, 1)
	for kind in RunState.SHAPE_REWARDS:
		main.run_mode.run.apply_reward({"type": "shape", "kind": kind})
	for id in RunState.RELICS:
		main.run_mode.run.apply_reward({"type": "relic", "id": id})
	for id in RunState.ITEMS:
		main.run_mode.run.apply_reward({"type": "item", "id": id})
	main.run_mode.update_run_ui()
	_expect_true(main.run_mode.item_bar.items_row.visible, "the item bar should show when you hold items")
	main.layout.fit()  # the game does this a frame later
	var needed: Vector2 = main.get_node("VBox").get_combined_minimum_size()
	var design := _design_viewport()
	_expect_true(needed.y + 16.0 <= design.y,
		"with a full build the layout needs %dpx but the design viewport is %d" % [int(needed.y), int(design.y)])
	_expect_true(needed.x + 16.0 <= design.x,
		"with a full build the layout needs %dpx of width but the design viewport is %d" % [int(needed.x), int(design.x)])
	_free_main(root, main)

# Lose the current round on purpose and replay it, so round-start relics
# just added to the build take effect.
func _replay_round(main: Node) -> void:
	main._end_round(RunState.COMPUTER)
	main.run_mode._on_run_result_closed()
	main.run_mode.run.hearts = main.run_mode.run.max_hearts

# ---------------------------------------------------------------------------
# Rivals, boss rules, curses
# ---------------------------------------------------------------------------
# Each test forces a twist onto round 1 (a plain 3x3) and replays it, so the
# twist is the only thing going on.

func _with_twist(root: Window, rival: String, rule: String = "") -> Node:
	var main := _make_run_main(root, 1)
	if rival != "":
		main.run_mode.run.rivals[0] = rival
	if rule != "":
		main.run_mode.run.boss_rules[0] = rule
	_replay_round(main)
	return main

func test_mirror_rival(root: Window) -> void:
	var main := _with_twist(root, "mirror")
	main._on_cell_pressed(1)
	_expect_eq(main.board[7], 2, "the Mirror should answer 1 with the opposite cell, 7")
	# The center mirrors to itself, which is taken, so it thinks for itself.
	main._on_cell_pressed(4)
	_expect_eq(main.board.count(2), 2, "the Mirror should still answer when its cell is taken")
	_expect_true(_rule_names(main).has("The Mirror"), "the run bar should name the rival")
	_free_main(root, main)
	# But it won't copy you into losing: X at 0 and 1 threatens 2, and the
	# mirror of 1 (cell 7) wouldn't stop it, so it blocks instead.
	var wary := _with_twist(root, "mirror")
	wary.ai_move_delay = 60.0
	wary.board[0] = 1
	wary.board[8] = 2
	wary._refresh_cells()
	wary.shifts_left = {1: 0, 2: 0}
	wary._on_cell_pressed(1)
	wary.ai_move_delay = 0.0
	wary._maybe_schedule_ai()
	_expect_eq(wary.board[2], 2, "the Mirror should block a real threat rather than copy")
	_free_main(root, wary)

func test_hoarder_rival(root: Window) -> void:
	var main := _with_twist(root, "hoarder")
	_expect_eq(main.board.count(2), RunState.HOARDER_MARKS, "the Hoarder starts with marks down")
	_expect_eq(main.board.count(1), 0, "and you start with none")
	_expect_eq(main.current_player, 1, "you still move first")
	_free_main(root, main)

func test_thief_rival(root: Window) -> void:
	var main := _with_twist(root, "thief")
	_expect_eq(main.run_mode.steals_left, 1, "the Thief gets one steal a round")
	_expect_true(main.run_mode.run_rule_label.text.contains("steal ready"), "the run bar should show the steal is ready")
	main.ai_move_delay = 60.0
	main._on_cell_pressed(0)
	main.run_mode.ai_steal(0)
	_expect_eq(main.board[0], 2, "a steal should turn your mark into the Thief's")
	_expect_eq(main.run_mode.steals_left, 0, "and use up the steal")
	_expect_eq(main.current_player, 1, "a steal is the Thief's whole turn")
	_expect_true(main.status_label.text.contains("stole"), "the status should say so: %s" % main.status_label.text)
	_free_main(root, main)

func test_twins_rival(root: Window) -> void:
	var main := _with_twist(root, "twins")
	main._on_cell_pressed(4)
	_expect_eq(main.board.count(2), 1, "an ordinary Twins turn is one mark")
	# Skip ahead so the computer's next turn is the one with the extra mark.
	main.run_mode._twins_turns = RunState.TWINS_EVERY - 1
	main._on_cell_pressed(main.board.find(0))
	_expect_eq(main.board.count(2), 3, "every TWINS_EVERY-th turn the Twins place two")
	_expect_eq(main.current_player, 1, "then it's your turn again")
	_free_main(root, main)

func test_shifter_rival(root: Window) -> void:
	var main := _with_twist(root, "shifter")
	_expect_eq(main.shifts_left[2], RunState.SHIFTER_ARROWS, "the Shifter should carry extra arrows")
	_free_main(root, main)

func test_gravity_boss_rule(root: Window) -> void:
	var main := _with_twist(root, "", "gravity")
	main.ai_move_delay = 60.0
	main._on_cell_pressed(1)
	_expect_eq(main.board[1], 0, "a mark placed at the top shouldn't stay there")
	_expect_eq(main.board[7], 1, "it should fall to the bottom of its column")
	main.ai_move_delay = 0.0
	main.current_player = 2
	main._maybe_schedule_ai()
	for i in range(main.board.size()):
		if int(main.board[i]) == 2:
			_expect_true(i + 3 >= 9 or int(main.board[i + 3]) != 0,
				"the computer's mark at %d should be resting on something" % i)
	_free_main(root, main)

func test_fog_boss_rule(root: Window) -> void:
	var main := _with_twist(root, "", "fog")
	main.ai_move_delay = 60.0
	main.board[8] = 2
	main.board[0] = 1
	main._refresh_cells()
	main._update_status()
	_expect_true(main.cells[8].fogged, "an O mark far from your marks should be fogged")
	_expect_eq(main.cells[8].text, "", "and hidden")
	_expect_false(main.cells[8].disabled, "a fogged cell shouldn't give itself away by being unclickable")
	main._on_cell_pressed(8)
	_expect_true(main.status_label.text.contains("fog"), "clicking it should hint at something hidden")
	main.board[4] = 1
	main._refresh_cells()
	main._update_status()
	_expect_false(main.cells[8].fogged, "a mark next to one of yours should show")
	_expect_eq(main.cells[8].text, "O", "and be drawn")
	main.board[4] = 0
	main._refresh_cells()
	main._update_status()
	main._end_round(RunState.PLAYER)
	_expect_false(main.cells[8].fogged, "the fog should lift when the round ends")
	_free_main(root, main)

func test_quake_boss_rule(root: Window) -> void:
	var main := _with_twist(root, "", "quake")
	_expect_eq(main.run_mode._quake_countdown, RunState.QUAKE_EVERY, "the quake countdown should start full")
	_expect_true(main.run_mode.run_rule_label.text.contains("Quake:"), "the run bar should announce the next quake")
	var dir: String = main.run_mode._quake_dir
	# Stand back so the computer's moves are ours to count: three turns.
	main.ai_move_delay = 60.0
	main._on_cell_pressed(4)        # turn 1 (X)
	main.board[0] = 2
	main._refresh_cells()
	var before: Array = main.board.duplicate()
	main._resolve_board(true)       # turn 2 (stands in for O)
	_expect_eq(str(main.board), str(before), "no quake before the countdown runs out")
	main._on_cell_pressed(main.board.find(0))   # turn 3: the quake goes off
	_expect_eq(main.run_mode._quake_countdown, RunState.QUAKE_EVERY, "the countdown should reset after a quake")
	_expect_true(main.status_label.text.contains("Quake"), "the status should report the quake: %s" % main.status_label.text)
	_expect_true(dir in GameLogic.SHIFT_DIRECTIONS, "the quake direction should be a real direction")
	_free_main(root, main)

func test_copycat_rival(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.rivals[0] = "copycat"
	main.run_mode.run.apply_reward({"type": "shape", "kind": "l_shape"})
	_replay_round(main)
	var copied := false
	for pattern in main.win_patterns:
		if GameLogic.pattern_player(pattern) == 2 and String(pattern["kind"]) == "l_shape":
			copied = true
			break
	_expect_true(copied, "the Copycat should score your newest shape, the L")
	_expect_true(_shape_names(main.run_mode.readout.cpu_shapes).has("L shape"), "and the run bar should say so")
	_free_main(root, main)

func test_free_play_lists_its_shapes(root: Window) -> void:
	var main := _make_main(root)
	var run_mode: Node = main.run_mode
	_expect_true(run_mode.readout.shapes_panel.visible, "free play should list its win conditions")
	_expect_false(run_mode.readout.cpu_shapes.get_parent().visible, "once, since both sides share them")
	_expect_eq(run_mode.readout.you_shapes.get_child(0).get_child(1).text, "3 in a row", "by name when the first one wins")
	_pick_preset(main, "Cornered")
	_expect_eq(_shape_names(run_mode.readout.you_shapes), ["3 in a row"], "changing the dialog doesn't change the game being played")
	main._on_restart_pressed()
	_expect_eq(run_mode.readout.you_shapes.get_children().map(func(entry): return entry.tooltip_text),
		["4 in a row +4", "Four corners +4", "L shape +2"], "a new game should list its own")
	_expect_eq(run_mode.readout.you_shapes.get_child(1).get_child(1).text, "+4", "with what each pays when it's played for points")
	run_mode.readout._show_rules()
	_expect_true(run_mode.readout.rules_dialog.visible, "pressing the panel explains the game")
	_expect_true(_rules_text(main).contains("First to 6 points") and _rules_text(main).contains("Four corners +4")
		and _rules_text(main).contains(GameLogic.TILE_TEXT["bolt"]), "in words: %s" % _rules_text(main))
	run_mode.readout.rules_dialog.hide()
	# A guest sees the host's shapes.
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	guest.online._on_mp_message(_by_wire(main.online._snapshot()), true)
	_expect_eq(_shape_names(guest.run_mode.readout.you_shapes), _shape_names(run_mode.readout.you_shapes), "an online guest gets the host's list")
	_disconnect(guest)
	_free_main(root, guest)
	_free_main(root, main)

func test_shapes_share_a_line(root: Window) -> void:
	var main := _make_run_main(root, 1)
	var run_mode: Node = main.run_mode
	var sides: BoxContainer = run_mode.readout.you_shapes.get_parent().get_parent()
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		var room: float = (ScreenLayout.COMPACT_SIZE.x - 16.0) if main.layout.compact else float(ScreenLayout.SIDE_WIDTH)
		run_mode.run.round_index = 4
		run_mode.run.boss = 0
		for mine in [["line"], ["line", "square"], ["line", "square", "l_shape", "ring", "corners", "x_cross", "diamond", "t_shape"]]:
			run_mode.run.shapes = {}
			for kind in mine:
				run_mode.run.shapes[kind] = 0
			run_mode._start_run_round(false)
			# The boss scores 6. A wide screen has the height for a line each.
			_expect_eq(sides.vertical, mine.size() > (2 if main.layout.compact else 1), "%d and 6 shapes at %s" % [mine.size(), size])
			_expect_true(run_mode.readout.shapes_panel.get_combined_minimum_size().x <= room, "%d and 6 shapes should fit %d" % [mine.size(), room])
			for flow in [run_mode.readout.you_shapes, run_mode.readout.cpu_shapes]:
				var line := -flow.get_theme_constant("h_separation") as float
				for entry in flow.get_children():
					line += entry.get_combined_minimum_size().x + flow.get_theme_constant("h_separation")
				_expect_true(flow.custom_minimum_size.x >= line, "neither should wrap")
		main.size_button.button_pressed = true
		_expect_true(run_mode.readout.shapes_panel.visible, "they stay with the bigger board")
		main.size_button.button_pressed = false
	run_mode.end_run()
	main.size_button.button_pressed = true
	_expect_true(run_mode.readout.shapes_panel.visible, "in free play too")
	_pick_preset(main, "Shape Hunt")
	main._on_restart_pressed()
	for on in [false, true, false]:
		main.size_button.button_pressed = on
		var line := 0.0
		for entry in run_mode.readout.you_shapes.get_children():
			line += entry.get_combined_minimum_size().x + run_mode.readout.you_shapes.get_theme_constant("h_separation")
		_expect_true(run_mode.readout.you_shapes.custom_minimum_size.x >= line - run_mode.readout.you_shapes.get_theme_constant("h_separation"),
			"and they stay on one line as the board changes size")
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_shapes_are_centered(root: Window) -> void:
	var main := _make_main(root)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		for in_run in [false, true]:
			if in_run:
				main.run_mode.start_run(1)
			else:
				main.run_mode.end_run()
			main.run_mode.update_run_ui()
			var you: Control = main.run_mode.readout.you_shapes
			var row: HBoxContainer = you.get_parent()
			_expect_eq(row.alignment, BoxContainer.ALIGNMENT_CENTER, "the row should be centered")
			var wide := 0.0
			for entry in you.get_children():
				wide += entry.get_combined_minimum_size().x
			_expect_true(you.custom_minimum_size.x >= wide, "with its shapes on one line")
			_expect_true(row.get_combined_minimum_size().x < size.x / 2.0, "and only as wide as they need")
			if in_run:
				_expect_false(row.get_parent().vertical, "the two sides share a line")
	# Turning a phone redoes free play's panel for the new layout.
	main.run_mode.end_run()
	root.size = ScreenLayout.COMPACT_SIZE
	main.layout.update()
	var icon: Control = main.run_mode.readout.you_shapes.get_child(0).get_child(0)
	_expect_eq(icon.custom_minimum_size.x, 26.0, "a phone's diagrams")
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	icon = main.run_mode.readout.you_shapes.get_child(0).get_child(0)
	_expect_eq(icon.custom_minimum_size.x, 30.0, "and a wide screen's")
	_free_main(root, main)

# Every shape at once, on the smallest screens the layouts are made for.
func test_free_play_shapes_fit(root: Window) -> void:
	var main := _make_main(root)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		for board in [[3, 3, 3], [8, 8, 4]]:
			_select_mnk(main, board[0], board[1], board[2])
			for kind in main.new_game.pattern_controls:
				main.new_game.pattern_controls[kind]["check"].button_pressed = true
			for mode in [main.WinMode.FIRST, main.WinMode.POINTS]:
				main.new_game.win_mode_option.select(main.new_game.win_mode_option.get_item_index(mode))
				main._on_restart_pressed()
				main.layout.fit()
				# Until the next frame the status has no width and wraps at every letter.
				main.status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
				var needed: Vector2 = main.get_node("VBox").get_combined_minimum_size()
				_expect_true(needed.y <= size.y and needed.x <= size.x,
					"%s with every shape needs %s but the screen is %s" % [str(board), str(needed), str(size)])
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_extra_shapes_are_announced(root: Window) -> void:
	var main := _make_main(root)
	main.run_mode.run_result_delay = 0.0
	main.run_mode.start_run(1)
	_expect_true(main.run_mode.readout.threat_dialog.visible, "round 1 should announce the computer's corners")
	_expect_true(main.run_mode.readout.shapes_panel.visible, "and what each side scores stays on screen")
	_expect_eq(_shape_names(main.run_mode.readout.you_shapes), ["In a row"], "you start with lines")
	_expect_eq(_shape_names(main.run_mode.readout.cpu_shapes), ["In a row", "Four corners"], "the computer has corners too")
	main._end_round(RunState.COMPUTER)
	main.run_mode._on_run_result_closed()
	_expect_false(main.run_mode.readout.threat_dialog.visible, "a replay isn't announced again")
	_expect_true(main.run_mode.readout.shapes_panel.visible, "but the panel stays")
	main.run_mode.end_run()
	_expect_false(main.run_mode.readout.cpu_shapes.get_parent().visible, "the computer's own shapes go with the run")
	_expect_eq(_shape_names(main.run_mode.readout.you_shapes), ["3 in a row"], "and free play's come back")
	_free_main(root, main)

# The shapes in one row of the run's win-condition panel.
func _shape_names(row: Node) -> Array:
	return row.get_children().map(func(entry): return entry.tooltip_text.get_slice(":", 0))

# The names on the run bar's chips.
func _rule_names(main: Node) -> Array:
	return main.run_mode.readout.run_chips.get_children().map(func(chip): return chip.text)

func _rules_text(main: Node) -> String:
	return "\n".join(main.run_mode.readout.rules_box.find_children("*", "Label", true, false).map(func(label): return label.text))

# A round with a rival but no extra shapes is still announced, by name.
func test_rivals_are_announced(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.rivals[1] = "mirror"
	main.run_mode.run.round_index = 1
	main.run_mode._start_run_round()
	_expect_true(main.run_mode.readout.threat_dialog.visible, "a rival should be announced")
	_expect_true(main.run_mode.readout.threat_dialog_rule.text.contains("The Mirror"), "by name")
	_expect_false(main.run_mode.readout.threat_dialog_shapes.visible, "with no shapes to warn about")
	_free_main(root, main)

func test_everything_has_a_picture() -> void:
	var ids: Array = ["heart"]
	for table in [RunState.RELICS, RunState.ITEMS, RunState.CURSES, RunState.CHARACTERS, RunState.RIVALS, RunState.BOSS_RULES]:
		ids.append_array(table.keys())
	ids.append(RunState.ROUNDS[-1]["icon"])
	for spec in RunState.OTHER_BOSSES:
		ids.append(spec["icon"])
	for id in ids:
		_expect_true(RunIcon.has(id) and RunIcon.texture_of(id) != null, "%s should have a picture" % id)
		if RunIcon.has(id):
			var drawing := RunIcon.svg_of(id)
			_expect_false(drawing.contains("{") or drawing.contains("SHOULDERS"), "%s's colors should all be filled in" % id)
	for id in RunIcon.ART:
		_expect_true(ids.has(id), "the picture %s isn't of anything" % id)

func _pictures(node: Node) -> Array:
	return node.find_children("*", "TextureRect", true, false).filter(func(icon): return icon is RunIcon).map(
		func(icon): return RunIcon.ART.keys().filter(func(id): return RunIcon.texture_of(id) == icon.texture)[0])

func test_pictures_show(root: Window) -> void:
	var main := _with_twist(root, "", "quake")
	var run_mode: Node = main.run_mode
	run_mode.run.apply_reward({"type": "relic", "id": "quiver"})
	run_mode.run.round_index = RunState.ROUNDS.size() - 1
	run_mode.run.boss_rules[RunState.ROUNDS.size() - 1] = "quake"
	run_mode.run.boss = 1
	run_mode._start_run_round()
	_expect_eq(run_mode.readout.run_chips.get_children().slice(0, 2).map(func(chip): return chip.icon), [RunIcon.texture_of("quake"), RunIcon.texture_of("quiver")], "each chip has its picture")
	_expect_eq(run_mode.run_portrait.texture, RunIcon.texture_of(run_mode.run.boss_icon()), "the run bar shows the boss")
	run_mode.readout._show_threats()
	_expect_eq(_pictures(run_mode.readout.threat_portraits), [run_mode.run.boss_icon(), "quake"], "so does the announcement, with its rule")
	run_mode.readout.threat_dialog.hide()
	run_mode.readout._show_rules()
	_expect_eq(_pictures(run_mode.readout.rules_box), ["quake", "quiver"], "and Rules has one for each rule")
	run_mode.readout.rules_dialog.hide()
	run_mode.between._show_map(false)
	_expect_eq(run_mode.between.map_road.stops[-1][0].portrait, run_mode.run.boss_icon(), "the map ends at the boss's face")
	_expect_eq(run_mode.between.map_road.stops[2].map(func(stop): return stop.portrait), run_mode.run.map[2]["rivals"], "and each lane shows its rival's")
	run_mode.between._on_map_closed()
	var bargain := {"type": "bargain", "rewards": [{"type": "shape", "kind": "ring"}, {"type": "relic", "id": "anchor"}], "curse": "brittle"}
	for reward in [{"type": "relic", "id": "phoenix"}, {"type": "item", "id": "swap"}, {"type": "heart"}, bargain]:
		var card: Control = run_mode.between._make_reward_card(0, reward, RunState.ROUNDS[1])
		_expect_eq(_pictures(card), ["anchor", "brittle"] if reward == bargain else [reward.get("id", "heart")], "the card shows what it is")
		card.free()
	_free_main(root, main)

func test_pictures_fit_a_phone(root: Window) -> void:
	var before := root.size
	var main := _with_twist(root, "", "quake")
	root.size = ScreenLayout.COMPACT_SIZE
	main.layout.update()
	var run_mode: Node = main.run_mode
	var run: RunState = run_mode.run
	run.relics = ["quiver", "second_wind", "phoenix"]
	run.curses = ["brittle"]
	var fits := func(dialog: Window) -> void:
		var needed: Vector2 = dialog.get_contents_minimum_size()
		_expect_true(needed.x <= ScreenLayout.COMPACT_SIZE.x and needed.y <= ScreenLayout.COMPACT_SIZE.y,
			"%s needs %s on a phone" % [dialog.name, needed])
		dialog.hide()
	run_mode.readout._show_rules()
	fits.call(run_mode.readout.rules_dialog)
	run.layer = 1
	run.hearts = 1
	run._stock_shop()
	run_mode.between._open_shop()
	fits.call(run_mode.between.node_dialog)
	run.offers = [{"type": "relic", "id": "anchor"}, {"type": "item", "id": "pin"},
		{"type": "bargain", "rewards": [{"type": "shape", "kind": "ring"}, {"type": "relic", "id": "compass"}], "curse": "crooked"}]
	run.last_round_index = 0
	run_mode.between._show_rewards()
	fits.call(run_mode.between.reward_dialog)
	run_mode.between._node_open = false
	run_mode.between._reward_open = false
	_free_main(root, main)
	root.size = before

func test_compass_and_second_wind(root: Window) -> void:
	var main := _with_twist(root, "", "sudden_death")
	var run_mode: Node = main.run_mode
	main.ai_move_delay = 60.0
	run_mode.run.relics = ["compass", "second_wind"]
	main.shifts_left[1] = 3
	main._on_shift("up")
	_expect_eq(main.current_player, 1, "the Compass keeps you on turn for one press")
	main._on_shift("up")
	_expect_eq(main.current_player, 2, "but only one a round")
	run_mode.reset_round_state()
	_expect_false(run_mode._compass_used, "it's back the next round")
	# The computer scores.
	main.round_points[2] = 2
	run_mode.after_scoring(2, {1: 0, 2: 0}, false)
	main.current_player = 1
	run_mode.on_turn_passed()
	_expect_eq(run_mode._extra_placements, 1, "then you get two marks")
	run_mode.after_scoring(2, {1: 0, 2: 0}, false)
	run_mode.on_turn_passed()
	_expect_eq(run_mode._extra_placements, 0, "once a round")
	_free_main(root, main)

func test_arsonist_and_mason(root: Window) -> void:
	var main := _with_twist(root, "arsonist", "")
	var run_mode: Node = main.run_mode
	_expect_true(run_mode.run_rule_label.text.contains("%d turns" % RunState.ARSON_EVERY), "the next fire is counted down: %s" % run_mode.run_rule_label.text)
	main.tiles = []
	var spot: int = main.board.size() - 1
	main.board[spot] = 1
	main.board[0] = 2
	for n in range(RunState.ARSON_EVERY):
		run_mode.on_turn_passed()
	_expect_eq(main.tiles[spot], "fire", "your mark's square is lit")
	_expect_eq(main.tiles.count("fire"), 1, "and nothing else")
	_expect_eq(main.fires[spot], [GameLogic.FIRE_TURNS, 1], "with its turns to get away")
	_free_main(root, main)

	main = _with_twist(root, "mason", "")
	run_mode = main.run_mode
	var walls: int = main.tiles.count("wall")
	main.round_points[1] = 2
	run_mode.after_scoring(1, {1: 0, 2: 0}, false)
	_expect_true(run_mode.on_turn_passed(), "you scored, so the Mason builds")
	_expect_eq(main.tiles.count("wall"), walls + 1, "one wall")
	_expect_false(run_mode.on_turn_passed(), "just the one")
	_free_main(root, main)

func test_double_time(root: Window) -> void:
	var main := _with_twist(root, "", "double_time")
	var run_mode: Node = main.run_mode
	_expect_eq(run_mode._extra_placements, 0, "your opening turn is a single")
	main.current_player = 2
	run_mode.on_turn_passed()
	_expect_eq([run_mode._ai_extra, run_mode._extra_placements], [1, 0], "then the computer has two")
	main.current_player = 1
	run_mode.on_turn_passed()
	_expect_eq([run_mode._ai_extra, run_mode._extra_placements], [0, 1], "and so do you")
	_free_main(root, main)

func test_every_rule_can_be_looked_up(root: Window) -> void:
	var main := _with_twist(root, "", "quake")
	var run_mode: Node = main.run_mode
	run_mode.run.apply_reward({"type": "relic", "id": "quiver"})
	run_mode.run.curses.append("crooked")
	_lay_terrain(main, {0: "ice"})
	run_mode.update_run_ui()
	_expect_eq(_rule_names(main), ["Quake", "Quiver", "Crooked Lines", "Ice"], "one chip per rule")
	run_mode.readout.run_chips.get_child(2).pressed.emit()
	_expect_eq(_rules_text(main), RunState.CURSES["crooked"]["text"], "a chip explains its rule")
	run_mode.readout._show_rules()
	for text in ["You score", "The computer scores", RunState.BOSS_RULES["quake"]["text"],
			RunState.RELICS["quiver"]["text"], RunState.CURSES["crooked"]["text"], GameLogic.TILE_TEXT["ice"]]:
		_expect_true(_rules_text(main).contains(text), "Rules should say: %s" % text)
	_free_main(root, main)

func test_run_info_can_be_hidden(root: Window) -> void:
	var main := _with_twist(root, "", "quake")
	var run_mode: Node = main.run_mode
	_expect_true(run_mode.readout.run_build.visible and run_mode.readout.shapes_panel.visible, "the info shows to start with")
	run_mode.readout.info_button.pressed.emit()
	run_mode.update_run_ui()
	_expect_false(run_mode.readout.run_build.visible or run_mode.readout.shapes_panel.visible, "Hide info should clear it away")
	_expect_true(run_mode.run_rule_label.visible, "but the quake countdown stays")
	_expect_eq(Profile.open(run_mode.profile.path).run_info, "hide", "and the choice is remembered")
	run_mode.readout.info_button.pressed.emit()
	_expect_true(run_mode.readout.run_build.visible and run_mode.readout.shapes_panel.visible, "Show info brings it back")
	run_mode.profile.run_info = ""
	run_mode.profile.save()
	_free_main(root, main)

# Close the game and open it again, leaving what's saved.
func _reopen(root: Window, main: Node) -> Node:
	_free_main(root, main)
	var again: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(again)
	again.ai_move_delay = 0.0
	return again

# Every boss rule and rival, part way through a round: the round picked up again
# has to be the same one, and go on exactly as it would have.
func test_a_round_survives_closing_the_game(root: Window) -> void:
	for twist in [["", "quake"], ["", "closing"], ["", "wildfire"], ["", "fog"], ["twins", ""], ["thief", ""], ["hoarder", ""]]:
		var main := _with_twist(root, twist[0], twist[1])
		main.run_mode.run.apply_reward({"type": "relic", "id": "anchor"})
		main.run_mode.run.apply_reward({"type": "item", "id": "eraser"})
		for i in range(2):
			if not main.game_over:
				main._on_cell_pressed(_quiet_cell(main))
		if main.game_over:
			failures.append("%s: the round ended too soon to test" % str(twist))
			_free_main(root, main)
			continue
		var before := _round_state(main)
		# What would come next, played out on a copy of the same save.
		var file: PackedByteArray = FileAccess.get_file_as_bytes(main.run_mode.profile.run_path())
		var cell := _quiet_cell(main)
		main._on_cell_pressed(cell)
		var after := _round_state(main)
		var out := FileAccess.open(main.run_mode.profile.run_path(), FileAccess.WRITE)
		out.store_buffer(file)
		out.close()
		main = _reopen(root, main)
		_expect_eq(main.run_mode.run_button.text, "Continue Run", "a saved run should be on offer")
		main.run_mode.run_button.pressed.emit()
		_expect_eq(_round_state(main), before, "%s: the round should come back as it was" % str(twist))
		main._on_cell_pressed(cell)
		_expect_eq(_round_state(main), after, "%s: and go on as it would have" % str(twist))
		main.run_mode.end_run()
		_free_main(root, main)

# An open cell that completes nothing for you, so the round goes on.
func _quiet_cell(main: Node) -> int:
	var found := -1
	for i in range(main.board.size()):
		if int(main.board[i]) != 0 or not GameLogic.is_open(main.tiles, i):
			continue
		found = i
		var scores := false
		for p in main.win_patterns:
			var cells: Array = p["cells"]
			if cells.has(i) and cells.all(func(c): return int(c) == i or int(main.board[c]) == 1):
				scores = true
		if not scores:
			return i
	return found

func _round_state(main: Node) -> String:
	var run_mode: Node = main.run_mode
	return str([main.board, main.tiles, main.fires, run_mode._wildfire_countdown, main.round_points, main.shifts_left, main.current_player, main.bonus_armed,
		main.claimed_patterns, main.win_patterns.size(), run_mode.rival, run_mode.boss_rule, run_mode._quake_countdown,
		run_mode._quake_dir, run_mode._closing_countdown, run_mode._twins_turns, run_mode._extra_placements,
		run_mode.steals_left, run_mode._anchored, run_mode.run.to_save()])

func test_every_run_screen_can_be_resumed(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main._end_round(RunState.PLAYER)
	var offers := str(main.run_mode.run.offers)
	main = _reopen(root, main)
	_expect_true(main.run_mode.resume_run(), "a run can be left on the reward screen")
	_expect_true(main.run_mode.between._reward_open, "and comes back to it")
	_expect_eq(str(main.run_mode.run.offers), offers, "with the same rewards")
	main.run_mode.between._skip_reward()
	main = _reopen(root, main)
	main.run_mode.resume_run()
	_expect_true(main.run_mode.between._choosing and main.run_mode.between.map_overlay.visible, "the map comes back")
	main.run_mode.run.coins = 50
	_pick(main, "shop")
	main.run_mode.between._on_buy(0)
	var coins: int = main.run_mode.run.coins
	main = _reopen(root, main)
	main.run_mode.resume_run()
	_expect_true(main.run_mode.between._node_open, "the shop comes back")
	_expect_true(main.run_mode.run.coins == coins and main.run_mode.run.shop[0]["sold"], "with what you bought still bought")
	main.run_mode.between._on_node_left()
	_expect_eq(main.run_mode.run.round_number(), 2, "and leads on to the next fight")
	main._end_round(RunState.COMPUTER)
	var hearts: int = main.run_mode.run.hearts
	main = _reopen(root, main)
	main.run_mode.resume_run()
	_expect_eq(main.run_mode.run.hearts, hearts, "a lost round stays lost")
	_expect_eq(main.run_mode.run.attempt, 1, "and is played again")
	main.run_mode.end_run()
	_expect_eq(main.run_mode.run_button.text, "Start Run", "an abandoned run is gone")
	_free_main(root, main)

func test_a_finished_run_is_not_saved(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.hearts = 1
	main._end_round(RunState.COMPUTER)
	_expect_true(main.run_mode.run.is_over(), "the run is lost")
	_expect_false(main.run_mode.profile.has_saved_run(), "and can't be picked up again")
	var junk := FileAccess.open(main.run_mode.profile.run_path(), FileAccess.WRITE)
	junk.store_string("not a saved run at all")
	junk.close()
	_expect_false(main.run_mode.profile.has_saved_run(), "a file that isn't a run is ignored")
	_free_main(root, main)

# The boss has the most extra shapes; the warning and panel have to fit both
# layouts, with the board still easy to tap.
func test_threat_warning_fits_the_boss(root: Window) -> void:
	var before := root.size
	var main := _make_run_main(root, 1)
	main.run_mode.run.boss = 0
	main.run_mode.run.round_index = RunState.ROUNDS.size() - 1
	main.run_mode._start_run_round()
	for kind in ["l_shape", "t_shape", "knight"]:
		main.run_mode.run.apply_reward({"type": "shape", "kind": kind})
	main.run_mode.update_run_ui()
	_expect_eq(main.run_mode.readout.cpu_shapes.get_child_count(), 6, "every boss shape is shown")
	_expect_eq(main.run_mode.readout.you_shapes.get_child_count(), 4, "and every one of yours")
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		main.layout.fit()
		var room := Vector2(ScreenLayout.COMPACT_SIZE) if main.layout.compact else _design_viewport()
		var needed: Vector2 = main.run_mode.readout.threat_dialog.get_contents_minimum_size()
		_expect_true(needed.x <= room.x and needed.y <= room.y, "the warning needs %s of %s" % [needed, room])
		var column: Control = main.get_node("VBox") if main.layout.compact else main.layout._side
		_expect_true(column.get_combined_minimum_size().y + 16.0 <= room.y, "the panel's column should fit")
		_expect_true(main.cells[0].custom_minimum_size.x >= ScreenLayout.MIN_TOUCH_CELL - 2,
			"the boss board's cells are only %d" % int(main.cells[0].custom_minimum_size.x))
	root.size = before
	main.layout.update()
	_free_main(root, main)

func test_banker_rival(root: Window) -> void:
	var main := _with_twist(root, "banker")
	main.ai_move_delay = 60.0
	main.run_mode.run.coins = 10
	# O completes the bottom row as its move.
	main.board[6] = 2; main.board[7] = 2; main.board[8] = 2
	main.board[0] = 1
	main._refresh_cells()
	main.current_player = 2
	main.points_target = 99
	main.run_mode.computer_target = 99
	main._resolve_board(true)
	_expect_eq(main.run_mode.run.coins, 10 - RunState.BANKER_TAKE, "the Banker should take coins when it scores")
	_expect_true(main.status_label.text.contains("Banker"), "and the status should say so: %s" % main.status_label.text)
	main.board[3] = 1; main.board[4] = 1; main.board[5] = 1
	main._refresh_cells()
	main.current_player = 1
	main._resolve_board(true)
	_expect_eq(main.run_mode.run.coins, 10 - RunState.BANKER_TAKE, "your scoring costs nothing")
	_free_main(root, main)

func test_closing_in_boss_rule(root: Window) -> void:
	var main := _with_twist(root, "", "closing")
	_expect_eq(main.run_mode._closing_countdown, RunState.CLOSING_EVERY, "the countdown starts full")
	_expect_true(main.run_mode.run_rule_label.text.contains("Next wall in"),
		"the run bar shows it: %s" % main.run_mode.run_rule_label.text)
	main.ai_move_delay = 60.0
	var lines_before: int = main.win_patterns.size()
	# Count down the turns, standing in for both sides so nothing scores.
	for t in range(RunState.CLOSING_EVERY):
		main._resolve_board(true)
	var walls: int = main.tiles.count(GameLogic.TILE_WALL)
	_expect_eq(walls, 1, "a wall should rise once the countdown runs out")
	var wall_at: int = main.tiles.find(GameLogic.TILE_WALL)
	_expect_true(wall_at != 4, "on the 3x3 the first wall goes on the edge, not the center")
	_expect_true(main.win_patterns.size() < lines_before, "shapes through the wall should be gone")
	for pattern in main.win_patterns:
		_expect_false(GameLogic.pattern_cells(pattern).has(wall_at), "no shape should run through the wall")
	_expect_true(main.cells[wall_at].disabled, "and the wall can't be played")
	_expect_eq(main.run_mode._closing_countdown, RunState.CLOSING_EVERY, "the countdown starts over")
	_free_main(root, main)

func test_wildfire_boss_rule(root: Window) -> void:
	var main := _with_twist(root, "", "wildfire")
	_expect_true(main.run_mode.run_rule_label.text.contains("Next fire in 3"),
		"the run bar counts down: %s" % main.run_mode.run_rule_label.text)
	main.ai_move_delay = 60.0
	# Stand in for both sides, passing.
	for t in range(RunState.WILDFIRE_EVERY):
		main._resolve_board(true)
	var lit: int = main.tiles.find(GameLogic.TILE_FIRE)
	_expect_eq(main.tiles.count(GameLogic.TILE_FIRE), 1, "a square should catch fire")
	_expect_eq(main.cells[lit].tile, GameLogic.TILE_FIRE, "and look it")
	_expect_true(main.board_fx.queued_kinds().has("ignite"), "and be shown lighting")
	_expect_true(main.status_label.text.contains("caught fire"), "and be mentioned: %s" % main.status_label.text)
	_expect_eq(main.run_mode._wildfire_countdown, RunState.WILDFIRE_EVERY, "the countdown starts over")
	_expect_true(_rule_names(main).has("Fire"), "the run bar explains fire tiles")
	# Under a mark, which gets its full time.
	for i in range(main.tiles.size()):
		main.tiles[i] = GameLogic.TILE_GOLD
	main.tiles[0] = ""
	main.board[0] = 1
	main.run_mode._ignite(range(main.board.size()), "A square caught fire")
	_expect_eq(main.fires.get(0), [GameLogic.FIRE_TURNS, 1], "a mark caught in it has 4 turns")
	_expect_eq(main.cells[0].tile_label.text, "4", "and says so")
	# Nothing left to burn.
	main.run_mode._ignite(range(main.board.size()), "A square caught fire")
	_expect_eq(main.tiles.count(GameLogic.TILE_FIRE), 1, "with no plain ground left, nothing catches")
	_free_main(root, main)

func test_sudden_death_boss_rule(root: Window) -> void:
	var main := _with_twist(root, "", "sudden_death")
	_expect_eq(main.win_mode, main.WinMode.FIRST, "Sudden Death is a first-shape-wins round")
	_expect_false(main.points_row.visible, "so there's no points race to show")
	_expect_eq(main.board.count(2), 0, "the computer gets no head start")
	main.ai_move_delay = 60.0
	var free: Array = []
	for row in [[0, 1, 2], [3, 4, 5], [6, 7, 8]]:
		if main.board[row[0]] == 0 and main.board[row[1]] == 0 and main.board[row[2]] == 0:
			free = row
			break
	main.board[free[0]] = 1; main.board[free[1]] = 1
	main._refresh_cells()
	main._on_cell_pressed(free[2])
	_expect_true(main.game_over, "the first completed shape should end the round at once")
	_expect_eq(main.scores[1], 1, "and you've won it")
	_free_main(root, main)

func test_curses_in_play(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.add_curse("crooked")
	main.run_mode.run.add_curse("rival_edge")
	_replay_round(main)
	for pattern in main.win_patterns:
		if GameLogic.pattern_player(pattern) == 1 and GameLogic.is_diagonal_line(pattern, 3):
			failures.append("Crooked Lines should drop your diagonal %s" % str(pattern["id"]))
			break
	var their_diagonals := 0
	for pattern in main.win_patterns:
		if GameLogic.pattern_player(pattern) == 2 and GameLogic.is_diagonal_line(pattern, 3):
			their_diagonals += 1
	_expect_eq(their_diagonals, 2, "the computer's diagonals still count")
	_expect_eq(main.round_points[2], 1, "Rival's Edge should give the computer a point to start")
	_expect_true(_rule_names(main).has("Crooked Lines"), "the run bar should list curses")
	_free_main(root, main)

# A run on round 2 (4x4, 4 in a row, first to 4) on a neutral board: no
# terrain, no rival, nothing pre-placed. Tests about relics and terrain
# shouldn't be thrown by a gold tile, the Hoarder's marks, or the Mirror
# answering their moves.
func _make_round2_main(root: Window) -> Node:
	var main := _make_run_main(root, 1)
	main._end_round(RunState.PLAYER)
	main.run_mode.between._skip_reward()
	_go_to_next_fight(main)
	_neutralize(main)
	return main

func _neutralize(main: Node) -> void:
	main.run_mode.rival = ""
	main.run_mode.boss_rule = ""
	main.run_mode.steals_left = 0
	main.run_mode._ai_extra = 0
	for i in range(main.board.size()):
		main.board[i] = 0
	_clear_terrain(main)
	main._refresh_cells()

func _clear_terrain(main: Node) -> void:
	main.tiles = []
	main._rebuild_patterns()
	main._apply_tile_visuals()

# Lay `kinds` (cell index -> tile) on the current board and refit the shapes.
func _lay_terrain(main: Node, kinds: Dictionary) -> void:
	var tiles: Array = []
	tiles.resize(main.board.size())
	tiles.fill("")
	for i in kinds:
		tiles[int(i)] = kinds[i]
	main.tiles = tiles
	main._rebuild_patterns()
	main._apply_tile_visuals()

# A run moved on to the round whose name contains `name_part`, by winning
# (and skipping the rewards for) the rounds before it.
func _make_run_main_at(root: Window, seed_value: int, name_part: String) -> Node:
	var main := _make_run_main(root, seed_value)
	for i in range(RunState.ROUNDS.size()):
		if String(main.run_mode.run.current_round()["name"]).contains(name_part):
			break
		main._end_round(RunState.PLAYER)
		main.run_mode.between._skip_reward()
		_go_to_next_fight(main)
	return main

# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------

func test_free_play_has_no_terrain(root: Window) -> void:
	var main := _make_main(root)
	_expect_eq(main.tiles.size(), 0, "free play should have a plain board")
	_expect_false(main.run_mode.readout.run_build.visible, "no terrain legend outside a run")
	_free_main(root, main)

func _pick_preset(main: Node, preset_name: String) -> void:
	for i in range(1, main.new_game.preset_option.item_count):
		if GamePresets.LIST[i - 1]["name"] == preset_name:
			main.new_game.preset_option.select(i)
			main.new_game._on_preset_selected(i)

func test_free_play_scatters_tiles(root: Window) -> void:
	var main := _make_main(root)
	_select_mnk(main, 6, 6, 4)
	var asked := {"ice": 4, "gold": 3, "wall": 2, "pit": 1, "void": 1, "trap": 2, "bolt": 1, "fire": 2}
	for kind in asked:
		main.new_game.tile_controls[kind].value = asked[kind]
	main._on_restart_pressed()
	for kind in asked:
		_expect_eq(main.tiles.count(kind), asked[kind], "the board should have the %s tiles asked for" % kind)
	for i in range(main.cells.size()):
		_expect_eq(main.cells[i].tile, main.tiles[i], "each cell should show its tile")
	for pattern in main.win_patterns:
		for idx in GameLogic.pattern_cells(pattern):
			_expect_true(GameLogic.is_open(main.tiles, idx), "no shape should run through a closed tile")
	var first: Array = main.tiles.duplicate()
	main._on_restart_pressed()
	_expect_true(main.tiles != first, "a new game should scatter them afresh")
	for kind in asked:
		main.new_game.tile_controls[kind].value = 0
	main._on_restart_pressed()
	_expect_eq(main.tiles.size(), 0, "with none asked for, the board is plain again")
	_free_main(root, main)

func test_scattered_tiles_leave_a_game(root: Window) -> void:
	var main := _make_main(root)
	for kind in ["wall", "pit", "void"]:
		main.new_game.tile_controls[kind].value = 40
	for n in range(30):
		main._on_restart_pressed()
		_expect_false(main.win_patterns.is_empty(), "there should always be a way to win")
	# The corners are the only way to win, and most rolls block one.
	_configure(main, main.WinMode.FIRST, 5, {"corners": {"enabled": true, "points": 2}})
	_expect_eq(main.win_patterns.size(), 1, "the one win condition should be kept possible")
	_free_main(root, main)

func test_tile_warnings(root: Window) -> void:
	var main := _make_main(root)
	main.new_game.tile_controls["wall"].value = 4
	_expect_true(main.new_game.pattern_warn_label.text.contains("room for 3"), "too many walls for a 3x3 should warn")
	main.new_game.tile_controls["wall"].value = 3
	_expect_eq(main.new_game.pattern_warn_label.text, "", "three walls fit")
	main.new_game.tile_controls["ice"].value = 7
	_expect_true(main.new_game.pattern_warn_label.text.contains("9 squares"), "more tiles than squares should warn")
	main.new_game.tile_controls["ice"].value = 0
	main.new_game.tile_controls["gold"].value = 1
	_expect_true(main.new_game.pattern_warn_label.text.contains("Points target"), "gold does nothing without points")
	_free_main(root, main)

func test_free_play_tiles_sit_out_a_run(root: Window) -> void:
	var main := _make_main(root)
	main.new_game.tile_controls["ice"].value = 2
	main._on_restart_pressed()
	main.run_mode.start_run(1)
	_expect_eq(main.tiles.count("ice"), 0, "a run's first round is plain whatever free play had")
	main.run_mode.end_run()
	_expect_eq(main.tiles.count("ice"), 2, "free play should get its ice back")
	_free_main(root, main)

func test_online_games_share_their_tiles(root: Window) -> void:
	var host := _host_mid_game(root)
	host.new_game.tile_controls["ice"].value = 2
	host.new_game.tile_controls["trap"].value = 2
	host.new_game.pattern_controls["l_shape"]["check"].button_pressed = true
	host._on_restart_pressed()
	var trap: int = host.tiles.find("trap")
	host._on_cell_pressed(trap)
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	guest.online._on_mp_message(_by_wire(host.online._snapshot()), true)
	for field in ["tiles", "tile_counts", "win_patterns", "round_points"]:
		_expect_eq(guest.get(field), host.get(field), "a guest catching up should have the host's %s" % field)
	# The next game goes out as a message of its own.
	guest.online._on_mp_message(_by_wire({
		"t": "new_game", "g": 5, "tile_counts": {"gold": 1}, "tiles": ["gold", "", "", "", "junk", 3, "", "", ""],
		"pattern_config": host.pattern_config,
	}), true)
	_expect_eq(guest.tiles, ["gold", "", "", "", "", "", "", "", ""], "a guest should lay the host's tiles, less any junk")
	_expect_false(guest.new_game.tile_controls["gold"].editable, "a guest can't change the tiles")
	guest.online._on_mp_message({"t": "new_game", "g": 6, "tiles": ["gold"]}, true)
	_expect_eq(guest.tiles, [], "tiles for some other board should be ignored")
	_disconnect(guest)
	_free_main(root, guest)
	_free_main(root, host)

# A two-player free game with `wanted` powers switched on in the dialog.
func _with_powers(root: Window, wanted: Dictionary) -> Node:
	var main := _make_main(root)
	main.new_game._show_powers(wanted)
	main._on_restart_pressed()
	return main

# Both sides get the items, aimed at each other's marks.
func test_powers_in_free_play(root: Window) -> void:
	var main := _with_powers(root, {"eraser": 1, "swap": 1, "convert": 1, "pin": 1, "nudge": 2, "double_move": 1, "rotate": 1})
	var run_mode: Node = main.run_mode
	_expect_true(run_mode.item_bar.items_row.visible, "the item bar should show in free play")
	_expect_eq(run_mode.item_bar.items_row.get_child_count(), 7, "with a button per item")
	main._on_cell_pressed(0)
	main._on_cell_pressed(4)
	run_mode.item_bar._on_item_pressed("eraser")
	main._on_cell_pressed(0)
	_expect_eq(main.board[0], 1, "X can't erase its own mark")
	main._on_cell_pressed(4)
	_expect_eq(main.board[4], 0, "X's Eraser takes O's mark")
	_expect_eq(main.current_player, 1, "and it's still X's turn")
	_expect_eq(run_mode.item_bar._item_count("eraser"), 0, "X's Eraser is spent")
	main._on_cell_pressed(1)
	_expect_eq(run_mode.item_bar._item_count("eraser"), 1, "O still has one")
	run_mode.item_bar._on_item_pressed("convert")
	_expect_true(main.status_label.text.contains("X's marks"), "O is asked for one of X's marks: %s" % main.status_label.text)
	main._on_cell_pressed(0)
	_expect_eq(main.board[0], 2, "O's Convert takes X's mark")
	run_mode.item_bar._on_item_pressed("swap")
	main._on_cell_pressed(0)
	main._on_cell_pressed(1)
	_expect_eq(main.board.slice(0, 2), [1, 2], "O's Swap trades the two")
	run_mode.item_bar._on_item_pressed("pin")
	main._on_cell_pressed(1)
	_expect_eq(GameLogic.tile_at(main.tiles, 1), GameLogic.TILE_BOLT, "O's Pin bolts its own mark")
	run_mode.item_bar._on_item_pressed("nudge")
	main._on_cell_pressed(0)
	var arrows: Dictionary = main.shifts_left.duplicate()
	main._on_shift("down")
	_expect_eq(main.board[3], 1, "O's Nudge slides the column")
	_expect_eq(main.shifts_left, arrows, "for free")
	run_mode.item_bar._on_item_pressed("double_move")
	main._on_cell_pressed(6)
	_expect_eq(main.current_player, 2, "O's Double Move leaves it on turn")
	main._on_cell_pressed(8)
	_expect_eq(main.current_player, 1, "for one more mark")
	main._on_restart_pressed()
	_expect_eq(run_mode.item_bar._item_count("eraser"), 1, "a new game hands them all out again")
	_free_main(root, main)

func test_relic_powers_in_free_play(root: Window) -> void:
	var main := _with_powers(root, {"first_strike": 1, "anchor": 1, "wraparound": 1, "star_seeker": 1})
	_select_mnk(main, 5, 5, 5)
	main._on_restart_pressed()
	main._on_cell_pressed(4)
	_expect_eq(main.current_player, 1, "First Strike: X places two")
	_expect_eq(main.shifts_left[1], main.max_shifts + 2, "Star Seeker: a ★ gives 2 arrows")
	main._on_cell_pressed(9)
	_expect_eq(main.current_player, 2, "then it's O's turn")
	main._on_cell_pressed(10)
	_expect_eq(main.current_player, 2, "O places two as well")
	main._on_cell_pressed(15)
	main._on_cell_pressed(12)
	_expect_eq(main.current_player, 2, "and after that it's one each")
	_expect_eq([4, 9, 10, 15].map(func(i): return GameLogic.tile_at(main.tiles, i)), ["bolt", "", "bolt", ""],
		"Anchor bolts each side's first mark only")
	main._on_shift("left")
	_expect_eq(main.board[19], 2, "Wraparound: O's mark comes back on the far edge")
	_free_main(root, main)

func test_powers_against_the_computer(root: Window) -> void:
	var main := _make_main(root)
	_select_opponent(main, main.Opponent.EASY)
	main.new_game._show_powers({"first_strike": 1, "eraser": 1})
	# With no arrows, all it can do is place its marks.
	main.new_game.shift_limit_spin.value = 0
	main.new_game.bonus_option.select(main.new_game.bonus_option.get_item_index(main.BonusMode.OFF))
	main._on_restart_pressed()
	main._on_cell_pressed(0)
	main._on_cell_pressed(5)
	_expect_eq(main.board.count(2), 2, "First Strike gives the computer two marks as well")
	_expect_eq(main.current_player, 1, "and then it's your turn")
	_expect_false((main.run_mode.item_bar.items_row.get_child(0) as Button).disabled, "with your Eraser ready")
	_free_main(root, main)

# Each item on a board where using it is plainly right: X (you) threatens to
# win two ways or O can win with it.
func test_the_computer_uses_its_items(root: Window) -> void:
	for case in [
			# id, board before your move, your cell, what to check
			["eraser", [1, 0, 0, 0, 2, 0, 1, 0, 2], 2, "a fork"],
			["double_move", [1, 0, 0, 0, 2, 0, 0, 0, 0], 8, "two marks to win"],
			["convert", [2, 0, 1, 0, 2, 0, 1, 0, 0], 8, "taking the winning cell"],
		]:
		var main := _make_main(root)
		_select_opponent(main, main.Opponent.HARD)
		main.new_game._show_powers({case[0]: 1})
		main.new_game.shift_limit_spin.value = 0
		main.new_game.bonus_option.select(main.new_game.bonus_option.get_item_index(main.BonusMode.OFF))
		main._on_restart_pressed()
		main.board = case[1].duplicate()
		main._refresh_cells()
		main._on_cell_pressed(case[2])
		_expect_eq(int(main.run_mode.item_bar._items_of(2).get(case[0], 0)), 0, "the computer should use its %s: %s" % [case[0], case[3]])
		_expect_true(main.current_player == 1 or main.game_over, "and then finish its turn")
		_expect_eq(int(main.run_mode.item_bar._items_of(1).get(case[0], 0)), 1, "leaving you yours")
		_free_main(root, main)
	# Whole games with every item, to see that none of them gets it stuck.
	# Seeded, and a few games each: Easy overlooks its items now and then, so it
	# can go a whole game without using one.
	for level in [1, 2, 3]:
		var used := 0
		for game in [1, 2, 3]:
			var main := _make_main(root)
			_select_opponent(main, [main.Opponent.EASY, main.Opponent.MEDIUM, main.Opponent.HARD][level - 1])
			_pick_preset(main, "Chaos")
			main.new_game._show_powers({"eraser": 1, "double_move": 1, "rotate": 1, "convert": 1, "pin": 1, "swap": 1, "nudge": 1})
			main.rng.seed = game
			main.ai_rng.seed = game
			main._on_restart_pressed()
			for turn in range(60):
				if main.game_over:
					break
				_expect_eq(main.current_player, 1, "level %d: the computer should have finished its turn" % level)
				var cell := _quiet_cell(main)
				if cell < 0:
					break
				main._on_cell_pressed(cell)
			used += 7 - main.run_mode.item_bar._items_of(2).size()
			_free_main(root, main)
		_expect_true(used > 0, "level %d should use some of its items" % level)

func test_events_fit_the_screen(root: Window) -> void:
	var main := _make_run_main(root, 1)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		for id in RunState.EVENTS:
			main.run_mode.between._open_event(id)
			var dialog: Window = main.run_mode.between.node_dialog
			var needed: Vector2 = dialog.get_contents_minimum_size()
			_expect_true(needed.x <= size.x and needed.y <= size.y, "%s needs %s but the screen is %s" % [id, str(needed), str(size)])
			dialog.hide()
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_help_button_is_clear_of_the_run_bar(root: Window) -> void:
	var main := _make_run_main(root, 1)
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		var help: Rect2 = main.help_button.get_global_rect()
		_expect_true(Rect2(Vector2.ZERO, main.size).encloses(help), "the ? should be on screen at %s" % str(size))
		_expect_false(help.intersects(main.sound_button.get_global_rect()), "and clear of the speaker")
		if not main.layout.compact:
			_expect_true(help.position.x > main.size.x / 2, "and of the side panel, where the run bar is")
	root.size = Vector2i(_design_viewport())
	main.layout.update()
	_free_main(root, main)

func test_grudge(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "relic", "id": "grudge"})
	var arrows: int = main.shifts_left[1]
	var before: Dictionary = main.round_points.duplicate()
	main.round_points[2] = 2
	var notes: Array = main.run_mode.after_scoring(2, before, false)
	_expect_eq(main.shifts_left[1], arrows + 1, "the computer scoring should give you an arrow")
	_expect_eq(notes, ["Grudge: +1 arrow"], "and say so")
	main.run_mode.after_scoring(1, main.round_points.duplicate(), false)
	_expect_eq(main.shifts_left[1], arrows + 1, "nothing happens when it doesn't")
	_free_main(root, main)

func test_the_warden(root: Window) -> void:
	var main := _make_run_main(root, 1)
	var run: RunState = main.run_mode.run
	run.boss = 1
	run.round_index = RunState.ROUNDS.size() - 1
	run.layer = run.map.size() - 1
	main.run_mode._start_run_round()
	_expect_true(main.run_mode.run_round_label.text.contains("The Warden"), "the run bar names the boss")
	_expect_true(main.cells[12].disabled, "the yard's wall can't be played on")
	_expect_true(main.run_mode.readout.threat_dialog.visible, "and it's announced")
	for i in range(main.board.size()):
		if not main.game_over and main.current_player == 1:
			main._on_cell_pressed(_quiet_cell(main))
	_expect_true(main.board.count(2) > 0, "the Warden plays")
	main.run_mode.between._show_map(false)
	_expect_true(main.run_mode.between.map_road.stops[-1][0].tooltip_text.contains("The Warden"), "the map names it too")
	_free_main(root, main)

func test_help(root: Window) -> void:
	for size in [_design_viewport(), Vector2(ScreenLayout.COMPACT_SIZE)]:
		var main := _make_main(root)
		root.size = Vector2i(size)
		main.layout.queue_fit()
		main.help_button.pressed.emit()
		_expect_true(main.run_mode.readout.rules_dialog.visible, "the ? button should open How to Play")
		_expect_true(main.run_mode.readout.rules_dialog.size.y <= size.y, "and it should fit the screen")
		_free_main(root, main)
	root.size = Vector2i(_design_viewport())

func test_powers_sit_out_a_run(root: Window) -> void:
	var main := _with_powers(root, {"eraser": 2, "wraparound": 1})
	main.run_mode.start_run(1)
	_expect_eq(main.run_mode.item_bar._items_of(1), {}, "a run starts with no items whatever free play had")
	_expect_eq(main.run_mode.wrap_players(), [], "or relics")
	main.run_mode.end_run()
	_expect_eq(main.powers, {"eraser": 2, "wraparound": 1}, "free play should get its powers back")
	_expect_eq(main.run_mode.item_bar._item_count("eraser"), 2, "ready to use")
	_free_main(root, main)

func test_powers_in_online_games(root: Window) -> void:
	var host := _host_mid_game(root)
	host.new_game._show_powers({"eraser": 2, "swap": 1, "nudge": 1, "anchor": 1})
	host._on_restart_pressed()
	host._on_cell_pressed(0)
	host.online._on_mp_message(_by_wire({"t": "click", "i": 4, "g": host.mp_game}), false)
	host.run_mode.item_bar._on_item_pressed("eraser")
	host._on_cell_pressed(4)
	host._on_cell_pressed(1)
	_expect_eq(host.current_player, 2, "the guest is on move")
	host.run_mode.item_bar._on_item_pressed("eraser")
	_expect_eq(host.run_mode.item_bar._targeting_item, "", "the host can't use items on the guest's turn")
	host.online._on_mp_message(_by_wire({"t": "item", "id": "eraser", "i": 4, "g": host.mp_game}), false)
	host.online._on_mp_message(_by_wire({"t": "item", "id": "rotate", "g": host.mp_game}), false)
	host.online._on_mp_message(_by_wire({"t": "item", "id": "eraser", "i": 99, "g": host.mp_game}), false)
	_expect_eq(host.run_mode.item_bar._items_of(2), {"eraser": 2, "swap": 1, "nudge": 1}, "an item that can't be used is ignored")
	host.online._on_mp_message(_by_wire({"t": "item", "id": "eraser", "i": 1, "g": host.mp_game}), false)
	_expect_eq(host.board[1], 0, "the guest's Eraser works on the host's board")
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	guest.online._on_mp_message(_by_wire(host.online._snapshot()), true)
	_expect_eq(guest.powers, host.powers, "a guest catching up gets the powers")
	_expect_eq(guest.run_mode.item_bar.power_state(), host.run_mode.item_bar.power_state(), "and what's left of them")
	_expect_eq(guest.board, host.board, "on the same board")
	_expect_true(guest.new_game.power_controls["eraser"].editable == false and guest.new_game.power_controls["anchor"].disabled,
		"a guest can't change them")
	guest.online._on_mp_message(_by_wire({"t": "new_game", "g": 5, "powers": {"pin": 1, "junk": 4, "swap": "x"}}), true)
	_expect_eq(guest.powers, {"pin": 1}, "the next game's powers are the host's, less any junk")
	_disconnect(guest)
	_free_main(root, guest)
	_free_main(root, host)

# There's no relay to answer here, but the socket has to get as far as trying,
# and give up in the end.
func test_hosting_opens_a_connection(root: Window) -> void:
	var before := OS.get_environment(Multiplayer.RELAY_VARIABLE)
	OS.set_environment(Multiplayer.RELAY_VARIABLE, "ws://localhost:9")
	var main := _make_main(root)
	main.online._on_host_pressed()
	_expect_eq(Multiplayer.state, Multiplayer.ConnState.CONNECTING, "hosting should start connecting")
	_expect_true(Multiplayer._ws != null and Multiplayer.is_processing(), "with a socket that's being polled")
	Multiplayer._process(Multiplayer.CONNECT_TIMEOUT + 1.0)
	_expect_eq(Multiplayer.state, Multiplayer.ConnState.IDLE, "and give up once it's taken too long")
	OS.set_environment(Multiplayer.RELAY_VARIABLE, before)
	_free_main(root, main)

func test_power_controls(root: Window) -> void:
	var main := _make_main(root)
	_expect_false(main.run_mode.item_bar.items_row.visible, "no item bar without powers")
	_expect_eq(main.new_game.preset_option.get_item_text(main.new_game.preset_option.selected), "Classic · 3x3", "a plain game is a preset")
	var box: Node = main.new_game.config_dialog.get_node("ConfigScroll/ConfigBox")
	main.new_game.more_button.button_pressed = true
	_expect_false(box.get_node("Powers").visible, "More options opens on the rules")
	var room: float = box.get_node("Columns").get_combined_minimum_size().y
	main.new_game.powers_button.button_pressed = true
	_expect_true(box.get_node("Powers").visible and not box.get_node("Columns").visible, "the button turns to the powers")
	_expect_true(box.get_node("Powers/PowerGrid").get_combined_minimum_size().y + 40.0 <= room, "which fit in the same space")
	main.new_game.powers_button.button_pressed = false
	main.new_game.power_controls["momentum"].button_pressed = true
	_expect_true(main.new_game.powers_button.text.contains("1 on"), "the button counts them: %s" % main.new_game.powers_button.text)
	_expect_eq(main.new_game.preset_option.selected, 0, "a power makes it a custom game")
	_expect_true(main.new_game.pattern_warn_label.text.contains("Momentum"), "Momentum does nothing without points")
	_expect_eq(main.new_game._dialog_powers(), {"momentum": 1}, "only what's switched on is listed")
	main.new_game.config_dialog.canceled.emit()
	_expect_eq(main.new_game._dialog_powers(), {}, "cancelling puts them back")
	_free_main(root, main)

func test_reward_shapes_in_free_play(root: Window) -> void:
	var main := _make_main(root)
	_select_mnk(main, 5, 5, 4)
	_configure(main, main.WinMode.POINTS, 20, {"l_shape": {"enabled": true, "points": 2}})
	_play(main, [0, 4, 5, 9, 10, 14, 11])
	_expect_eq(main.round_points[1], 2, "an L should pay in free play")
	_play(main, [24, 1])
	_expect_eq(main.round_points[1], 2, "an overlapping one shouldn't")
	_expect_true(main.status_label.text.contains("overlaps one already paid"),
		"and the status should say why, got: %s" % main.status_label.text)
	_free_main(root, main)

func test_presets_set_up_their_games(root: Window) -> void:
	var main := _make_main(root)
	_expect_eq(main.new_game.preset_option.get_item_text(main.new_game.preset_option.selected), "Classic · 3x3",
		"the game starts out as the Classic preset")
	_expect_eq(main.new_game.preset_option.get_item_text(2), "Classic · 4x4", "a size isn't said twice")
	_expect_eq(main.new_game.preset_option.get_item_text(GamePresets.LIST.size()), "Notakto x3 · 3x3", "and Notakto gives each board's")
	_select_opponent(main, main.Opponent.MEDIUM)
	for preset in GamePresets.LIST:
		_pick_preset(main, preset["name"])
		_expect_eq(main.new_game.preset_option.get_item_text(main.new_game.preset_option.selected), GamePresets.title(preset),
			"the dropdown should show the preset picked")
		_expect_eq(main.new_game._win_rule_warning(), "", "%s shouldn't warn about anything" % preset["name"])
		_expect_eq(main.new_game.preset_text.text, preset["text"], "and say what it is")
		main._on_restart_pressed()
		_expect_eq(Vector3i(main.grid_rows, main.grid_cols, main.win_length),
			Vector3i(preset["rows"], preset["cols"], preset["k"]), "%s's board" % preset["name"])
		_expect_eq(main.shifts_left[1], preset["arrows"], "%s's arrows" % preset["name"])
		for kind in main.pattern_config:
			_expect_eq(main.pattern_config[kind]["enabled"], preset["shapes"].has(kind),
				"%s's %s" % [preset["name"], kind])
		for kind in preset.get("tiles", {}):
			_expect_eq(main.tiles.count(kind), preset["tiles"][kind], "%s's %s tiles" % [preset["name"], kind])
		_expect_eq(main.ai_level, main.Opponent.MEDIUM, "a preset leaves the opponent alone")
		# Reopening the dialog still shows it.
		main.new_game._sync_ui_to_applied_state()
		_expect_eq(main.new_game.preset_option.get_item_text(main.new_game.preset_option.selected), GamePresets.title(preset),
			"%s should still show once it's being played" % preset["name"])
	_free_main(root, main)

func _make_notakto(root: Window, boards: int) -> Node:
	var main := _make_main(root)
	main.new_game.win_mode_option.select(main.new_game.win_mode_option.get_item_index(main.WinMode.NOTAKTO))
	main.new_game._on_win_mode_selected(0)
	main.new_game.notakto_boards_spin.value = boards
	main._on_restart_pressed()
	return main

func test_notakto_one_board(root: Window) -> void:
	var main := _make_notakto(root, 1)
	_expect_eq(main.status_label.text, "Player 1's turn", "sides go by number, since both play X")
	_expect_eq(main.get_node("%ScoreContainer/ScoreO/ScoreLabelO").text, "Player 2", "in the tally too")
	_play(main, [0, 4, 2])
	_expect_eq(main.board, [1, 0, 1, 0, 1, 0, 0, 0, 0], "every mark is the same")
	_expect_eq(main.cells[4].text, "X", "Player 2 places X too")
	_expect_false(main.game_over, "no line yet")
	main._on_cell_pressed(1)
	_expect_true(main.game_over, "a line ends it")
	_expect_eq(main.status_label.text, "Player 1 wins!", "and whoever made it loses")
	_expect_eq(main.scores, {1: 1, 2: 0, "draw": 0}, "the win should be counted")
	_expect_eq(main.dead_lines(), [[0, 1, 2]], "the line should be struck through")
	main._on_restart_pressed()
	_expect_eq(main.dead_lines(), [], "a new game clears it")
	_expect_false(main.cells[0].disabled, "and opens the cells")
	_free_main(root, main)

func test_notakto_dead_boards_close(root: Window) -> void:
	var main := _make_notakto(root, 2)
	_expect_eq([main.grid_cols, main.grid_rows], [7, 3], "two boards and the gap between")
	main._on_cell_pressed(3)
	_expect_eq(main.board[3], 0, "the gap can't be played")
	_play(main, [0, 1, 2])
	_expect_false(main.game_over, "one board is left")
	_expect_eq(main.status_label.text, "Board 1 is dead — Player 2's turn", "the status should say so")
	_expect_true(main.cells[7].disabled, "the dead board's empty cells should close")
	main._on_cell_pressed(7)
	_expect_eq([main.board[7], main.current_player], [0, 2], "and take no marks")
	_play(main, [4, 5, 6])
	_expect_true(main.game_over, "the last board ends it")
	_expect_eq(main.round_winner, 1, "Player 2 killed it, so Player 1 wins")
	_free_main(root, main)

func test_notakto_arrows(root: Window) -> void:
	var main := _make_notakto(root, 2)
	main.new_game.shift_limit_spin.value = 2
	main._on_restart_pressed()
	_expect_true(main.shift_left_button.visible, "the arrows should show when there are some")
	_play(main, [0, 1, 2, 4, 13])  # board 1 dead; two marks on board 2
	main.shift_right_button.mouse_entered.emit()
	var preview: Array = main.board_fx.preview_board()
	main._on_shift("right")
	_expect_eq(main.board, preview, "the preview should show the slide")
	_expect_eq(range(21).filter(func(i): return main.board[i] == 1), [0, 1, 2, 5],
		"the live board slides, and the dead one stays")
	_expect_eq(main.dead_lines(), [[0, 1, 2]], "still dead")
	_expect_eq([main.current_player, main.shifts_left[2]], [1, 1], "it costs an arrow and the turn")
	_expect_eq(main.shift_remaining_o.text, "Arrows: 1", "and the count goes down")
	main.board_fx._process(5.0)
	_free_main(root, main)

# Picking Notakto starts from no arrows; changing your mind gives them back.
func test_notakto_arrow_setting(root: Window) -> void:
	var main := _make_main(root)
	for step in [[main.WinMode.NOTAKTO, 0], [main.WinMode.FIRST, 3]]:
		main.new_game.win_mode_option.select(main.new_game.win_mode_option.get_item_index(step[0]))
		main.new_game._on_win_mode_selected(0)
		_expect_eq(int(main.new_game.shift_limit_spin.value), step[1], "arrows under rule %d" % step[0])
	_pick_preset(main, "Notakto")
	_expect_true(main.new_game.shift_limit_spin.editable, "Notakto can be given arrows")
	main.new_game.shift_limit_spin.value = 1
	_expect_eq(main.new_game.preset_option.selected, 0, "which makes it a custom game")
	main._on_restart_pressed()
	main.new_game._sync_ui_to_applied_state()
	_expect_eq(int(main.new_game.shift_limit_spin.value), 1, "and the dialog remembers them")
	_free_main(root, main)

func test_notakto_against_the_computer(root: Window) -> void:
	var main := _make_notakto(root, 3)
	_select_opponent(main, main.Opponent.HARD)
	main._on_restart_pressed()
	_expect_eq(main.status_label.text, "Your turn", "you go first")
	main._on_cell_pressed(0)
	_expect_eq(main.board.count(1), 2, "the computer should answer")
	_expect_eq(main.current_player, 1, "and pass the turn back")
	_free_main(root, main)

func test_notakto_clears_and_restores_settings(root: Window) -> void:
	var main := _make_main(root)
	_pick_preset(main, "Ice Rink")
	main._on_restart_pressed()
	_pick_preset(main, "Notakto x3")
	_expect_true(main.new_game.notakto_boards_spin.visible, "the dialog should offer a number of boards")
	_expect_true(main.new_game.bonus_option.disabled, "and close what Notakto has no use for")
	main._on_restart_pressed()
	_expect_eq(main.shifts_left, {1: 0, 2: 0}, "no arrows")
	_expect_false(main.shift_up_button.visible, "nor their buttons")
	_expect_eq(main.bonus_armed, {}, "no stars")
	main.new_game.win_mode_option.select(main.new_game.win_mode_option.get_item_index(main.WinMode.POINTS))
	main.new_game._on_win_mode_selected(0)
	_expect_eq(main.new_game.preset_option.get_item_text(main.new_game.preset_option.selected), "Ice Rink · 5x5",
		"another rule brings back the game before")
	_expect_true(main.new_game.shift_limit_spin.editable, "and opens its controls")
	main._on_restart_pressed()
	_expect_true(main.shift_up_button.visible, "the arrows are back")
	_expect_eq(main.shifts_left[1], 6, "all six")
	_free_main(root, main)

# A run started from Notakto plays by its own rules, and Notakto comes back.
func test_notakto_over_a_run(root: Window) -> void:
	var main := _make_notakto(root, 2)
	main.run_mode.start_run(12345)
	_expect_false(main.is_notakto(), "a run isn't Notakto")
	_expect_true(main.shift_up_button.visible, "a run has arrows")
	main._on_cell_pressed(main.tiles.find("") if main.tiles.size() > 0 else 0)
	_expect_true(main.board.has(2), "the computer plays O there")
	main.run_mode.end_run()
	_expect_true(main.is_notakto(), "Notakto should be back after the run")
	_expect_eq([main.notakto_boards, main.grid_cols], [2, 7], "on as many boards")
	_expect_eq(main._before_notakto["win_mode"], main.WinMode.FIRST, "the run isn't the game to go back to")
	_free_main(root, main)

func test_notakto_online(root: Window) -> void:
	var host := _host_mid_game(root)
	host.new_game.win_mode_option.select(host.new_game.win_mode_option.get_item_index(host.WinMode.NOTAKTO))
	host.new_game.notakto_boards_spin.value = 2
	host._on_restart_pressed()
	_play(host, [0])
	host.online._on_mp_message(_by_wire({"t": "click", "i": 1, "g": host.mp_game}), false)
	_play(host, [2])
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	guest.online._on_mp_message(_by_wire(host.online._snapshot()), true)
	for field in ["board", "tiles", "win_patterns", "notakto_boards", "_dead_boards", "current_player"]:
		_expect_eq(guest.get(field), host.get(field), "a guest catching up should have the host's %s" % field)
	_expect_true(guest.cells[7].disabled, "with the dead board closed")
	for step in [[4, false], [5, true], [6, false]]:
		for main in [host, guest]:
			main.online._on_mp_message(_by_wire({"t": "click", "i": step[0], "g": host.mp_game}), step[1])
	_expect_eq([host.round_winner, guest.round_winner], [1, 1], "both should see the host win")
	# A new game goes out as a message of its own.
	guest.online._on_mp_message(_by_wire({"t": "new_game", "g": 9, "win_mode": guest.WinMode.NOTAKTO,
		"notakto_boards": 3, "max_shifts": 0, "pattern_config": host.pattern_config}), true)
	_expect_eq([guest.grid_cols, guest.notakto_boards], [11, 3], "a guest should lay the host's boards")
	_expect_false(guest.new_game.notakto_boards_spin.editable, "but can't change how many")
	_disconnect(guest)
	_free_main(root, guest)
	_free_main(root, host)

func test_notakto_fits_a_phone(root: Window) -> void:
	var main := _make_notakto(root, 3)
	root.size = ScreenLayout.COMPACT_SIZE
	main.layout.update()
	for arrows in [0, 3]:
		main.new_game.shift_limit_spin.value = arrows
		main._on_restart_pressed()
		main.layout.fit()
		var needed: Vector2 = main.get_node("VBox").get_combined_minimum_size()
		_expect_true(needed.x <= ScreenLayout.COMPACT_SIZE.x and needed.y <= ScreenLayout.COMPACT_SIZE.y,
			"three boards with %d arrows need %s of %s px" % [arrows, needed, ScreenLayout.COMPACT_SIZE])
		_expect_true(main.cells[0].custom_minimum_size.x >= 40,
			"with cells big enough to tap: %d px" % main.cells[0].custom_minimum_size.x)
	# The side arrows go back beside the board for any other game.
	_pick_preset(main, "Classic")
	main._on_restart_pressed()
	main.layout.fit()
	_expect_eq(main.shift_left_button.get_parent().get_children(),
		[main.shift_left_button, main.grid_container, main.shift_right_button], "the arrows should be back beside the board")
	_free_main(root, main)

func test_preset_follows_the_controls(root: Window) -> void:
	var main := _make_main(root)
	var changes := {
		"arrows": func(): main.new_game.shift_limit_spin.value += 1,
		"a tile": func(): main.new_game.tile_controls["bolt"].value += 1,
		"the target": func(): main.new_game.points_target_spin.value += 1,
		"a shape": func(): main.new_game.pattern_controls["ring"]["check"].button_pressed = true,
		"points": func(): main.new_game.pattern_controls["line"]["points"].value += 1,
		"the board": func(): main.new_game.mnk_n_spin.value += 1,
	}
	for what in changes:
		_pick_preset(main, "Ice Rink")
		changes[what].call()
		_expect_eq(main.new_game.preset_option.selected, 0, "changing %s makes it a custom game" % what)
	main.tiles = []
	_pick_preset(main, "Ice Rink")
	main.new_game.config_dialog.canceled.emit()
	_expect_eq(main.new_game.preset_option.get_item_text(main.new_game.preset_option.selected), "Classic · 3x3",
		"cancelling goes back to the game being played")
	_free_main(root, main)

# Set who's who in the dialog and start a game, as a player would.
func _start_as(main: Node, side: int, starter: int, level: int) -> void:
	main.new_game.side_option.select(main.new_game.side_option.get_item_index(side))
	main.new_game.starter_option.select(main.new_game.starter_option.get_item_index(starter))
	_select_opponent(main, level)

func test_playing_as_o(root: Window) -> void:
	var main := _make_main(root)
	_start_as(main, 2, 1, main.Opponent.HARD)
	_expect_eq(main.board.count(1), 1, "the computer should open, as X")
	_expect_eq(main.current_player, 2, "then it's your turn, as O")
	_expect_eq(main.turn_x_label.text, "X (CPU)", "the chips say who's who")
	_expect_eq(main.turn_o_label.text, "O (You)", "on both sides")
	main._on_cell_pressed(main.board.find(0))
	_expect_eq(main.board.count(2), 1, "your mark is an O")
	_expect_true(main.board.count(1) == 2 or main.shifts_left[1] < 3, "and the computer answers")
	_expect_eq(main.run_mode.item_bar._bar_player(), 2, "the item bar shows O's items")
	# O can go first as well.
	_start_as(main, 2, 2, main.Opponent.EASY)
	_expect_eq(main.board.count(0), 9, "nobody has moved")
	_expect_eq(main.current_player, 2, "it's yours to open")
	_free_main(root, main)

func test_taking_turns_to_go_first(root: Window) -> void:
	var main := _make_main(root)
	_start_as(main, 1, main.TAKE_TURNS, main.Opponent.HUMAN)
	_expect_eq(main.first_player, 1, "X goes first to start with")
	main._on_restart_pressed()
	_expect_eq(main.first_player, 1, "and still does if that game wasn't finished")
	main._end_round(1)
	main._on_restart_pressed()
	_expect_eq(main.current_player, 2, "then it's O's turn to go first")
	main._end_round(-1)
	main._on_restart_pressed()
	_expect_eq(main.current_player, 1, "and X's again")
	_free_main(root, main)

func test_runs_ignore_your_side(root: Window) -> void:
	var main := _make_main(root)
	_start_as(main, 2, 2, main.Opponent.EASY)
	main.run_mode.start_run(12345)
	_expect_eq([main.ai_side, main.current_player], [2, 1], "in a run you're X and go first")
	main.run_mode.end_run()
	_expect_eq([main.ai_side, main.current_player], [1, 2], "and free play comes back as it was")
	_free_main(root, main)

func test_second_side_gets_first_strike_too(root: Window) -> void:
	var main := _with_powers(root, {"first_strike": 1})
	_start_as(main, 1, 2, main.Opponent.HUMAN)
	_play(main, [0, 1])
	_expect_eq([main.board[0], main.board[1], main.current_player], [2, 2, 1], "O opens with two")
	_play(main, [3, 5])
	_expect_eq([main.board[3], main.board[5], main.current_player], [1, 1, 2], "and X answers with two")
	_free_main(root, main)

func test_undo_between_two_people(root: Window) -> void:
	var main := _make_main(root)
	_expect_true(main.undo_button.visible and main.undo_button.disabled, "nothing to undo yet")
	_play(main, [4, 0])
	main._on_shift("left")
	_expect_false(main.undo_button.disabled, "now there is")
	main.undo_button.pressed.emit()
	_expect_eq([main.board[4], main.board[0], main.shifts_left[1]], [1, 2, 3], "the arrow is taken back")
	_expect_eq(main.current_player, 1, "and it's X's turn again")
	main.undo_button.pressed.emit()
	_expect_eq([main.board[0], main.current_player], [0, 2], "then O's mark")
	_expect_false(main.cells[0].disabled, "its cell can be played again")
	main.undo_button.pressed.emit()
	_expect_eq(main.board.count(0), 9, "back to the start")
	_expect_true(main.undo_button.disabled, "with nothing left to undo")
	_play(main, [0])
	main._on_restart_pressed()
	_expect_true(main.undo_button.disabled, "nor is there in a new game")
	_free_main(root, main)

func test_undo_against_the_computer(root: Window) -> void:
	var main := _make_main(root)
	_select_opponent(main, main.Opponent.MEDIUM)
	main._on_cell_pressed(4)
	var answered: Array = main.board.duplicate()
	main.undo_button.pressed.emit()
	_expect_eq(main.board.count(0), 9, "its reply goes back along with your move")
	_expect_eq(main.current_player, 1, "to your turn")
	main._on_cell_pressed(4)
	_expect_eq(main.board, answered, "the same move gets the same answer")
	# While it's still thinking.
	main._on_restart_pressed()
	main.ai_move_delay = 60.0
	main._on_cell_pressed(4)
	var token: int = main._ai_token
	main.undo_button.pressed.emit()
	main._take_ai_turn(token)
	_expect_eq(main.board.count(0), 9, "the move it was thinking about is dropped")
	_free_main(root, main)

func test_undo_puts_everything_back(root: Window) -> void:
	var main := _with_powers(root, {"eraser": 1, "convert": 1, "anchor": 1, "swap": 1})
	_configure(main, main.WinMode.POINTS, 9, {"line": {"enabled": true, "points": 3}})
	main.tiles = ["", "trap", "", "", "", "", "", "", ""]
	main._apply_tile_visuals()
	main._init_bonuses([0, 2])
	var seen: Array = []
	var steps: Array = [
		func(): main._on_cell_pressed(0),
		func(): main._on_cell_pressed(1),
		func(): main._on_cell_pressed(2),
		func(): main._on_shift("down"),
		func():
			main.run_mode.item_bar._on_item_pressed("convert")
			main._on_cell_pressed(1),
		func(): main._on_cell_pressed(2),
	]
	for step in steps:
		seen.append(main._position())
		step.call()
	_expect_eq(main.round_points[1], 4, "a trap and a finished row, for X")
	while not seen.is_empty():
		main.undo_button.pressed.emit()
		_expect_eq(main._position(), seen.pop_back(), "undoing step %d" % (seen.size() + 1))
	_expect_eq(main.cells[1].tile, "trap", "the trap shows again")
	_expect_true(main.cells[0].bonus_icon.visible, "and the ★")
	_expect_true(main.undo_button.disabled, "one undo for each move")
	_free_main(root, main)

func test_undo_after_the_game_ends(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [0, 3, 1, 4, 2])
	_expect_true(main.game_over and main.scores[1] == 1, "X wins")
	main.undo_button.pressed.emit()
	_expect_false(main.game_over, "the game is on again")
	_expect_eq([main.scores[1], main.score_x.text], [0, "0"], "without the win on the tally")
	_expect_eq([main.board[2], main.current_player], [0, 1], "and X to move")
	main._on_cell_pressed(8)
	_expect_eq(main.board[8], 1, "somewhere else, say")
	_free_main(root, main)

func test_no_undo_in_a_run_or_online(root: Window) -> void:
	var main := _make_main(root)
	_play(main, [4])
	main.run_mode.start_run(12345)
	main.run_mode.readout.threat_dialog.hide()
	main._on_cell_pressed(4)
	_expect_false(main.undo_button.visible, "a run has no undo")
	_expect_true(main._undo.is_empty(), "and remembers nothing")
	main.run_mode.end_run()
	_expect_true(main.undo_button.visible, "it's back in free play")
	_free_main(root, main)
	var host := _host_mid_game(root)
	host._on_cell_pressed(host.board.find(0))
	_expect_false(host.undo_button.visible, "nor has an online game")
	_expect_true(host._undo.is_empty(), "which remembers nothing either")
	_disconnect(host)
	_free_main(root, host)

func test_the_tutorial(root: Window) -> void:
	var main := _make_main(root)
	var tutorial: Tutorial = main.tutorial
	tutorial.start()
	_expect_true(tutorial.panel.visible and not main.status_label.visible, "its panel takes the status line's place")
	_expect_true(main.get_node("%RestartButton").disabled and main.run_mode.run_button.disabled, "nothing else can start")
	main._on_cell_pressed(8)
	main._on_shift("up")
	_expect_eq(main.board, [1, 1, 0, 2, 2, 0, 0, 0, 0], "only the move it asks for is open")
	main._on_cell_pressed(2)
	_expect_eq(main.round_points[1], 3, "the row pays")
	_expect_true(tutorial.next_button.visible, "and it moves on")
	main._on_cell_pressed(8)
	_expect_eq(main.board[8], 0, "with the board closed until then")
	tutorial.next_button.pressed.emit()
	main._on_cell_pressed(6)
	_expect_eq(main.shifts_left[1], 1, "the ★ gives an arrow")
	tutorial.next_button.pressed.emit()
	_expect_true(main.shift_down_button.disabled and not main.shift_up_button.disabled, "only ▲ is open")
	var threats := AIPlayer.threat_cells(main.board, main.win_patterns, {1: {}, 2: {}}, 2)
	_expect_eq(threats.size(), 2, "O should threaten in two places, as it says")
	main.shift_up_button.mouse_entered.emit()
	_expect_true(main.board_fx.has_preview(), "and shows what it will do")
	main._on_shift("up")
	_expect_false(main.board_fx.has_preview(), "but not a second push once it's pressed")
	_expect_eq(main.board.count(2), 1, "two O's should fall off")
	threats = AIPlayer.threat_cells(main.board, main.win_patterns, {1: {}, 2: {}}, 1)
	_expect_eq(threats.keys().size(), 2, "and leave X with two ways to finish")
	tutorial.next_button.pressed.emit()
	_expect_eq(main.board[7], 2, "O blocks one")
	main._on_cell_pressed(6)
	_expect_true(main.game_over and main.round_winner == 1, "and the other wins")
	tutorial.next_button.pressed.emit()
	_expect_false(tutorial.active, "that's the end")
	_expect_eq([main.ai_level, main.board.count(0), main.scores[1]], [main.Opponent.EASY, 9, 0],
		"on to a real game against the Easy computer, with nothing on the tally")
	_expect_false(main.get_node("%RestartButton").disabled, "with the buttons back")
	_free_main(root, main)

func test_leaving_the_tutorial_restores_the_game(root: Window) -> void:
	var main := _make_main(root)
	_pick_preset(main, "Gold Rush" if GamePresets.LIST.any(func(p): return p["name"] == "Gold Rush") else "Ice Rink")
	main._on_restart_pressed()
	for turn in range(3):
		for i in range(main.board.size()):
			if main.board[i] == 0 and GameLogic.is_open(main.tiles, i):
				main._on_cell_pressed(i)
				break
	var settings: Dictionary = main._capture_settings()
	var position: Dictionary = main._position()
	var patterns := str(main.win_patterns)
	main.tutorial.start()
	main._on_cell_pressed(2)
	main.tutorial.quit_button.pressed.emit()
	_expect_eq(main._capture_settings(), settings, "the settings should come back")
	_expect_eq(main._position(), position, "and the game, move for move")
	_expect_eq(str(main.win_patterns), patterns, "worth what it was")
	_expect_true(main.status_label.visible and not main.tutorial.panel.visible, "the panel goes away")
	_expect_false(main.undo_button.disabled, "and there's still a move to undo")
	_expect_eq(main.run_mode.profile.free_play, {}, "none of it is saved as your game")
	# On the computer's turn, it picks up where it was.
	_configure(main, main.WinMode.FIRST, 5, {"line": {"enabled": true, "points": 3}})
	main.ai_move_delay = 60.0
	_select_opponent(main, main.Opponent.EASY)
	main._on_cell_pressed(main.tiles.find("") if main.tiles.size() > 0 else 0)
	main.tutorial.start()
	main.ai_move_delay = 0.0
	main.tutorial.stop()
	_expect_eq(main.current_player, 1, "the computer should have its turn on the way back")
	main.run_mode.start_run(12345)
	main.tutorial.start()
	_expect_false(main.tutorial.active, "there's no tutorial during a run")
	_free_main(root, main)

func test_the_tutorial_is_offered_once(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.tutorial.offer()
	_expect_true(main.tutorial.offer_dialog.visible, "someone new should be offered it")
	main.tutorial.offer_dialog.hide()
	main.tutorial.offer()
	_expect_false(main.tutorial.offer_dialog.visible, "but not twice")
	main.run_mode.readout.show_help()
	var button: Button = main.run_mode.readout.rules_box.get_node("TutorialButton")
	button.pressed.emit()
	_expect_true(main.tutorial.active, "it can still be started from How to Play")
	_free_main(root, main)
	var regular := _fresh_profile_main(root)
	regular.run_mode.profile.runs_started = 1
	regular.tutorial.offer()
	_expect_false(regular.tutorial.offer_dialog.visible, "nor to someone who has played")
	_free_main(root, regular)

func test_the_tutorial_fits(root: Window) -> void:
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		var main := _make_main(root)
		root.size = size
		main.layout.update()
		main.tutorial.start()
		for i in range(2):
			main.layout.fit()
		var needed: float = main.get_node("VBox").get_combined_minimum_size().y
		_expect_true(needed <= main.get_viewport_rect().size.y, "the tutorial needs %d of height at %s" % [needed, size])
		_expect_true(main.cells[0].custom_minimum_size.y >= ScreenLayout.MIN_TOUCH_CELL, "with cells easy to tap")
		_free_main(root, main)
	root.size = Vector2i(_design_viewport())

# A game where the computer is on move and stops for a frame at every chance.
func _make_thinking_main(root: Window) -> Node:
	var main := _make_main(root)
	_select_opponent(main, main.Opponent.HARD)
	main.ai_move_delay = 60.0
	main.ai_think_ms = 0
	main._on_cell_pressed(4)
	main._take_ai_turn(main._ai_token, main._ai_pause.bind(main._ai_token))
	return main

func test_thinking_is_spread_over_frames(root: Window) -> void:
	var main := _make_thinking_main(root)
	_expect_eq(main.board.count(2), 0, "it should still be thinking")
	main._on_cell_pressed(0)
	_expect_eq(main.board[0], 0, "and it's still not your turn")
	var frames := 0
	while main.board.count(2) == 0 and frames < 100:
		main.get_tree().process_frame.emit()
		frames += 1
	_expect_true(frames > 1, "it should take a few frames")
	_expect_eq(main.board.count(2), 1, "then it plays its one mark")
	_expect_eq(main.current_player, 1, "and it's your turn")
	_free_main(root, main)

func test_new_game_while_thinking(root: Window) -> void:
	var main := _make_thinking_main(root)
	main.get_tree().process_frame.emit()
	main._on_restart_pressed()
	for frame in range(100):
		main.get_tree().process_frame.emit()
	_expect_eq(main.board.count(0), main.board.size(), "the old game's move shouldn't land on the new board")
	_expect_eq(main.current_player, 1, "and X still goes first")
	_free_main(root, main)

# Two computers play each preset out: every one has to reach a result.
func test_presets_play_to_a_finish(root: Window) -> void:
	var main := _make_main(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for preset in GamePresets.LIST:
		_pick_preset(main, preset["name"])
		main._on_restart_pressed()
		var turns := 0
		while not main.game_over and turns < 200:
			turns += 1
			var state: Dictionary = main._ai_state([])
			state["player"] = main.current_player
			state["difficulty"] = AIPlayer.EASY
			var move := AIPlayer.choose_move(state, rng)
			if move.is_empty():
				break
			if move["type"] == "shift":
				main._on_shift(move["dir"])
			else:
				main._on_cell_pressed(move["index"])
		_expect_true(main.game_over, "%s should play to a finish" % preset["name"])
	_free_main(root, main)

# Round 4 has a gap in the middle: not drawn, not playable, no shape through it.
func test_the_donut_has_a_hole(root: Window) -> void:
	var main := _make_run_main_at(root, 3, "Donut")
	var center := 12
	_expect_eq(GameLogic.tile_at(main.tiles, center), GameLogic.TILE_VOID, "the middle should be a gap")
	var cell: Button = main.cells[center]
	_expect_eq(cell.modulate.a, 0.0, "a gap shouldn't be drawn")
	_expect_true(cell.disabled, "a gap can't be clicked")
	main._on_cell_pressed(center)
	_expect_eq(main.board[center], 0, "a mark can't go in the gap")
	for pattern in main.win_patterns:
		if GameLogic.pattern_cells(pattern).has(center):
			failures.append("no shape should run through the gap: %s" % str(pattern["id"]))
			break
	_expect_true(_rule_names(main).has("Gold"), "the run bar should name the gold: %s" % str(_rule_names(main)))
	_free_main(root, main)

# Every line of 4 takes a 4x4 round, whichever cell finishes it; no 3 does.
func test_four_by_four_round_lines(root: Window) -> void:
	var main := _make_round2_main(root)
	main.ai_move_delay = 60.0
	main.run_mode.run_result_delay = 60.0
	for k in [3, 4]:
		for line in GameLogic.generate_win_lines(4, 4, k, false):
			for last in line:
				for i in range(16):
					main.board[i] = 1 if i != last and line.has(i) else 0
				main.game_over = false
				main.current_player = 1
				main.round_points = {1: 0, 2: 0}
				main.claimed_patterns = {1: {}, 2: {}}
				main._refresh_cells()
				main._on_cell_pressed(last)
				_expect_eq(main.round_points[1], 4 if k == 4 else 0, "%s finished at %d" % [str(line), last])
				_expect_eq(main.game_over, k == 4, "%s finished at %d ends the round only if it's 4 long" % [str(line), last])
	_free_main(root, main)

func _lit_cells(main: Node) -> Array:
	var lit: Array = []
	for e in main.board_fx._effects:
		if String(e["kind"]) == "score":
			lit.append(int(e["cell"]))
	return lit

# X finishes the top-left square on round 2's board, worth 2 of the 4 needed.
func _score_a_square(main: Node) -> void:
	for i in [0, 1, 4]:
		main.board[i] = 1
	main._refresh_cells()
	main._on_cell_pressed(5)

func test_scoring_shows_on_the_board(root: Window) -> void:
	var main := _make_round2_main(root)
	main.ai_move_delay = 60.0
	_finish_animations(main)
	_score_a_square(main)
	_expect_eq(main.round_points[1], 2, "the square should score")
	_expect_false(main.game_over, "without ending the round")
	_expect_true(main.board_fx.queued_kinds().has("score"), "and the board should show it: %s" % str(main.board_fx.queued_kinds()))
	for i in range(20):
		if not _lit_cells(main).is_empty():
			break
		main.board_fx._process(0.02)
	_expect_eq(_lit_cells(main), [0, 1, 4, 5], "by lighting up the square's cells")
	_free_main(root, main)

func test_scoring_note_outlasts_the_computers_reply(root: Window) -> void:
	var main := _make_round2_main(root)
	main.ai_move_delay = 0.0
	_score_a_square(main)
	_expect_eq(main.current_player, 1, "the computer should have replied")
	_expect_true(main.status_label.text.contains("X +2 2x2 square"),
		"your score should still be on show, got: %s" % main.status_label.text)
	main.ai_move_delay = 60.0
	main._on_cell_pressed(main.board.rfind(0))
	_expect_false(main.status_label.text.contains("X +2 2x2 square"), "until your next move")
	_free_main(root, main)

func test_scoring_keeps_fogged_marks_hidden(root: Window) -> void:
	var main := _with_twist(root, "", "fog")
	main.ai_move_delay = 60.0
	_finish_animations(main)
	for i in range(main.board.size()):
		main.board[i] = 0
	main.board[0] = 2
	main._refresh_cells()
	main.run_mode.sync_to_board()
	main.board_fx.play_score([0], 2, 2)
	_expect_true(main.board_fx._effects.is_empty(), "a hidden mark that scores shouldn't be pointed out")
	_free_main(root, main)

func test_gold_pays_extra(root: Window) -> void:
	var main := _make_round2_main(root)
	_lay_terrain(main, {0: GameLogic.TILE_GOLD})
	main.ai_move_delay = 60.0
	# X: 0 to 3 (the top row, through the gold cell).
	main.board[1] = 1; main.board[2] = 1; main.board[3] = 1
	main._refresh_cells()
	main._on_cell_pressed(0)
	_expect_eq(main.round_points[1], 5, "a line through gold should pay 4 + 1")
	_expect_true(main.cells[0].tooltip_text.contains("worth 1 more"), "the gold cell should explain itself")
	_free_main(root, main)

func test_fire_burns_after_four_turns(root: Window) -> void:
	var main := _make_main(root)
	_lay_terrain(main, {0: "fire"})
	main._on_cell_pressed(0)
	_expect_eq(main.cells[0].tile_label.text, "4", "the tile should count the turns left")
	for cell in [1, 3, 5]:
		main._on_cell_pressed(cell)
	_expect_eq([main.board[0], main.cells[0].tile_label.text], [1, "1"], "still there after three")
	main._on_cell_pressed(7)
	_expect_eq(main.board[0], 0, "and gone after the fourth")
	_expect_eq(main.cells[0].text, "", "from the board too")
	_expect_false(main.cells[0].disabled, "leaving a cell you can play on")
	_expect_true(main.status_label.text.contains("X burned up"), "the status should say so, got: %s" % main.status_label.text)
	main._on_cell_pressed(0)
	_expect_eq(main.cells[0].tile_label.text, "4", "the next piece starts again")
	_free_main(root, main)

func test_sliding_off_a_fire_saves_the_piece(root: Window) -> void:
	var main := _make_main(root)
	_lay_terrain(main, {0: "fire"})
	_play(main, [0, 8, 3])
	_expect_eq(main.fires[0][0], 2, "two turns gone")
	# X's piece leaves, and nothing takes its place.
	main._on_shift("right")
	_expect_true(main.fires.is_empty(), "nothing is burning")
	_expect_eq([main.board[1], main.cells[0].tile_label.text], [1, "fire"], "the piece is safe beside it")
	# One X slides off as another slides on.
	main.board = [1, 0, 0, 1, 0, 0, 0, 0, 0]
	main.fires = {0: [1, 1]}
	main._on_shift("up")
	_expect_eq([main.board[0], main.fires[0][0]], [1, GameLogic.FIRE_TURNS], "a new piece starts afresh, whoever's it is")
	_free_main(root, main)

func test_fire_opens_a_full_board(root: Window) -> void:
	var main := _make_main(root)
	_lay_terrain(main, {0: "fire"})
	main.shifts_left = {1: 0, 2: 0}
	main.bonus_armed = {}
	main.board = [1, 2, 1, 1, 2, 2, 2, 1, 0]
	main._refresh_cells()
	main.fires = {0: [1, 1]}
	main._on_cell_pressed(8)
	_expect_false(main.game_over, "a piece burning up makes room, so it isn't a draw")
	_expect_eq([main.board[0], main.current_player], [0, 2], "and O plays on")
	_free_main(root, main)

func test_undo_and_guests_keep_the_fires(root: Window) -> void:
	var main := _make_main(root)
	_lay_terrain(main, {0: "fire"})
	_play(main, [0, 4])
	var before: Dictionary = main.fires.duplicate(true)
	main._on_cell_pressed(8)
	main._on_undo_pressed()
	_expect_eq(main.fires, before, "undo should wind the countdown back")
	_expect_eq(main.cells[0].tile_label.text, "3", "on the tile as well")
	var data := _by_wire(main.online._snapshot())
	var guest := _make_main(root)
	_connect_as(guest, Multiplayer.GUEST)
	guest.online._on_mp_message(data, true)
	_expect_eq(guest.fires, before, "a guest catching up should have the countdown")
	_disconnect(guest)
	_free_main(root, guest)
	_free_main(root, main)

func test_traps_go_off_once(root: Window) -> void:
	var main := _make_round2_main(root)
	_lay_terrain(main, {5: GameLogic.TILE_TRAP})
	main.ai_move_delay = 60.0
	main._on_cell_pressed(5)
	_expect_eq(main.round_points[2], 1, "stepping on a trap should give O a point")
	_expect_eq(GameLogic.tile_at(main.tiles, 5), "", "the trap should be spent")
	_expect_true(main.status_label.text.contains("Trap"), "the status should say so, got: %s" % main.status_label.text)
	_free_main(root, main)

func test_terrain_shapes_slides_in_play(root: Window) -> void:
	var main := _make_round2_main(root)
	# Row 0: ice at 1 and 2; row 1: a pit at 4; row 2: a wall at 8.
	_lay_terrain(main, {1: "ice", 2: "ice", 4: "pit", 8: "wall"})
	main.ai_move_delay = 60.0
	main.board[3] = 1    # slides over the ice to the left edge
	main.board[5] = 2    # slides into the pit
	main.board[9] = 1    # stops against the wall
	main._refresh_cells()
	main._on_shift("left")
	_expect_eq(main.board[0], 1, "X should slide across the ice to the edge")
	_expect_eq(main.board[5], 0, "O should have slid into the pit")
	_expect_eq(main.board.count(2), 0, "and be gone")
	_expect_eq(main.board[9], 1, "X should stop against the wall")
	_free_main(root, main)

# The boss board is scattered with walls; the computer must never play one.
func test_computer_stays_off_closed_cells(root: Window) -> void:
	var main := _make_run_main_at(root, 11, "Boss")
	var stand_in := RandomNumberGenerator.new()
	stand_in.seed = 2
	for _turn in range(30):
		if main.game_over:
			break
		var move: Dictionary = AIPlayer.choose_move({
			"board": main.board, "cols": main.grid_cols, "rows": main.grid_rows,
			"patterns": main.win_patterns, "claimed": main.claimed_patterns,
			"round_points": main.round_points, "points_mode": true,
			"target": main.points_target, "player": 1, "shifts_left": main.shifts_left,
			"arrows_end_turn": true, "difficulty": AIPlayer.MEDIUM, "tiles": main.tiles,
		}, stand_in)
		if String(move["type"]) == "shift":
			main._on_shift(String(move["dir"]))
		else:
			main._on_cell_pressed(int(move["index"]))
	for i in range(main.board.size()):
		if int(main.board[i]) != 0 and not GameLogic.is_open(main.tiles, i):
			failures.append("cell %d is a %s but holds a mark" % [i, GameLogic.tile_at(main.tiles, i)])
	_expect_true(main.tiles.count(GameLogic.TILE_WALL) == 2, "the boss board should have two walls")
	_free_main(root, main)

func test_terrain_clears_after_the_run(root: Window) -> void:
	var main := _make_run_main_at(root, 3, "Donut")
	main.run_mode.end_run()
	_expect_eq(main.tiles.size(), 0, "free play after a run should be plain")
	for cell in main.cells:
		_expect_eq(cell.modulate.a, 1.0, "every free-play cell should be drawn")
		_expect_false(cell.disabled, "every free-play cell should be playable")
		_expect_eq(cell.tile, "", "no free-play cell should carry terrain")
	_free_main(root, main)

func test_layout_fits_with_every_tile(root: Window) -> void:
	var main := _make_run_main(root, 1)
	for id in RunState.RELICS:
		main.run_mode.run.apply_reward({"type": "relic", "id": id})
	for id in RunState.ITEMS:
		main.run_mode.run.apply_reward({"type": "item", "id": id})
	_lay_terrain(main, {0: "wall", 1: "pit", 2: "ice", 3: "gold", 5: "trap", 6: "bolt"})
	main.run_mode.update_run_ui()
	_expect_true(_rule_names(main).has("Bolt"), "the terrain should be listed")
	main.layout.fit()  # the game does this a frame later
	var needed: Vector2 = main.get_node("VBox").get_combined_minimum_size()
	var design := _design_viewport()
	_expect_true(needed.y + 16.0 <= design.y,
		"with every tile explained the layout needs %dpx but the design viewport is %d" % [int(needed.y), int(design.y)])
	_free_main(root, main)

# A run on round 1 holding one `item`, with one O mark on the board and X to
# move. The computer is slowed down so tests control every move.
func _make_item_main(root: Window, item: String) -> Node:
	var main := _make_run_main(root, 1)
	main.run_mode.run.apply_reward({"type": "item", "id": item})
	main._on_cell_pressed(0)  # X, then the computer replies
	main.ai_move_delay = 60.0
	main.run_mode.item_bar.update_items_ui()
	return main

func _o_cell(main: Node) -> int:
	return main.board.find(2)

# ---------------------------------------------------------------------------
# The map and economy
# ---------------------------------------------------------------------------

# A run that has won round 1 and is standing at the first fork.
func _at_first_fork(root: Window, seed_value: int = 1) -> Node:
	var main := _make_run_main(root, seed_value)
	main._end_round(RunState.PLAYER)
	main.run_mode.between._skip_reward()
	return main

# Pick the fork's stop of `kind`, returning its index or -1.
func _pick(main: Node, kind: String) -> int:
	var nodes: Array = main.run_mode.run.fork_nodes()
	# Whichever lane the test came by, let it lead there.
	main.run_mode.run.map[main.run_mode.run.layer].erase("from")
	for j in range(nodes.size()):
		if String(nodes[j]["type"]) == kind:
			main.run_mode.between._on_map_node_pressed(j)
			return j
	failures.append("this fork has no %s" % kind)
	return -1

func test_the_fork_shows_the_map(root: Window) -> void:
	var main := _at_first_fork(root)
	_expect_true(main.run_mode.between.map_overlay.visible, "after the reward the map should show")
	_expect_true(main.run_mode.between._choosing, "waiting for a pick")
	var run: RunState = main.run_mode.run
	_expect_true(main.run_mode.between.map_purse.text.contains("%d coins" % run.coins), "showing what you have to spend")
	run.coins += 7
	main.run_mode.between._show_map(true)
	_expect_true(main.run_mode.between.map_purse.text.contains("%d coins" % run.coins), "up to date each time")
	_expect_false(main.run_mode.between.map_close_button.visible, "with no way to close it before picking")
	var clickable: Array = []
	for row in main.run_mode.between.map_road.stops:
		for icon in row:
			if not icon.disabled:
				clickable.append(icon.kind)
	var nodes: Array = main.run_mode.run.fork_nodes()
	_expect_eq(clickable, nodes.map(func(node): return node["type"]),
		"only this fork's stops can be picked, each with its own picture")
	_expect_eq(main.run_mode.between.map_road.stops[0][0].state, "done", "the fight you won is behind you")
	_expect_eq(main.run_mode.between.map_road.stops[-1][0].kind, "boss", "the road ends at the boss")
	main.run_mode.between.map_road.stops[1][1].pressed.emit()
	_expect_eq(int(main.run_mode.run.map[1]["picked"]), 1, "pressing a picture goes to that stop")
	_expect_false(main.run_mode.between.map_overlay.visible, "and puts the map away")
	main.run_mode.between._show_map(false)
	_expect_eq(main.run_mode.between.map_road.stops[1].map(func(icon): return icon.state), ["missed", "here", "missed"],
		"the map should show the way you went")
	_expect_eq(main.run_mode.between.map_road.stops[2].map(func(icon): return icon.state), ["missed", "ahead", "missed"],
		"and that it leads to the fight in the same lane")
	_expect_eq(main.run_mode.between.map_road.stops[3].filter(func(icon): return icon.state == "missed").size(), 1,
		"with one of the stops after it out of reach")
	# As wide as it is on a phone, where there's least room.
	main.run_mode.between.map_road.size = Vector2(ScreenLayout.COMPACT_SIZE.x - 50, 800)
	main.run_mode.between.map_road._place()
	for icon in main.run_mode.between.map_road._names:
		var label: Label = main.run_mode.between.map_road._names[icon]
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		_expect_true(label.position.x + width <= main.run_mode.between.map_road.size.x + 1.0, "%s should fit on the map" % label.text)
	_expect_true(main.run_mode.run_hearts_label.text.contains("coins"), "the run bar should show your coins")
	_free_main(root, main)

func test_map_button_shows_the_road(root: Window) -> void:
	var main := _make_run_main(root, 1)
	var before := root.size
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		_expect_eq(main.run_mode.between.run_map_button.get_global_rect().position,
			Vector2(main.size.x - ScreenLayout.MARGIN - ScreenLayout.TOUCH_HEIGHT, ScreenLayout.MARGIN),
			"the map should be in the top right corner")
	root.size = before
	main.layout.update()
	main.run_mode.between.run_map_button.pressed.emit()
	_expect_true(main.run_mode.between.map_overlay.visible, "the Map button should show the road")
	_expect_true(main.run_mode.between.map_close_button.visible, "just to look: it can be closed")
	main.run_mode.between._on_map_node_pressed(0)
	_expect_false(main.run_mode.run.at_fork(), "looking can't pick a stop")
	main.run_mode.between._on_map_closed()
	_expect_false(main.run_mode.between.map_overlay.visible, "Close should hide it")
	main.run_mode.end_run()
	_expect_false(main.run_mode.between.run_map_button.visible, "there's no map outside a run")
	_free_main(root, main)

func test_shop_stop(root: Window) -> void:
	var main := _at_first_fork(root)
	main.run_mode.run.coins = 50
	_pick(main, "shop")
	_expect_true(main.run_mode.between.node_dialog.visible, "picking the shop should open it")
	_expect_eq(main.run_mode.between.node_options.get_child_count(), main.run_mode.run.shop.size(), "one row per thing for sale")
	var price: int = main.run_mode.run.shop[0]["price"]
	main.run_mode.between._on_buy(0)
	_expect_eq(main.run_mode.run.coins, 50 - price, "buying should spend coins")
	_expect_true(main.run_mode.run_hearts_label.text.contains("%d coins" % (50 - price)), "and the run bar should follow")
	var buy_button: Button = main.run_mode.between.node_options.get_child(0).get_child(-1)
	_expect_true(buy_button.disabled, "a sold slot can't be bought again")
	main.run_mode.between._on_node_left()
	_expect_false(main.run_mode.between.node_dialog.visible, "leaving closes the shop")
	_expect_eq(main.grid_cols, int(RunState.ROUNDS[1]["cols"]), "and the next fight starts")
	_free_main(root, main)

func test_event_stop(root: Window) -> void:
	var main := _at_first_fork(root)
	_pick(main, "event")
	var event_id: String = main.run_mode.between._event_id
	_expect_true(main.run_mode.between.node_dialog.visible, "picking the event should open it")
	_expect_eq(main.run_mode.between.node_dialog.title, String(RunState.EVENTS[event_id]["title"]), "titled with the event")
	var last: int = main.run_mode.between.node_options.get_child_count() - 1
	main.run_mode.between._on_event_choice(last)
	_expect_eq(main.run_mode.between.node_options.get_child_count(), 0, "once chosen, the choices are gone")
	_expect_eq(main.run_mode.between.node_dialog.ok_button_text, "Continue", "and it's time to move on")
	main.run_mode.between._on_node_left()
	_expect_false(main.game_over, "then the next fight starts")
	_free_main(root, main)

func test_rest_stop(root: Window) -> void:
	var main := _at_first_fork(root)
	main.run_mode.run.hearts = 2
	_pick(main, "rest")
	main.run_mode.between._on_rest_choice(main.run_mode.run.rest_options()[0])
	_expect_eq(main.run_mode.run.hearts, 2 + RunState.REST_HEAL, "resting should heal")
	main.run_mode.between._on_node_left()
	_expect_eq(main.run_mode.run.round_number(), 2, "then on to round 2")
	_free_main(root, main)

# Fork 2, after round 2, always offers an elite.
func _at_elite_fork(root: Window) -> Node:
	var main := _at_first_fork(root, 2)
	_go_to_next_fight(main)
	main._end_round(RunState.PLAYER)
	main.run_mode.between._skip_reward()
	return main

func test_elite_stop(root: Window) -> void:
	var main := _at_elite_fork(root)
	_pick(main, "elite")
	var spec: Dictionary = main.run_mode.run.current_round()
	_expect_true(String(spec["name"]).begins_with("Elite: "), "picking the elite should start it")
	_expect_eq(main.ai_level, AIPlayer.HARD, "against the Hard computer")
	_expect_eq(main.points_target, int(spec["target"]), "to the elite's higher target")
	_expect_true(main.targets()[2] < main.targets()[1], "which is only higher for you: %s" % main.targets())
	_expect_eq(main.points_label_o.text, "O points: 0 / %d" % main.targets()[2], "as the score shows")
	_expect_true(main.run_mode.readout.threat_dialog_text.text.contains("computer only %d" % main.targets()[2]), "and the announcement says")
	_expect_eq(main._ai_state([])["target"], main.targets(), "the computer knows it")
	main.round_points = {1: main.targets()[2], 2: 0}
	main._resolve_board(false)
	_expect_false(main.game_over, "its target isn't enough for you")
	_expect_eq(main.run_mode.rival, String(spec["rival_id"]), "with its rival")
	_expect_true(main.run_mode.run_round_label.text.begins_with("Elite"), "the run bar should say it's an elite")
	main._end_round(RunState.PLAYER)
	_expect_true(main.run_mode.between.reward_dialog.visible, "beating it should offer rewards")
	_expect_true(main.run_mode.between.reward_dialog.title.contains("two"), "two of them")
	main.run_mode.between._take_reward(0)
	_expect_true(main.run_mode.between.reward_dialog.visible, "after the first, the screen stays for the second")
	main.run_mode.between._take_reward(0)
	_expect_false(main.run_mode.between.reward_dialog.visible, "after the second it closes")
	_expect_eq(String(main.run_mode.run.current_round()["name"]), String(RunState.ROUNDS[2]["name"]), "and round 3 starts")
	_expect_false(main.game_over, "ready to play")
	_free_main(root, main)

func test_elite_loss_moves_on(root: Window) -> void:
	var main := _at_elite_fork(root)
	_pick(main, "elite")
	main._end_round(RunState.COMPUTER)
	_expect_eq(main.run_mode.run_result_dialog.title, "Elite lost", "losing should say so")
	main.run_mode._on_run_result_closed()
	_expect_eq(String(main.run_mode.run.current_round()["name"]), String(RunState.ROUNDS[2]["name"]),
		"an elite isn't replayed: round 3 starts")
	_free_main(root, main)

func test_blowouts_cost_more(root: Window) -> void:
	var main := _make_run_main(root, 1)
	main.round_points = {1: 0, 2: 9}
	main._end_round(RunState.COMPUTER)
	_expect_eq(main.run_mode.run.hearts, RunState.STARTING_HEARTS - RunState.MAX_LOSS_DAMAGE, "a 9-0 loss should cost the most")
	_expect_true(main.run_mode.run_result_dialog.dialog_text.contains("%d hearts" % RunState.MAX_LOSS_DAMAGE),
		"the result should say how many: %s" % main.run_mode.run_result_dialog.dialog_text)
	_free_main(root, main)

func test_map_fits_the_screen(root: Window) -> void:
	var before := root.size
	var main := _at_first_fork(root)
	var panel: Control = main.get_node("RunMode/MapOverlay/MapCenter/MapPanel")
	for size in [Vector2i(_design_viewport()), ScreenLayout.COMPACT_SIZE]:
		root.size = size
		main.layout.update()
		var needed: Vector2 = panel.get_combined_minimum_size()
		_expect_true(needed.y <= size.y and needed.x <= size.x, "the map needs %s of %s" % [needed, size])
		_expect_true(main.run_mode.between.map_road.stops[1][0].size.x >= ScreenLayout.TOUCH_HEIGHT, "stops should be easy to tap")
	root.size = before
	main.layout.update()
	_free_main(root, main)

# ---------------------------------------------------------------------------
# Progress between runs
# ---------------------------------------------------------------------------

# A Main whose profile starts empty (the session's test profile is wiped).
# Never the real profile: if the runner hasn't redirected the session, this
# records a failure and leaves the file alone.
func _fresh_profile_main(root: Window) -> Node:
	var file := Profile.session_path()
	if file == Profile.DEFAULT_PATH:
		failures.append("refusing to wipe the real profile: the runner didn't redirect it")
	elif FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var main := _make_main(root)
	main.run_mode.run_result_delay = 0.0
	return main

func test_start_screen_with_a_fresh_profile(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.run_mode._on_run_button_pressed()
	_expect_true(main.run_mode.run_start_dialog.visible, "Start Run should open its screen")
	_expect_eq(main.run_mode.run_character_option.item_count, 1, "only the Novice to pick at first")
	_expect_eq(main.run_mode.run_tier_option.item_count, 1, "and only the standard tier")
	_expect_eq(main.run_mode.run_unlocks_label.text, "Next unlock: Relic: Lucky Charm (finish a run)", "it should say what's next to unlock")
	_expect_true(main.run_mode.run_character_text.text.contains("standard"), "and describe the character")
	_expect_true(main.run_mode.run_intro_label.visible, "a first run is explained")
	_expect_false(main.run_mode.run_profile_label.visible or main.run_mode.run_tier_text.visible, "with no record or extra rules to show")
	main.run_mode.history_button.pressed.emit()
	var unlocks: Array = main.run_mode.history_dialog.box.get_children().map(func(label): return label.text)
	_expect_true(unlocks.any(func(text): return text.begins_with("Still to unlock:") and text.contains("Ring") and text.contains("The Exile")), "the history lists every unlock")
	main.run_mode.history_dialog.hide()
	# After that, your record takes the explanation's place.
	main.run_mode.profile.runs_finished = 3
	main.run_mode.profile.runs_won = 1
	main.run_mode.profile.best_score = 900
	main.run_mode.profile.tier_unlocked = 1
	main.run_mode._fill_start_dialog()
	_expect_false(main.run_mode.run_intro_label.visible, "later runs aren't")
	_expect_true(main.run_mode.run_profile_label.visible and main.run_mode.run_profile_label.text.begins_with("Won 1 of 3 · Best score 900"), "they show your record")
	_expect_true(main.run_mode.run_tier_text.visible, "and a harder tier says what it does")
	main.run_mode.run_start_dialog.hide()
	_free_main(root, main)

func test_daily_run_option(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.run_mode._on_run_button_pressed()
	main.run_mode.run_daily_check.button_pressed = true
	_expect_true(main.run_mode.run_character_option.disabled, "a daily run has no character choice")
	_expect_false(main.run_mode.run_seed_edit.editable, "or seed")
	main.run_mode._on_run_start_confirmed()
	var today := RunState.today_key()
	_expect_eq(main.run_mode.run.run_seed, RunState.daily_seed(today), "it should play today's seed")
	_expect_eq(main.run_mode.run.daily_key, today, "and know it's a daily run")
	_expect_eq(main.run_mode.run.locked.size(), 0, "with everything unlocked")
	_expect_true(main.run_mode.run_seed_label.text.contains("Daily"), "the run bar should say so")
	_free_main(root, main)

func test_starting_a_run_is_saved(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.run_mode._on_run_button_pressed()
	main.run_mode._on_run_start_confirmed()
	_expect_eq(main.run_mode.profile.runs_started, 1, "starting a run counts it")
	_expect_true(main.run_mode.run.locked.has("lucky_charm"), "a normal run keeps locked things out")
	_free_main(root, main)
	var again := _make_main(root)
	_expect_eq(again.run_mode.profile.runs_started, 1, "and it's saved for next time")
	_free_main(root, again)

func test_a_finished_run_unlocks_and_saves(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.run_mode.start_run(3, {"locked": main.run_mode.profile.locked_ids()})
	main.run_mode.run.hearts = 1
	main._end_round(RunState.COMPUTER)
	_expect_eq(main.run_mode.run_result_dialog.title, "Run over", "losing the last heart ends the run")
	var text: String = main.run_mode.run_result_dialog.dialog_text
	_expect_true(text.contains("Score:"), "the result should give a score: %s" % text)
	_expect_true(text.contains("Unlocked Relic: Lucky Charm"), "and say what it unlocked: %s" % text)
	main.run_mode._on_run_result_closed()
	_free_main(root, main)
	var again := _make_main(root)
	_expect_eq(again.run_mode.profile.runs_finished, 1, "the finished run is saved")
	_expect_true(again.run_mode.profile.unlocks.has("lucky_charm"), "and so is the unlock")
	_free_main(root, again)

func test_characters_from_the_start_screen(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.run_mode.profile.unlocks = ["architect", "gambler"]
	main.run_mode.profile.tier_unlocked = 2
	main.run_mode._on_run_button_pressed()
	_expect_eq(main.run_mode.run_character_option.item_count, 3, "unlocked characters show up")
	_expect_eq(main.run_mode.run_tier_option.item_count, 3, "and tiers up to the one you've opened")
	_expect_eq(main.run_mode.run_tier_option.get_selected_id(), 2, "the top tier is picked to start with")
	for i in range(main.run_mode.run_character_option.item_count):
		if String(main.run_mode.run_character_option.get_item_metadata(i)) == "gambler":
			main.run_mode.run_character_option.select(i)
	main.run_mode.run_tier_option.select(0)
	main.run_mode._on_run_start_confirmed()
	_expect_eq(main.run_mode.run.character, "gambler", "the picked character should play")
	_expect_eq(main.run_mode.run.coins, 12, "with their loadout")
	_expect_eq(main.bonus_mode, main.BonusMode.RANDOM, "the Gambler's rounds have random ★ cells")
	_expect_true(main.run_mode.run_seed_label.text.contains("The Gambler"), "the run bar names the character")
	_free_main(root, main)

func test_start_screen_fits(root: Window) -> void:
	var main := _fresh_profile_main(root)
	main.run_mode._on_run_button_pressed()
	var dialog: Window = main.run_mode.run_start_dialog
	var needed: Vector2 = dialog.get_contents_minimum_size()
	var design := _design_viewport()
	_expect_true(dialog.size.y >= needed.y and dialog.size.y <= design.y,
		"the Start Run screen (%s) should fit its contents (%s) and the screen" % [str(dialog.size), str(needed)])
	main.run_mode.run_start_dialog.hide()
	_free_main(root, main)

# After a round's reward the road forks: take the first stop that isn't an
# elite, and leave it straight away, so the next fight starts.
func _go_to_next_fight(main: Node) -> void:
	if main.run_mode.run == null or not main.run_mode.run.at_fork():
		return
	var nodes: Array = main.run_mode.run.fork_nodes()
	for j in main.run_mode.run.open_stops():
		if String(nodes[j]["type"]) != "elite":
			main.run_mode.between._on_map_node_pressed(j)
			main.run_mode.between._on_node_left()
			return

# A Main with a run already started from `seed_value`, with the computer and
# the result screen both acting immediately.
func _make_run_main(root: Window, seed_value: int) -> Node:
	var main := _make_main(root)
	main.run_mode.run_result_delay = 0.0
	main.run_mode.start_run(seed_value)
	# On the boards in ROUNDS, whatever the seed would have dealt.
	main.run_mode.run.boards = {}
	main.run_mode.readout.threat_dialog.hide()
	return main

# Choose an opponent in the dialog and start a game with it, as a player would.
func _select_opponent(main: Node, level: int) -> void:
	main.new_game.opponent_option.select(main.new_game.opponent_option.get_item_index(level))
	main._on_restart_pressed()

# The design resolution the layout is built against, from project.godot.
func _design_viewport() -> Vector2:
	return Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 720)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 980)))

# ---------------------------------------------------------------------------
# Harness helpers
# ---------------------------------------------------------------------------

# Pick a grid mode the way a user would, including the signal handler that
# re-seeds the preset's shape checkboxes (OptionButton.select alone doesn't
# emit item_selected).
func _select_grid_mode(main: Node, mode: int) -> void:
	var idx: int = main.new_game.grid_size_option.get_item_index(mode)
	main.new_game.grid_size_option.select(idx)
	main.new_game._on_grid_size_selected(idx)

func _select_mnk(main: Node, rows: int, cols: int, k: int) -> void:
	_select_grid_mode(main, main.GridMode.MNK)
	main.new_game.mnk_m_spin.value = float(rows)
	main.new_game.mnk_n_spin.value = float(cols)
	main.new_game.mnk_k_spin.value = float(k)

# Instantiate Main.tscn and add it to the tree so _ready runs. The computer
# opponent replies instantly in tests, so a test can make a move and check
# the reply on the next line; a test that needs it slow sets the delay back.
# It opens on the usual free-play game, unless `remember` is set.
func _make_main(root: Window, remember: bool = false) -> Node:
	# Headless windows start out tiny; use the wide layout's design size. The
	# compact layout's tests change it once they're under way.
	root.size = Vector2i(_design_viewport())
	var scene: PackedScene = load("res://Main.tscn")
	var main: Node = scene.instantiate()
	# A run an earlier test left part way through isn't this one's to continue.
	var profile := Profile.open()
	profile.clear_run()
	if not remember and not profile.free_play.is_empty():
		profile.free_play = {}
		profile.save()
	root.add_child(main)
	main.ai_move_delay = 0.0
	return main

func _free_main(root: Window, main: Node) -> void:
	# The engine may have an update of these windows queued for the end of the
	# frame, and crashes if one is gone by then, so they're freed after that.
	for dialog in [main.run_mode.readout.threat_dialog, main.run_mode.readout.rules_dialog]:
		dialog.get_parent().remove_child(dialog)
		dialog.queue_free()
	root.remove_child(main)
	main.free()

# Apply a rule set the way the New Game dialog would: push the config onto the
# dialog controls, then start a game, which reads them back. Going through the
# controls (rather than setting `pattern_config` directly) is deliberate — it
# covers the round trip the real UI performs.
#
# `config` may list only the kinds a test cares about; the rest are filled in
# as disabled.
func _configure(main: Node, mode: int, target: int, config: Dictionary) -> void:
	var full: Dictionary = {}
	for kind in main.pattern_config:
		var defaults: Dictionary = {"enabled": false, "points": 1}
		if kind == GameLogic.KIND_EDGES:
			defaults["count"] = 3
		var given: Variant = config.get(kind, null)
		if typeof(given) == TYPE_DICTIONARY:
			for key in given:
				defaults[key] = given[key]
		full[kind] = defaults
	main.pattern_config = full
	main.new_game._sync_pattern_controls_to_config()
	main.new_game.win_mode_option.select(main.new_game.win_mode_option.get_item_index(mode))
	main.new_game.points_target_spin.value = float(target)
	main._on_restart_pressed()

# Click the given cell indices in order, alternating players as the game does.
func _play(main: Node, indices: Array) -> void:
	for i in indices:
		main._on_cell_pressed(int(i))

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)

class_name OnlinePlay
extends Node

# Playing over the network: hosting, joining and leaving, the controls for it
# below the board, and the messages that keep everyone's board the same.
# Multiplayer.gd is the connection itself.
#
# Each message is one move, played here through the handlers a click would use
# with Main.applying_remote set, so that it isn't sent straight back. Someone who
# arrives later, or comes back, gets the whole game at once (see _snapshot).
# Main keeps whose side we're on and whether the game is paused, which decide
# who may move.

var main: Main

# (Host) True once a guest has joined and the online game is under way.
var mp_started := false

var mp_host_button: Button
var mp_join_button: Button
var mp_lobby_edit: LineEdit
var mp_copy_button: Button
var mp_leave_button: Button
var mp_status_label: Label
# The chevron that opens and closes the online-play controls.
var mp_toggle: Button

# Wire up the controls below the board, and the relay connection. Main's _ready calls this.
func setup(board_owner: Main) -> void:
	main = board_owner
	mp_host_button = main.get_node("VBox/MPRow/HostButton")
	mp_join_button = main.get_node("VBox/MPRow/JoinButton")
	mp_lobby_edit = main.get_node("VBox/MPRow/LobbyIdEdit")
	mp_copy_button = main.get_node("VBox/MPRow/CopyButton")
	mp_leave_button = main.get_node("VBox/MPRow/LeaveButton")
	mp_status_label = main.get_node("VBox/MPStatusLabel")
	mp_toggle = main.get_node("VBox/MPToggle")
	mp_toggle.toggled.connect(func(_open: bool): _refresh_mp_section())
	mp_host_button.pressed.connect(_on_host_pressed)
	mp_join_button.pressed.connect(_on_join_pressed)
	mp_copy_button.pressed.connect(_on_copy_pressed)
	mp_leave_button.pressed.connect(_on_leave_pressed)
	Multiplayer.joined.connect(_on_mp_joined)
	Multiplayer.presence_changed.connect(_on_mp_presence_changed)
	Multiplayer.sync_requested.connect(_on_mp_sync_requested)
	Multiplayer.message_received.connect(_on_mp_message)
	Multiplayer.connection_lost.connect(_on_mp_connection_lost)
	Multiplayer.ended.connect(_on_mp_disconnected)
	if not Multiplayer.is_relay_configured():
		mp_status_label.text = "Online play isn't set up yet: this build has no relay server."

# ---------------------------------------------------------------------------
# Multiplayer button / signal handlers
# ---------------------------------------------------------------------------

func _on_host_pressed() -> void:
	Multiplayer.host()
	_refresh_online()

func _on_join_pressed() -> void:
	var code := SessionLink.code_in(mp_lobby_edit.text)
	if code == "":
		mp_status_label.text = "Paste a game link or a room code first."
		return
	_join_room(code)

func _join_room(code: String) -> void:
	mp_lobby_edit.text = code
	Multiplayer.join(code)
	_refresh_online()

# Join the game in the page's address, if there's one there.
func _open_page_link() -> void:
	var code := SessionLink.page_code()
	if code == "":
		return
	if main.run_mode.is_active():
		SessionLink.set_page_code("")
		main._show_hint("Finish or abandon your run before joining an online game.")
		return
	main.tutorial.stop()
	main.puzzle.stop()
	mp_toggle.button_pressed = true
	_join_room(code)

func _on_copy_pressed() -> void:
	if not Multiplayer.is_in_room():
		return
	DisplayServer.clipboard_set(SessionLink.link_to(Multiplayer.room_code))
	mp_status_label.text = "Link copied. Send it to whoever you want to play."

func _on_leave_pressed() -> void:
	Multiplayer.leave()
	# Local teardown; _on_mp_disconnected will handle UI refresh.

# We have a place in the room, for the first time or again after our
# connection dropped or the page was reloaded.
func _on_mp_joined() -> void:
	main.is_net_host = Multiplayer.role == Multiplayer.HOST
	main.my_side = {Multiplayer.HOST: 1, Multiplayer.GUEST: 2}.get(Multiplayer.role, 0)
	mp_lobby_edit.text = Multiplayer.room_code
	main.mp_synced = main.is_net_host
	if not main.is_net_host:
		main.multiplayer_enabled = true
		_set_opponent_human()
	elif not mp_started:
		# After a reload, pick the game up where the page left it.
		var saved: Variant = Multiplayer.take_saved_game()
		if typeof(saved) == TYPE_DICTIONARY:
			mp_started = true
			main.multiplayer_enabled = true
			_apply_snapshot(saved)
			_save_online_game()
	_refresh_online()

func _on_mp_presence_changed() -> void:
	# The host will send its game again when it's back.
	if not Multiplayer.host_here:
		main.mp_synced = false
	_refresh_online()

func _on_mp_connection_lost() -> void:
	main.mp_synced = main.is_net_host
	_refresh_online()

# (Host) Someone arrived, or came back, and needs the game as it stands. The
# first guest to arrive starts it.
func _on_mp_sync_requested(id: int, _role: String) -> void:
	if not main.is_net_host:
		return
	if not mp_started:
		mp_started = true
		main.multiplayer_enabled = true
		_set_opponent_human()
		# Bring the board up from behind a dialog opened while waiting.
		main.new_game.config_dialog.hide()
		main.new_game._sync_ui_to_applied_state()
		main._on_reset_scores_pressed()
	Multiplayer.send_to(id, _snapshot())
	_refresh_online()

# Bring the online status, the pause and the controls up to date with the room.
func _refresh_online() -> void:
	var was_paused := main.mp_paused
	main.mp_paused = main.multiplayer_enabled and not (
		Multiplayer.is_in_room() and Multiplayer.host_here
		and Multiplayer.guest_seat == "here" and main.mp_synced)
	if Multiplayer.is_busy():
		mp_status_label.text = _online_status()
	# Don't leave a stopped game unexplained behind a closed chevron.
	if main.mp_paused and not was_paused:
		mp_toggle.button_pressed = true
	_update_mp_ui()
	main._refresh_turn_indicator()
	main._update_shift_ui()

func _online_status() -> String:
	match Multiplayer.state:
		Multiplayer.ConnState.CONNECTING:
			return "Connecting… (the server can take half a minute to wake up)"
		Multiplayer.ConnState.RECONNECTING:
			return "Connection lost. Reconnecting…"
		Multiplayer.ConnState.LEAVING:
			return "Leaving…"
	if main.is_net_host and not mp_started:
		return "Copy the link and share it. The first to open it plays O; anyone after that watches."
	var text: String
	if not Multiplayer.host_here:
		text = "X lost their connection. Waiting for them to come back…"
	elif Multiplayer.guest_seat == "away":
		text = "O lost their connection. Waiting for them to come back…"
	elif Multiplayer.guest_seat == "empty":
		if main.is_net_host:
			text = "O left. The next to open the link takes over."
		else:
			text = "O left. To take over, press Leave, then open the link again."
	elif not main.mp_synced:
		text = "Waiting for X. Their game has to be open on their screen."
	else:
		text = {1: "You are X.", 2: "You are O."}.get(main.my_side, "You're watching this game.")
	if Multiplayer.watching > 0:
		text = Lang.t(text) + Lang.t(" (%d watching)", Multiplayer.watching)
	return text

# A connected game is always person against person, so connecting switches
# the computer off, and leaves it off after disconnecting too: nobody gets a
# surprise CPU taking over their opponent's side mid-game.
func _set_opponent_human() -> void:
	main.ai_level = Main.Opponent.HUMAN
	main._ai_token += 1
	if main.new_game.opponent_option != null:
		main.new_game.opponent_option.select(main.new_game.opponent_option.get_item_index(Main.Opponent.HUMAN))

func _on_mp_disconnected(reason: String) -> void:
	main.multiplayer_enabled = false
	main.is_net_host = false
	main.my_side = 0
	main.mp_paused = false
	main.mp_synced = false
	mp_started = false
	main.mp_game = 0
	mp_status_label.text = reason
	# Don't let a dropped game go unexplained behind a closed chevron.
	mp_toggle.button_pressed = true
	_update_mp_ui()
	main._refresh_turn_indicator()
	main._update_shift_ui()

# ---------------------------------------------------------------------------
# Online snapshots
# ---------------------------------------------------------------------------
#
# The whole game in one message, for someone who wasn't here for the moves.

func _snapshot() -> Dictionary:
	return {
		"t": "snapshot",
		"g": main.mp_game,
		"settings": main._capture_settings(),
		"board": main.board,
		"tiles": main.tiles,
		"fires": main.fires.keys().map(func(i): return [i, main.fires[i][0]]),
		"stars": main.bonus_armed.keys().filter(func(i): return main.bonus_armed[i]),
		"player": main.current_player,
		"over": main.game_over,
		"winner": main.round_winner,
		"note": main.last_score_note,
		"shifts": [main.shifts_left[1], main.shifts_left[2]],
		"points": [main.round_points[1], main.round_points[2]],
		"scores": [main.scores[1], main.scores[2], main.scores["draw"]],
		# JSON would turn its number keys into text.
		"claimed": Marshalls.variant_to_base64(main.claimed_patterns),
		"paid": main.paid_shapes,
		"power_state": main.run_mode.item_bar.power_state(),
	}

# Put the game in `data`, which came from _snapshot by way of JSON, on the
# board. False if it isn't one.
func _apply_snapshot(data: Dictionary) -> bool:
	var raw: Variant = data.get("settings")
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var settings: Dictionary = raw.duplicate()
	settings.merge(main._capture_settings())
	var shapes: Variant = settings["pattern_config"]
	settings["pattern_config"] = main._sanitize_pattern_config(shapes if typeof(shapes) == TYPE_DICTIONARY else {})
	settings["ai_level"] = Main.Opponent.HUMAN

	# Start a game with those settings, then move it on to where theirs is.
	var was_applying := main.applying_remote
	main.applying_remote = true
	main._remote_bonus_indices = []
	main._remote_tiles = data.get("tiles")
	main._apply_settings(settings)
	main._remote_bonus_indices = null
	main._remote_tiles = null
	main.applying_remote = was_applying

	var marks := _ints(data.get("board"))
	var shifts := _ints(data.get("shifts"))
	var points := _ints(data.get("points"))
	var tally := _ints(data.get("scores"))
	if marks.size() != main.board.size() or shifts.size() != 2 or points.size() != 2 or tally.size() != 3:
		return false
	main.mp_game = int(data.get("g", 0))
	for i in range(marks.size()):
		main.board[i] = clampi(marks[i], 0, 2)
	main.fires = {}
	var burning: Variant = data.get("fires")
	for pair in burning if burning is Array else []:
		var fire := _ints(pair)
		if fire.size() == 2 and GameLogic.tile_at(main.tiles, fire[0]) == GameLogic.TILE_FIRE and main.board[fire[0]] != 0:
			main.fires[fire[0]] = [clampi(fire[1], 1, GameLogic.FIRE_TURNS), main.board[fire[0]]]
	main._refresh_cells()
	main._init_bonuses(_ints(data.get("stars")))
	main._refresh_bonus_icons()
	main.shifts_left = {1: shifts[0], 2: shifts[1]}
	main.round_points = {1: points[0], 2: points[1]}
	main.scores = {1: tally[0], 2: tally[1], "draw": tally[2]}
	main._show_scores()
	var claimed: Variant = Marshalls.base64_to_variant(str(data.get("claimed", "")))
	if typeof(claimed) == TYPE_DICTIONARY and claimed.has_all([1, 2]):
		main.claimed_patterns = claimed
	main.paid_shapes = main._clean_paid(data.get("paid"))
	main.run_mode.item_bar.restore_power_state(data.get("power_state"))
	main.last_score_note = str(data.get("note", ""))
	main.current_player = 2 if int(data.get("player", 1)) == 2 else 1
	main.game_over = bool(data.get("over", false))
	if main.game_over:
		main._show_round_result(int(data.get("winner", -1)))
	else:
		main._update_status()
		main._update_shift_ui()
		main._update_points_ui()
		main._refresh_turn_indicator()
	return true

# The whole numbers in a JSON array, which has them as floats.
func _ints(raw: Variant) -> Array:
	return raw.map(func(v): return int(v)) if raw is Array else []

# The host's game is the only one that counts, so keep it safe from a reload.
func _save_online_game() -> void:
	if main.multiplayer_enabled and main.is_net_host:
		Multiplayer.save_game(_snapshot())

# Whether a move from the host or the guest belongs on our board: it's for this
# game, and it's their turn.
func _is_their_move(data: Dictionary, from_host: bool) -> bool:
	return main.mp_synced and int(data.get("g", -1)) == main.mp_game and main.current_player == (1 if from_host else 2)

# Handle a message from the host or the guest. Each message describes one user
# action; we re-apply it locally with `applying_remote=true` so the same
# handlers run but don't echo the action back over the network.
func _on_mp_message(data: Variant, from_host: bool) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	main.applying_remote = true
	var t := str(data.get("t", ""))
	match t:
		"click":
			var i := int(data.get("i", -1))
			if i >= 0 and i < main.cells.size() and _is_their_move(data, from_host):
				main._on_cell_pressed(i)
		"shift":
			var d := str(data.get("d", ""))
			if d in ["up", "down", "left", "right"] and _is_their_move(data, from_host):
				main._on_shift(d)
		"snapshot":
			if from_host:
				main.mp_synced = _apply_snapshot(data)
				_refresh_online()
		"new_game":
			# Only the host starts games.
			if from_host:
				main.mp_game = int(data.get("g", 0))
				var gm := int(data.get("grid_mode", main.grid_mode))
				var idx: int = main.new_game.grid_size_option.get_item_index(gm)
				if idx >= 0:
					main.new_game.grid_size_option.select(idx)
				main.new_game.mnk_m_spin.value = float(int(data.get("mnk_m", int(main.new_game.mnk_m_spin.value))))
				main.new_game.mnk_n_spin.value = float(int(data.get("mnk_n", int(main.new_game.mnk_n_spin.value))))
				main.new_game.mnk_k_spin.value = float(int(data.get("mnk_k", int(main.new_game.mnk_k_spin.value))))
				main.new_game.shift_limit_spin.value = float(int(data.get("max_shifts", main.max_shifts)))
				var bm := int(data.get("bonus_mode", main.bonus_mode))
				var bidx: int = main.new_game.bonus_option.get_item_index(bm)
				if bidx >= 0:
					main.new_game.bonus_option.select(bidx)
				main.new_game.arrows_end_turn_checkbox.button_pressed = bool(data.get("arrows_end_turn", main.arrows_end_turn))
				main.arrows_end_turn = main.new_game.arrows_end_turn_checkbox.button_pressed
				# A host on an older version doesn't say, and pays.
				main.new_game.rebuilt_pays_checkbox.button_pressed = bool(data.get("rebuilt_pays", true))
				# Win conditions: adopt the host's rule set verbatim, then push
				# it onto our dialog controls so _read_win_rule_settings (run
				# from _on_restart_pressed just below) reads back the same
				# values rather than whatever this machine had selected.
				var wm := int(data.get("win_mode", main.win_mode))
				var widx: int = main.new_game.win_mode_option.get_item_index(wm)
				if widx >= 0:
					main.new_game.win_mode_option.select(widx)
				main.new_game.points_target_spin.value = float(int(data.get("points_target", main.points_target)))
				main.new_game.notakto_boards_spin.value = float(int(data.get("notakto_boards", 1)))
				var raw_cfg: Variant = data.get("pattern_config", null)
				if typeof(raw_cfg) == TYPE_DICTIONARY:
					main.pattern_config = main._sanitize_pattern_config(raw_cfg)
				main.new_game._sync_pattern_controls_to_config()
				main.new_game._refresh_mnk_row_visibility()
				# Copy the host's rolled ★ indices so _on_restart_pressed uses
				# them verbatim instead of rolling new ones on our end. Without
				# this the RANDOM mode would produce different patterns on each
				# machine.
				var raw_indices: Variant = data.get("bonus_indices", null)
				if raw_indices is Array:
					var copied: Array = []
					for v in raw_indices:
						copied.append(int(v))
					main._remote_bonus_indices = copied
				else:
					main._remote_bonus_indices = null
				# The same goes for the special tiles.
				main.new_game._show_tile_counts(data.get("tile_counts"))
				main.new_game._show_powers(data.get("powers"))
				main._remote_tiles = data.get("tiles")
				main._on_restart_pressed()
				main._remote_bonus_indices = null
				main._remote_tiles = null
		"item":
			if _is_their_move(data, from_host):
				main.run_mode.item_bar.play_remote_item(data)
		"reset_scores":
			# Only zero the scores here — don't trigger a full New Game.
			# The host is about to (or just did) send a separate "new_game"
			# message with the freshly-rolled bonus indices, and we need to
			# wait for that so the client applies the host's pattern rather
			# than rolling its own.
			if from_host:
				main.scores = {1: 0, 2: 0, "draw": 0}
				main._show_scores()
	main.applying_remote = false

# Update enabled/disabled state for every multiplayer-affected control.
# Online play stays folded away behind its chevron until it's wanted.
func _refresh_mp_section() -> void:
	# Nor is there room or use for it during a puzzle.
	var run_active := main.run_mode.is_active() or main.puzzle.active
	var open := mp_toggle.button_pressed
	mp_toggle.visible = not run_active
	mp_toggle.text = ("▼" if open else "▶") + Lang.t(" Online play")
	main.get_node("%MPRow").visible = open and not run_active
	mp_status_label.visible = open and not run_active
	if main.layout != null:
		main.layout.queue_fit()

func _update_mp_ui() -> void:
	if mp_host_button == null:
		return
	var plugin_ok: bool = Multiplayer.is_relay_configured()
	var in_lobby: bool = main.multiplayer_enabled or Multiplayer.is_busy()
	var teaching := main.tutorial.active or main.puzzle.active
	var run_active := main.run_mode.is_active()
	# Multiplayer is off-limits during a run, so its controls step aside and
	# leave the room to the run bar.
	_refresh_mp_section()
	# A run is single-player, so hosting or joining waits until it's over.
	mp_host_button.disabled = (not plugin_ok) or in_lobby or run_active or teaching
	mp_join_button.disabled = (not plugin_ok) or in_lobby or run_active or teaching
	mp_lobby_edit.editable = not in_lobby
	mp_leave_button.disabled = not in_lobby
	mp_copy_button.disabled = not Multiplayer.is_in_room()
	# When connected as the non-host, lock all rule-setting controls — only
	# the host decides grid size, arrow rules, etc.
	var client_locked: bool = main.multiplayer_enabled and not main.is_net_host
	main.new_game._refresh_rule_locks()
	if main.new_game.mnk_m_spin != null:
		main.new_game.mnk_m_spin.editable = not client_locked
		main.new_game.mnk_n_spin.editable = not client_locked
		main.new_game.mnk_k_spin.editable = not client_locked
	if main.new_game.preset_option != null:
		main.new_game.preset_option.disabled = client_locked
	# Owns the points-target spinbox's editable state (it also depends on the
	# selected win mode), so run it after the lock flags above.
	main.new_game._refresh_win_rule_visibility()
	# A connected game is always two people, so the opponent can't be changed.
	if main.new_game.opponent_option != null:
		main.new_game.opponent_option.disabled = main.multiplayer_enabled
	main.get_node("%RestartButton").disabled = client_locked or run_active or teaching
	main.get_node("%ResetScoresButton").disabled = client_locked or run_active or teaching
	main.run_mode.update_run_button(in_lobby)

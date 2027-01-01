class_name RunItems
extends Node

# The item bar: what each side holds, aiming an item at the board, and what each
# one does. Runs have items, and so can free play and online games (the powers
# picked in the New Game dialog, see Main.powers), for both sides, the computer's
# included.

var run_mode: RunController
var main: Main
# The run in progress, or null.
var run: RunState:
	get: return run_mode.run

# True once the item bar has had an item in it this round.
var _bar_kept := false
# The item waiting for the player to pick a mark, or "".
var _targeting_item := ""
# Swap's first pick (one of your marks) while it waits for the second, or -1.
var _swap_from := -1
# What each side has left of the items free play hands out (see Main.powers).
var _free_items: Dictionary = {1: {}, 2: {}}
# The cell a Nudge has picked, waiting for an arrow to slide its row or
# column, or -1.
var _nudge_cell := -1
var items_row: HFlowContainer
# Height of an item button, and so of the item bar.
const ITEM_BUTTON_HEIGHT := 40
# Where the computer means to put the first mark of a Double Move, or -1.
var _ai_plan := -1

# Called from RunController's setup.
func setup(controller: RunController) -> void:
	run_mode = controller
	main = controller.main
	items_row = main.get_node("VBox/ItemsRow")

# The items `player` holds, id -> how many. In a run only you have any.
func _items_of(player: int) -> Dictionary:
	if run == null:
		return _free_items.get(player, {})
	return run.items if player == RunState.PLAYER else {}

func _item_count(id: String) -> int:
	return int(_items_of(main.current_player).get(id, 0))

# Use up one of the current player's `id`. False if they have none.
func _spend_item(id: String) -> bool:
	if run != null:
		return run.use_item(id)
	var held := _items_of(main.current_player)
	var n := int(held.get(id, 0))
	if n > 1:
		held[id] = n - 1
	else:
		held.erase(id)
	return n > 0

# The side that isn't on move: whose marks an Eraser or Convert takes.
func _them() -> int:
	return 3 - main.current_player

# Whose items the item bar shows: yours against the computer or online, and
# whoever's turn it is when two people share the screen.
func _bar_player() -> int:
	if main.multiplayer_enabled:
		return main.my_side if main.my_side != 0 else main.current_player
	return main.current_player if main.ai_level == Main.Opponent.HUMAN and run == null else 3 - main.ai_side

# True when the person at this screen is on move, and so can use an item.
func _can_use_items() -> bool:
	if main.game_over or main._is_ai_turn():
		return false
	if main.multiplayer_enabled:
		return main.current_player == main.my_side and not main.mp_paused
	return true

# What power `id` does, worded for a game between any two players.
static func power_text(id: String) -> String:
	var info: Dictionary = RunState.ITEMS[id] if RunState.ITEMS.has(id) else RunState.RELICS[id]
	return String(info["text"]).replace("the computer's", "your opponent's")

# What's left of the free-play powers, for an online game's snapshot or Undo, and
# putting it back from one that came by way of JSON.
func power_state() -> Dictionary:
	return {
		"items": [_free_items[1], _free_items[2]],
		"anchored": [run_mode._anchored.has(1), run_mode._anchored.has(2)],
		"extra": run_mode._extra_placements,
		"strike": run_mode._strike_due,
	}

func restore_power_state(raw: Variant) -> void:
	if not raw is Dictionary:
		return
	var items: Variant = raw.get("items")
	var anchored: Variant = raw.get("anchored")
	if not items is Array or items.size() != 2 or not anchored is Array or anchored.size() != 2:
		return
	run_mode._anchored = {}
	for player in [1, 2]:
		var held: Dictionary = {}
		if items[player - 1] is Dictionary:
			for id in RunState.ITEMS:
				var n := int(items[player - 1].get(id, 0))
				if n > 0:
					held[id] = n
		_free_items[player] = held
		if anchored[player - 1]:
			run_mode._anchored[player] = true
	run_mode._extra_placements = maxi(0, int(raw.get("extra", 0)))
	run_mode._strike_due = bool(raw.get("strike", false))
	_ai_plan = -1

# Whether item `id` would do anything right now.
func _item_usable(id: String) -> bool:
	match id:
		"eraser", "convert":
			return main.board.has(_them())
		"rotate":
			return main.grid_cols == main.grid_rows
		"pin":
			for i in range(main.board.size()):
				if _takes_aim(id, i):
					return true
			return false
		"swap":
			return main.board.has(1) and main.board.has(2)
		"nudge":
			return main.board.has(1) or main.board.has(2)
	return true

# Whose marks item `id` is aimed at: "theirs", "mine", "swap" or "cell".
func _aim_of(id: String) -> String:
	return String(RunState.ITEMS[id].get("aim", "theirs"))

# True when aimed item `id` would take a click on `index` right now: one of
# the other side's marks you can see, or for Pin one of your marks on plain ground. Swap
# wants one of your marks first, then one of theirs; Nudge takes any cell that
# can hold a mark.
func _takes_aim(id: String, index: int) -> bool:
	var piece := int(main.board[index])
	var aim := _aim_of(id)
	if aim == "cell":
		return GameLogic.is_open(main.tiles, index)
	if aim == "mine":
		return piece == main.current_player and GameLogic.tile_at(main.tiles, index) == ""
	if aim == "swap" and _swap_from < 0:
		return piece == main.current_player
	return piece == _them() and not main.cells[index].fogged

# What the status line asks for while an item is aimed.
func _aim_prompt() -> String:
	match _aim_of(_targeting_item):
		"mine":
			return "pick one of your marks"
		"swap":
			if _swap_from >= 0:
				return Lang.t("pick one of %s's marks to trade with", ("X" if _them() == 1 else "O"))
			return "pick one of your marks to trade"
		"cell":
			if _nudge_cell >= 0:
				return "now press an arrow"
			return "pick a cell to slide its row or column"
	return Lang.t("pick one of %s's marks", ("X" if _them() == 1 else "O"))

# Outline the cells the aimed item takes a click on, in the color of whose
# mark it is, and switch every other cell off. Swap's first pick stays lit,
# and clicking it again takes it back. Nudge takes a click anywhere, so
# rather than outline everything it lights up the row and column through
# its pick: the lines an arrow can now slide.
func _show_targets() -> void:
	main._refresh_cells()
	main._refresh_bonus_icons()
	var nudging := _aim_of(_targeting_item) == "cell"
	for i in range(main.cells.size()):
		var target := _takes_aim(_targeting_item, i) or i == _swap_from
		main.cells[i].disabled = not target
		if not target:
			continue
		if not nudging:
			main.cells[i].set_target(true, int(main.board[i]))
		elif _nudge_cell >= 0 and (i / main.grid_cols == _nudge_cell / main.grid_cols
				or i % main.grid_cols == _nudge_cell % main.grid_cols):
			main.cells[i].set_target(true, main.current_player)

func _on_item_pressed(id: String) -> void:
	if not _can_use_items():
		return
	# Pressing the item you're aiming cancels it.
	if _targeting_item == id:
		_cancel_targeting()
		main._update_status()
		update_items_ui()
		return
	if _item_count(id) <= 0 or not _item_usable(id):
		return
	_cancel_targeting()
	if bool(RunState.ITEMS[id]["target"]):
		# Wait for a click on a mark the item can take; only those cells take
		# clicks, and they're outlined so they stand out.
		_targeting_item = id
		_show_targets()
		main._update_status()
		update_items_ui()
		return
	_play_item(id)

# The click that an aimed item (Eraser, Convert, Pin, Swap) was waiting for.
func _use_targeted_item(index: int) -> void:
	var id := _targeting_item
	if not _can_use_items():
		return
	# Swap's first pick, clicked again: take it back.
	if _aim_of(id) == "swap" and index == _swap_from:
		_swap_from = -1
		_show_targets()
		main._update_status()
		return
	# Anything the item can't take isn't a target (a mark hidden by fog
	# included); keep waiting.
	if not _takes_aim(id, index):
		return
	# Nudge: pick the cell (clicking it again takes it back), then wait for
	# an arrow; see take_shift.
	if _aim_of(id) == "cell":
		_nudge_cell = -1 if index == _nudge_cell else index
		_show_targets()
		main._update_status()
		main._update_shift_ui()
		return
	if _aim_of(id) == "swap" and _swap_from < 0:
		_swap_from = index
		_show_targets()
		main._update_status()
		return
	_play_item(id, index, _swap_from)

# Use up one of the current player's `id` and do what it does. `index` is the
# cell it's aimed at, `from` is Swap's first pick and `direction` Nudge's
# arrow. The turn carries on, but most items can complete shapes.
func _play_item(id: String, index: int = -1, from: int = -1, direction: String = "") -> void:
	_targeting_item = ""
	_swap_from = -1
	_nudge_cell = -1
	if _item_count(id) > 0:
		main.remember_position()
	if not _spend_item(id):
		main._refresh_cells()
		main._refresh_bonus_icons()
		main._update_shift_ui()
		return
	if main.multiplayer_enabled and not main.applying_remote:
		Multiplayer.send({"t": "item", "id": id, "i": index, "from": from, "d": direction, "g": main.mp_game})
	var me: int = main.current_player
	var before: Array = main.board.duplicate()
	match id:
		"double_move":
			run_mode._extra_placements += 1
			main._update_status()
			update_items_ui()
			main.online._save_online_game()
			run_mode.save_board()
			return
		"rotate":
			main.board = GameLogic.rotate_board(main.board, main.grid_cols, main.tiles)
			var trips := BoardMotion.rotate_moves(before, main.grid_cols, main.tiles)
			main.carry_claims(BoardMotion.moved_cells(trips))
			main._refresh_cells()
			main.board_fx.play_rotate(before, trips, main.grid_cols)
		"nudge":
			run_mode._last_placement = -1
			main.slide_board(direction, false, index)
		"eraser":
			main.board[index] = 0
			main._refresh_cells()
			main.board_fx.play_erase(before, index)
		"convert":
			main.board[index] = me
			main._refresh_cells()
			main.board_fx.play_flip(before, index, _them(), me)
			main.placed_cell = index
		"swap":
			main.board[from] = _them()
			main.board[index] = me
			main.carry_claims({from: index, index: from})
			main._refresh_cells()
			main.board_fx.play_swap(before, from, index)
			main.placed_cell = index
		"pin":
			main._refresh_cells()
			run_mode._bolt(index)
	main._refresh_bonus_icons()
	# Not `by_shift` for a Nudge: Momentum gives back an arrow, and none was
	# spent.
	main._resolve_board(false)
	main.online._save_online_game()

# Have the computer use one of its free-play items, if one would help. It's
# still its turn afterwards, so it gets to think again: about another item, or
# its move. `pause` is as in AIPlayer.think_move.
func ai_use_item(state: Dictionary, pause: Callable) -> bool:
	# Half way through a double turn, just finish it.
	if run != null or run_mode._extra_placements > 0:
		return false
	var use := await AIPlayer.think_item(state, _items_of(main.current_player), main.ai_rng, pause)
	if use.is_empty():
		return false
	var id := String(use["id"])
	_ai_plan = int(use.get("then", -1))
	main._pending_notes.append(Lang.t("%s used %s", ["X" if main.current_player == 1 else "O", RunState.ITEMS[id]["name"]]))
	_play_item(id, int(use.get("index", -1)), int(use.get("from", -1)), String(use.get("dir", "")))
	# The others settle the board, which has the computer move again.
	if id == "double_move":
		main._maybe_schedule_ai()
	return true

# The first mark of the Double Move the computer has just used, or {}.
func ai_planned_move() -> Dictionary:
	var cell := _ai_plan
	_ai_plan = -1
	if cell < 0 or cell >= main.board.size() or int(main.board[cell]) != 0:
		return {}
	return {"type": "place", "index": cell}

# An item the other side of an online game has used, checked as if it were
# picked here: only what they hold, on a target it can take.
func play_remote_item(data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	var index := int(data.get("i", -1))
	var from := int(data.get("from", -1))
	var direction := str(data.get("d", ""))
	if not RunState.ITEMS.has(id) or _item_count(id) <= 0 or not _item_usable(id):
		return
	if bool(RunState.ITEMS[id]["target"]):
		if index < 0 or index >= main.board.size():
			return
		if id == "swap":
			if from < 0 or from >= main.board.size() or int(main.board[from]) != main.current_player:
				return
			_swap_from = from
		var fits := _takes_aim(id, index)
		_swap_from = -1
		if not fits or (id == "nudge" and not GameLogic.SHIFT_DIRECTIONS.has(direction)):
			return
	_play_item(id, index, from, direction)

# Stop waiting for an item's target and put the board's clicks back to normal.
func _cancel_targeting() -> void:
	if _targeting_item == "":
		return
	var was_nudging := _nudge_cell >= 0
	_targeting_item = ""
	_swap_from = -1
	_nudge_cell = -1
	# The arrows were on for the Nudge; put them back as the turn has them.
	if was_nudging:
		main._update_shift_ui()
	if main.cells.size() == main.board.size():
		main._refresh_cells()
		main._refresh_bonus_icons()

# Escape: stop aiming, as pressing the item again does. False if none is.
func put_item_away() -> bool:
	if _targeting_item == "":
		return false
	_on_item_pressed(_targeting_item)
	return true

# Rebuild the item bar: one button per item held, usable on your turn. Main
# calls this whenever the arrows' state changes, since both follow the turn.
func update_items_ui() -> void:
	if items_row == null:
		return
	for child in items_row.get_children():
		items_row.remove_child(child)
		child.queue_free()
	# Once it has shown items the bar keeps its height for the round, even with
	# nothing left in it: hiding it then would shift the board mid-round.
	var player := _bar_player()
	var held := _items_of(player)
	_bar_kept = _bar_kept or run != null and not held.is_empty()
	var shown := _bar_kept if run != null else not main.powers.is_empty()
	if items_row.visible != shown and main.layout != null:
		main.layout.queue_fit()
	items_row.visible = shown
	var height := ScreenLayout.TOUCH_HEIGHT if main.layout != null and main.layout.compact else ITEM_BUTTON_HEIGHT
	items_row.custom_minimum_size = Vector2(0, height)
	var my_turn: bool = _can_use_items() and main.current_player == player
	for id in held:
		var info: Dictionary = RunState.ITEMS[id]
		var b := Button.new()
		b.text = Lang.t("%s ×%d", [info["name"], int(held[id])])
		if _targeting_item == id:
			b.text = Lang.t("Cancel %s", info["name"])
		RunIcon.put_on(b, id, 22)
		b.tooltip_text = String(info["text"]) if run != null else power_text(id)
		b.custom_minimum_size = Vector2(0, height)
		b.add_theme_font_size_override("font_size", main.layout.text_px(17))
		b.disabled = not my_turn or not _item_usable(id)
		b.pressed.connect(_on_item_pressed.bind(id))
		items_row.add_child(b)
	# The relics that are on in free play just work; say which they are.
	var always: Array = main.powers.keys().filter(func(id): return run == null and RunState.RELICS.has(id))
	if not always.is_empty():
		var label := Label.new()
		label.text = Lang.t("On: %s", Lang.list(always.map(func(id): return RunState.RELICS[id]["name"])))
		label.tooltip_text = "\n".join(always.map(func(id): return Lang.t("%s: %s", [RunState.RELICS[id]["name"], power_text(id)])))
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.custom_minimum_size.y = height
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", main.layout.text_px(16) if main.layout != null else 16)
		label.add_theme_color_override("font_color", RunReadout.RULE_COLORS["Relic"])
		items_row.add_child(label)

# True while an item is waiting to be aimed at a square.
func is_aiming() -> bool:
	return _targeting_item != ""

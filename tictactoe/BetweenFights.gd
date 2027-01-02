class_name BetweenFights
extends Node

# What happens between a run's fights: picking a reward, then the map, then the
# shop, event or rest you chose. RunState has what each of them does; this shows
# it, and passes your choice on. The dialogs and the map are on the RunMode node.

var run_mode: RunController
var main: Main
# The run in progress, or null.
var run: RunState:
	get: return run_mode.run

# True while the reward screen is up, so taking or skipping happens once.
var _reward_open := false
var reward_dialog: AcceptDialog
var reward_intro_label: Label
var reward_cards: BoxContainer
# What's next, under the cards: icons, with the rest behind a Details button.
var reward_next: PanelContainer
var reward_details: Label

# ---- The map, and its shops, events and rests ----
var map_overlay: Control
# Your hearts and coins: the map covers the run bar.
var map_purse: Label
var map_hint: Label
var map_road: Control
var map_legend: HFlowContainer
var map_close_button: Button
var run_map_button: Button
const MapIconScript = preload("res://MapIcon.gd")
# Height between one stop on the road and the next, and the height the map
# screen needs besides the road (title, purse, hint, legend, button, margins).
const MAP_STEP_MIN := 54.0
const MAP_STEP_MAX := 90.0
const MAP_CHROME := 205.0
const MAP_CHROME_COMPACT := 290.0
# True while the map is waiting for you to pick where to go.
var _choosing := false
# The shop / event / rest screen, and what it's showing.
var node_dialog: AcceptDialog
var node_text: Label
var node_options: VBoxContainer
var _node_open := false
var _node_kind := ""
var _event_id := ""
# True once an event or rest choice has been made, so it can't be made twice.
var _node_done := false
const COIN_COLOR := Color(1.0, 0.85, 0.35)
const DIM_COLOR := Color(0.75, 0.75, 0.82)

# Called from RunController's setup.
func setup(controller: RunController) -> void:
	run_mode = controller
	main = controller.main
	reward_dialog = run_mode.get_node("RewardDialog")
	reward_intro_label = run_mode.get_node("RewardDialog/RewardBox/RewardIntroLabel")
	reward_cards = run_mode.get_node("RewardDialog/RewardBox/RewardCards")
	reward_intro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward_intro_label.add_theme_color_override("font_color", COIN_COLOR)
	reward_next = PanelContainer.new()
	reward_next.name = "RewardNext"
	run_mode.get_node("RewardDialog/RewardBox").add_child(reward_next)
	# The dialog's own button is Skip; closing it skips too, so the run can't
	# get stuck behind a dismissed reward screen.
	run_mode._let_scroll(reward_dialog, run_mode.get_node("RewardDialog/RewardBox"))
	reward_dialog.confirmed.connect(_skip_reward)
	reward_dialog.canceled.connect(_skip_reward)

	# The map and its stops.
	map_overlay = run_mode.get_node("MapOverlay")
	map_purse = run_mode.get_node("MapOverlay/MapCenter/MapPanel/MapBox/MapPurse")
	map_hint = run_mode.get_node("MapOverlay/MapCenter/MapPanel/MapBox/MapHint")
	map_road = run_mode.get_node("MapOverlay/MapCenter/MapPanel/MapBox/MapRoad")
	map_road.stop_pressed.connect(_on_map_node_pressed)
	map_legend = run_mode.get_node("MapOverlay/MapCenter/MapPanel/MapBox/MapLegend")
	map_close_button = run_mode.get_node("MapOverlay/MapCenter/MapPanel/MapBox/MapCloseButton")
	map_close_button.pressed.connect(_on_map_closed)
	# A solid panel, so the game behind doesn't show through the road.
	var map_style := StyleBoxFlat.new()
	map_style.bg_color = Color(0.11, 0.11, 0.15)
	map_style.border_color = Color(0.34, 0.34, 0.44)
	map_style.set_border_width_all(1)
	map_style.set_corner_radius_all(12)
	map_style.set_content_margin_all(18)
	run_mode.get_node("MapOverlay/MapCenter/MapPanel").add_theme_stylebox_override("panel", map_style)
	run_map_button = main.get_node("VBox/RunRow/RunMapButton")
	run_map_button.pressed.connect(_show_map.bind(false))
	node_dialog = run_mode.get_node("NodeDialog")
	node_text = run_mode.get_node("NodeDialog/NodeBox/NodeTextLabel")
	node_options = run_mode.get_node("NodeDialog/NodeBox/NodeOptions")
	# Leaving (the dialog's button, or closing it) moves on down the road.
	run_mode._let_scroll(node_dialog, run_mode.get_node("NodeDialog/NodeBox"))
	node_dialog.confirmed.connect(_on_node_left)
	node_dialog.canceled.connect(_on_node_left)

# The next fight on the road (not an elite).
func _next_fight_spec() -> Dictionary:
	return run.round_spec(run.next_round())

# ---- Rewards ----

# The "choose a reward" screen after a round won: one card per offer, each
# with a Take button. The dialog's own button skips.
func _show_rewards(again: bool = false) -> void:
	var next := _next_fight_spec()
	if again:
		reward_dialog.title = "Choose one more"
	elif run.in_elite:
		reward_dialog.title = "Elite beaten! Choose two rewards"
	else:
		reward_dialog.title = "Round won! Choose a reward"
	# Just what the win paid; the cards and icons say the rest.
	var paid: Array = []
	if run.last_coins > 0 and not again:
		paid.append(Lang.t("+%d coin%s · you have %d", [run.last_coins, "" if run.last_coins == 1 else "s", run.coins]))
	if not again:
		paid.append_array(run.last_perks)
	reward_intro_label.text = "\n".join(paid.map(func(line): return Lang.t(line)))
	reward_intro_label.visible = not paid.is_empty()
	for child in reward_cards.get_children():
		reward_cards.remove_child(child)
		child.queue_free()
	# Side by side, or stacked on a phone.
	reward_cards.vertical = main.layout.compact
	for i in range(run.offers.size()):
		reward_cards.add_child(_make_reward_card(i, run.offers[i], next))
	_show_next(next)
	_reward_open = true
	run_mode._save_run("rewards")
	main.layout.popup(reward_dialog)
	# Enter shouldn't skip the reward by accident, so start on the first one.
	if reward_cards.get_child_count() > 0:
		reward_cards.get_child(0).find_children("*", "Button", true, false)[0].grab_focus()

# The next fight at a glance: the board and the computer in a line, what each
# side scores as diagrams, and a chip for each kind of tile and any twist.
# Details has it all in words.
func _show_next(next: Dictionary) -> void:
	next = run._tuned(next)
	for child in reward_next.get_children():
		reward_next.remove_child(child)
		child.queue_free()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	reward_next.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	reward_next.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	if next.has("icon"):
		head.add_child(RunIcon.make(String(next["icon"]), 32))
	var place := Lang.t("Next: %s (endless %d)", [next["name"], run.endless_wins() + 1]) if run.endless \
		else Lang.t("Next: %s (%d of %d)", [next["name"], run.round_number(), run.round_count()])
	var title := _small_label(place, 18, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	var more := Button.new()
	more.name = "RewardDetails"
	more.text = "Details"
	more.toggle_mode = true
	more.add_theme_font_size_override("font_size", main.layout.text_px(16))
	more.custom_minimum_size = Vector2(84, ScreenLayout.TOUCH_HEIGHT if main.layout.compact else 34)
	head.add_child(more)
	var goal := Lang.t("first to %d", next["target"]) if RunState.computer_target(next) == int(next["target"]) \
		else Lang.t("you need %d, CPU %d", [next["target"], RunState.computer_target(next)])
	box.add_child(_small_label(Lang.t("%dx%d · %d in a row · %s · %s computer", [next["cols"], next["rows"], next["k"],
		goal, AIPlayer.NAMES.get(int(next["ai"]), "?")]), 16, DIM_COLOR))
	if RunState.head_marks_text(next) != "":
		box.add_child(_small_label(RunState.head_marks_text(next), 16, Main.CellScript.color_o))

	for side in [["You", Main.CellScript.color_x, run.player_shape_config(next), run.player_arrows(next)],
			["CPU", Main.CellScript.color_o, run.computer_shape_config(next), run.enemy_arrows(next)]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var who := _small_label(side[0], 16, side[1])
		who.custom_minimum_size.x = RunReadout.CAPTION_WIDTH
		row.add_child(who)
		var arrows := _small_label("▲ %d" % side[3], 16, side[1])
		arrows.tooltip_text = "Arrow uses"
		arrows.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(arrows)
		var shapes := HFlowContainer.new()
		shapes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shapes.add_theme_constant_override("h_separation", 10)
		row.add_child(shapes)
		run_mode.readout._fill_shapes(shapes, run_mode.readout._shape_points(side[2]), 24, 15, side[0] == "CPU", false)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	var tiles := RunState.terrain_counts(next)
	for kind in tiles:
		chips.add_child(_tile_chip(kind, int(tiles[kind])))
	var twist := run.rival_for(next)
	var rule := run.boss_rule_for(next)
	if twist != "":
		chips.add_child(run_mode.readout._make_chip(run_mode.readout._rule_entry("Rival", twist, RunState.RIVALS[twist])))
	elif String(next.get("rival", "")) == "random":
		chips.add_child(run_mode.readout._make_chip({"group": "Rival", "name": "Rival: ?", "text": "Depends on the road you take."}))
	if rule != "":
		chips.add_child(run_mode.readout._make_chip(run_mode.readout._rule_entry("Boss rule", rule, RunState.BOSS_RULES[rule])))
	if chips.get_child_count() > 0:
		box.add_child(chips)

	reward_details = _small_label(run.describe(next), 16, DIM_COLOR)
	reward_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reward_details.custom_minimum_size.x = 440
	reward_details.visible = false
	box.add_child(reward_details)
	more.toggled.connect(func(on: bool):
		reward_details.visible = on
		main.layout.refit(reward_dialog))

func _small_label(text: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", main.layout.text_px(px))
	label.add_theme_color_override("font_color", color)
	return label

# A tile as it looks on the board, and how many there'll be.
func _tile_chip(kind: String, count: int) -> Control:
	var look: Dictionary = Main.CellScript.TILE_LOOKS.get(kind, {"bg": Color(0, 0, 0, 0), "border": Color(0.34, 0.34, 0.42)})
	var chip := HBoxContainer.new()
	chip.tooltip_text = Lang.t("%s: %s", [GameLogic.TILE_NAMES[kind], GameLogic.TILE_TEXT[kind]])
	var swatch := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = look["bg"]
	style.border_color = look["border"]
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	swatch.add_theme_stylebox_override("panel", style)
	swatch.custom_minimum_size = Vector2(24, 24)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(swatch)
	var label := _small_label(Lang.t("%s ×%d", [GameLogic.TILE_NAMES[kind], count]), 16, DIM_COLOR)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_child(label)
	return chip

# One reward card: a diagram for shape rewards, the headline, what it does,
# and a Take button. On a phone it's a row, with the button on the right.
func _make_reward_card(index: int, reward: Dictionary, next: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var row: bool = main.layout.compact
	panel.custom_minimum_size = Vector2(ScreenLayout.COMPACT_CONTENT if row else 180, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.17, 0.22)
	style.border_color = Color(0.36, 0.36, 0.46)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := BoxContainer.new()
	box.vertical = not row
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	box.add_child(_reward_picture(reward, 52, row))

	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2 if row else 8)
	box.add_child(words)

	var title := Label.new()
	title.text = RunState.reward_title(reward)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if row else HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(160 if row else 205, 0)
	title.add_theme_font_size_override("font_size", main.layout.text_px(18))
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	words.add_child(title)

	var desc := Label.new()
	desc.text = run.reward_text(reward, next)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(160 if row else 205, 0)
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", main.layout.text_px(16))
	words.add_child(desc)

	var take := Button.new()
	take.text = "Take"
	take.add_theme_font_size_override("font_size", main.layout.text_px(18))
	if row:
		take.custom_minimum_size = Vector2(76, 0)
	take.pressed.connect(_take_reward.bind(index))
	box.add_child(take)
	return panel

# What a reward looks like: a shape's diagram, or the picture of a relic, item,
# curse or heart. A bargain is all three of its parts, smaller, one above the
# other if `stacked`.
func _reward_picture(reward: Dictionary, px: int, stacked := false) -> Control:
	var kind := String(reward.get("kind", ""))
	if Main.PATTERN_DIAGRAMS.has(kind):
		var icon := Control.new()
		icon.set_script(RunController.PatternIconScript)
		icon.custom_minimum_size = Vector2(px, px)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.setup(3, 3, Main.PATTERN_DIAGRAMS[kind])
		return icon
	if String(reward["type"]) == "bargain":
		var parts := BoxContainer.new()
		parts.vertical = stacked
		parts.alignment = BoxContainer.ALIGNMENT_CENTER
		parts.custom_minimum_size.x = px if stacked else 0
		parts.add_theme_constant_override("separation", 8)
		for part in reward["rewards"] + [{"type": "cleanse", "curse": reward["curse"]}]:
			parts.add_child(_reward_picture(part, int(px * 0.7)))
		return parts
	return RunIcon.make(String(reward.get("id", reward.get("curse", "heart"))), px)

func _take_reward(index: int) -> void:
	if not _reward_open or run == null:
		return
	run.take_offer(index)
	run_mode.update_run_ui()
	# After an elite there's a second pick to make.
	if not run.offers.is_empty():
		_show_rewards(true)
		return
	_reward_open = false
	reward_dialog.hide()
	_after_rewards()

func _skip_reward() -> void:
	if not _reward_open or run == null:
		return
	_reward_open = false
	run.skip_offers()
	# The dialog's own button already closes it; this covers being called
	# any other way, so it can't linger over the next screen.
	if reward_dialog.visible:
		reward_dialog.hide()
	_after_rewards()

# Rewards settled: after an elite, on to the next fight; after a round, to
# the fork in the road.
func _after_rewards() -> void:
	if run.in_elite:
		run.finish_node()
		run_mode._start_run_round()
	elif run.at_fork():
		_show_map(true)
	else:
		run_mode._start_run_round()

# ---- The map ----

# Show the road: every fight and fork, where you've been, and (when
# `choosing`) the stops you can pick now. Opened by the Map button just to
# look, in which case it can be closed.
func _show_map(choosing: bool) -> void:
	if run == null:
		return
	_choosing = choosing
	if choosing:
		run_mode._save_run("map")
	map_hint.text = "Where you've been, and what's ahead."
	if choosing and RunState.is_boss_round(run.round_index):
		map_hint.text = "One last stop before the boss."
	elif choosing and run.endless:
		map_hint.text = Lang.t("Pick where to go before endless fight %d, %s.", [
			run.endless_wins() + 1, run.current_round()["name"]])
	elif choosing:
		map_hint.text = Lang.t("Pick where to go before round %d, %s.", [
			run.round_number(), run.current_round()["name"]])
	map_close_button.visible = not choosing
	_build_map()
	map_overlay.visible = true

func _on_map_closed() -> void:
	if _choosing:
		return
	map_overlay.visible = false

# Lay out the road (see MapRoad) as tall as the screen has room for, and the
# legend that says what each picture means.
func _build_map() -> void:
	var compact: bool = main.layout.compact
	map_purse.text = run_mode.purse_text()
	run_mode.readout._clear(map_legend)
	# The fights have their rival's or boss's face on them, so the legend does too.
	var faces := {"boss": run.boss_icon()}
	var shown: Array = run.map.slice(run.road_start())
	for step_ahead in shown:
		if step_ahead.has("rivals"):
			faces["rival"] = step_ahead["rivals"][0]
	for entry in [["fight", "Fight"], ["rival", "Rival"], ["elite", "Elite"], ["shop", "Shop"], ["event", "Event"],
			["rest", "Rest"], ["boss", "Boss"]]:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 6)
		var icon := Button.new()
		icon.set_script(MapIconScript)
		icon.portrait = String(faces.get(entry[0], ""))
		icon.setup("fight" if entry[0] == "rival" else entry[0], "ahead", 24 if icon.portrait != "" else 20, "", true)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(icon)
		var label := Label.new()
		label.text = entry[1]
		label.add_theme_font_size_override("font_size", main.layout.text_px(16))
		label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.82))
		pair.add_child(label)
		map_legend.add_child(pair)
	var room := main.get_viewport_rect().size.y - (MAP_CHROME_COMPACT if compact else MAP_CHROME)
	var step := clampf(room / shown.size(), MAP_STEP_MIN, MAP_STEP_MAX)
	map_road.setup(run, _choosing, int(minf(step - 18, 60)), step, main.layout.text_px(16))

# You picked stop `index` at the fork.
func _on_map_node_pressed(index: int) -> void:
	if not _choosing or run == null:
		return
	_choosing = false
	map_overlay.visible = false
	_enter_node(run.choose_node(index))

# Arrive at a stop: open its screen, or start its fight.
func _enter_node(node: Dictionary) -> void:
	match String(node.get("type", "")):
		"elite":
			run_mode._start_run_round()
		"shop":
			_open_shop()
		"event":
			_open_event(String(node["event"]))
		"rest":
			_open_rest()
		_:
			run_mode._start_run_round()

# ---- Shops, events, rests ----

# Put the stop screen up (or refresh it if it's already up) with a title,
# some text, and no options yet; options are added with _add_node_option.
func _open_node(kind: String, title: String, text: String, leave_text: String) -> void:
	_node_kind = kind
	node_dialog.title = title
	node_text.text = text
	node_dialog.ok_button_text = leave_text
	for child in node_options.get_children():
		node_options.remove_child(child)
		child.queue_free()

func _show_node() -> void:
	_node_open = true
	run_mode._save_run("node")
	if node_dialog.visible:
		main.layout.refit(node_dialog)
	else:
		main.layout.popup(node_dialog)

# One row on the stop screen: a picture if there is one, a headline, a line of
# detail, and a button.
func _add_node_option(headline: String, detail: String, button_text: String, enabled: bool, on_press: Callable, picture: Control = null) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var words_width := 340 if main.layout.compact else 480
	if picture != null:
		words_width -= 56
		picture.modulate.a = 1.0 if enabled else 0.45
		row.add_child(picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Label.new()
	head.text = headline
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size = Vector2(words_width, 0)
	head.add_theme_font_size_override("font_size", main.layout.text_px(18))
	head.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35) if enabled else Color(0.55, 0.55, 0.6))
	words.add_child(head)
	if detail != "":
		var body := Label.new()
		body.text = detail
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(words_width, 0)
		body.add_theme_font_size_override("font_size", main.layout.text_px(16))
		body.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
		words.add_child(body)
	row.add_child(words)
	var b := Button.new()
	b.text = button_text
	b.custom_minimum_size = Vector2(96, 34)
	b.disabled = not enabled
	b.pressed.connect(on_press)
	row.add_child(b)
	node_options.add_child(row)

func _open_shop() -> void:
	_node_done = false
	_open_node("shop", "Shop", Lang.t("You have %d coins. Everything's one of a kind.", run.coins), "Leave")
	var next := _next_fight_spec()
	for i in range(run.shop.size()):
		var slot: Dictionary = run.shop[i]
		var sold := bool(slot["sold"])
		var price := int(slot["price"])
		_add_node_option(RunState.reward_title(slot["reward"]), run.reward_text(slot["reward"], next),
			"Sold" if sold else Lang.t("Buy: %d", price), not sold and run.coins >= price, _on_buy.bind(i),
			_reward_picture(slot["reward"], 44))
	_show_node()

func _on_buy(index: int) -> void:
	if run == null or not run.buy(index):
		return
	run_mode.update_run_ui()
	_open_shop()

func _open_event(id: String) -> void:
	_event_id = id
	_node_done = false
	var event: Dictionary = RunState.EVENTS[id]
	_open_node("event", String(event["title"]), String(event["text"]), "Leave")
	var choices: Array = event["choices"]
	for c in range(choices.size()):
		_add_node_option(String(choices[c]), "", "Choose", run.event_choice_open(id, c), _on_event_choice.bind(c))
	_show_node()

func _on_event_choice(choice: int) -> void:
	if _node_done or run == null:
		return
	_node_done = true
	var outcome := run.resolve_event(_event_id, choice)
	_open_node("event", node_dialog.title, outcome, "Continue")
	run_mode.update_run_ui()
	_show_node()

func _open_rest() -> void:
	_node_done = false
	_open_node("rest", "Rest", Lang.t("A quiet spot to catch your breath (♥ %d/%d).", [run.hearts, run.max_hearts]), "Leave")
	for option in run.rest_options():
		_add_node_option(String(option["label"]), "", "Choose", true, _on_rest_choice.bind(option),
			_reward_picture({"type": "heart"} if option["action"] == "heal" else {"type": "upgrade", "kind": option["kind"]}, 44))
	_show_node()

func _on_rest_choice(option: Dictionary) -> void:
	if _node_done or run == null:
		return
	_node_done = true
	var outcome := run.take_rest(option)
	_open_node("rest", "Rest", outcome, "Continue")
	run_mode.update_run_ui()
	_show_node()

# The stop screen was left: on to the next fight.
func _on_node_left() -> void:
	if not _node_open or run == null:
		return
	_node_open = false
	if node_dialog.visible:
		node_dialog.hide()
	run.finish_node()
	run_mode._start_run_round()

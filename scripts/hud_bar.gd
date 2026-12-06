extends CanvasLayer
## hud_bar.gd — four-corner product HUD, following the reference project's
## layout instead of a single top-left text card:
##   top-left     clickable mini-map
##   top-right    clock box + clickable objective box
##   bottom-centre hearts/XP/held tool + the current verb tip
##   bottom-right 40px wood icon buttons (no save/load — use F5/F9 or GM)
##   bottom-left  auto-fading message stack (the old log toast, done properly)

const U := preload("res://scripts/panel_util.gd")
const Minimap := preload("res://scripts/minimap.gd")

const AI_NAMES := {"off": "关", "low": "低", "medium": "中", "high": "高"}
const WEATHER_NAMES := {"sun": "晴", "cloud": "多云", "rain": "下雨", "storm": "暴雨", "fog": "起雾"}
const BUTTONS := ["status", "log", "map", "help", "bag", "quest", "volume", "mech"]

var main: Node
var _font: Font
var _buttons := {}
var _mini: Minimap
var _clock: Label
var _objective: Label
var _objective_scroll: ScrollContainer
var _objective_folded := false
var _vitals: Label
var _xp_toast: Label          # "+40 经验" floating over the vitals
var _lv_banner: PanelContainer  # the level-up payoff card
var _lv_title: Label
var _lv_sub: Label
var _lv_ts := -1
var _hint: Label
var _messages: VBoxContainer
var _learned: PanelContainer
var _learned_label: Label
var _learned_ts := -1
var _learned_persistent := false
var _map_name: Label
var _map_id_seen := ""

func setup(font: Font, main_node: Node) -> void:
	_font = font
	main = main_node
	layer = 15
	name = "HudLayer"
	_build()
	Game.snapshot_changed.connect(refresh)
	Game.bridge_ready.connect(_on_bridge_ready)
	refresh()

func _on_bridge_ready(_llm: bool) -> void:
	refresh()

## Show the "a rule was learned" moment in the world, not just in the log.
## A learned rule stays until the next interaction (it is world state, not a
## flash message); a rejected proposal fades like a normal toast.
func show_learned(rule_id: String, ok: bool) -> void:
	if _learned == null:
		return
	_learned_label.text = ("📖 学会新规则：" if ok else "✕ 提案被拒：") + rule_id
	_learned_label.modulate = Color(1, 0.94, 0.78) if ok else Color(1, 0.65, 0.55)
	_learned.visible = true
	_learned_ts = Time.get_ticks_msec()
	_learned_persistent = ok
	if not ok:
		_call_delayed(_hide_learned.bind(_learned_ts), 5.0)

func clear_learned() -> void:
	_learned_persistent = false
	_learned_ts = -1
	if is_instance_valid(_learned):
		_learned.visible = false

func _hide_learned(ts: int) -> void:
	if ts == _learned_ts and not _learned_persistent and is_instance_valid(_learned):
		_learned.visible = false

## The xp gain floats up over the vitals: "经验 +30". A quest turn-in reaches
## this through the bridge's xp_gained signal, so the number that moves the
## curve is seen at the moment it is earned, not just accumulated silently.
func show_xp_gain(delta: int) -> void:
	if _xp_toast == null or delta <= 0:
		return
	_xp_toast.text = "经验 +%d" % delta
	_xp_toast.visible = true
	_xp_toast.modulate = Color(1, 1, 1, 1)
	_xp_toast.pivot_offset = _xp_toast.get_combined_minimum_size() * 0.5
	_xp_toast.scale = Vector2(1.16, 1.16)
	var tween := create_tween()
	tween.tween_property(_xp_toast, "scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.45)
	tween.tween_property(_xp_toast, "modulate:a", 0.0, 0.55)
	tween.tween_callback(_hide_xp_toast)

func _hide_xp_toast() -> void:
	if is_instance_valid(_xp_toast):
		_xp_toast.visible = false

## The one moment where the growth curve is visible on screen. Non-modal: the
## world keeps running and the card fades on its own after ~2.6s.
func show_level_up(level: int, max_hp: int, power: int) -> void:
	if _lv_banner == null:
		return
	_lv_title.text = "升级！  Lv.%d" % level
	_lv_sub.text = "生命上限 %d   挥击 +%d   生命已回满" % [max_hp, power]
	_lv_banner.visible = true
	_lv_banner.modulate = Color(1, 1, 1, 0)
	_lv_banner.pivot_offset = _lv_banner.get_combined_minimum_size() * 0.5
	_lv_banner.scale = Vector2(0.9, 0.9)
	var ts := Time.get_ticks_msec()
	_lv_ts = ts
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_lv_banner, "modulate:a", 1.0, 0.18)
	tween.tween_property(_lv_banner, "scale", Vector2.ONE, 0.26) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_call_delayed(_hide_level_up.bind(ts), 2.6)

func _hide_level_up(ts: int) -> void:
	if ts != _lv_ts or not is_instance_valid(_lv_banner):
		return
	var tween := create_tween()
	tween.tween_property(_lv_banner, "modulate:a", 0.0, 0.45)
	tween.tween_callback(_after_level_up_hide)

func _after_level_up_hide() -> void:
	if is_instance_valid(_lv_banner):
		_lv_banner.visible = false

## Text of the level-up card while it is up, for acceptance. Empty once it has
## faded, so a script can assert both "it appeared" and "it went away".
func levelup_text() -> String:
	if _lv_banner == null or not _lv_banner.visible:
		return ""
	return _lv_title.text + "  " + _lv_sub.text

func learned_text() -> String:
	return _learned_label.text if _learned_label != null else ""

func map_name_text() -> String:
	return _map_name.text if _map_name != null else ""

## The HUD shows the display name from map data, fetched once per map switch.
## The id is shown immediately as a fallback so a slow VM reply never blanks it.
func _fetch_map_name(map_id: String) -> void:
	var reply: Variant = await Game.call_async("game:map-name", [])
	if not is_instance_valid(self) or main == null:
		return
	if main.current_map_id() != map_id:
		return  # crossed another door while the reply was in flight
	var display := str(reply) if reply != null else ""
	_map_name.text = "📍 " + (display if display != "" else map_id)

func learned_visible() -> bool:
	return _learned != null and _learned.visible

func set_hint(text: String) -> void:
	if _hint != null:
		_hint.text = text

## Same path as the reference's .msgs stack: dedupe the last line, keep 6,
## start fading at 5s and remove at 6s (animation replaced by a 1s dim).
func push_message(text: String) -> void:
	if text == "" or _messages == null:
		return
	if _messages.get_child_count() > 0:
		var last: Label = _messages.get_child(_messages.get_child_count() - 1) as Label
		if last != null and last.text == text:
			_last_message_at[last] = Time.get_ticks_msec()
			last.modulate = Color(1, 1, 1, 1)
			return
	var msg := U.label(_font, "• " + text, 13, U.PAPER_LIGHT)
	msg.modulate = Color(1, 1, 1, 1)
	msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_messages.add_child(msg)
	var ts := Time.get_ticks_msec()
	_last_message_at[msg] = ts
	while _messages.get_child_count() > 6:
		_messages.remove_child(_messages.get_child(0))
	_call_delayed(_dim_message.bind(msg, ts), 5.0)
	_call_delayed(_erase_message.bind(msg, ts), 6.0)

var _last_message_at := {}

func _dim_message(msg: Label, ts: int) -> void:
	if is_instance_valid(msg) and _last_message_at.get(msg, -1) == ts:
		msg.modulate = Color(1, 1, 1, 0.45)

func _erase_message(msg: Label, ts: int) -> void:
	if _last_message_at.get(msg, -1) != ts:
		return  # a newer identical message refreshed this entry
	if is_instance_valid(msg):
		msg.queue_free()
	_last_message_at.erase(msg)

func _call_delayed(callable: Callable, seconds: float) -> void:
	get_tree().create_timer(seconds).timeout.connect(callable)

func refresh() -> void:
	if _clock == null:
		return
	var map_id: String = main.current_map_id() if main != null else ""
	if map_id != _map_id_seen:
		_map_id_seen = map_id
		_map_name.text = "📍 " + map_id
		_fetch_map_name(map_id)
	var s := Game.snapshot
	var weather := str(WEATHER_NAMES.get(str(s.get("weather", "sun")), s.get("weather", "sun")))
	_clock.text = "第 %d 天  %02d:%02d  %s" % [
			int(s.get("day", 1)), int(s.get("hour", 8)), int(s.get("minute", 0)), weather]
	var quest_text := _quest_lines(s.get("quests", []))
	_objective.text = quest_text
	if _objective_scroll != null and not _objective_folded:
		var lines: int = quest_text.count("\n") + 1
		_objective_scroll.custom_minimum_size.y = clampi(lines * 30 + 12, 64, 260)
	var level := int(s.get("level", 1))
	var xp_need := int(s.get("xp_level_need", 0))
	var xp_text := "经验 %d（满级）" % int(s.get("xp", 0))
	if xp_need > 0:
		xp_text = "经验 %d/%d" % [int(s.get("xp_in_level", 0)), xp_need]
	_vitals.text = "Lv.%d  ♥ %d/%d  %s  %d文  %s" % [
			level, int(s.get("hp", 10)), int(s.get("max_hp", 10)),
			xp_text, int(s.get("coins", 0)), str(s.get("held", "空手"))]
	if _mini != null:
		_mini.refresh()

func messages_text() -> String:
	if _messages == null:
		return ""
	var lines: Array[String] = []
	for child in _messages.get_children():
		if child is Label:
			lines.append(child.text)
	return "\n".join(lines)

func press_button(which: String) -> bool:
	var button: Variant = _buttons.get(which, null)
	if button == null:
		return false
	button.pressed.emit()
	return true

## Compact quest list for the HUD: one quest per line, state + title +
## objective progress. The full text stays in the J panel.
func _quest_lines(rows: Variant) -> String:
	if not (rows is Array) or rows.is_empty():
		return "• 暂无任务（在村里走走看看）"
	# With a pool of side quests most rows are still locked behind earlier jobs
	# at the same NPC. Show live jobs first, then the one quest each giver can
	# hand out now; only fill the remaining slots with the rest of the pool.
	var live: Array = []
	var offered: Array = []
	var later: Array = []
	for row in rows:
		if not (row is Array) or row.size() < 5:
			continue
		var state := str(row[2])
		if state == "completed":
			continue
		if state == "accepted":
			live.append(row)
		elif row.size() >= 7 and bool(row[6]):
			offered.append(row)
		else:
			later.append(row)
	var ordered: Array = []
	ordered.append_array(live)
	ordered.append_array(offered)
	ordered.append_array(later)
	var lines: Array[String] = []
	for row in ordered:
		if lines.size() >= 4:
			break
		var state := str(row[2])
		var mark := "○" if state == "not-offered" else "◆"
		var title := str(row[1])
		var progress: Array = row[4] if row[4] is Array else []
		var bits: Array[String] = []
		for obj in progress:
			if obj is Array and obj.size() >= 3:
				bits.append("%s %s/%s" % [str(obj[0]), str(obj[1]), str(obj[2])])
		lines.append("%s %s%s" % [mark, title,
				"  ·  " + "  ".join(bits) if not bits.is_empty() else ""])
	return "\n".join(lines)

## Read-only text of the tracking box, used by acceptance to assert that a
## live quest outranks the rest of the pool.
func tracked_quest_text() -> String:
	return _objective.text

## Wood box for the mini-map frame. Opaque on purpose: a translucent frame
## lets busy tiles show through and the dots stop reading against the world.
func opaque_wood_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.78, 0.53, 0.28, 1.0)
	sb.border_color = U.FRAME
	sb.set_border_width_all(3)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _toggle_objective() -> void:
	_objective_folded = not _objective_folded
	if _objective_scroll == null:
		return
	_objective_scroll.custom_minimum_size.y = 26 if _objective_folded else 96
	_objective_scroll.visible = not _objective_folded

## Bottom hint / quest tracking / level-up card backing. Water, roads and
## tree shadows must never print through the text on a busy map.
func dark_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.13, 0.10, 0.97)
	sb.border_color = U.GOLD
	sb.set_border_width_all(2)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _build() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left: current map name above the mini-map. Doors change the whole
	# scene, so a permanent place name is the cheapest cure for "where am I?".
	var map_box := PanelContainer.new()
	map_box.add_theme_stylebox_override("panel", U.wood_style(Color(1, 1, 1, 1.0)))
	map_box.anchor_left = 0.0; map_box.anchor_top = 0.0
	map_box.anchor_right = 0.0; map_box.anchor_bottom = 0.0
	map_box.offset_left = 12; map_box.offset_top = 12
	map_box.offset_right = 168; map_box.offset_bottom = 48
	map_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map_box)
	_map_name = U.label(_font, "📍 …", 15, U.PAPER_LIGHT)
	_map_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_box.add_child(_map_name)

	# Top-left: mini-map (clickable).
	var mini_frame := PanelContainer.new()
	mini_frame.add_theme_stylebox_override("panel", opaque_wood_box())
	mini_frame.anchor_left = 0.0; mini_frame.anchor_top = 0.0
	mini_frame.anchor_right = 0.0; mini_frame.anchor_bottom = 0.0
	mini_frame.offset_left = 12; mini_frame.offset_top = 52
	mini_frame.offset_right = 168; mini_frame.offset_bottom = 156
	mini_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(mini_frame)
	_mini = Minimap.new()
	_mini.setup(main)
	_mini.custom_minimum_size = Vector2(148, 92)
	mini_frame.add_child(_mini)

	# Top-right: clock + objective.
	var right := VBoxContainer.new()
	right.anchor_left = 1.0; right.anchor_top = 0.0
	right.anchor_right = 1.0; right.anchor_bottom = 0.0
	right.offset_left = -236; right.offset_top = 12
	right.offset_right = -12; right.offset_bottom = 160
	right.add_theme_constant_override("separation", 6)
	root.add_child(right)

	# Top-centre: a learned-rule banner. A rule learned from the LLM is an
	# event in the world, so it deserves its own visible moment instead of
	# being buried in the message stack.
	_learned = PanelContainer.new()
	_learned.add_theme_stylebox_override("panel", U.wood_style(Color(1, 1, 1, 1.0)))
	_learned.anchor_left = 0.5; _learned.anchor_top = 0.0
	_learned.anchor_right = 0.5; _learned.anchor_bottom = 0.0
	_learned.offset_left = -190; _learned.offset_top = 12
	_learned.offset_right = 190; _learned.offset_bottom = 52
	_learned.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_learned.visible = false
	_learned_label = U.label(_font, "", 15, U.PAPER_LIGHT)
	_learned.add_child(_learned_label)
	root.add_child(_learned)

	var clock_box := PanelContainer.new()
	clock_box.add_theme_stylebox_override("panel", U.wood_style(Color(1, 1, 1, 1.0)))
	right.add_child(clock_box)
	_clock = U.label(_font, "", 15)
	clock_box.add_child(_clock)
	var objective_box := PanelContainer.new()
	objective_box.add_theme_stylebox_override("panel", dark_box())
	objective_box.mouse_filter = Control.MOUSE_FILTER_STOP
	objective_box.custom_minimum_size = Vector2(224, 0)
	right.add_child(objective_box)

	var obj_col := VBoxContainer.new()
	obj_col.add_theme_constant_override("separation", 4)
	objective_box.add_child(obj_col)
	var obj_head := HBoxContainer.new()
	obj_col.add_child(obj_head)
	var obj_title := U.label(_font, "任务追踪", 13, U.GOLD)
	obj_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	obj_head.add_child(obj_title)
	var fold := U.make_button("▾", _font)
	fold.custom_minimum_size = Vector2(28, 26)
	fold.pressed.connect(_toggle_objective)
	obj_head.add_child(fold)
	var open := U.make_button("日志", _font)
	open.custom_minimum_size = Vector2(46, 26)
	open.pressed.connect(func():
		if main != null and main.input_router != null: main.input_router.open_panel("quest"))
	obj_head.add_child(open)

	# Bounded scroll area: a long quest string must not stretch the dark box
	# across the screen. Height adapts to the number of quests, and folds.
	_objective_scroll = ScrollContainer.new()
	_objective_scroll.custom_minimum_size = Vector2(196, 76)
	_objective_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_objective_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	obj_col.add_child(_objective_scroll)
	_objective = U.label(_font, "", 13, U.PAPER_LIGHT)
	_objective.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_objective_scroll.add_child(_objective)

	# Bottom-centre: vitals + verb tip.
	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.5; bottom.anchor_top = 1.0
	bottom.anchor_right = 0.5; bottom.anchor_bottom = 1.0
	bottom.offset_left = -210; bottom.offset_top = -96
	bottom.offset_right = 210; bottom.offset_bottom = -12
	bottom.add_theme_constant_override("separation", 4)
	root.add_child(bottom)
	var hint_box := PanelContainer.new()
	hint_box.add_theme_stylebox_override("panel", dark_box())
	bottom.add_child(hint_box)
	_hint = U.label(_font, "", 13, U.PAPER_LIGHT)
	hint_box.add_child(_hint)
	var vitals_box := PanelContainer.new()
	vitals_box.add_theme_stylebox_override("panel", U.wood_style(Color(1, 1, 1, 1.0)))
	bottom.add_child(vitals_box)
	_vitals = U.label(_font, "", 15)
	vitals_box.add_child(_vitals)

	# "+40 经验": the gain itself deserves a moment, not just a changed number.
	_xp_toast = U.label(_font, "", 17, U.PAPER_LIGHT)
	_xp_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_toast.anchor_left = 0.5; _xp_toast.anchor_top = 1.0
	_xp_toast.anchor_right = 0.5; _xp_toast.anchor_bottom = 1.0
	_xp_toast.offset_left = -100; _xp_toast.offset_top = -146
	_xp_toast.offset_right = 100; _xp_toast.offset_bottom = -116
	_xp_toast.add_theme_constant_override("outline_size", 6)
	_xp_toast.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.05))
	_xp_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_toast.visible = false
	root.add_child(_xp_toast)

	# Level-up card: the one moment where the growth curve is visible on screen.
	# Non-modal: the world keeps running, it fades on its own.
	_lv_banner = PanelContainer.new()
	_lv_banner.add_theme_stylebox_override("panel", dark_box())
	_lv_banner.anchor_left = 0.5; _lv_banner.anchor_top = 1.0
	_lv_banner.anchor_right = 0.5; _lv_banner.anchor_bottom = 1.0
	_lv_banner.offset_left = -182; _lv_banner.offset_top = -246
	_lv_banner.offset_right = 182; _lv_banner.offset_bottom = -176
	_lv_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lv_banner.visible = false
	var lv_col := VBoxContainer.new()
	lv_col.add_theme_constant_override("separation", 4)
	_lv_banner.add_child(lv_col)
	_lv_title = U.label(_font, "", 22, U.GOLD)
	_lv_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv_col.add_child(_lv_title)
	_lv_sub = U.label(_font, "", 14, U.PAPER_LIGHT)
	_lv_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv_col.add_child(_lv_sub)
	root.add_child(_lv_banner)

	# Bottom-right: 40px icon buttons, max four per row.
	var corner := HFlowContainer.new()
	corner.anchor_left = 1.0; corner.anchor_top = 1.0
	corner.anchor_right = 1.0; corner.anchor_bottom = 1.0
	corner.offset_left = -192; corner.offset_top = -112
	corner.offset_right = -12; corner.offset_bottom = -12
	corner.custom_minimum_size = Vector2(180, 100)
	corner.add_theme_constant_override("h_separation", 6)
	corner.add_theme_constant_override("v_separation", 6)
	root.add_child(corner)
	for key in BUTTONS:
		var button := U.make_button("", _font, U.pixel_icon(key))
		button.custom_minimum_size = Vector2(40, 40)
		button.tooltip_text = str(key)
		button.pressed.connect(_on_button.bind(str(key)))
		corner.add_child(button)
		_buttons[str(key)] = button
	if main != null and main.gm != null:
		var gm_button := U.make_button("", _font, U.pixel_icon("gm"))
		gm_button.custom_minimum_size = Vector2(40, 40)
		gm_button.pressed.connect(_on_button.bind("gm"))
		corner.add_child(gm_button)
		_buttons["gm"] = gm_button

	# Bottom-left: message stack.
	_messages = VBoxContainer.new()
	_messages.anchor_left = 0.0; _messages.anchor_top = 1.0
	_messages.anchor_right = 0.0; _messages.anchor_bottom = 1.0
	_messages.offset_left = 12; _messages.offset_top = -180
	_messages.offset_right = 340; _messages.offset_bottom = -20
	_messages.add_theme_constant_override("separation", 3)
	_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_messages)

func _on_button(which: String) -> void:
	if main != null and main.input_router != null:
		main.input_router.open_panel(which)

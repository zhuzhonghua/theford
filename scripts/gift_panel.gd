extends CanvasLayer
## gift_panel.gd — 村民的送礼面板（对话里选「送点东西」打开）。
##
## The panel owns no preference data and no counter. scheme/game/gift.scm
## returns the bag rows with each villager's taste, and game:give performs the
## whole action: whether a gift is accepted, what it says, how much 熟识度 it
## adds and the once-per-day rule all come from Scheme. No model call is made.

const PanelUtil := preload("res://scripts/panel_util.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")

const FRAME_TEXTURE := "res://assets/na/Ui/Dialog/DialogueBoxSimple.png"
const PLAQUE_TEXTURE := "res://assets/na/Ui/Dialog/ChoiceBox.png"
const WIDTH := 680.0
const HEIGHT := 480.0

var is_open := false

var _main: Node
var _font: Font
var _title: Label
var _status: Label
var _content: VBoxContainer
var _icons: ItemIcons = null
var _npc := ""
var _given_today := false
## Rows as painted: [id name sprite family feeling have can-give].
var _rows: Array = []
var _widgets: Array = []
var _painted_ids: Array = []
var _busy := false
var _loading := false
var _reload_queued := false
var _last_state: Variant = null

func setup_with_main(font: Font, main_node: Node) -> void:
	_main = main_node
	_font = font
	_icons = ItemIcons.new()
	_build(font)
	visible = false
	Game.snapshot_changed.connect(_on_snapshot_changed)

## ------------------------------------------------------------------- chrome --

func _build(font: Font) -> void:
	layer = 26
	var root := Control.new()
	root.name = "GiftRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.05, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var frame := NinePatchRect.new()
	frame.name = "Frame"
	frame.texture = load(FRAME_TEXTURE)
	frame.patch_margin_left = 12
	frame.patch_margin_top = 10
	frame.patch_margin_right = 12
	frame.patch_margin_bottom = 10
	frame.anchor_left = 0.5
	frame.anchor_top = 0.5
	frame.anchor_right = 0.5
	frame.anchor_bottom = 0.5
	frame.offset_left = -WIDTH * 0.5
	frame.offset_top = -HEIGHT * 0.5
	frame.offset_right = WIDTH * 0.5
	frame.offset_bottom = HEIGHT * 0.5
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(frame)

	var plaque := NinePatchRect.new()
	plaque.texture = load(PLAQUE_TEXTURE)
	plaque.patch_margin_left = 8
	plaque.patch_margin_top = 6
	plaque.patch_margin_right = 8
	plaque.patch_margin_bottom = 6
	plaque.offset_left = 22.0
	plaque.offset_top = 12.0
	plaque.offset_right = 218.0
	plaque.offset_bottom = 48.0
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(plaque)
	_title = PanelUtil.label(font, "送礼", 22, PanelUtil.INK)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.offset_left = 12.0
	_title.offset_top = 2.0
	_title.offset_right = -12.0
	_title.offset_bottom = -2.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(_title)

	PanelUtil.add_close_button(self, font, frame)

	var rule := ColorRect.new()
	rule.color = PanelUtil.GOLD
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.anchor_right = 1.0
	rule.offset_left = 28.0
	rule.offset_right = -12.0
	rule.offset_top = 56.0
	rule.offset_bottom = 58.0
	frame.add_child(rule)

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.offset_left = 30.0
	margin.offset_top = 70.0
	margin.offset_right = -30.0
	margin.offset_bottom = -48.0
	frame.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)
	_style_scrollbar(scroll)

	_status = PanelUtil.label(font, "", 15, PanelUtil.GOLD)
	# Both anchors: a negative right offset with the default right anchor 0
	# collapses the label outside the frame (the same trap as the shop panel).
	_status.anchor_left = 0.0
	_status.anchor_right = 1.0
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = 32.0
	_status.offset_top = -40.0
	_status.offset_right = -32.0
	_status.offset_bottom = -12.0
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_status)

func _style_scrollbar(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	if bar == null:
		return
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.95, 0.86, 0.66, 0.9)
	back.border_color = PanelUtil.FRAME
	back.set_border_width_all(2)
	for part in ["normal", "hover", "pressed"]:
		bar.add_theme_stylebox_override(part, back)
	var grab := StyleBoxFlat.new()
	grab.bg_color = PanelUtil.GOLD
	grab.border_color = PanelUtil.FRAME
	grab.set_border_width_all(2)
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(part, grab)

## ------------------------------------------------------------------- flow --

func open(npc_id: String) -> void:
	if is_open:
		return
	_npc = npc_id
	_last_state = null
	is_open = true
	visible = true
	Modals.push(self)
	_load()

func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	Modals.pop(self)

func modal_input(event: InputEvent) -> bool:
	if not is_open or not (event is InputEventKey) \
			or not event.pressed or event.echo:
		return false
	if event.keycode == KEY_E or event.keycode == KEY_ESCAPE:
		close()
		return true
	return false

func verb_hint() -> String:
	return "E / Esc 离开礼物" if is_open else ""

func _on_snapshot_changed() -> void:
	if not is_open:
		return
	var state: Variant = [Game.snapshot.get("bag", []),
			Game.snapshot.get("day", 0)]
	if state == _last_state:
		return
	_last_state = state
	_load()

func _load() -> void:
	if _loading:
		_reload_queued = true
		return
	_loading = true
	var view: Variant = await Game.call_async("game:gifts", [_npc])
	_loading = false
	if not is_open:
		return
	if view is Array and view.size() >= 4:
		_last_state = [Game.snapshot.get("bag", []), Game.snapshot.get("day", 0)]
		_title.text = "送礼 · " + str(view[1]) if str(view[1]) != "" else "送礼"
		var given := int(view[3]) == 1
		_given_today = given
		_status.text = "%s · %s · %s" % [str(view[1]), str(view[2]),
				"今天已经收过礼，明天再来" if given else "今天还没收礼"]
		_rows = view[4] if view.size() >= 5 and view[4] is Array else []
		_render()
	if _reload_queued:
		_reload_queued = false
		_load()

## --------------------------------------------------------------- actions --

func give(id: String) -> void:
	if _busy or not is_open:
		return
	_busy = true
	var reply: Variant = await Game.call_async("game:give", [_npc, id])
	_busy = false
	if not is_open:
		return
	if reply is Array and reply.size() >= 6:
		var ok := bool(reply[0])
		var reason := str(reply[1])
		var line := str(reply[2])
		if ok:
			_log("%s：%s" % [_item_name(id), line])
			Audio.play("pickup")
			var up := str(reply[5])
			if up != "":
				_log(up)
				Audio.play("levelup")
		else:
			_log("没送成：" + failure_text(reason, line))
	await _load()

func failure_text(reason: String, line: String) -> String:
	match reason:
		"short": return "身上没有这件东西"
		"today": return "今天已经收过礼了"
		"disliked": return line if line != "" else "这位不爱这个"
		"unknown": return "这里没人收礼"
		_: return "这份礼没送出去"

func _log(text: String) -> void:
	if _main != null and _main.runtime != null:
		_main.runtime._log_line(text)

## ------------------------------------------------------- read-only for tests --

func row_ids() -> Array:
	var out: Array = []
	for row in _rows:
		if row is Array and row.size() >= 1:
			out.append(str(row[0]))
	return out

func row(id: String) -> Array:
	for r in _rows:
		if r is Array and r.size() >= 7 and str(r[0]) == id:
			return r
	return []

func painted_rows() -> int:
	var n := 0
	for widget in _widgets:
		var root: Control = widget["root"]
		if root != null and root.get_parent() == _content:
			n += 1
	return n

func status_text() -> String:
	return _status.text if _status != null else ""

## Acceptance/read-only view of the first row's give button, so a replay can
## check that the once-per-day rule is visible on the buttons themselves.
func give_button_text(index: int = 0) -> String:
	if index < 0 or index >= _widgets.size():
		return ""
	var button: Button = _widgets[index].get("give")
	return button.text if button != null else ""

func _item_name(id: String) -> String:
	for r in _rows:
		if r is Array and r.size() >= 2 and str(r[0]) == id:
			return str(r[1])
	return id

## ------------------------------------------------------------- rendering --

func _render() -> void:
	if not is_open or _content == null:
		return
	var ids := row_ids()
	if ids == _painted_ids and (not ids.is_empty() or _content.get_child_count() > 0):
		_update_rows()
		return
	_rebuild()

func _rebuild() -> void:
	PanelUtil.clear(_content)
	_widgets.clear()
	_painted_ids = row_ids()
	for row in _rows:
		if row is Array and row.size() >= 7:
			var widget := _row_block(row)
			_widgets.append(widget)
			_content.add_child(widget["root"])
	if _rows.is_empty():
		_content.add_child(PanelUtil.label(_font, "包里空空的，没什么可送。", 18))

func _update_rows() -> void:
	for widget in _widgets:
		var row: Array = row(str(widget["id"]))
		if row.is_empty():
			continue
		var mood := str(row[4])
		var mood_text := "喜欢" if mood == "liked" else ("还行" if mood == "neutral" else "不收")
		var gain := " +2" if mood == "liked" else (" +1" if mood == "neutral" else "")
		var detail: Label = widget["detail"]
		detail.text = "%s · %s%s · 身上 %d" % [str(row[3]), mood_text,
				gain, int(row[5])]
		var button: Button = widget["give"]
		var can_give := bool(row[6])
		button.disabled = not can_give
		button.text = "送出"
		button.tooltip_text = "不喜欢的东西不会收走，也不会涨熟识度"
		if _given_today:
			# Every row greys out at once: say why on the button itself, not only
			# in the status line, or the panel looks broken after one gift.
			button.text = "明日再来"
			button.tooltip_text = "今天已经送过礼了，明天再来"
		var icon: TextureRect = widget["icon"]
		icon.texture = _icons.texture_for(str(row[2]), _on_icon_loaded)

func _on_icon_loaded() -> void:
	if is_open:
		_update_rows()

func _row_block(row: Array) -> Dictionary:
	var id := str(row[0])
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 4)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	block.add_child(line)

	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(44, 44)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.add_theme_stylebox_override("panel", _slot_style())
	var icon := TextureRect.new()
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 5.0
	icon.offset_top = 5.0
	icon.offset_right = -5.0
	icon.offset_bottom = -5.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = _icons.texture_for(str(row[2]), _on_icon_loaded)
	slot.add_child(icon)
	line.add_child(slot)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	text.add_child(PanelUtil.label(_font, str(row[1]), 20))
	var detail := PanelUtil.label(_font, "", 15, PanelUtil.GOLD)
	detail.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.add_child(detail)
	line.add_child(text)

	var button := PanelUtil.make_button("送出", _font)
	button.custom_minimum_size = Vector2(76, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(give.bind(id))
	line.add_child(button)

	var sep := ColorRect.new()
	sep.color = Color(PanelUtil.FRAME, 0.35)
	sep.custom_minimum_size = Vector2(0, 1)
	block.add_child(sep)
	return {"id": id, "root": block, "detail": detail, "icon": icon,
			"give": button}

func _slot_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.85, 0.76, 0.60, 0.55)
	sb.border_color = PanelUtil.FRAME
	sb.set_border_width_all(2)
	return sb

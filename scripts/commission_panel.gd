extends CanvasLayer
## commission_panel.gd — the notice board (E on the village board).
##
## The day's rotation, the player's accepted jobs and every reward come from
## scheme/game/commission.scm; this panel keeps no counts. It asks for a fresh
## view on open and after each accept/claim/drop, and repaints in place when the
## bridge publishes a snapshot (a GM `give` while the board is up updates the
## delivered counts too).
##
## The chrome follows the game's own dialogue art instead of the product-panel
## shell: the same parchment frame and nameplate the reading panel uses, with
## each commission written as one line of a posted list (item icon, text,
## reward, a real wooden button). It is still a self-contained CanvasLayer +
## Modals member: the effect system opens it, E / Esc closes it.

const PanelUtil := preload("res://scripts/panel_util.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")

const FRAME_TEXTURE := "res://assets/na/Ui/Dialog/DialogueBoxSimple.png"
const PLAQUE_TEXTURE := "res://assets/na/Ui/Dialog/ChoiceBox.png"
const WIDTH := 720.0
const HEIGHT := 470.0

var is_open := false

var _main: Node
var _font: Font
var _title: Label
var _content: VBoxContainer
var _day_label: Label
var _icons: ItemIcons = null
var _day := 0
## Rows as painted: [id, title, desc, item, have, need, xp, reward, status, icon].
var _rows: Array = []
var _widgets: Array = []
var _painted_ids: Array = []
var _busy := false
var _loading := false
var _reload_queued := false
var _empty_note: Label = null
## Last bag snapshot the board asked Scheme about: snapshot_changed fires
## several times a second, so this skips redundant round trips and repaints.
var _last_bag: Variant = null

func setup_with_main(font: Font, main_node: Node) -> void:
	_main = main_node
	_font = font
	_icons = ItemIcons.new()
	_build(font)
	visible = false
	Game.snapshot_changed.connect(_on_snapshot_changed)

## ------------------------------------------------------------------- chrome --

## Warm dusk behind the board, then the game's own parchment frame: the same
## skin NPC dialogue and the reading panel use, so the board reads as something
## that belongs in the village rather than an app window.
func _build(font: Font) -> void:
	layer = 26
	var root := Control.new()
	root.name = "CommissionRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	# Lighter than the reading panel's dusk: a notice board should sit in the
	# village, not swallow it.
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

	# Parchment nameplate, exactly like the bottom talk box / reading panel.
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
	_title = PanelUtil.label(font, "委托板", 22, PanelUtil.INK)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.offset_left = 12.0
	_title.offset_top = 2.0
	_title.offset_right = -12.0
	_title.offset_bottom = -2.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(_title)

	var close := PanelUtil.add_close_button(self, font, frame)
	var hover := PanelUtil.close_style()
	hover.bg_color = Color(0.89, 0.74, 0.45, 1.0)
	close.add_theme_stylebox_override("hover", hover)
	var pressed := PanelUtil.close_style()
	pressed.bg_color = Color(0.76, 0.57, 0.32, 1.0)
	close.add_theme_stylebox_override("pressed", pressed)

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
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)
	_style_scrollbar(scroll)

	_day_label = PanelUtil.label(font, "", 15, PanelUtil.INK)
	_day_label.anchor_top = 1.0
	_day_label.anchor_bottom = 1.0
	_day_label.offset_left = 32.0
	_day_label.offset_top = -40.0
	_day_label.offset_right = -320.0
	_day_label.offset_bottom = -12.0
	_day_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_day_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_day_label)
	var hint := PanelUtil.label(font, "E / Esc 合上 · 滚轮翻看", 15, PanelUtil.INK)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.anchor_left = 1.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -320.0
	hint.offset_top = -40.0
	hint.offset_right = -32.0
	hint.offset_bottom = -12.0
	frame.add_child(hint)

## Brown edge + gold grabber, matching the parchment (the default grey bar
## breaks the illusion).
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

func open() -> void:
	if is_open:
		return
	_last_bag = null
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
	return "E / Esc 关闭委托板" if is_open else ""

func _on_snapshot_changed() -> void:
	if not is_open:
		return
	var bag: Variant = Game.snapshot.get("bag", [])
	if bag == _last_bag:
		return
	_last_bag = bag
	_load()

## A second request while one is in flight is folded into one trailing reload
## instead of racing replies.
func _load() -> void:
	if _loading:
		_reload_queued = true
		return
	_loading = true
	var view: Variant = await Game.call_async("game:commissions", [])
	_loading = false
	if not is_open:
		return
	if view is Array and view.size() >= 2:
		_day = int(view[0])
		_rows = view[1] if view[1] is Array else []
	_render()
	if _reload_queued:
		_reload_queued = false
		_load()

## ----------------------------------------------------------------- actions --

## Both the buttons and the acceptance replay go through here, so a scripted
## click exercises the same Scheme call a mouse click does.
func accept(id: String) -> void:
	if _busy or not is_open:
		return
	_busy = true
	var reply: Variant = await Game.call_async("game:commission-accept", [id])
	_busy = false
	_after_reply("接取", id, reply)

func claim(id: String) -> void:
	if _busy or not is_open:
		return
	_busy = true
	var reply: Variant = await Game.call_async("game:commission-claim", [id])
	_busy = false
	_after_reply("领取", id, reply)

func drop(id: String) -> void:
	if _busy or not is_open:
		return
	_busy = true
	var reply: Variant = await Game.call_async("game:commission-drop", [id])
	_busy = false
	_after_reply("放弃", id, reply)

func _after_reply(verb: String, id: String, reply: Variant) -> void:
	var ok := false
	var reason := ""
	if reply is Array and reply.size() >= 2:
		ok = bool(reply[0])
		reason = str(reply[1])
	if ok:
		_log("%s：%s" % [verb, _row_title(id)])
		Audio.play("pickup")
	else:
		_log("%s失败：%s" % [verb, failure_text(reason)])
	Game.send("game:bag")
	await _load()

func failure_text(reason: String) -> String:
	match reason:
		"short": return "身上带的东西还不够"
		"full": return "背包放不下奖励"
		"accepted": return "这单已经接了"
		"claimed": return "今天这单已经领过了"
		"not-accepted": return "还没接这单"
		"not-offered": return "委托板今天没有这单"
		_: return "没有这单委托"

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

func row_count() -> int:
	return _rows.size()

func painted_rows() -> int:
	var n := 0
	for widget in _widgets:
		var root: Control = widget["root"]
		if root != null and root.get_parent() == _content:
			n += 1
	return n

## Status as Scheme reports it: offer | accepted | ready | claimed.
func status_of(id: String) -> String:
	for row in _rows:
		if row is Array and row.size() >= 9 and str(row[0]) == id:
			return str(row[8])
	return ""

func row_text(id: String) -> String:
	for row in _rows:
		if row is Array and row.size() >= 9 and str(row[0]) == id:
			return "%s｜%s｜%s %d/%d｜%s｜%s" % [
					str(row[1]), str(row[2]), str(row[3]),
					int(row[4]), int(row[5]), str(row[7]), str(row[8])]
	return ""

func button_id(id: String) -> int:
	for widget in _widgets:
		if str(widget["id"]) == id:
			var button: Button = widget["button"]
			return button.get_instance_id()
	return 0

func _row_title(id: String) -> String:
	for row in _rows:
		if row is Array and row.size() >= 2 and str(row[0]) == id:
			return str(row[1])
	return id

## ------------------------------------------------------------- rendering --

func _render() -> void:
	if not is_open or _content == null:
		return
	_day_label.text = "第 %d 天 · 今日委托" % _day
	var ids := row_ids()
	if ids == _painted_ids and (not ids.is_empty() or _empty_note != null):
		_update_rows()
		return
	_rebuild()

func _rebuild() -> void:
	PanelUtil.clear(_content)
	_widgets.clear()
	_empty_note = null
	_painted_ids = row_ids()
	if _rows.is_empty():
		_empty_note = PanelUtil.label(_font, "今天板上没有委托。", 18)
		_content.add_child(_empty_note)
		return
	_content.add_child(_header_line())
	for row in _rows:
		if row is Array and row.size() >= 9:
			var widget := _row_block(row)
			_widgets.append(widget)
			_content.add_child(widget["root"])
	_content.add_child(PanelUtil.label(_font,
			"每天换一批 · 已接的委托会一直留在板上 · 攒够物品再回来领取",
			14, Color(0.38, 0.27, 0.16)))

func _header_line() -> Control:
	var head := HBoxContainer.new()
	var day := PanelUtil.label(_font, "今日告示", 18, PanelUtil.FRAME)
	day.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(day)
	head.add_child(PanelUtil.label(_font, "接取 → 攒物 → 领取", 14,
			Color(0.38, 0.27, 0.16)))
	return head

func _update_rows() -> void:
	for widget in _widgets:
		var row := _row_by_id(str(widget["id"]))
		if row.is_empty():
			continue
		var status := str(row[8])
		var progress: Label = widget["progress"]
		progress.text = "%s %d / %d" % [str(row[3]), int(row[4]), int(row[5])]
		progress.add_theme_color_override("font_color",
				PanelUtil.GREEN if status == "ready" else PanelUtil.FRAME)
		var button: Button = widget["button"]
		button.text = _button_text(status)
		button.disabled = status == "claimed"
		button.tooltip_text = _button_hint(status)
		var icon: TextureRect = widget["icon"]
		icon.texture = _icon_texture(row)

func _button_text(status: String) -> String:
	match status:
		"offer": return "接取"
		"accepted": return "放弃"
		"ready": return "领取"
		"claimed": return "已完成"
		_: return "?"

func _button_hint(status: String) -> String:
	match status:
		"offer": return "接下这单，物品够了过来领取"
		"accepted": return "物品还没攒够；点这里把委托放回板上"
		"ready": return "交付物品并领取奖励"
		"claimed": return "今天已经领过了"
		_: return ""

func _row_by_id(id: String) -> Array:
	for row in _rows:
		if row is Array and row.size() >= 9 and str(row[0]) == id:
			return row
	return []

func _icon_texture(row: Array) -> Texture2D:
	if row.size() < 10:
		return null
	return _icons.texture_for(str(row[9]), _on_icon_loaded)

func _on_icon_loaded() -> void:
	if is_open:
		_update_rows()

## One posted line: item icon, the job text, reward, and a real wooden button.
func _row_block(row: Array) -> Dictionary:
	var id := str(row[0])
	var status := str(row[8])

	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 4)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	block.add_child(line)

	# A framed slot that stays put while the texture loads: swapping the
	# TextureRect's texture later is a repaint, not a rebuild.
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
	icon.texture = _icon_texture(row)
	slot.add_child(icon)
	line.add_child(slot)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	text.add_child(PanelUtil.label(_font, str(row[1]), 20))
	text.add_child(PanelUtil.label(_font, str(row[2]), 14,
			Color(0.38, 0.27, 0.16)))
	var progress := PanelUtil.label(_font,
			"%s %d / %d" % [str(row[3]), int(row[4]), int(row[5])], 15,
			PanelUtil.GREEN if status == "ready" else PanelUtil.FRAME)
	text.add_child(progress)
	line.add_child(text)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(150, 0)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.add_theme_constant_override("separation", 4)
	var reward := PanelUtil.label(_font, "酬劳 " + str(row[7]), 13,
			PanelUtil.GOLD)
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(reward)
	var button := PanelUtil.make_button(_button_text(status), _font)
	button.custom_minimum_size = Vector2(0, 36)
	button.disabled = status == "claimed"
	button.tooltip_text = _button_hint(status)
	button.pressed.connect(_on_action_pressed.bind(id))
	side.add_child(button)
	line.add_child(side)

	var sep := ColorRect.new()
	sep.color = Color(PanelUtil.FRAME, 0.35)
	sep.custom_minimum_size = Vector2(0, 1)
	block.add_child(sep)
	return {"id": id, "root": block, "progress": progress, "button": button,
			"icon": icon}

func _slot_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.85, 0.76, 0.60, 0.55)
	sb.border_color = PanelUtil.FRAME
	sb.set_border_width_all(2)
	return sb

func _on_action_pressed(id: String) -> void:
	# Read the status at click time: rows repaint in place, so the status
	# captured when the button was built may already be stale.
	var status := status_of(id)
	if status == "ready":
		claim(id)
	elif status == "accepted":
		drop(id)
	elif status == "offer":
		accept(id)

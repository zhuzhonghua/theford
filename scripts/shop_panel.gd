extends CanvasLayer
## shop_panel.gd — 商贩的货摊（对话里选「看看货」打开）。
##
## The panel keeps no prices and no coin count. scheme/game/economy.scm owns the
## price table, the relation discount, the purse and both transactions; this
## script only paints the rows it gets back and forwards a click to game:buy /
## game:sell. It is a self-contained CanvasLayer + Modals member, so switching
## map, hot reload and other modals close it through the shared stack.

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
var _status: Label
var _content: VBoxContainer
var _icons: ItemIcons = null
var _npc := ""
## Rows as painted: [id name icon buy-price sell-price have can-buy can-sell].
var _rows: Array = []
var _widgets: Array = []
var _painted_ids: Array = []
var _coins := 0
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
	root.name = "ShopRoot"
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
	_title = PanelUtil.label(font, "小铺", 22, PanelUtil.INK)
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
	# Both horizontal anchors must be set: with the default right anchor 0 the
	# -280 right offset pointed past the left edge, collapsing the label and
	# wrapping 钱/袋 onto separate lines outside the frame.
	_status.anchor_left = 0.0
	_status.anchor_right = 1.0
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = 32.0
	_status.offset_top = -40.0
	_status.offset_right = -280.0
	_status.offset_bottom = -12.0
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_status)
	var hint := PanelUtil.label(font, "E / Esc 离开 · 价格已含熟识度折扣", 15, PanelUtil.INK)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.anchor_left = 1.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -280.0
	hint.offset_top = -40.0
	hint.offset_right = -32.0
	hint.offset_bottom = -12.0
	frame.add_child(hint)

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
	return "E / Esc 离开货摊" if is_open else ""

func _on_snapshot_changed() -> void:
	if not is_open:
		return
	var state: Variant = [Game.snapshot.get("bag", []), Game.snapshot.get("coins", 0)]
	if state == _last_state:
		return
	_last_state = state
	_load()

## Fold overlapping refreshes into one trailing reload instead of racing
## replies from the single logic thread.
func _load() -> void:
	if _loading:
		_reload_queued = true
		return
	_loading = true
	var view: Variant = await Game.call_async("game:shop", [_npc])
	_loading = false
	if not is_open:
		return
	if view is Array and view.size() >= 4:
		# Mark the snapshot this view was built from: _absorb_shop also emits
		# snapshot_changed, and without this the panel would queue a second
		# identical request on every open and every trade.
		_last_state = [Game.snapshot.get("bag", []), Game.snapshot.get("coins", 0)]
		_coins = int(view[0])
		_title.text = str(view[1]) if str(view[1]) != "" else "小铺"
		_rows = view[3] if view[3] is Array else []
		var discount := int(view[4]) if view.size() >= 5 else 0
		var deal := "买货无折扣"
		if discount > 0:
			deal = "买货省 %d%%" % discount
		_status.text = "钱袋 %d 文 · %s · %s" % [_coins, str(view[2]), deal]
		_render()
	if _reload_queued:
		_reload_queued = false
		_load()

## --------------------------------------------------------------- actions --

func buy(id: String) -> void:
	await _trade("game:buy", "买入", id)

func sell(id: String) -> void:
	await _trade("game:sell", "卖出", id)

func _trade(fn: String, verb: String, id: String) -> void:
	if _busy or not is_open:
		return
	_busy = true
	var reply: Variant = await Game.call_async(fn, [_npc, id, 1])
	_busy = false
	if not is_open:
		return
	var ok := false
	var reason := ""
	if reply is Array and reply.size() >= 2:
		ok = bool(reply[0])
		reason = str(reply[1])
	if ok:
		_log("%s：%s" % [verb, _item_name(id)])
		Audio.play("pickup")
	else:
		_log("%s失败：%s" % [verb, failure_text(reason)])
	await _load()

func failure_text(reason: String) -> String:
	match reason:
		"poor": return "铜钱不够"
		"full": return "背包放不下"
		"short": return "身上没有这么多"
		"not-sold": return "这位不卖这种货"
		"not-bought": return "这位不收这种货"
		"bad-count": return "数量不对"
		_: return "这笔生意没做成"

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
		if r is Array and r.size() >= 8 and str(r[0]) == id:
			return r
	return []

func painted_rows() -> int:
	var n := 0
	for widget in _widgets:
		var root: Control = widget["root"]
		if root != null and root.get_parent() == _content:
			n += 1
	return n

func coin_count() -> int:
	return _coins

func status_text() -> String:
	return _status.text if _status != null else ""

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
		if row is Array and row.size() >= 8:
			var widget := _row_block(row)
			_widgets.append(widget)
			_content.add_child(widget["root"])
	if _rows.is_empty():
		_content.add_child(PanelUtil.label(_font, "这位今天没有货。", 18))

func _update_rows() -> void:
	for widget in _widgets:
		var row: Array = row(str(widget["id"]))
		if row.is_empty():
			continue
		var price: Label = widget["price"]
		# One price per side: the status line already carries the tier and
		# discount, so rows stay short enough for the narrow panel.
		var buy_text := "只收不卖"
		if int(row[3]) > 0:
			buy_text = "买 %d 文" % int(row[3])
		var sell_text := "不收"
		if int(row[4]) > 0:
			sell_text = "卖 %d 文" % int(row[4])
		price.text = "%s　%s　身上 %d" % [buy_text, sell_text, int(row[5])]
		var buy_button: Button = widget["buy"]
		buy_button.disabled = not bool(row[6])
		buy_button.tooltip_text = "铜钱不够或背包满时买不了"
		var sell_button: Button = widget["sell"]
		sell_button.disabled = not bool(row[7])
		sell_button.tooltip_text = "身上没有这种货就卖不了"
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
	var price := PanelUtil.label(_font, "", 15, PanelUtil.GOLD)
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.add_child(price)
	line.add_child(text)

	var side := HBoxContainer.new()
	side.custom_minimum_size = Vector2(150, 0)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var buy_button := PanelUtil.make_button("买入", _font)
	buy_button.custom_minimum_size = Vector2(70, 36)
	buy_button.pressed.connect(buy.bind(id))
	side.add_child(buy_button)
	var sell_button := PanelUtil.make_button("卖出", _font)
	sell_button.custom_minimum_size = Vector2(70, 36)
	sell_button.pressed.connect(sell.bind(id))
	side.add_child(sell_button)
	line.add_child(side)

	var sep := ColorRect.new()
	sep.color = Color(PanelUtil.FRAME, 0.35)
	sep.custom_minimum_size = Vector2(0, 1)
	block.add_child(sep)
	return {"id": id, "root": block, "price": price, "icon": icon,
			"buy": buy_button, "sell": sell_button}

func _slot_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.85, 0.76, 0.60, 0.55)
	sb.border_color = PanelUtil.FRAME
	sb.set_border_width_all(2)
	return sb

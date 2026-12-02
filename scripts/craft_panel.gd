extends CanvasLayer
## craft_panel.gd — a station's crafting panel (E on the anvil).
##
## Recipes, needs and the craft itself all come from scheme/game/craft.scm: the
## panel keeps no item counts. It asks for a fresh view on open, after every
## craft and whenever the bridge publishes a snapshot (a GM `give` while the
## panel is up repaints the counts, too).
##
## Like the bag, this is a self-contained CanvasLayer + Modals member: main.gd
## only creates it and the effect system opens it with the station name Scheme
## decided. E / Esc closes, exactly like the other panels.

const PanelUtil := preload("res://scripts/panel_util.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")

var is_open := false

var _main: Node
var _font: Font
var _title: Label
var _content: VBoxContainer
var _icon_cache: ItemIcons = null
var _station := ""
var _station_name := ""
## Recipe rows as painted: [id, name, sprite, station, needs, can].
var _rows: Array = []
var _loading := false
var _reload_queued := false
var _busy := false
## Painted rows: [{id, needs, button, icon}]. Rebuilt only when the recipe set
## changes; snapshot refreshes rewrite these in place, so the button under the
## pointer is never freed and re-created (which made it blink).
var _widgets: Array = []
var _painted_ids: Array = []
var _empty_note: Label = null
## Last bag snapshot the panel asked Scheme about. snapshot_changed fires
## several times a second even when nothing moved; comparing this skips the
## redundant round trips (and the repaint work they cause).
var _last_bag: Variant = null

func setup_with_main(font: Font, main_node: Node) -> void:
	_main = main_node
	_font = font
	_icon_cache = ItemIcons.new()
	var ui := PanelUtil.build_shell(self, font, "CraftPanelLayer", 26,
			"打造台", 760, 520)
	_title = ui.get("title")
	_content = ui.get("content")
	visible = false
	Game.snapshot_changed.connect(_on_snapshot_changed)
	Game.bridge_ready.connect(_on_bridge_ready)

## ------------------------------------------------------------------- flow --

func open(station: String) -> void:
	if is_open:
		return
	_station = station
	_station_name = station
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
	return "E / Esc 关闭打造台" if is_open else ""

func _on_snapshot_changed() -> void:
	if not is_open:
		return
	var bag: Variant = Game.snapshot.get("bag", [])
	if bag == _last_bag:
		return
	_last_bag = bag
	_load()

func _on_bridge_ready(_llm: bool) -> void:
	if is_open:
		_load()

## Ask Scheme for the station's recipes. A second request while one is in
## flight is folded into one trailing reload instead of racing replies.
func _load() -> void:
	if _loading:
		_reload_queued = true
		return
	_loading = true
	var view: Variant = await Game.call_async("game:recipes", [_station])
	_loading = false
	if not is_open:
		return
	if view is Array and view.size() >= 2:
		_station_name = str(view[0])
		_rows = view[1] if view[1] is Array else []
	_render()
	if _reload_queued:
		_reload_queued = false
		_load()

## ------------------------------------------------------------------- craft --

## Both the button and the acceptance replay go through here, so a scripted
## craft exercises the same Scheme call a mouse click does.
func craft(recipe_id: String) -> void:
	if _busy or not is_open:
		return
	_busy = true
	var reply: Variant = await Game.call_async("game:craft", [recipe_id, _station])
	_busy = false
	var ok := false
	var reason := ""
	if reply is Array and reply.size() >= 2:
		ok = bool(reply[0])
		reason = str(reply[1])
	var display := _recipe_name(recipe_id)
	if ok:
		_log("打造完成：%s" % display)
		Audio.play("pickup")
		Game.send("game:bag")
		await _load()
	else:
		_log(craft_failure(reason, display))
		Game.send("game:bag")

func _on_craft_pressed(recipe_id: String) -> void:
	craft(recipe_id)

func craft_failure(reason: String, display: String) -> String:
	match reason:
		"short": return "材料不够：%s" % display
		"full": return "背包放不下：%s" % display
		"station": return "这里打不了：%s" % display
		_: return "没有这个配方：%s" % display

func _log(text: String) -> void:
	if _main != null and _main.runtime != null:
		_main.runtime._log_line(text)

## ------------------------------------------------------- read-only for tests --

func recipe_ids() -> Array:
	var out: Array = []
	for row in _rows:
		if row is Array and row.size() >= 1:
			out.append(str(row[0]))
	return out

func row_count() -> int:
	return _rows.size()

## Rows actually mounted under the panel content. `row_count()` alone reads the
## Scheme view, so it stayed green even when the rows were never added to the
## tree (the panel painted nothing).
func painted_rows() -> int:
	var n := 0
	for widget in _widgets:
		var root: Control = widget["root"]
		if root != null and root.get_parent() == _content:
			n += 1
	return n

func can_make(recipe_id: String) -> bool:
	for row in _rows:
		if row is Array and row.size() >= 6 and str(row[0]) == recipe_id:
			return bool(row[5])
	return false

func has_recipe(recipe_id: String) -> bool:
	return recipe_id in recipe_ids()

func needs_text(recipe_id: String) -> String:
	for row in _rows:
		if row is Array and row.size() >= 5 and str(row[0]) == recipe_id:
			return _needs_text(row[4])
	return ""

## Instance id of the row's button. A snapshot refresh must keep the same
## button alive (repaint in place); rebuilding it is what made the old button
## blink while the pointer sat on it.
func button_id(recipe_id: String) -> int:
	for widget in _widgets:
		if str(widget["id"]) == recipe_id:
			var button: Button = widget["button"]
			return button.get_instance_id()
	return 0

## Sprite keys still without a texture (loading or a bad catalog path).
## Rows are reshaped to the bag's [type, count, name, sprite] view so both
## panels share one icon cache contract.
func missing_icons() -> Array:
	var shaped: Array = []
	for row in _rows:
		if row is Array and row.size() >= 3:
			shaped.append([str(row[0]), 1, str(row[1]), str(row[2])])
	return _icon_cache.missing(shaped)

func _recipe_name(recipe_id: String) -> String:
	for row in _rows:
		if row is Array and row.size() >= 2 and str(row[0]) == recipe_id:
			return str(row[1])
	return recipe_id

## ------------------------------------------------------------- rendering --

func _render() -> void:
	if not is_open or _content == null:
		return
	_title.text = "%s · 打造" % (_station_name if _station_name != "" else "打造")
	var ids := recipe_ids()
	if ids == _painted_ids and (not ids.is_empty() or _empty_note != null):
		_update_rows()
		return
	_rebuild()

func _rebuild() -> void:
	PanelUtil.clear(_content)
	_widgets.clear()
	_empty_note = null
	_painted_ids = recipe_ids()
	if _rows.is_empty():
		_empty_note = PanelUtil.label(_font, "这里没有可打造的东西。", 18)
		_content.add_child(_empty_note)
		return
	for row in _rows:
		if row is Array and row.size() >= 6:
			var widget := _recipe_block(row)
			_widgets.append(widget)
			_content.add_child(widget["root"])
	_content.add_child(PanelUtil.label(_font,
			"材料够时点「制作」 · 做出来的工具/武器在背包里点一下装到手上（影响 F）",
			16, Color(0.38, 0.27, 0.16)))

## Rewrite counts and enabled state on the existing rows.
func _update_rows() -> void:
	for widget in _widgets:
		var row := _row_by_id(str(widget["id"]))
		if row.is_empty():
			continue
		var can := bool(row[5])
		var needs: Label = widget["needs"]
		needs.text = _needs_text(row[4])
		needs.add_theme_color_override("font_color",
				PanelUtil.GREEN if can else PanelUtil.FRAME)
		var button: Button = widget["button"]
		button.disabled = not can
		button.tooltip_text = _button_hint(str(row[1]), can)
		var icon: TextureRect = widget["icon"]
		icon.texture = _icon_cache.texture_for(str(row[2]), _on_icon_loaded)

func _button_hint(display: String, can: bool) -> String:
	return ("材料齐全，可以做一把%s" % display) if can else "材料不够"

func _row_by_id(recipe_id: String) -> Array:
	for row in _rows:
		if row is Array and row.size() >= 6 and str(row[0]) == recipe_id:
			return row
	return []

func _recipe_block(row: Array) -> Dictionary:
	var recipe_id := str(row[0])
	var display := str(row[1])
	var sprite := str(row[2])
	var can := bool(row[5])

	var block := HBoxContainer.new()
	block.add_theme_constant_override("separation", 12)

	# A framed slot that stays put while the texture loads: swapping the
	# TextureRect's texture later is a repaint, not a rebuild.
	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(52, 52)
	slot.add_theme_stylebox_override("panel", _slot_style())
	var icon := TextureRect.new()
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 6.0
	icon.offset_top = 6.0
	icon.offset_right = -6.0
	icon.offset_bottom = -6.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = _icon_cache.texture_for(sprite, _on_icon_loaded)
	slot.add_child(icon)
	block.add_child(slot)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	text.add_child(PanelUtil.label(_font, display, 21))
	var needs := PanelUtil.label(_font, _needs_text(row[4]), 16,
			PanelUtil.GREEN if can else PanelUtil.FRAME)
	text.add_child(needs)
	block.add_child(text)

	var button := PanelUtil.make_button("制作", _font)
	button.custom_minimum_size = Vector2(86, 40)
	button.disabled = not can
	button.tooltip_text = _button_hint(display, can)
	button.pressed.connect(_on_craft_pressed.bind(recipe_id))
	block.add_child(button)
	return {"id": recipe_id, "root": block, "needs": needs,
			"button": button, "icon": icon}

## "铁矿石 3（有 1）· 木头 2（有 0）" — the counts the player can act on.
func _needs_text(needs: Variant) -> String:
	if not (needs is Array) or needs.is_empty():
		return "不需要材料"
	var parts: PackedStringArray = []
	for need in needs:
		if need is Array and need.size() >= 5:
			parts.append("%s %d（有 %d）" % [
					str(need[1]), int(need[2]), int(need[3])])
	return "  ·  ".join(parts)

func _slot_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.85, 0.76, 0.60, 0.55)
	sb.border_color = PanelUtil.FRAME
	sb.set_border_width_all(2)
	return sb

func _on_icon_loaded() -> void:
	if is_open:
		_update_rows()

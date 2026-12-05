extends CanvasLayer
## map_panel.gd — M key: a village-group overview plus the existing local map.
## Both views are read-only: selecting a place only highlights it, never moves
## the player. The side list mirrors whichever canvas is visible.

const U := preload("res://scripts/panel_util.gd")
const MapCanvas := preload("res://scripts/map_canvas.gd")
const WorldMapCanvas := preload("res://scripts/world_map_canvas.gd")

var is_open := false
var toggle_key := KEY_NONE
var _font: Font
var main: Node
var _canvas: MapCanvas
var _world_canvas: WorldMapCanvas
var _legend: VBoxContainer
var _legend_map := ""
var _world_legend_signature := ""
var _view := "world"
var _world_button: Button
var _local_button: Button

func setup_with_main(font: Font, main_node: Node) -> void:
	_font = font
	main = main_node
	var ui := U.build_shell(self, font, "MapLayer", 28, "世界地图", 860, 540)
	var holder: Node = ui.get("content")
	# View tabs sit in the header row, so the whole body below is map + list
	# and both stretch as tall as the panel allows.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	var title: Label = ui.get("title")
	var head: Node = title.get_parent()
	head.add_child(tabs)
	head.move_child(tabs, 1)  # between the title and the close button
	# Keep the title from expanding so the tabs hug it on the left; an
	# expanding spacer pushes the close button back to the right edge. Turning
	# autowrap off lets the title size to its own text width instead of
	# collapsing to a vertical stack when its fill flag is removed.
	title.size_flags_horizontal = 0
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	head.move_child(spacer, 2)  # between the tabs and the close button
	_world_button = _view_button("村庄群", "world", U.pixel_icon("map"))
	_local_button = _view_button("当前区域", "local", U.pixel_icon("pin"))
	tabs.add_child(_world_button)
	tabs.add_child(_local_button)
	_refresh_tab_styles()
	var split := HSplitContainer.new()
	split.add_theme_constant_override("separation", 14)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(split)

	# A wood-framed panel wraps both canvases (only one is visible at a time),
	# giving the map the same chunky game-UI border as the side legend panel.
	var map_holder := PanelContainer.new()
	map_holder.add_theme_stylebox_override("panel", _map_frame_style())
	map_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(map_holder)

	_world_canvas = WorldMapCanvas.new()
	_world_canvas.setup(font, main_node)
	_world_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_world_canvas.network_loaded.connect(_on_world_loaded)
	map_holder.add_child(_world_canvas)

	_canvas = MapCanvas.new()
	_canvas.setup(font, main_node)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.visible = false
	map_holder.add_child(_canvas)

	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", U.wood_style(Color(1, 1, 1, 1)))
	side.custom_minimum_size = Vector2(270, 0)
	split.add_child(side)
	var side_margin := MarginContainer.new()
	for s in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		side_margin.add_theme_constant_override(s, 10)
	side.add_child(side_margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_margin.add_child(scroll)
	# A filler VBox centers the short legend vertically; when the list grows
	# taller than the side panel the ScrollContainer takes over and scrolls.
	var legend_holder := VBoxContainer.new()
	legend_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	legend_holder.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll.add_child(legend_holder)
	_legend = VBoxContainer.new()
	_legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend.add_theme_constant_override("separation", 6)
	legend_holder.add_child(_legend)

	U.add_close_button(self, font)
	visible = false
	Game.snapshot_changed.connect(_on_snapshot)

func set_toggle_key(key: int) -> void:
	toggle_key = key

func open() -> void:
	if is_open: return
	is_open = true
	visible = true
	Modals.push(self)
	_world_canvas.invalidate()
	set_view("world")

func close() -> void:
	if not is_open: return
	is_open = false
	visible = false
	Modals.pop(self)

func modal_input(event: InputEvent) -> bool:
	if not is_open: return false
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.keycode == toggle_key):
		close()
	return true

func verb_hint() -> String:
	return "Esc / M 关闭"

func _on_snapshot() -> void:
	if not is_open:
		return
	# Rebuild buttons only when their content changes; snapshot ticks otherwise
	# repaint the canvases without making the hovered row flicker.
	var map_id: String = main.current_map_id() if main != null else ""
	if map_id != _legend_map:
		_legend_map = map_id
		refresh()
	elif _view == "world":
		_world_canvas.refresh()
		if _world_canvas.legend_signature() != _world_legend_signature:
			_rebuild_world_legend()
	else:
		_canvas.refresh()

func _view_button(text: String, view: String, icon: Texture2D) -> Button:
	var button := Button.new()
	button.text = " " + text
	button.icon = icon
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.button_pressed = _view == view
	button.custom_minimum_size = Vector2(118, 40)
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", U.INK)
	button.add_theme_color_override("font_hover_color", U.INK)
	button.add_theme_color_override("font_pressed_color", U.INK)
	button.add_theme_stylebox_override("hover", U.wood_style(Color(1.06, 0.98, 0.86, 1)))
	button.add_theme_stylebox_override("pressed", U.wood_style(Color(0.82, 0.76, 0.66, 1)))
	button.add_theme_stylebox_override("focus", U.wood_style(Color(0.92, 0.88, 0.78, 1)))
	button.pressed.connect(set_view.bind(view))
	return button

func _tab_style(selected: bool) -> StyleBoxTexture:
	# The selected tab glows gold so it reads as a real toggle, not flat text.
	return U.wood_style(Color(1.1, 0.9, 0.6, 1) if selected else Color(0.92, 0.88, 0.78, 1))

func _refresh_tab_styles() -> void:
	if _world_button == null or _local_button == null:
		return
	_world_button.add_theme_stylebox_override("normal", _tab_style(_view == "world"))
	_local_button.add_theme_stylebox_override("normal", _tab_style(_view == "local"))

func _map_frame_style() -> StyleBoxTexture:
	# Reuse the game's wood nine-slice frame so the map border matches every
	# other panel, instead of the hand-drawn hairline the canvas used to draw.
	var sb := StyleBoxTexture.new()
	sb.texture = load(U.WOOD_FRAME)
	sb.texture_margin_left = 8
	sb.texture_margin_top = 8
	sb.texture_margin_right = 8
	sb.texture_margin_bottom = 8
	sb.modulate_color = Color(1, 1, 1, 1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _item_style(bright: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(clampf(0.949 * bright, 0.0, 1.0),
			clampf(0.812 * bright, 0.0, 1.0), clampf(0.553 * bright, 0.0, 1.0), 1.0)
	sb.border_color = U.FRAME
	sb.set_border_width_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func set_view(view: String) -> void:
	if view != "world" and view != "local":
		return
	_view = view
	_refresh_tab_styles()
	if _world_canvas == null or _canvas == null:
		return
	_world_canvas.visible = view == "world"
	_canvas.visible = view == "local"
	_world_button.button_pressed = view == "world"
	_local_button.button_pressed = view == "local"
	refresh()

func current_view() -> String:
	return _view

func refresh() -> void:
	if _canvas == null or _world_canvas == null: return
	_legend_map = str(main.current_map_id()) if main != null else ""
	_world_canvas.refresh()
	_canvas.refresh()
	if _view == "world":
		_rebuild_world_legend()
	else:
		_rebuild_local_legend()

func _rebuild_world_legend() -> void:
	U.clear(_legend)
	_world_legend_signature = _world_canvas.legend_signature()
	var hint := Label.new()
	hint.text = "村庄群总图 · 点击只高亮\n任务随发布者日程落点，不传送"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", U.INK)
	_legend.add_child(hint)
	for row in _world_canvas.legend_rows():
		var lines: Array[String] = []
		var status := ""
		if bool(row.get("current", false)):
			status += "  ● 当前位置"
		if int(row.get("available", 0)) > 0:
			status += "  ! 可接 %d" % int(row["available"])
		if int(row.get("active", 0)) > 0:
			status += "  进行 %d" % int(row["active"])
		lines.append(str(row.get("label", "")) + status)
		for quest in row.get("quests", []):
			lines.append("  %s · %s" % [str(quest.get("title", "")),
					"可接" if str(quest.get("state", "")) == "not-offered" else "进行中"])
		var button := Button.new()
		button.text = "\n".join(lines)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 42)
		button.add_theme_font_override("font", _font)
		button.add_theme_font_size_override("font_size", 13)
		button.add_theme_color_override("font_color", U.INK)
		button.add_theme_color_override("font_hover_color", U.INK)
		button.add_theme_stylebox_override("normal", _item_style(1.0))
		button.add_theme_stylebox_override("hover", _item_style(1.12))
		button.add_theme_stylebox_override("pressed", _item_style(0.86))
		button.pressed.connect(_world_canvas.focus.bind(str(row["id"])))
		_legend.add_child(button)

func _on_world_loaded() -> void:
	if is_open and _view == "world":
		_rebuild_world_legend()

func _rebuild_local_legend() -> void:
	U.clear(_legend)
	for row in _canvas.legend_rows():
		var label := str(row.get("label", ""))
		var kind := str(row.get("kind", ""))
		var pos: Vector2 = row.get("pos", Vector2.ZERO)
		var button := Button.new()
		button.text = "%s %s  (%d,%d)" % [
				"◈" if kind == "portal" else ("●" if kind == "npc" else "·"),
				label, int(pos.x), int(pos.y)]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 40)
		button.add_theme_font_override("font", _font)
		button.add_theme_font_size_override("font_size", 14)
		button.add_theme_color_override("font_color", U.INK)
		button.add_theme_color_override("font_hover_color", U.INK)
		button.add_theme_stylebox_override("normal", _item_style(1.0))
		button.add_theme_stylebox_override("hover", _item_style(1.12))
		button.add_theme_stylebox_override("pressed", _item_style(0.86))
		button.pressed.connect(_on_legend_pressed.bind(label))
		_legend.add_child(button)

func _on_legend_pressed(label: String) -> void:
	_canvas.focus(label)

func item_count() -> int:
	return _canvas.item_count() if _canvas != null else 0

func overview() -> WorldMapCanvas:
	return _world_canvas

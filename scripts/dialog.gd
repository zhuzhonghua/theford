extends CanvasLayer
## dialog.gd — the Talk Panel: portrait box at the bottom, topic menu above.
## The panel / portrait / labels / menu are authored in main.tscn; this script
## only fills them and owns the open-close flow.
## Line source: Game (Scheme VM on its own thread). Recipe:
##   玩家选话题 → Scheme 查状态（LLM 可用时生成台词）→ 确定性状态更新
## All calls are async RPC (Game.call_async), so the main thread keeps
## rendering while the logic thread thinks.
##
## NPCs keep the bottom parchment. Readable fixtures (signs, steles, old trees)
## use a centred, scrollable reading panel built from PanelUtil: their prose is
## often much longer than a talk line, and the old bottom box paged it one E at
## a time. Both modes share this script, so the acceptance API (is_open,
## dialog_text, close, modal_input) stays the same.
const PanelUtil := preload("res://scripts/panel_util.gd")
const LORE_FRAME := "res://assets/na/Ui/Dialog/DialogueBoxSimple.png"
const LORE_PLAQUE := "res://assets/na/Ui/Dialog/ChoiceBox.png"

# Portrait asset paths come from data/catalog.scm (catalog-faceset).
# The npc_id keys must match scheme/game/main.scm.

var cjk_font: Font

@onready var _portrait: TextureRect = $Box/Portrait
@onready var _name_label: Label = $Box/NameLabel
@onready var _text: RichTextLabel = $Box/Text
@onready var _box: NinePatchRect = $Box
@onready var _menu: NinePatchRect = $Menu
@onready var _menu_vbox: VBoxContainer = $Menu/MenuVBox

## The box grows with the reply instead of leaving a fixed three-line hole:
## short lines keep a compact box; long lines are split into pages the player
## turns with E, so the whole sentence is readable in normal play without a
## hidden HUD or a scrollbar. The source tag keeps its own strip under the text.
const TEXT_TOP := 54.0
const TEXT_MIN_HEIGHT := 64.0
const TEXT_MAX_HEIGHT := 264.0
const BOX_BOTTOM_STRIP := 30.0
const LINE_SEPARATION := 6

var _menu_gap := 14.0

var is_open := false
var _npc_id := ""
var _base_name := ""
## Display name without the 熟识度 suffix; the suffix is added per turn.
var _raw_name := ""
## Small line-source tag inside the dialogue box. Shown even while recording
## (F1 mechanism HUD is hidden then), so the LLM's role stays visible on video.
var _source_label: Label
var _typing := false
var _type_speed := 40.0  # visible ratio per second
# True-token streaming: while `game:talk` is in flight, pieces arrive via
# Game.stream_pieces (worker thread -> bridge poll) and are appended live.
var _stream_live := false
var _stream_buf := ""
## Long replies are split into pages so nothing hides behind a scrollbar/HUD.
var _pages := PackedStringArray()
var _page_index := 0
var _source_base := ""
## Readable-fixture narrator: no portrait, no topic menu, base text plus one
## optional streamed model detail. The learned/decision machinery stays off.
var _lore_mode := false
var _stream_base := ""
## Centred reading panel: a child CanvasLayer so main.tscn stays untouched.
var _lore_layer: CanvasLayer
var _lore_text: RichTextLabel
var _lore_title: Label
var _lore_source: Label
var _lore_scroll: ScrollContainer
var _lore_frame: NinePatchRect
var _lore_close: Button
var _lore_rule: ColorRect

func _ready() -> void:
	visible = false
	_text.add_theme_constant_override("line_separation", LINE_SEPARATION)
	_source_label = Label.new()
	_source_label.name = "SourceLabel"
	_source_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_source_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_source_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_source_label.offset_left = -700.0
	_source_label.offset_top = -28.0
	_source_label.offset_right = -16.0
	_source_label.offset_bottom = -12.0
	$Box.add_child(_source_label)
	_menu.visible = false
	Game.stream_pieces.connect(_on_stream_pieces)

## Called by main.gd with the project's bundled CJK font (see _load_cjk_font).
func apply_font(f: Font) -> void:
	cjk_font = f
	_name_label.add_theme_font_override("font", f)
	_text.add_theme_font_override("normal_font", f)
	if _source_label != null:
		_source_label.add_theme_font_override("font", f)
		_source_label.add_theme_font_size_override("font_size", 15)
		_source_label.add_theme_color_override("font_color", Color(0.45, 0.32, 0.20, 0.9))
	_build_lore_panel(f)

## One code-built modal for every long readable text. It borrows the game's
## own parchment-and-orange dialogue art (the talk box uses the same family),
## with a title plaque and a footer hint, so an inscription reads as an in-game
## object instead of a generic product modal. The scroll container is still a
## real ScrollContainer: long steles stay fully readable, not paged by E.
func _build_lore_panel(f: Font) -> void:
	if _lore_layer != null:
		return
	_lore_layer = CanvasLayer.new()
	_lore_layer.name = "LorePanel"
	_lore_layer.layer = 29
	add_child(_lore_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_lore_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.05, 0.72)  # warm dusk, not a blue app overlay
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var frame := NinePatchRect.new()
	frame.texture = load(LORE_FRAME)
	frame.patch_margin_left = 12
	frame.patch_margin_top = 10
	frame.patch_margin_right = 12
	frame.patch_margin_bottom = 10
	frame.anchor_left = 0.5
	frame.anchor_top = 0.5
	frame.anchor_right = 0.5
	frame.anchor_bottom = 0.5
	frame.offset_left = -380.0
	frame.offset_top = -260.0
	frame.offset_right = 380.0
	frame.offset_bottom = 260.0
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(frame)
	_lore_frame = frame

	# Small parchment nameplate, like the one on the bottom talk box.
	var plaque := NinePatchRect.new()
	plaque.texture = load(LORE_PLAQUE)
	plaque.patch_margin_left = 8
	plaque.patch_margin_top = 6
	plaque.patch_margin_right = 8
	plaque.patch_margin_bottom = 6
	plaque.offset_left = 22.0
	plaque.offset_top = 12.0
	plaque.offset_right = 244.0
	plaque.offset_bottom = 48.0
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(plaque)
	_lore_title = PanelUtil.label(f, "阅读", 22, PanelUtil.INK)
	_lore_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lore_title.offset_left = 12.0
	_lore_title.offset_top = 2.0
	_lore_title.offset_right = -12.0
	_lore_title.offset_bottom = -2.0
	_lore_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lore_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lore_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(_lore_title)

	# Reuse the exact close button the other panels get from PanelUtil: same
	# centred icon, 36×36 hit area and 12px inset from the frame edge. Keeping
	# its own offsets here was what made it look pasted on. Only the hover and
	# pressed colours are added, so the mouse actually gets a visible response.
	var close := PanelUtil.add_close_button(self, f, frame)
	close.name = "CloseButton"
	# PanelUtil now gives every panel the same top/right inset (12px).
	var hover := PanelUtil.close_style()
	hover.bg_color = Color(0.89, 0.74, 0.45, 1.0)
	close.add_theme_stylebox_override("hover", hover)
	var pressed := PanelUtil.close_style()
	pressed.bg_color = Color(0.76, 0.57, 0.32, 1.0)
	close.add_theme_stylebox_override("pressed", pressed)
	_lore_close = close

	# Decoration must never steal hover from the button painted under it. The
	# rule also sits below the button with a gap, not across its lower border.
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = PanelUtil.GOLD
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.anchor_right = 1.0
	rule.offset_left = 28.0
	rule.offset_right = -12.0  # ends under the close button's right edge
	rule.offset_top = 56.0
	rule.offset_bottom = 58.0
	frame.add_child(rule)
	_lore_rule = rule

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.offset_left = 30.0
	margin.offset_top = 74.0
	margin.offset_right = -30.0
	margin.offset_bottom = -48.0
	frame.add_child(margin)
	_lore_scroll = ScrollContainer.new()
	_lore_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_lore_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_lore_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lore_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_lore_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	_lore_scroll.add_child(content)
	_lore_text = PanelUtil.rich_text(f, 21)
	# The outer ScrollContainer owns the wheel; a nested scrolling label would
	# swallow it and leave the plaque fixed while the words moved.
	_lore_text.scroll_active = false
	_lore_text.fit_content = true
	content.add_child(_lore_text)
	_style_lore_scrollbar(_lore_scroll)

	_lore_source = PanelUtil.label(f, "", 14, PanelUtil.INK)
	_lore_source.anchor_right = 1.0
	_lore_source.anchor_top = 1.0
	_lore_source.anchor_bottom = 1.0
	_lore_source.offset_left = 32.0
	_lore_source.offset_top = -40.0
	_lore_source.offset_right = -360.0
	_lore_source.offset_bottom = -12.0
	_lore_source.autowrap_mode = TextServer.AUTOWRAP_OFF
	_lore_source.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_lore_source)
	var hint := PanelUtil.label(f, "E / Esc 合上 · 滚轮翻看", 14, PanelUtil.INK)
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
	_lore_layer.visible = false

## The default grey scrollbar broke the parchment illusion. Give it the same
## brown edge and gold grabber as the rest of the game's UI.
func _style_lore_scrollbar(scroll: ScrollContainer) -> void:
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

func close_panel() -> void:
	close()

## ------------------------------------------------------------------ flow --

func open_npc(npc: Node2D) -> void:
	_lore_mode = false
	_stream_base = ""
	_text = $Box/Text
	$Box.visible = true
	if _lore_layer != null:
		_lore_layer.visible = false
	_portrait.visible = true
	_npc_id = npc.npc_id
	await _set_portrait(_npc_id)
	_base_name = npc.display_name
	_raw_name = npc.display_name
	_name_label.text = _base_name
	_source_base = ""
	_set_source("")
	npc.face_towards(position_of_player())
	_clear_menu()
	_text.text = ""
	_pages.clear()
	_page_index = 0
	_fit_box()
	visible = true
	is_open = true
	Modals.push(self)
	Audio.play("dialog-open")
	# Canned greeting (no LLM), then topics straight from Scheme data.
	var greet: Variant = await Game.call_async("game:greet", [_npc_id])
	if not is_open:
		return
	var line: String = "……"
	if greet is Array and greet.size() >= 1:
		line = str(greet[0])
	# 4th element: 熟识度 tier. The name plate says how well the player knows
	# this villager, so a new tier is readable the moment the panel opens.
	if greet is Array and greet.size() >= 4:
		_set_relation(str(greet[3]))
	_type_out_free(line)
	var topics: Variant = await Game.call_async("game:topics", [_npc_id])
	if not is_open:
		return
	var i := 1
	if topics is Array:
		for t in topics:
			if t is Array and t.size() == 2:
				_add_choice(str(t[1]), str(t[0]), i)
				i += 1

func close() -> void:
	if is_open:
		Audio.play("dialog-close")
	visible = false
	is_open = false
	Modals.pop(self)
	_typing = false
	if _lore_layer != null:
		_lore_layer.visible = false
	_text = $Box/Text
	_text.text = ""
	_pages.clear()
	_page_index = 0
	_source_base = ""
	_lore_mode = false
	_stream_base = ""
	_set_source("")

## E on a readable fixture: authored line immediately, then the same streamed
## model path NPCs use may append one detail. No topics, no world mutation.
func open_lore(host: String, title: String, text: String) -> void:
	_lore_mode = true
	_npc_id = ""
	_base_name = title
	_raw_name = title
	_name_label.text = title
	_portrait.visible = false
	_source_base = ""
	_set_source("")
	_clear_menu()
	# Long prose lives in the centred reading panel, not the bottom talk box.
	# _text is redirected so dialog_text()/acceptance still see the same line.
	if _lore_layer == null:
		_build_lore_panel(cjk_font)
	_text = _lore_text
	_lore_title.text = title
	_text.text = text
	_pages.clear()
	_page_index = 0
	_stream_base = text
	_stream_buf = ""
	$Box.visible = false
	_lore_layer.visible = true
	_lore_scroll.scroll_vertical = 0
	visible = true
	is_open = true
	Modals.push(self)
	Audio.play("dialog-open")
	_stream_live = true
	var out: Variant = await Game.call_async("game:read", [host])
	_stream_live = false
	_stream_buf = ""
	if not is_open:
		return
	var base := text
	var flavor := ""
	var source := ""
	if out is Array:
		if out.size() >= 1:
			base = str(out[0])
		if out.size() >= 2:
			flavor = str(out[1])
		if out.size() >= 3:
			source = str(out[2])
	_stream_base = ""
	var full := base
	if not flavor.is_empty():
		full += "\n" + flavor
	# The whole text is shown now; paging still applies if it grew long.
	_show_reply(full, true)
	_set_source(_lore_source_text(source))

func _lore_source_text(source: String) -> String:
	match source:
		"llm": return "叙述 · AI 实时生成"
		"cache": return "叙述 · 村庄记得"
		"stub": return "叙述 · 预置"
		"canned": return "叙述 · 预置"
		"fallback": return "叙述 · 模型未产出"
		_: return ""

## 熟识度 tier on the name plate; "" leaves the plain display name.
func _set_relation(tier: String) -> void:
	if _raw_name == "":
		return
	_base_name = _raw_name if tier == "" else _raw_name + "（" + tier + "）"
	_name_label.text = _base_name

## Name plate text, including the tier suffix and the "记住了" marker.
func name_text() -> String:
	return _name_label.text

## Id of the npc currently being talked to, "" when the panel is closed.
func current_npc_id() -> String:
	return _npc_id if is_open else ""

## True while the centred reading panel (not the bottom talk box) is up.
func lore_panel_open() -> bool:
	return is_open and _lore_mode

func lore_title() -> String:
	return _lore_title.text if _lore_title != null else ""

## How far the reading panel can scroll. Acceptance uses it to prove a long
## inscription is reachable instead of clipped behind a fixed-height box.
## Resource path of the reading panel's frame. Acceptance uses it to keep the
## panel on the game's own dialogue art instead of drifting back to a generic
## product modal.
func lore_frame_path() -> String:
	if _lore_frame == null or _lore_frame.texture == null:
		return ""
	return _lore_frame.texture.resource_path

func lore_scroll_max() -> int:
	if _lore_scroll == null:
		return 0
	var bar := _lore_scroll.get_v_scroll_bar()
	return int(bar.max_value) if bar != null else 0

## Close-button layout as seen by the mouse. Acceptance checks that no other
## mouse-stopping decoration covers the button and that the gold rule starts
## below it: an overlapping rule used to steal hover and make the X flicker.
func lore_close_metrics() -> Dictionary:
	if _lore_frame == null or _lore_close == null or _lore_rule == null:
		return {}
	var button: Rect2 = _lore_close.get_rect()
	var normal := _lore_close.get_theme_stylebox("normal")
	var hover := _lore_close.get_theme_stylebox("hover")
	var hover_distinct := true
	if normal is StyleBoxFlat and hover is StyleBoxFlat:
		hover_distinct = (normal as StyleBoxFlat).bg_color != (hover as StyleBoxFlat).bg_color
	var blockers: Array[String] = []
	for child in _lore_frame.get_children():
		if child == _lore_close or not (child is Control):
			continue
		var control := child as Control
		if (control.mouse_filter == Control.MOUSE_FILTER_STOP
				and control.get_rect().intersects(button)):
			blockers.append(String(control.name))
	return {
		"button": button,
		"size": _lore_close.size,
		"rule": _lore_rule.get_rect(),
		"blockers": blockers,
		"hover_distinct": hover_distinct,
	}

func verb_hint() -> String:
	return "E / Esc 关闭阅读面板" if lore_panel_open() else ""

## Current visible panel text; acceptance uses it to prove a readable fixture
## showed its authored line or the narrator's detail.
func dialog_text() -> String:
	return _text.text

func _clear_menu() -> void:
	# queue_free, not free: a choice button is often inside its own pressed
	# signal when this runs, and a locked object cannot be freed.
	for child in _menu_vbox.get_children():
		_menu_vbox.remove_child(child)
		child.queue_free()
	# No buttons means no menu frame: the reply is thinking/streaming and the
	# box is still growing, so an empty frame would just sit on top of it.
	_menu.visible = false

func _add_choice(label: String, topic_key: String, hotkey: int) -> void:
	var b := Button.new()
	b.text = "%d. %s" % [hotkey, label]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if cjk_font:
		b.add_theme_font_override("font", cjk_font)
		b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(func() -> void: _choose(topic_key))
	_menu_vbox.add_child(b)
	_layout_menu()

func _add_choices_after_reply() -> void:
	_clear_menu()
	var leave := Button.new()
	leave.text = "1. 离开" if _lore_mode else "1. 再见"
	if cjk_font:
		leave.add_theme_font_override("font", cjk_font)
		leave.add_theme_font_size_override("font_size", 24)
	leave.custom_minimum_size = Vector2(0, 40)
	leave.pressed.connect(close)
	_menu_vbox.add_child(leave)
	_layout_menu()

## Acceptance hook: the numbers _fit_box works with. A replay can prove that a
## short line stays compact and a long line is paged instead of spilling out.
func layout_metrics() -> Dictionary:
	var content_h := float(_text.get_content_height())
	return {
		"content_h": content_h,
		"text_h": _text.offset_bottom - _text.offset_top,
		"box_h": _box.offset_bottom - _box.offset_top,
		"text_bottom": _text.offset_bottom,
		"min_h": TEXT_MIN_HEIGHT,
		"max_h": TEXT_MAX_HEIGHT,
		"pages": _pages.size(),
		"page_index": _page_index,
		"last_page": _pages.size() <= 1 or _page_index >= _pages.size() - 1,
		"scroll_active": _text.scroll_active,
	}

## Height of the characters revealed so far by the typewriter. Sizing the box
## to this (not the full line) removes the brief "big blank" while typing.
func _visible_content_height() -> float:
	var total := _text.get_total_character_count()
	if total <= 0:
		return float(_text.get_content_height())
	var shown := int(ceil(float(total) * _text.visible_ratio))
	shown = clampi(shown, 1, total)
	var line := _text.get_character_line(shown - 1)
	if line < 0:
		line = 0
	return float(_text.get_line_offset(line)) + float(_text.get_line_height(line))

## Split a reply on wrapped-line boundaries. Each page is at most the readable
## text height, so it fits the parchment whole — no scrollbar, no hidden HUD.
func _split_pages(text: String) -> PackedStringArray:
	var pages := PackedStringArray()
	if text.is_empty():
		pages.append(text)
		return pages
	_text.text = text
	var lines := _text.get_line_count()
	if lines <= 0:
		pages.append(text)
		return pages
	var line_h := maxf(1.0, float(_text.get_line_height(0) + LINE_SEPARATION))
	var per_page := maxi(1, int(floor(TEXT_MAX_HEIGHT / line_h)))
	var i := 0
	while i < lines:
		var first := _text.get_line_range(i).x
		var j := mini(i + per_page - 1, lines - 1)
		var past := _text.get_line_range(j).y
		pages.append(text.substr(first, maxi(0, past - first)))
		i = j + 1
	return pages

## Fit the parchment to the current text. With `use_visible` the typewriter's
## partial line is measured, so the box grows with what the player can see.
func _fit_box(use_visible := false) -> void:
	if _text == null or _box == null or _lore_mode:
		return  # the reading panel is sized by the shell, not the talk box
	var measured := _visible_content_height() if use_visible else float(_text.get_content_height())
	var text_h := clampf(measured, TEXT_MIN_HEIGHT, TEXT_MAX_HEIGHT)
	_text.offset_top = TEXT_TOP
	_text.offset_bottom = TEXT_TOP + text_h
	_text.scroll_active = false
	_text.scroll_following = false
	_box.offset_top = _box.offset_bottom - (TEXT_TOP + text_h + BOX_BOTTOM_STRIP)
	_layout_menu()

## The menu frame is anchored to the bottom-right of the screen; grow it
## upward as choices are added so the last button never falls out of the box,
## and keep it just above the dialogue frame as that frame changes height.
func _layout_menu() -> void:
	var count := _menu_vbox.get_child_count()
	var inner := 20 + count * 46
	inner = mini(inner, 460)
	_menu_vbox.offset_bottom = inner - 10
	var bottom: float = _box.offset_top - _menu_gap
	_menu.offset_bottom = bottom
	_menu.offset_top = bottom - inner
	_menu.visible = count > 0

func _choose(topic: String) -> void:
	# Trading is a UI action, not a conversation turn: Scheme only offers this
	# choice to shopkeepers, and the panel asks Scheme for every price and
	# performs every transaction. No LLM call, no relation gain, no wait.
	if topic == "trade":
		close()
		Effects.dispatch([["shop", _npc_id]])
		return
	# Gifting is likewise a UI action: no conversation turn, no model wait and
	# no relation gain from the chat path. Scheme judges it in game:give.
	if topic == "gift":
		close()
		Effects.dispatch([["gift", _npc_id]])
		return
	_clear_menu()
	_stream_live = true
	_stream_buf = ""
	_text.text = "……（思考中）"
	_text.visible_ratio = 1.0
	_fit_box()
	var out: Variant = await Game.call_async("game:talk", [_npc_id, topic])
	_stream_live = false
	if not is_open:
		return
	var reply: String = "……（不知为何沉默了）"
	var learned := false
	if out is Array and out.size() >= 3:
		reply = str(out[0])
		if out.size() >= 4:
			learned = bool(out[3])
		if out.size() >= 5 and out[4] is Array:
			_source_base = _source_text(out[4])
			_set_source(_source_base)
		# 6th element: the tier after this turn (the exchange itself counts).
		if out.size() >= 6:
			_set_relation(str(out[5]))
		# 7th element: the tier-up line, "" when the turn did not cross one.
		# Crossing a tier is the one moment the player should notice, so it goes
		# to the message stack (and the log panel) with the level-up sound.
		if out.size() >= 7:
			var up := str(out[6])
			if up != "":
				var host: Node = get_parent()
				if host != null and host.runtime != null:
					host.runtime._log_line(up)
				Audio.play("levelup")
	_stream_live = false
	_stream_buf = ""
	if learned:
		# "learned" line: this exact (NPC, topic, village state) hit the Scheme
		# cache, so the answer is stable — mark it on the name plate.
		_name_label.text = _base_name + "  📖 记住了"
	else:
		_name_label.text = _base_name
	var shown_live: bool = _text.text != "" and _text.visible_ratio >= 1.0
	# Paging shows the whole reply inside the dialogue itself; no HUD/scrollbar.
	# If the token stream already revealed it, skip re-typing page one.
	_show_reply(reply, shown_live)

## Split the final line into pages and show the first one. Long replies are
## read here, in the talk panel, by pressing E — never in the F1 HUD.
func _show_reply(reply: String, instant: bool) -> void:
	var full := _strip_name(reply).strip_edges()
	if _lore_mode:
		# The reading panel scrolls; no E-paging through a long inscription.
		_pages = PackedStringArray([full])
		_page_index = 0
		_text.text = full
		_text.visible_ratio = 1.0
		return
	_pages = _split_pages(full)
	_page_index = 0
	_show_page(instant)

func _show_page(instant := false) -> void:
	if _pages.is_empty():
		return
	_text.text = _pages[_page_index]
	_text.visible_ratio = 1.0 if instant else 0.0
	_fit_box(true)
	# Menu appears only on the last page; until then E means "next page".
	if _page_index >= _pages.size() - 1:
		_add_choices_after_reply()
		_set_source(_source_base)
	else:
		_clear_menu()
		_set_source("E 继续 · 第 %d/%d 页" % [_page_index + 1, _pages.size()])
	if instant or DisplayServer.get_name() == "headless":
		_text.visible_ratio = 1.0
		_fit_box()
		return
	_typing = true
	_run_typewriter(_text.text)

## True when E has another page to reveal. Used by modal_input and acceptance.
func next_page() -> bool:
	if _lore_mode:
		return false
	if not is_open or _page_index >= _pages.size() - 1:
		return false
	_page_index += 1
	_show_page()
	return true

## Live stream from the worker: replace the "thinking" placeholder with real
## text the moment the first token lands, then keep appending. The retrievable
## final reply replaces this afterwards (same text, so no visible jump).
func _on_stream_pieces(pieces: PackedStringArray) -> void:
	if not _stream_live or not is_open:
		return
	for p in pieces:
		_stream_buf += p
	# Qwen often emits leading/trailing newlines before the actual sentence.
	# Without this trim the box first grows to fit blank lines, then visibly
	# "squeezes" them out as real characters arrive.
	var shown := _stream_buf.strip_edges()
	if shown.is_empty():
		return
	if _lore_mode:
		# Append the model's detail in place; the scroll container exposes the
		# rest of a long paragraph and the authored line stays above it.
		_text.text = (_stream_base + "\n" if not _stream_base.is_empty() else "") + shown
		_text.visible_ratio = 1.0
		Audio.play("type")
		return
	if _text.text == "……（思考中）" or _text.text == "……":
		_text.text = ""
	_typing = false
	# Show only what fits on one page: the rest is still in _stream_buf and
	# will be written into the talk panel as pages once the line is complete.
	var pages := _split_pages(shown)
	var first := pages[0] if not pages.is_empty() else shown
	# A narrator panel keeps the authored line visible while the detail streams.
	if not _stream_base.is_empty():
		_text.text = _stream_base + "\n" + first
	else:
		_text.text = first
	_text.visible_ratio = 1.0
	_fit_box()
	# The Audio autoload throttles this per key, so a fast token stream still
	# reads as steady typing instead of a machine-gun of clicks.
	Audio.play("type")

## Line-source tag: decision = (topic intent verdict reason source model
## prefill-tps decode-tps quality), from game:talk. Short on purpose — this
## sits under the dialogue text, not in the F1 mechanism HUD.
func _source_text(decision: Array) -> String:
	var source := str(decision[4]) if decision.size() > 4 else ""
	match source:
		"llm":
			var decode := float(decision[7]) if decision.size() > 7 else 0.0
			return "AI 实时生成 · 解码 %.0f 字/秒" % decode
		"cache":
			return "村庄记得 · 缓存命中"
		"canned":
			return "剧本台词 · 确定性回复"
		"fallback":
			return "预置台词 · 模型未产出"
		_:
			return ""

func _set_source(text: String) -> void:
	if _lore_mode:
		if _lore_source != null:
			_lore_source.text = text
		return
	if _source_label != null:
		_source_label.text = text

## Fire-and-forget typewriter for lines already known (greeting / reply).
func _type_out_free(line: String) -> void:
	# Greeting stays a single page: open_npc adds the topic menu afterwards.
	var text := _strip_name(line)
	_pages = PackedStringArray([text])
	_page_index = 0
	_text.text = text
	_text.visible_ratio = 0.0
	_fit_box(true)
	_typing = true
	_run_typewriter(_text.text)

## Lines from Scheme are authored as "老王：……"; the panel already shows the
## name above the text, so drop the duplicated prefix.
func _strip_name(line: String) -> String:
	for sep in ["：", ":"]:
		var prefix: String = _base_name + str(sep)
		if line.begins_with(prefix):
			return line.substr(prefix.length())
	return line

func _run_typewriter(line: String) -> void:
	# Headless acceptance runs skip presentation time; manual GM playback in a
	# window keeps the typewriter so the replay still reads like a conversation.
	if DisplayServer.get_name() == "headless":
		_text.visible_ratio = 1.0
		_fit_box()
		_typing = false
		# One cue per line keeps the audio acceptance meaningful even though
		# the visible typewriter is skipped.
		Audio.play("type")
		return
	var t := 0.0
	while t < 8.0:  # safety cap so a long LLM line still completes
		var dt := get_process_delta_time()
		t += dt
		_text.visible_ratio = clampf(
			_text.visible_ratio + dt * _type_speed / maxf(1.0, line.length()),
			0.0, 1.0)
		_fit_box(true)
		Audio.play("type")
		await get_tree().process_frame
		if _text.visible_ratio >= 1.0:
			break
	_fit_box()
	_typing = false

## Called by the modal stack while this dialog is on top.
func modal_input(event: InputEvent) -> bool:
	if not is_open:
		return false
	if _lore_mode:
		if event.is_action_pressed("interact") \
				or (event is InputEventKey and event.pressed and not event.echo \
						and event.keycode == KEY_ESCAPE):
			close()
			return true
		return false
	if event.is_action_pressed("interact"):
		if _typing:
			_text.visible_ratio = 1.0
			_fit_box()
			_typing = false
		elif not next_page():
			close()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var idx: int = event.keycode - KEY_1 + 1
		if idx >= 1 and idx <= 9:
			var buttons := _menu_vbox.get_children()
			if idx <= buttons.size():
				var b: Button = buttons[idx - 1]
				b.pressed.emit()
			return true
	return false

func position_of_player() -> Vector2:
	var main: Node = get_parent()
	return main.player.position if main and main.player else Vector2.ZERO

func _set_portrait(npc_id: String) -> void:
	var path: Variant = await Game.call_async("game:catalog-faceset", [npc_id])
	# Never fall back to the previous speaker's face: an empty or broken
	# faceset must show an empty portrait box, not an unrelated NPC's portrait.
	if path == null or str(path) == "":
		_portrait.texture = null
		return
	var at := AtlasTexture.new()
	at.atlas = load("res://" + str(path))
	if at.atlas == null:
		_portrait.texture = null
		return
	at.region = Rect2(0, 0, 38, 38)
	_portrait.texture = at

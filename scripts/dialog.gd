extends CanvasLayer
## dialog.gd — the Talk Panel: portrait box at the bottom, topic menu above.
## The panel / portrait / labels / menu are authored in main.tscn; this script
## only fills them and owns the open-close flow.
## Line source: Game (Scheme VM on its own thread). Recipe:
##   玩家选话题 → Scheme 查状态（LLM 可用时生成台词）→ 确定性状态更新
## All calls are async RPC (Game.call_async), so the main thread keeps
## rendering while the logic thread thinks.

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

## ------------------------------------------------------------------ flow --

func open_npc(npc: Node2D) -> void:
	_lore_mode = false
	_stream_base = ""
	_portrait.visible = true
	_npc_id = npc.npc_id
	await _set_portrait(_npc_id)
	_base_name = npc.display_name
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
	_name_label.text = title
	_portrait.visible = false
	_source_base = ""
	_set_source("")
	_clear_menu()
	_text.text = text
	_pages.clear()
	_page_index = 0
	_stream_base = text
	_stream_buf = ""
	_fit_box(true)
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

## Id of the npc currently being talked to, "" when the panel is closed.
func current_npc_id() -> String:
	return _npc_id if is_open else ""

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
	if _text == null or _box == null:
		return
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
	_pages = _split_pages(_strip_name(reply).strip_edges())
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
	if path == null or str(path) == "":
		return
	var at := AtlasTexture.new()
	at.atlas = load("res://" + str(path))
	at.region = Rect2(0, 0, 38, 38)
	_portrait.texture = at

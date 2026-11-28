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
@onready var _menu: NinePatchRect = $Menu
@onready var _menu_vbox: VBoxContainer = $Menu/MenuVBox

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

func _ready() -> void:
	visible = false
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
	_npc_id = npc.npc_id
	await _set_portrait(_npc_id)
	_base_name = npc.display_name
	_name_label.text = _base_name
	_set_source("")
	npc.face_towards(position_of_player())
	_clear_menu()
	_text.text = ""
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
	_set_source("")

## Id of the npc currently being talked to, "" when the panel is closed.
func current_npc_id() -> String:
	return _npc_id if is_open else ""

func _clear_menu() -> void:
	# queue_free, not free: a choice button is often inside its own pressed
	# signal when this runs, and a locked object cannot be freed.
	for child in _menu_vbox.get_children():
		_menu_vbox.remove_child(child)
		child.queue_free()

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
	leave.text = "1. 再见"
	if cjk_font:
		leave.add_theme_font_override("font", cjk_font)
		leave.add_theme_font_size_override("font_size", 24)
	leave.custom_minimum_size = Vector2(0, 40)
	leave.pressed.connect(close)
	_menu_vbox.add_child(leave)
	_layout_menu()

## The menu frame is anchored to the bottom-right of the screen; grow it
## upward as choices are added so the last button never falls out of the box.
func _layout_menu() -> void:
	var count := _menu_vbox.get_child_count()
	var inner := 20 + count * 46
	inner = mini(inner, 460)
	_menu_vbox.offset_bottom = inner - 10
	_menu.offset_top = -204.0 - inner
	_menu.offset_bottom = -204.0

func _choose(topic: String) -> void:
	_clear_menu()
	_stream_live = true
	_stream_buf = ""
	_text.text = "……（思考中）"
	_text.visible_ratio = 1.0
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
			_set_source(_source_text(out[4]))
	_stream_live = false
	_stream_buf = ""
	if learned:
		# "learned" line: this exact (NPC, topic, village state) hit the Scheme
		# cache, so the answer is stable — mark it on the name plate.
		_name_label.text = _base_name + "  📖 记住了"
	else:
		_name_label.text = _base_name
	var shown_live: bool = _text.text != "" and _text.visible_ratio >= 1.0
	if shown_live:
		# The token stream already revealed this line; just finalize it
		# (the panel strips the "老王：" prefix) without re-typing.
		_text.text = _strip_name(reply)
		_text.visible_ratio = 1.0
	else:
		_type_out_free(reply)
	_add_choices_after_reply()

## Live stream from the worker: replace the "thinking" placeholder with real
## text the moment the first token lands, then keep appending. The retrievable
## final reply replaces this afterwards (same text, so no visible jump).
func _on_stream_pieces(pieces: PackedStringArray) -> void:
	if not _stream_live or not is_open:
		return
	for p in pieces:
		_stream_buf += p
	if _stream_buf.is_empty():
		return
	if _text.text == "……（思考中）" or _text.text == "……":
		_text.text = ""
	_typing = false
	_text.text = _stream_buf
	_text.visible_ratio = 1.0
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
	_text.text = _strip_name(line)
	_text.visible_ratio = 0.0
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
		Audio.play("type")
		await get_tree().process_frame
		if _text.visible_ratio >= 1.0:
			break
	_typing = false

## Called by the modal stack while this dialog is on top.
func modal_input(event: InputEvent) -> bool:
	if not is_open:
		return false
	if event.is_action_pressed("interact"):
		if _typing:
			_text.visible_ratio = 1.0
		else:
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

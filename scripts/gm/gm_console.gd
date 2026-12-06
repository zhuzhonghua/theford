extends CanvasLayer
## gm_console.gd — in-game GM console, toggled with F8.
##
## Part of the optional GM module (scripts/gm/). main.gd loads this file by
## path at runtime, so a release build can delete the whole folder without
## touching the game shell. Command logic lives in gm_commands.gd; this file
## is the panel, the command browser and the input box.
##
## The browser renders gm_commands.gd's COMMAND_GROUPS (one source of truth for
## every verb) plus a live directory scan of scheme/acceptance/*.scm, so the
## panel lists all commands and all loadable scripts even if the docs lag.

const GmCommands := preload("res://scripts/gm/gm_commands.gd")
const AcceptanceRunner := preload("res://scripts/gm/acceptance_runner.gd")
const U := preload("res://scripts/panel_util.gd")
const MOVE_ACTIONS := ["move_up", "move_down", "move_left", "move_right"]

## Short purpose lines for the acceptance scripts. Unknown scripts still show
## up from the directory scan with a placeholder note.
const SCRIPT_NOTES := {
	"audio": "脚步、雨声随天气与室内外切换；对话开关与打字音",
	"axun-nails": "阿笋短支线：接任务 → 捡 2 矿石 → 交付",
	"bag-pickup": "磁吸拾取与堆叠：开箱拿斧、砍树、捡矿石",
	"combat": "史莱姆刷出、咬人掉血、斧头击杀、掉落凝胶",
	"commission": "委托板：每日轮换、接取/领取/放弃、跨天保留与存档；70 步",
	"consume": "真咬后跑回村吃干粮回血，再击杀并敷药膏；85 步",
	"container-panel": "箱子 8 格；整堆点击转移，Shift+点击转一个",
	"container-persist": "箱内物品跨图保留，不会重置出第二把斧头",
	"craft": "铁砧配方行、缺料拒绝、扣料产出、铁剑实战；77 步",
	"craft-salve": "药臼：2 凝胶 + 2 草药连调 2 瓶药膏；37 步",
	"creature-body": "三种生物用类型行的速度/视野/拴绳/触及/冷却；32 步",
	"creature-level": "等级与词缀：Lv.2/3 派生行、铁剑五剑击杀、22 xp；55 步",
	"creatures": "生物数据化、刷怪、咬人台词、击杀经验与掉落；66 步",
	"dialog-fit": "短句收到最小高度、长句收成一句、文本不压来源栏",
	"equipment": "手中槽：未装备 F 无效、装备后生效、卸下留包",
	"farshore": "渡船门槛：未开时锁门提示；放第三幕后过河交草药订单；82 步",
	"fell-tree": "开箱拿斧 → 两下砍树 → 树桩 → 再生",
	"flee": "史莱姆引到张掌柜旁，村民自行发现并逃开",
	"forester-traces": "守林人支线：问话 → 读生成图木牌 → 交 2 矿石",
	"game-over": "生命归零出现结束画面，按 R 从渡口重开",
	"inventory-panel": "I 面板网格；面板开着时 give 即时刷新",
	"level": "经验 → 等级 → 生命上限/挥击，跨级回满；58 步",
	"life": "今日村中事：按天选角、进对话情境、跨天换新、进存档；不改状态",
	"relation": "村民熟识度：真聊与交任务推进计数，档位进 prompt、分缓存桶、升档进消息栈；不改其他状态",
	"economy": "统一经济：对话进货摊、买卖检查、熟识度折扣、按钮态、无套利、存档往返；66 步",
	"gift": "送礼闭环：对话入口、家族偏好、一天一件、不收不拿、跨档提示、存档往返；不改钱袋/经验",
	"map-text": "生成图短地名：按 seed/主题题名、tier 缓存、存档往返；43 步",
	"world-map": "村庄群总图：连通边、锁门、当前位置与任务落点；真实过门并接任务；52 步",
	"hinterland": "S1 铺量：直接落到水磨坊、开免伤；三图三住民三支线全覆盖（含立绘断言）；114 步",
	"mod-data-driven": "临时加 host，语法与提议 Prompt 跟着变",
	"mod_debug": "规则补丁调试模块（辅助文件，不是独立验收脚本）",
	"mod-effects": "log/vfx、transform、spawn 三类效果一条流程走完",
	"mod-emit": "规则 emit 冲击到玩家：扣血、命中反馈、只发生一次",
	"mod-eval": "固定提示 + GBNF 生成 5 条补丁，统计可解析率",
	"mod-leaf": "作者已定义的叶规则不被 learned 规则抢占",
	"mod-port": "补丁数据格式、校验、拒绝/安装、影响规则引擎",
	"mod-real": "真实模型驱动的规则补丁链路",
	"mod-real-ancient": "真实模型在古树现场生成补丁",
	"mod-real-model": "真实模型补丁验收（需 THEFORD_MODEL 指向大模型）",
	"mod-release": "发布数据与自动 Prompt 里没有试炼石等测试内容",
	"mod-retry": "非法 → 回灌错误 → 合法，最多 3 次；HUD 显示重试",
	"mod-runtime": "未定义 E → 桩提议 → 校验 → 安装 → 重放",
	"mod-runtime-model": "真实模型走完整运行时链路（需 THEFORD_MODEL）",
	"mod-sandbox": "坏补丁在隔离世界重放 8 次；失控产出被拒",
	"mod-save": "learned 规则进存档；读档逐条重校验",
	"mod-scenario": "提议 Prompt 带真实地图/时钟/天气/附近实体/已有规则",
	"mod-spawn": "规则生成 2 块矿石，磁吸进包，只产一次",
	"mod-test": "补丁自带 (test (expect ...))，不符则拒绝",
	"mod-transform": "石头变树桩；宿主类型变化后规则不再匹配",
	"oldford": "第三张生成图：东门箭头、旧渡口、木牌、往返状态；55 步",
	"playthrough": "完整三幕跑一遍，演示视频脚本",
	"portal": "铁匠铺门口往返：落点、回村、相机与站位",
	"procedural": "生成图骨架：同 seed 可复现、走廊连通、原路返回",
	"procedural-entities": "生成图实体：树、可读木牌、2 处矿石",
	"procedural-npcs": "守林人按日程站在雾林锚点，对话与 Prompt 情境",
	"procedural-streaming": "多图串联：离图卸载、回图一致、背包保留",
	"prompt": "同一 NPC 在晴/雨、不同时辰的 Prompt 情境行不同",
	"quality": "AI 三档：token 预算与缓存分级规则",
	"react": "NPC 自发评论：事件 → 附近村民气泡，LLM/缓存，状态不变",
	"quests": "双任务并行、目标对象、J 日志、经验与物品奖励",
	"quest-pool": "支线池铺到 39 条：可接标记、HUD 优先级、真实接做交与存档；126 步",
	"quest-pool-play": "支线池玩家操作共用步骤库（辅助文件，不是独立验收脚本）",
	"quest-pool-smith": "老王支线 3 条：捡矿、开箱拿斧、打史莱姆、读石碑；全玩家操作；235 步",
	"quest-pool-apothecary": "陈婆支线 3 条：问话、药圃、补石/打怪；全玩家操作；121 步",
	"quest-pool-innkeeper": "张掌柜支线 3 条：线索、木牌回报、补柴/草药；全玩家操作；115 步",
	"quest-pool-axun": "阿笋支线 2 条：断缆回报、石头交差；全玩家操作；67 步",
	"quest-pool-forester": "守林人支线 3 条：过雾林读木牌/古树、砍树、交草药；全玩家操作；144 步",
	"quest-pool-ferryman": "老渡工支线 4 条：过三张图到旧渡口，读牌/看老树/交材料；全玩家操作；134 步",
	"quest-pool-merchant": "货郎支线 5 条：过河到集市，草药/木头/矿石/石头逐条交；全玩家操作；277 步",
	"quest-pool-quick": "支线池快速全量：32 条支线逐条走真实状态机接/做/交，纯断言不靠走位，几秒跑完；102 步",
	"quest-pool-all": "支线池全量：串接七份玩家操作子脚本，走完 23 条支线；1095 步",
	"read-sign": "木牌与石碑按 E 阅读：居中弹窗、滚动、关闭按钮；31 步",
	"reload-scene": "砍树留桩后 reload，场景与掉落回入场状态",
	"rumor": "传闻白名单、话题/天气/时段隔离与跨图传播",
	"save": "F5 快存 → 改乱状态 → F9 读档，全量恢复",
	"story": "剧情引擎：地点到达 → beat 触发 → 事实写入 → 演出面板",
	"story-chain": "三幕任务链真实走通：矿石 → 线索 → 渡船",
	"story-narration": "剧情旁白：作者剧本逐字保留，模型只追加一句收束旁白；22 步",
	"ui-panels": "状态/日志/地图/帮助/背包面板快捷键与关闭按钮；42 步",
	"volume": "三总线滑条、静音边界、settings.cfg 持久化",
}

const SCRIPT_GROUPS: Array = [
	{"name": "场景 / 移动 / 生成图", "ids": ["portal", "procedural", "procedural-entities",
		"procedural-npcs", "procedural-streaming", "oldford", "farshore", "read-sign",
		"reload-scene", "map-text", "world-map", "hinterland"]},
	{"name": "背包 / 容器 / 装备 / 打造", "ids": ["bag-pickup", "inventory-panel",
		"container-panel", "container-persist", "equipment", "consume", "craft",
		"craft-salve", "fell-tree", "economy", "gift"]},
	{"name": "战斗 / 任务 / 剧情", "ids": ["combat", "creatures", "creature-body",
		"creature-level", "flee", "game-over", "quests", "quest-pool", "quest-pool-smith",
		"quest-pool-apothecary", "quest-pool-innkeeper", "quest-pool-axun",
		"quest-pool-forester", "quest-pool-ferryman", "quest-pool-merchant",
		"quest-pool-quick", "quest-pool-all", "level", "axun-nails",
		"forester-traces", "story", "story-chain", "story-narration", "react", "life", "commission", "playthrough"]},
	{"name": "UI / 音频 / 存档 / AI", "ids": ["ui-panels", "audio", "volume", "save",
		"quality", "prompt", "rumor", "dialog-fit"]},
	{"name": "动态规则补丁", "ids": []},
	{"name": "其它 / 未登记", "ids": []},
]

var main: Node
var is_open := false

var _commands: GmCommands
var _acceptance: CanvasLayer
var _loading := false
var _font: Font

var _panel: Control
var _frame: NinePatchRect
var _count_label: Label
var _search: LineEdit
var _groups: ItemList
var _catalog_scroll: ScrollContainer
var _catalog_view: RichTextLabel
var _log: RichTextLabel
var _edit: LineEdit

## Sidebar row 0 = all commands, 1..N = catalogue groups, last = scripts.
var _group_count := 0
var _script_names: Array[String] = []

func setup(main_node: Node, font: Font) -> void:
	main = main_node
	_font = font
	_commands = GmCommands.new(main)
	layer = 40
	_acceptance = AcceptanceRunner.new()
	add_child(_acceptance)
	_acceptance.setup(main_node, self, font)
	_acceptance.finished.connect(_on_acceptance_finished)
	_build(font)

## Time multiplier read by main.gd every frame: 1 normal, 0 paused, N = Nx.
func speed() -> float:
	return _commands.tick_rate if _commands != null else 1.0

## `game:people` rows with GM overrides applied, for main.gd's movement pass.
func apply_overrides(rows: Array) -> Array:
	return _commands.apply_overrides(rows) if _commands != null else rows

## Death restart returns time to real speed just like the GM reload command.
func reset_speed() -> void:
	if _commands != null:
		_commands.tick_rate = 1.0

func execute(line: String) -> String:
	return await _commands.execute(line) if _commands != null else ""

func is_gm_command(word: String) -> bool:
	return _commands != null and _commands.is_gm_command(word)

## Read-only views for the GM-panel acceptance: the whole browser text, the
## verbs it must list, the script names found on disk and the sidebar rows.
func catalog_text() -> String:
	return _catalog_view.text if _catalog_view != null else ""

func command_verbs() -> PackedStringArray:
	return _commands.gm_verbs if _commands != null else PackedStringArray()

func script_names() -> Array[String]:
	return _script_names.duplicate()

func group_names() -> Array[String]:
	var out: Array[String] = []
	if _commands == null:
		return out
	for group in _commands.catalog():
		out.append(str(group.get("name", "")))
	return out

## Dev hook: THEFORD_ACCEPTANCE=<name> plays a script once the bridge is up.
## Headless-friendly; prints the summary so a terminal run carries the result.
func autoplay(script_name: String) -> void:
	var error: String = await _acceptance.load_script(script_name)
	if error != "":
		print("[acceptance] load failed: " + error)
		return
	_acceptance.finished.connect(func(ok: bool, summary: String) -> void:
		print("[acceptance] %s: %s" % ["OK" if ok else "FAIL", summary])
		if OS.get_environment("THEFORD_ACCEPTANCE_QUIT") == "1":
			get_tree().quit(0 if ok else 1))
	_acceptance.start()

## ------------------------------------------------------------------- panel --

func _build(font: Font) -> void:
	_panel = Control.new()
	_panel.name = "GmPanelRoot"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var dim := ColorRect.new()
	dim.color = Color(0.114, 0.145, 0.169, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_child(dim)

	var vp := get_viewport().get_visible_rect().size
	var w := maxi(720, mini(1180, int(vp.x) - 40))
	var h := maxi(460, mini(720, int(vp.y) - 48))
	_frame = NinePatchRect.new()
	_frame.texture = load(U.WOOD_FRAME)
	_frame.patch_margin_left = 8
	_frame.patch_margin_top = 8
	_frame.patch_margin_right = 8
	_frame.patch_margin_bottom = 8
	_frame.anchor_left = 0.5
	_frame.anchor_top = 0.5
	_frame.anchor_right = 0.5
	_frame.anchor_bottom = 0.5
	_frame.offset_left = -w * 0.5
	_frame.offset_top = -h * 0.5
	_frame.offset_right = w * 0.5
	_frame.offset_bottom = h * 0.5
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_child(_frame)

	var paper := ColorRect.new()
	paper.color = U.PAPER
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(paper)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	_frame.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var head_margin := MarginContainer.new()
	head_margin.add_theme_constant_override("margin_left", int(U.CLOSE_INSET))
	head_margin.add_theme_constant_override("margin_top", int(U.CLOSE_INSET))
	head_margin.add_theme_constant_override("margin_right", int(U.CLOSE_INSET + 36.0 + 10.0))
	head_margin.add_theme_constant_override("margin_bottom", 6)
	head_margin.add_child(head)
	column.add_child(head_margin)

	var title := U.label(font, "GM 控制台 / 指令手册", 24, U.INK)
	head.add_child(title)
	_count_label = U.label(font, "", 15, U.FRAME)
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_count_label)

	var rule := ColorRect.new()
	rule.color = U.GOLD
	rule.custom_minimum_size = Vector2(0, 2)
	column.add_child(rule)

	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", int(U.CLOSE_INSET))
	body_margin.add_theme_constant_override("margin_top", 10)
	body_margin.add_theme_constant_override("margin_right", int(U.CLOSE_INSET))
	body_margin.add_theme_constant_override("margin_bottom", int(U.CLOSE_INSET))
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body_margin)

	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 214
	body_margin.add_child(split)

	# Left: search + group list ------------------------------------------------
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(190, 0)
	sidebar.add_theme_constant_override("separation", 6)
	split.add_child(sidebar)

	_search = LineEdit.new()
	_search.placeholder_text = "搜索指令 / 用法 / 说明"
	_search.add_theme_font_override("font", font)
	_search.add_theme_font_size_override("font_size", 15)
	_search.add_theme_color_override("font_color", U.INK)
	_search.add_theme_color_override("font_placeholder_color", Color(0.42, 0.29, 0.16, 0.9))
	_search.add_theme_stylebox_override("normal", _field_style())
	_search.add_theme_stylebox_override("focus", _field_style())
	_search.text_changed.connect(_on_search_changed)
	sidebar.add_child(_search)

	_groups = ItemList.new()
	_groups.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_groups.select_mode = ItemList.SELECT_SINGLE
	_groups.add_theme_font_override("font", font)
	_groups.add_theme_font_size_override("font_size", 16)
	_groups.add_theme_color_override("font_color", U.INK)
	_groups.add_theme_color_override("font_selected_color", U.PAPER_LIGHT)
	var selected_style := StyleBoxFlat.new()
	selected_style.bg_color = U.FRAME
	selected_style.content_margin_left = 6
	selected_style.content_margin_right = 6
	selected_style.content_margin_top = 3
	selected_style.content_margin_bottom = 3
	_groups.add_theme_stylebox_override("selected", selected_style)
	_groups.add_theme_stylebox_override("panel", U.close_style())
	_groups.item_selected.connect(_on_group_selected)
	sidebar.add_child(_groups)

	# Right: catalogue + live log/input ---------------------------------------
	var vsplit := VSplitContainer.new()
	vsplit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vsplit.split_offset = maxi(220, int(h * 0.60))
	split.add_child(vsplit)

	_catalog_scroll = ScrollContainer.new()
	_catalog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_catalog_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vsplit.add_child(_catalog_scroll)

	_catalog_view = RichTextLabel.new()
	_catalog_view.bbcode_enabled = true
	_catalog_view.fit_content = true
	_catalog_view.scroll_active = false
	_catalog_view.selection_enabled = true
	_catalog_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_view.add_theme_font_override("normal_font", font)
	_catalog_view.add_theme_font_size_override("normal_font_size", 15)
	_catalog_view.add_theme_color_override("default_color", U.INK)
	_catalog_view.meta_clicked.connect(_on_meta_clicked)
	_catalog_scroll.add_child(_catalog_view)

	var console_box := VBoxContainer.new()
	console_box.add_theme_constant_override("separation", 6)
	console_box.custom_minimum_size = Vector2(0, 170)
	vsplit.add_child(console_box)

	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", U.close_style())
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_box.add_child(log_panel)
	_log = RichTextLabel.new()
	_log.scroll_following = true
	_log.add_theme_color_override("default_color", U.INK)
	if font != null:
		_log.add_theme_font_override("normal_font", font)
		_log.add_theme_font_size_override("normal_font_size", 15)
	log_panel.add_child(_log)

	_edit = LineEdit.new()
	_edit.placeholder_text = "输入 GM 指令，help 查看；F8 关闭"
	_edit.keep_editing_on_text_submit = true
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if font != null:
		_edit.add_theme_font_override("font", font)
		_edit.add_theme_font_size_override("font_size", 17)
	_edit.add_theme_color_override("font_color", U.INK)
	_edit.add_theme_color_override("font_placeholder_color", Color(0.42, 0.29, 0.16, 0.9))
	_edit.add_theme_stylebox_override("normal", _field_style())
	_edit.add_theme_stylebox_override("focus", _field_style())
	_edit.text_submitted.connect(_on_submitted)
	_edit.gui_input.connect(_on_edit_gui)
	console_box.add_child(_edit)

	U.add_close_button(self, font, _frame)
	_scan_scripts()
	_groups.add_item("全部指令")
	for group in GmCommands.COMMAND_GROUPS:
		_groups.add_item(str(group.get("name", "")))
	_groups.add_item("验收脚本")
	_group_count = _groups.item_count
	_groups.select(0)
	var entries := 0
	for group in _commands.catalog():
		entries += (group.get("commands", []) as Array).size()
	_count_label.text = "%d 条（含 help/clear/load） · %d 个脚本文件" % [
		entries, _script_names.size()]
	_render_catalog()
	_append("F8 打开 / 关闭，Esc 关闭。左侧选分组或搜索，点击示例填入指令，回车执行。")
	_panel.visible = false

func _scan_scripts() -> void:
	_script_names.clear()
	var dir := DirAccess.open("res://scheme/acceptance")
	if dir == null:
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.ends_with(".scm"):
			_script_names.append(file.substr(0, file.length() - 4))
		file = dir.get_next()
	dir.list_dir_end()
	_script_names.sort()

## --------------------------------------------------------------- catalogue --

func toggle() -> void:
	if is_open:
		close()
	else:
		open()

func open() -> void:
	if is_open:
		return
	is_open = true
	_release_movement()
	_panel.visible = true
	Modals.push(self)
	_render_catalog()
	_edit.grab_focus()
	_edit.caret_column = _edit.text.length()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_release_movement()
	_panel.visible = false
	Modals.pop(self)
	_edit.release_focus()
	_search.release_focus()

func verb_hint() -> String:
	return "F8 / Esc 关闭 GM 面板"

## Release movement keys the IME may have swallowed on the way in/out.
func _release_movement() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)

## The console sits on the modal stack so nothing reaches the world while it
## is up. Its LineEdit handles its own Esc/F8; swallowing here isolates the
## world and lets Esc work while the search box has focus.
func modal_input(event: InputEvent) -> bool:
	if not is_open:
		return false
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	return true

func _on_edit_gui(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()

func _on_search_changed(_text: String) -> void:
	_render_catalog()

func _on_group_selected(_index: int) -> void:
	_render_catalog()
	_catalog_scroll.scroll_vertical = 0

static func _bbcode(text: String) -> String:
	return text.replace("[", "\\[").replace("]", "\\]")

static func _field_style() -> StyleBoxFlat:
	var sb := U.close_style()
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _append_entry(out: PackedStringArray, entry: Dictionary) -> void:
	out.append("")
	out.append("[color=#c48b36][b]%s[/b][/color]  %s" % [
		_bbcode(str(entry.get("usage", ""))), _bbcode(str(entry.get("desc", "")))])
	var detail := str(entry.get("detail", ""))
	if detail != "":
		out.append("  [color=#51351f]说明：%s[/color]" % _bbcode(detail))
	var example := str(entry.get("example", ""))
	if example != "":
		out.append("  示例：[url=fill:%s][color=#8c4c2b]%s[/color][/url]" % [
			example, _bbcode(example)])
	for sub in entry.get("subs", []):
		var usage := str(sub.get("usage", ""))
		var desc := str(sub.get("desc", ""))
		var ex := str(sub.get("example", ""))
		if ex != "":
			out.append("    [url=fill:%s]%s[/url] — %s" % [
				ex, _bbcode(usage), _bbcode(desc)])
		else:
			out.append("    %s — %s" % [_bbcode(usage), _bbcode(desc)])

func _script_group(name: String) -> int:
	for i in SCRIPT_GROUPS.size():
		if (SCRIPT_GROUPS[i].get("ids", []) as Array).has(name):
			return i
	return 4 if name.begins_with("mod") else 5

func _append_script_buckets(out: PackedStringArray, query: String, only_group: int) -> int:
	var total := 0
	for gi in SCRIPT_GROUPS.size():
		if only_group >= 0 and gi != only_group:
			continue
		var bucket: Array[String] = []
		for name in _script_names:
			if _script_group(name) != gi:
				continue
			if query == "" or name.contains(query) \
					or str(SCRIPT_NOTES.get(name, "")).contains(query):
				bucket.append(name)
		if bucket.is_empty():
			continue
		total += bucket.size()
		out.append("")
		out.append("[b]%s[/b]（%d）" % [str(SCRIPT_GROUPS[gi].get("name", "")), bucket.size()])
		for name in bucket:
			out.append("  [url=fill:load %s]%s[/url]  %s" % [
				name, _bbcode(name),
				_bbcode(str(SCRIPT_NOTES.get(name, "（未登记说明，直接 load 查看）")))])
	return total

func _render_catalog() -> void:
	if _catalog_view == null:
		return
	var query := _search.text.strip_edges().to_lower()
	var selected := _groups.get_selected_items()
	var group_index: int = selected[0] if not selected.is_empty() else 0
	var out := PackedStringArray()
	out.append("[b]GM 指令手册[/b]  [color=#6d8b45]点击示例填入输入框，回车执行[/color]")
	if query != "":
		out.append("搜索「%s」— 匹配当前分组" % _bbcode(query))

	var found := 0
	if group_index == _group_count - 1:
		out.append("")
		out.append("[b]验收脚本[/b]  [color=#6d8b45]load <脚本名> 播放，Esc 中止[/color]")
		found = _append_script_buckets(out, query, -1)
	else:
		for gi in GmCommands.COMMAND_GROUPS.size():
			if group_index > 0 and group_index != gi + 1:
				continue
			var group: Dictionary = GmCommands.COMMAND_GROUPS[gi]
			var shown: Array[Dictionary] = []
			for entry in group.get("commands", []):
				var hay := "%s %s %s %s" % [
					str(entry.get("verb", "")), str(entry.get("usage", "")),
					str(entry.get("desc", "")), str(entry.get("detail", ""))]
				for sub in entry.get("subs", []):
					hay += " " + str(sub.get("usage", "")) + " " + str(sub.get("desc", ""))
				if query == "" or hay.to_lower().contains(query):
					shown.append(entry)
			if shown.is_empty():
				continue
			found += shown.size()
			out.append("")
			out.append("[b]%s[/b]（%d）" % [str(group.get("name", "")), shown.size()])
			for entry in shown:
				_append_entry(out, entry)
		# "全部指令" really means everything: include the loadable scripts too.
		if group_index == 0:
			out.append("")
			out.append("[b]验收脚本[/b]  [color=#6d8b45]load <脚本名> 播放，Esc 中止[/color]")
			found += _append_script_buckets(out, query, -1)
	if found == 0:
		out.append("")
		out.append("没有匹配项；清空搜索框查看全部。")
	_catalog_view.text = "\n".join(out)
	_catalog_scroll.scroll_vertical = 0

func _on_meta_clicked(meta: Variant) -> void:
	var value := str(meta)
	if not value.begins_with("fill:"):
		return
	_edit.text = value.substr(5)
	_edit.grab_focus()
	_edit.caret_column = _edit.text.length()
	_append("已填入：%s（回车执行）" % _edit.text)

## ------------------------------------------------------------------ console --

func _on_submitted(text: String) -> void:
	_submit(text)

func _submit(text: String) -> void:
	var cmd := text.strip_edges()
	_edit.text = ""
	_edit.grab_focus()
	if cmd == "":
		return
	if cmd == "help" or cmd == "?":
		_append(_commands.help_text())
		return
	if cmd == "clear":
		_log.text = ""
		return
	_append("> " + cmd)
	var verb := cmd.split(" ", false)[0].to_lower()
	if verb == "load":
		await _load_acceptance(cmd)
		return
	if _loading:
		_append("验收脚本加载中，请稍候…")
		return
	if not _commands.is_gm_command(verb):
		_append("（LLM 解析中…）")
	var out: String = await _commands.execute(cmd)
	if out != "":
		_append(out)
	# Action commands close the console so the world change (teleport, bubble,
	# weather…) is visible without a manual F8. Pure info dumps stay open.
	if not _commands.keeps_open(verb):
		close()
		return
	# Keep the caret in the box after Enter, including after an LLM round-trip.
	_edit.grab_focus()
	_edit.caret_column = _edit.text.length()

func _load_acceptance(line: String) -> void:
	if _loading:
		_append("验收脚本加载中，请稍候…")
		return
	var args := line.split(" ", false)
	if args.size() != 2:
		_append("用法：load <脚本名>，例如 load portal（左侧「验收脚本」列出全部）")
		return
	_loading = true
	_edit.editable = false
	_append("正在加载验收脚本 %s…" % args[1])
	var error: String = await _acceptance.load_script(args[1])
	_loading = false
	_edit.editable = true
	if error != "":
		_append(error)
		_edit.grab_focus()
		return
	_append("已加载 %s，开始自动验收。" % args[1])
	if is_open:
		close()
	_acceptance.start()

func _on_acceptance_finished(ok: bool, summary: String) -> void:
	if ok:
		_append("验收通过：%s" % summary)
	elif summary == "用户中止":
		_append("验收已中止，已保留当前现场。")
	else:
		_append("验收失败：%s" % summary)

func _append(line: String) -> void:
	_log.add_text(line + "\n")

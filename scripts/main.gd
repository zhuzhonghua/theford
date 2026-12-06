extends Node2D
## main.gd — presentation shell for the village.
##
## The map, trees, ores, NPCs and the player are authored by hand in
## scenes/world.tscn (instanced below as $World). This script only wires
## input -> dialog -> Game (Scheme) -> HUD, and enforces walkability.
## All game state lives in the Scheme VM; this script only renders consequences.

const TILE := 16
const SAVE_PATH := "user://save1.scm"
const TICK_SECONDS := 0.1
const PEOPLE_SECONDS := 1.0
const NPC_SPEED := 40.0
const TREE_TEXTURE := "res://assets/na/Backgrounds/Tilesets/TilesetNature.png"
const TREE_REGION := Rect2(0, 32, 48, 48)
const LOG_REGION := Rect2(208, 208, 32, 16)
## What the player picks up by walking over it: group -> item type.
const PICKUP_REACH := 2 * TILE
const PICKUP_RETRY_MS := 1000
const PICKUP_TYPES := {"ore": "item/material/ore", "log": "item/material/log",
		"gel": "item/material/gel", "herb": "item/material/herb"}
## A villager runs from a creature inside this radius (the reference uses a
## sight of four tiles; fleeing starts a little wider so it reads clearly).
const FLEE_RADIUS := 56.0
const FLEE_SPEED := 62.0
const WEATHER_NAMES := {
	"sun": "晴", "cloud": "阴", "rain": "雨", "storm": "暴雨", "fog": "雾",
}
var map_w := 0
var map_h := 0

var blocked := {}        # Vector2i -> true
const MechHud := preload("res://scripts/mech_hud.gd")
const BagPanel := preload("res://scripts/bag_panel.gd")
const ContainerPanel := preload("res://scripts/container_panel.gd")
const CraftPanel := preload("res://scripts/craft_panel.gd")
const CommissionPanel := preload("res://scripts/commission_panel.gd")
const ShopPanel := preload("res://scripts/shop_panel.gd")
const GiftPanel := preload("res://scripts/gift_panel.gd")
const GameOver := preload("res://scripts/game_over.gd")
const QuestPanel := preload("res://scripts/quest_panel.gd")
const VolumePanel := preload("res://scripts/volume_panel.gd")
const StartMenu := preload("res://scripts/start_menu.gd")
const StoryPanel := preload("res://scripts/story_panel.gd")
const StatusPanel := preload("res://scripts/status_panel.gd")
const LogPanel := preload("res://scripts/log_panel.gd")
const HelpPanel := preload("res://scripts/help_panel.gd")
const MapPanel := preload("res://scripts/map_panel.gd")
const HudBar := preload("res://scripts/hud_bar.gd")
const ModelError := preload("res://scripts/model_error.gd")
const Recorder := preload("res://scripts/recorder.gd")
const WeatherSystem := preload("res://scripts/systems/weather_system.gd")
const EffectSystem := preload("res://scripts/systems/effect_system.gd")
const NavigationSystem := preload("res://scripts/systems/navigation_system.gd")
const SaveSystem := preload("res://scripts/systems/save_system.gd")
const InputRouter := preload("res://scripts/systems/input_router.gd")
const WorldSystem := preload("res://scripts/systems/world_system.gd")
const ProceduralMapSystem := preload("res://scripts/systems/procedural_map_system.gd")
const MapSystem := preload("res://scripts/systems/map_system.gd")
const RuntimeSystem := preload("res://scripts/systems/runtime_system.gd")
const AudioSystem := preload("res://scripts/systems/audio_system.gd")
## Hotkey -> panel name. One table for the whole shell (HUD buttons and
## acceptance use the same panel registry).
const PANEL_KEYS := {
	KEY_I: "bag", KEY_J: "quest", KEY_O: "volume",
	KEY_C: "status", KEY_L: "log", KEY_M: "map", KEY_H: "help",
}
const OreScene := preload("res://scenes/ore.tscn")
const HerbScene := preload("res://scenes/herb.tscn")
## Optional debug module: loaded by path, so deleting scripts/gm/ ships a
## release build without changing this shell.
const GM_SCRIPT_PATH := "res://scripts/gm/gm_console.gd"
var mech: MechHud = null
var bag_ui: BagPanel = null
var container_ui: ContainerPanel = null
var craft_ui: CraftPanel = null
var commission_ui: CommissionPanel = null
var shop_ui: ShopPanel = null
var gift_ui: GiftPanel = null
var game_over_ui: GameOver = null
var quest_ui: QuestPanel = null
var volume_ui: VolumePanel = null
var start_menu: StartMenu = null
var story_ui: StoryPanel = null
var status_panel: StatusPanel = null
var log_panel: LogPanel = null
var help_panel: HelpPanel = null
var map_panel: MapPanel = null
var hud_bar: HudBar = null
var model_error: ModelError = null
var gm: Node = null
## Single source of truth for "panel name -> node" (HUD buttons, hotkeys,
## acceptance runner). Adding a panel only needs one registration here.
var _panels := {}
var recorder: Recorder = null
var weather: WeatherSystem = null
var effects: EffectSystem = null
var nav: NavigationSystem = null
var saver: SaveSystem = null
var input_router: InputRouter = null
var world_sys: WorldSystem = null
var proc_map_sys: ProceduralMapSystem = null
var map_sys: MapSystem = null
var runtime: RuntimeSystem = null
var audio_sys: AudioSystem = null
var _restarting := false
var _saving := false
var _loading := false
var _tick_accumulator := 0.0
var _people_accumulator := 0.0
var _effects_accumulator := 0.0
var _last_player_pos := Vector2.ZERO  # footstep cadence tracks real movement
var _step_distance := 0.0
var _last_quest_completions := 0   # for the one-shot completion jingle
var _astar := AStarGrid2D.new()
var _anchors := {}       # anchor name -> world position (from Marker2D nodes)
var _npc_state := {}     # npc id -> {anchor, activity, path, step}
var _portals := {}       # portal id -> world position (Marker2D under $World/Portals)
var _portal_traveling := false
var _portal_wait_release := false
var _scene_path_cache := {}  # map id -> "scenes/xxx.tscn" (populated from Scheme)
var _current_map_id := "village"
var _current_music := ""
var _entities := {}         # entity-id string -> Node2D node reference
var _entity_types := {}     # entity-id string -> type id ("fixture/tree", ...)
var last_used_id := ""      # entity targeted by the most recent F, for tests
var _log_history: Array[String] = []
## Today's village news, shown as a fixed row on top of the log panel. It is
## kept out of _log_history on purpose: that list is a rolling 20, and the one
## line a player may want to re-read hours later must not age out.
var _life_pinned: String = ""
var _verb_hint := ""
var _effects_polling := false
var _picked_scene_items := {}  # static pickups already taken, kept across map travel
var _reloading := false   # ignore a second reload while one is in flight
## Optional hook installed by scripts/gm/mod_dev.gd: drops its throwaway test
## object before a map switch. Null in a release build (no scripts/gm/).
var mod_dev_on_map_switch: Callable = Callable()
var _last_story_place := ""  # nearest named anchor reported to the story engine

# World and talk panel live in main.tscn; the HUD is built by hud_bar.gd.
@onready var world: Node2D = $World
@onready var ground: TileMapLayer = $World/Ground
@onready var player: Node2D = $World/Player
@onready var dialog_ui: CanvasLayer = $Dialog

func _ready() -> void:
	var font := _load_cjk_font()
	dialog_ui.apply_font(font)
	mech = MechHud.new()
	add_child(mech)
	mech.setup(font)
	bag_ui = BagPanel.new()
	add_child(bag_ui)
	bag_ui.setup(font, self)
	container_ui = ContainerPanel.new()
	add_child(container_ui)
	container_ui.setup(font)
	container_ui.close_requested.connect(_close_container)
	craft_ui = CraftPanel.new()
	add_child(craft_ui)
	craft_ui.setup_with_main(font, self)
	commission_ui = CommissionPanel.new()
	add_child(commission_ui)
	commission_ui.setup_with_main(font, self)
	shop_ui = ShopPanel.new()
	add_child(shop_ui)
	shop_ui.setup_with_main(font, self)
	gift_ui = GiftPanel.new()
	add_child(gift_ui)
	gift_ui.setup_with_main(font, self)
	game_over_ui = GameOver.new()
	add_child(game_over_ui)
	game_over_ui.setup(font, _restart_game)
	quest_ui = QuestPanel.new()
	add_child(quest_ui)
	quest_ui.setup(font)
	volume_ui = VolumePanel.new()
	add_child(volume_ui)
	volume_ui.setup(font)
	start_menu = StartMenu.new()
	add_child(start_menu)
	start_menu.setup(font, _continue_game, _restart_game)
	story_ui = StoryPanel.new()
	add_child(story_ui)
	story_ui.setup(font)
	status_panel = StatusPanel.new()
	add_child(status_panel)
	status_panel.setup_with_main(font, self)
	log_panel = LogPanel.new()
	add_child(log_panel)
	log_panel.setup_with_main(font, self)
	help_panel = HelpPanel.new()
	add_child(help_panel)
	help_panel.setup_ui(font)
	map_panel = MapPanel.new()
	add_child(map_panel)
	map_panel.setup_with_main(font, self)
	status_panel.set_toggle_key(KEY_C)
	log_panel.set_toggle_key(KEY_L)
	map_panel.set_toggle_key(KEY_M)
	help_panel.set_toggle_key(KEY_H)
	_panels = {
		"status": status_panel, "log": log_panel, "map": map_panel,
		"help": help_panel, "bag": bag_ui, "quest": quest_ui,
		"volume": volume_ui, "story": story_ui, "craft": craft_ui,
		"commission": commission_ui, "shop": shop_ui, "gift": gift_ui,
		"game-over": game_over_ui, "start": start_menu,
	}
	hud_bar = HudBar.new()
	add_child(hud_bar)
	hud_bar.setup(font, self)
	model_error = ModelError.new()
	add_child(model_error)
	model_error.setup(font, "")
	# Video capture keeps the gameplay HUD (mini-map, clock, messages); only
	# the replay progress panel and the F1 mechanism panel are hidden by their
	# own scripts.
	recorder = Recorder.new()
	add_child(recorder)
	recorder.setup(self)
	effects = EffectSystem.new()
	add_child(effects)
	effects.setup(self)
	nav = NavigationSystem.new()
	add_child(nav)
	nav.setup(self)
	saver = SaveSystem.new()
	add_child(saver)
	saver.setup(self)
	input_router = InputRouter.new()
	add_child(input_router)
	input_router.setup(self)
	world_sys = WorldSystem.new()
	add_child(world_sys)
	world_sys.setup(self)
	proc_map_sys = ProceduralMapSystem.new()
	add_child(proc_map_sys)
	proc_map_sys.setup(self)
	map_sys = MapSystem.new()
	add_child(map_sys)
	map_sys.setup(self)
	runtime = RuntimeSystem.new()
	add_child(runtime)
	runtime.setup(self)
	audio_sys = AudioSystem.new()
	add_child(audio_sys)
	audio_sys.setup(self)
	_setup_gm(font)
	audio_sys.setup_audio()
	world_sys._setup_world()
	weather = WeatherSystem.new()
	add_child(weather)
	weather.setup(self)
	Game.snapshot_changed.connect(runtime._refresh_hud)
	Game.level_up.connect(runtime._on_level_up)
	Game.xp_gained.connect(runtime._on_xp_gained)
	if Game.booted:
		_on_bridge_ready(Game.use_llm)
	else:
		Game.bridge_ready.connect(_on_bridge_ready)
	recorder.maybe_run_demo()

## Dev hook (GM module only): THEFORD_ACCEPTANCE=<name> auto-plays a script
## once the Scheme bridge is up. Works headless, so a terminal run exercises
## the same steps the F8 console would.
func _maybe_autoplay_acceptance() -> void:
	var script_name := OS.get_environment("THEFORD_ACCEPTANCE")
	if script_name == "" or gm == null:
		return
	gm.autoplay(script_name)

## The world is static now, so it is ready immediately. Only the HUD text
## depends on the Scheme thread (bridge_ready).
func _on_bridge_ready(llm: bool) -> void:
	# The GGUF is part of the product. If it failed to load there is no
	# dialogue at all, so block entry instead of falling back to canned lines.
	if Game.vm_error != "":
		_block_with_model_error("Scheme 启动失败：\n" + Game.vm_error)
		return
	if not llm:
		_block_with_model_error(
			"找不到或无法加载 GGUF 模型。\n\n" \
			+ "请把 Qwen3-0.6B-Q4_K_M.gguf 放到 models/，\n" \
			+ "或用环境变量 THEFORD_MODEL 指向有效路径。\n" \
			+ "本项目以本地 LLM 驱动 NPC 对话，没有模型不能进入游戏。")
		return
	_after_bridge_ready()

func _block_with_model_error(message: String) -> void:
	if model_error != null:
		model_error.show_error(message)
	if hud_bar != null:
		hud_bar.visible = false

func _after_bridge_ready() -> void:
	runtime._refresh_hud()
	audio_sys.start_bgm()
	Game.send("game:people")
	Game.send("game:bag")
	Game.send("game:hp")
	Game.send("game:quests")
	Game.send("game:story-status")
	world_sys._check_anchors()
	if OS.get_environment("THEFORD_ACCEPTANCE") != "":
		# Headless playback needs the world unobstructed; the menu is mouse-only.
		Game.send("game:story-start")
		_maybe_autoplay_acceptance()
	else:
		start_menu.open(FileAccess.file_exists(SAVE_PATH))

## Optional GM console: the file is the whole debug module (see scripts/gm/).
func _setup_gm(font: Font) -> void:
	if not ResourceLoader.exists(GM_SCRIPT_PATH):
		return
	var script: Script = load(GM_SCRIPT_PATH)
	if script == null:
		return
	gm = script.new()
	add_child(gm)
	gm.setup(self, font)

## ------------------------------------------------------------------ world --

## Player-facing words for quest targets; the raw entity id is not useful
## feedback, and "只有一行提示" was exactly the complaint about the winch.
func _sched_at(id: String) -> String:
	for row in Game.snapshot.get("people", []):
		if row is Array and row.size() >= 2 and str(row[0]) == id:
			return str(row[1])
	return ""

## ---- read-only interface for the optional GM module --------------------------
## The game shell never calls these; they keep the debug tool out of core logic.
func npc_node(id: String) -> Node2D:
	return world_sys._npc_by_id(id)

func current_map_id() -> String:
	return _current_map_id

func entity_node(id: String) -> Node2D:
	var ref: Variant = _entities.get(id, null)
	return ref if ref is Node2D else null

## Read-only views for the product UI panels (no state is duplicated there).
func minimap_data() -> Dictionary:
	var anchors: Array = []
	for name in _anchors.keys():
		anchors.append({"name": str(name), "pos": _anchors[name]})
	return {
		"blocked": blocked.keys(),
		"anchors": anchors,
		"npcs": npc_visual_rows(),
		"portals": _portals.values(),
		"player": player.position if is_instance_valid(player) else Vector2.ZERO,
		# The mini-map frames the whole map instead of guessing from the dots:
		# without the real extents, a small indoor/generated map is drawn with
		# its content pinned to the top-left corner of the widget.
		"map_w": map_w,
		"map_h": map_h,
		"tile": TILE,
	}

func npc_visual_rows() -> Array:
	var rows: Array = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc is Node2D and npc.visible:
			rows.append({"id": str(npc.get("npc_id")), "pos": npc.position})
	return rows

## Read-only views of main-owned state (GM / UI panels). These are not forwards.
func npc_progress(id: String) -> Dictionary:
	return _npc_state.get(id, {})

func anchor_names() -> Array:
	return _anchors.keys()

func anchor_position(name: String) -> Variant:
	return _anchors.get(name, null)

func portal_position(id: String) -> Variant:
	return _portals.get(id, null)

func log_history() -> Array:
	return _log_history.duplicate()

func today_life_line() -> String:
	return _life_pinned

func portal_positions() -> Dictionary:
	return _portals.duplicate()

## UI callable bindings — panels receive these before systems are created.
func _close_container() -> void:
	runtime._close_container()

func _restart_game() -> void:
	_life_pinned = ""
	await runtime._restart_game()

func _continue_game() -> void:
	# A loaded save may be a different day; do not keep yesterday's line pinned.
	_life_pinned = ""
	await saver.continue_game()

## Godot callbacks only forward; key mappings and frame logic live in systems.
func _process(delta: float) -> void:
	runtime.tick(delta)

func _input(event: InputEvent) -> void:
	input_router.handle_input(event)

func _unhandled_input(event: InputEvent) -> void:
	input_router.handle_unhandled(event)

func _exit_tree() -> void:
	runtime.close()

## A cell centre from which the player can reach `target` (an entity's origin):
## the target cell when walkable, otherwise the nearest walkable cell within
## `radius`. Returns null when nothing in reach is walkable.
## Reads the bridge's cached snapshot only — the main thread never touches
## the Scheme VM.
## Thin shell hooks: music/audio logic lives in AudioSystem.
## Thin forwarding layer: all business logic lives in scripts/systems/.
func _load_cjk_font() -> Font:
	# Bundled pixel CJK font: Fusion Pixel 12px proportional zh-Hans (SIL OFL,
	# see assets/fonts/OFL.txt). Distributed with the game, no system dependency.
	var bundled: Font = load("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.otf.woff2")
	if bundled != null:
		return bundled
	# Fallback for development: macOS system CJK font.
	for path in ["/System/Library/Fonts/STHeiti Light.ttc",
			"/System/Library/Fonts/STHeiti Medium.ttc",
			"/System/Library/Fonts/PingFang.ttc"]:
		if FileAccess.file_exists(path):
			var f := FontFile.new()
			f.load_dynamic_font(path)
			return f
	return ThemeDB.fallback_font

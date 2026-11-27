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
var _verb_hint := ""
var _effects_polling := false
var _picked_scene_items := {}  # static pickups already taken, kept across map travel
var _reloading := false   # ignore a second reload while one is in flight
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
	bag_ui.setup(font)
	container_ui = ContainerPanel.new()
	add_child(container_ui)
	container_ui.setup(font)
	container_ui.close_requested.connect(_close_container)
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
		"volume": volume_ui, "story": story_ui,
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
	_setup_audio()
	_setup_world()
	weather = WeatherSystem.new()
	add_child(weather)
	weather.setup(self)
	Game.snapshot_changed.connect(_refresh_hud)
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
	_refresh_hud()
	_start_bgm()
	Game.send("game:people")
	Game.send("game:bag")
	Game.send("game:hp")
	Game.send("game:quests")
	Game.send("game:story-status")
	_check_anchors()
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
	return _npc_by_id(id)

func npc_progress(id: String) -> Dictionary:
	return _npc_state.get(id, {})

func anchor_names() -> Array:
	return _anchors.keys()

func anchor_position(name: String) -> Variant:
	return _anchors.get(name, null)

func current_map_id() -> String:
	return _current_map_id

func entity_node(id: String) -> Node2D:
	var ref: Variant = _entities.get(id, null)
	return ref if ref is Node2D else null

func portal_position(id: String) -> Variant:
	return _portals.get(id, null)

## Read-only views for the product UI panels (no state is duplicated there).
func log_history() -> Array:
	return _log_history.duplicate()

func portal_positions() -> Dictionary:
	return _portals.duplicate()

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
	}

func npc_visual_rows() -> Array:
	var rows: Array = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc is Node2D and npc.visible:
			rows.append({"id": str(npc.get("npc_id")), "pos": npc.position})
	return rows

## A cell centre from which the player can reach `target` (an entity's origin):
## the target cell when walkable, otherwise the nearest walkable cell within
## `radius`. Returns null when nothing in reach is walkable.
## Reads the bridge's cached snapshot only — the main thread never touches
## the Scheme VM.
## Thin shell hooks: music/audio logic lives in AudioSystem.
func _setup_audio() -> void:
	audio_sys.setup_audio()

func _play_sfx(key: String) -> void:
	audio_sys.play_sfx(key)

func _start_bgm() -> void:
	await audio_sys.start_bgm()

func _play_music_for_map(map_id: String) -> void:
	await audio_sys.play_music_for_map(map_id)

## Thin forwarding layer: all business logic lives in scripts/systems/.
func _close_container() -> void:
	runtime._close_container()

func _continue_game() -> void:
	await runtime._continue_game()

func _log_line(text: String) -> void:
	runtime._log_line(text)

func _apply_effects(effects: Variant) -> void:
	runtime._apply_effects(effects)

func _refresh_hud() -> void:
	runtime._refresh_hud()

func _poll_effects() -> void:
	await runtime._poll_effects()

func _fire_use_action() -> void:
	await runtime._fire_use_action()

func _interact_entity(target_id: String) -> void:
	await runtime._interact_entity(target_id)

func _try_pick(node: Node2D, type_id: String) -> void:
	await runtime._try_pick(node, type_id)

func _target_feedback(target_id: String, moved: bool) -> String:
	return runtime._target_feedback(target_id, moved)

func _restart_game() -> void:
	await runtime._restart_game()

func _check_quest_jingle() -> void:
	runtime._check_quest_jingle()

func _check_game_over() -> void:
	runtime._check_game_over()

func _enter_portal(portal_id: String) -> void:
	await map_sys.enter_portal(portal_id)

func _setup_camera() -> void:
	map_sys.setup_camera()

func _place_npcs_on_entry() -> void:
	map_sys.place_npcs_on_entry()

func _switch_map(map_id: String, at: String) -> void:
	await map_sys.switch_map(map_id, at)

func hot_reload() -> void:
	await map_sys.hot_reload()

func map_transitioning() -> bool:
	return map_sys.transitioning()

func entity_visual_is_tree(eid: String) -> bool:
	return map_sys.entity_visual_is_tree(eid)

func entity_scene_type(eid: String) -> String:
	return map_sys.entity_scene_type(eid)

func _nearest_creature(pos: Vector2, radius: float) -> Node2D:
	return world_sys._nearest_creature(pos, radius)

func _nearest_of_types(pos: Vector2, max_dist: float, types: Array) -> Array:
	return world_sys._nearest_of_types(pos, max_dist, types)

func _nearest_interactable(pos: Vector2, max_dist: float) -> String:
	return world_sys._nearest_interactable(pos, max_dist)

func _e_target() -> Dictionary:
	return world_sys._e_target()

func _creature_entity_id(node: Node2D) -> String:
	return world_sys._creature_entity_id(node)

func is_walkable(world_pos: Vector2) -> bool:
	return world_sys.is_walkable(world_pos)

func _foot_cell(pos: Vector2) -> Vector2i:
	return world_sys._foot_cell(pos)

func _setup_world() -> void:
	world_sys._setup_world()

func _check_anchors() -> void:
	world_sys._check_anchors()

func _npc_by_id(id: String) -> Node2D:
	return world_sys._npc_by_id(id)

func walk_player_to(goal: Vector2, timeout := 10.0) -> bool:
	return await nav.walk_player_to(goal, timeout)

func approach_point(target: Vector2, radius := 48.0) -> Variant:
	return nav.approach_point(target, radius)

func quick_save() -> bool:
	return await saver.quick_save()

func quick_load() -> bool:
	return await saver.quick_load()

func open_panel(which: String) -> void:
	input_router.open_panel(which)

func panel_named(name: String) -> Variant:
	return input_router.panel_named(name)

func _process(delta: float) -> void:
	runtime.tick(delta)

func _input(event: InputEvent) -> void:
	input_router.handle_input(event)

func _unhandled_input(event: InputEvent) -> void:
	input_router.handle_unhandled(event)

func _exit_tree() -> void:
	runtime.close()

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

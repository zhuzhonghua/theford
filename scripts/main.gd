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

## BGM player is created early; the stream is loaded from the catalog once
## the Scheme bridge is up (see _start_bgm). This keeps asset paths in
## data/catalog.scm — changing the track needs no GDScript edit.
func _setup_audio() -> void:
	# Be defensive: a scene reload must never leave two BGM players running
	# (that used to sound like the track overlapping itself after a restart).
	for child in get_children():
		if child.name == "BGM":
			child.queue_free()
	var bgm := AudioStreamPlayer.new()
	bgm.name = "BGM"
	bgm.bus = "Music"
	bgm.volume_db = -10.0
	add_child(bgm)
	# One-shot cues, ambience beds and bus routing all live in the Audio
	# autoload. This shell only owns the map's BGM player; everything else is
	# fired by key so the cue table stays in data/catalog.scm.

## Play a catalogued sound effect once. Delegated to the Audio autoload so the
## death/quest jingles and every other cue share one mixer and one bus split.
func _play_sfx(key: String) -> void:
	Audio.play(key)

## Kick off BGM for the starting map once the bridge is up.
func _start_bgm() -> void:
	await _play_music_for_map(_current_map_id)

## Switch the BGM stream if `map_id` declares a different track than the one
## currently playing. No-op when the track is unchanged (e.g. the same peaceful
## theme inside the smithy and out in the village).
func _play_music_for_map(map_id: String) -> void:
	var key_v: Variant = await Game.call_async("game:map-music", [map_id])
	var key := str(key_v) if key_v != null else ""
	if key == "" or key == _current_music:
		return
	_current_music = key
	var path: Variant = await Game.call_async("game:catalog-music", [key])
	if path == null or str(path) == "":
		return
	var theme_stream: AudioStream = load("res://" + str(path))
	if theme_stream == null:
		return
	if theme_stream is AudioStreamOggVorbis:
		theme_stream.loop = true
	var bgm: AudioStreamPlayer = get_node_or_null("BGM")
	if bgm == null:
		return
	bgm.stop()  # never let two streams of the same track overlap
	bgm.stream = theme_stream
	bgm.play()

## ------------------------------------------------------------------ world --

## Player-facing words for quest targets; the raw entity id is not useful
## feedback, and "只有一行提示" was exactly the complaint about the winch.
func _target_feedback(target_id: String, moved: bool) -> String:
	if moved:
		match target_id:
			"winch": return "缆绳接好了！去告诉老王，渡船可以下了。"
			"axun": return "阿笋终于说出实情。"
			"river-mud": return "泥印记下了，再去看看断缆。"
			"rope-end": return "断口是刀割的，线索齐了。"
			_: return "任务进展：" + target_id
	match target_id:
		"winch": return "绞盘还缺一截缆绳。先找阿笋问清旧缆绳的事（按 J 看任务）。"
		"axun": return "阿笋把绳头往怀里藏，再跟他搭句话试试。"
		_: return ""

func _update_verb_hint() -> void:
	var hint := ""
	if player != null and Game.booted:
		hint = Modals.verb_hint()
		if hint == "":
			var tool_in_hand := str(Game.snapshot.get("held", "")) != ""
			var creature := _nearest_creature(player.position, 40.0)
			if creature != null:
				hint = "F 攻击史莱姆" if tool_in_hand else "F 需要装备武器（I 装备）"
			else:
				var tree: Array = _nearest_of_types(player.position, 48.0, ["fixture/tree"])
				if tree[0] != null:
					hint = "F 砍树" if tool_in_hand else "F 需要装备斧头（I 装备）"
				else:
					# Same target as the real E press, so the hint never lies.
					var pick := _e_target()
					match pick.get("kind", ""):
						"entity":
							var inter := str(pick.get("id", ""))
							var itype := str(_entity_types.get(inter, ""))
							if itype == "fixture/sign":
								hint = "E 阅读木牌"
							elif itype == "fixture/container/chest":
								hint = "E 打开箱子"
							elif inter == "winch":
								hint = "E 查看渡船" if _fact_true("ford.ferry-open") else "E 接缆绳"
							elif inter == "axun":
								hint = "E 问阿笋"
							else:
								hint = "E 查看线索"
						"npc":
							var npc: Node2D = pick.get("node") as Node2D
							if npc != null:
								var display := str(npc.get("display_name"))
								hint = "E 与%s交谈" % display if display != "" else "E 交谈"
	if hint != _verb_hint:
		_verb_hint = hint
		_refresh_hud()
		if hud_bar != null:
			hud_bar.set_hint(hint)

## F key — use whatever tool the player carries on the nearest tree. Scheme
## decides whether the bag holds an axe; without one no rule matches and the
## effect list comes back empty (the "no axe, no effect" check is structural).
func _fire_use_action() -> void:
	if player == null:
		return
	# A creature in melee range takes priority over a tree: in a fight F means
	# "swing at the thing that is biting you". Otherwise the verb is unchanged.
	var target_id := ""
	var creature := _nearest_creature(player.position, 48.0)
	if creature != null:
		target_id = _creature_entity_id(creature)
	if target_id == "":
		var hit: Array = _nearest_of_types(player.position, 48.0, ["fixture/tree"])
		target_id = str(hit[0]) if hit[0] != null else ""
	if target_id == "":
		return
	last_used_id = target_id
	var effects: Variant = await Game.call_async("game:use", ["player", target_id])
	_apply_effects(effects)
	# A blow may have killed the creature (spawning loot); refresh the bag view.
	Game.send("game:bag")

## E helper: fire impulse/handle on a sign or chest. The rule decides whether
## that means reading or opening.
func _interact_entity(target_id: String) -> void:
	last_used_id = target_id
	var effects: Variant = await Game.call_async("game:handle", ["player", target_id])
	_apply_effects(effects)

## Bind each effect kind to the system that renders it. Adding an effect no
## longer means editing a match in this file — the owning system registers its
## handler, and the bus routes payloads to it.
## Execute a list of effect tuples returned by the rule engine. Scheme has
## already updated its state; the registered handlers only render.
func _apply_effects(effects: Variant) -> void:
	Effects.dispatch(effects, _after_effects)

## Kept as a stable callback for the container panel's ✕ button; the logic
## lives in the effect system with the rest of the effect handlers.
func _close_container() -> void:
	if effects != null:
		effects.close_container()

## World/entity logic lives in WorldSystem; these are stable shell hooks.
func _pick_key(node: Node2D) -> String:
	return world_sys._pick_key(node)

func _spawn_pickups() -> void:
	world_sys._spawn_pickups()
func _setup_world() -> void:
	world_sys._setup_world()
func _build_blocked() -> void:
	world_sys._build_blocked()
func _setup_anchors() -> void:
	world_sys._setup_anchors()
func _setup_portals() -> void:
	world_sys._setup_portals()
func _setup_astar() -> void:
	world_sys._setup_astar()
func _check_anchors() -> void:
	world_sys._check_anchors()
func _npc_by_id(id: String) -> Node2D:
	return world_sys._npc_by_id(id)

func _register_scene_entities() -> void:
	world_sys._register_scene_entities()
func _nearest_of_types(pos: Vector2, max_dist: float, types: Array) -> Array:
	return world_sys._nearest_of_types(pos, max_dist, types)

func _fact_true(key: String) -> bool:
	return world_sys._fact_true(key)

func _facing_vector() -> Vector2:
	return world_sys._facing_vector()

func _e_target() -> Dictionary:
	return world_sys._e_target()

func _nearest_interactable(pos: Vector2, max_dist: float) -> String:
	return world_sys._nearest_interactable(pos, max_dist)

func _nearest_creature(pos: Vector2, radius: float) -> Node2D:
	return world_sys._nearest_creature(pos, radius)

func _creature_entity_id(node: Node2D) -> String:
	return world_sys._creature_entity_id(node)

func is_walkable(world_pos: Vector2) -> bool:
	return world_sys.is_walkable(world_pos)

func _foot_cell(pos: Vector2) -> Vector2i:
	return world_sys._foot_cell(pos)

## Godot input callbacks only forward to the router; key mappings live there.
func _input(event: InputEvent) -> void:
	input_router.handle_input(event)

func _unhandled_input(event: InputEvent) -> void:
	input_router.handle_unhandled(event)

func verb_hint() -> String:
	return input_router.verb_hint()

func panel_named(name: String) -> Variant:
	return input_router.panel_named(name)

func open_panel(which: String) -> void:
	input_router.open_panel(which)

## Stable hooks for panels / GM / acceptance; logic lives in the systems.
func quick_save() -> bool:
	return await saver.quick_save()

func quick_load() -> bool:
	return await saver.quick_load()

func _continue_game() -> void:
	await saver.continue_game()

## Stable hooks for the acceptance runner / GM module; logic lives in nav.
func walk_player_to(goal: Vector2, timeout := 10.0) -> bool:
	return await nav.walk_player_to(goal, timeout)

func approach_point(target: Vector2, radius := 48.0) -> Variant:
	return nav.approach_point(target, radius)

## Shared post-effect refresh: held-tool hints and bag rows live in Scheme.
func _after_effects() -> void:
	Game.send("game:bag")

func _log_line(text: String) -> void:
	if text == "":
		return
	# Messages live in the log panel now; the HUD no longer flashes them for
	# five seconds and discards them.
	_log_history.append(text)
	while _log_history.size() > 20:
		_log_history.pop_front()
	if hud_bar != null:
		hud_bar.push_message(text)
	Game.snapshot_changed.emit()

## Current "map:anchor" for an NPC straight from the people snapshot, or "".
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

func map_transitioning() -> bool:
	return _portal_traveling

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
## -------------------------------------------------------------- map travel --
## Portals are walkable spots; stepping onto one asks Scheme where it leads and
## swaps the whole map instance. The old map's villagers are simply unloaded
## (dormant); on the new map each villager is placed at its schedule anchor.

func _enter_portal(portal_id: String) -> void:
	Modals.close_all()
	var result: Variant = await Game.call_async("game:enter-portal", [portal_id])
	if not (result is Array and result.size() >= 2):
		push_warning("[portal] bad reply for " + portal_id)
		_portal_traveling = false
		_portal_wait_release = true
		return
	var target_map := str(result[0])
	var target_at := str(result[1])
	await _switch_map(target_map, target_at)
	# Do not bounce straight back while a direction is still held. Releasing the
	# movement keys rearms portals; no timing-dependent cooldown is involved.
	_portal_wait_release = true
	_portal_traveling = false

## Replace the live map instance with `map_id`'s scene and drop the player at
## `at` ("map:anchor"). Rebuilds all per-map state (walkability, anchors,
## portals, nav grid, camera) and re-seeds NPC positions from the schedule.
func _switch_map(map_id: String, at: String) -> void:
	_current_map_id = map_id
	weather.refresh_ambience()  # rain is audible outside, muffled indoors
	Modals.close_all()
	var scene_path: String = _scene_path_cache.get(map_id, "")
	if scene_path == "":
		scene_path = str(await Game.call_async("game:map-scene", [map_id]))
		if scene_path == "":
			push_error("[map] no scene declared for " + map_id)
			return
		_scene_path_cache[map_id] = scene_path
	if is_instance_valid(world):
		# Group membership must end now, not at the frame's deferred free: the new
		# map rebuilds collision/NPC state from scene-tree groups immediately.
		remove_child(world)
		world.queue_free()
	var packed: PackedScene = load("res://" + scene_path)
	if packed == null:
		push_error("[map] cannot load scene " + scene_path)
		return
	var new_world: Node2D = packed.instantiate()
	new_world.name = "World"
	add_child(new_world)
	world = new_world
	ground = new_world.get_node_or_null("Ground")
	player = new_world.get_node_or_null("Player")
	_setup_world()
	# Drop the player at the destination anchor (e.g. "smithy:door").
	var anchor_name := at.get_slice(":", 1) if at.contains(":") else at
	if player != null and _anchors.has(anchor_name):
		player.position = _anchors[anchor_name]
	_place_npcs_on_entry()
	_check_anchors()
	Game.send("game:people")
	await _play_music_for_map(map_id)

## Hot reload is a fresh boot, not travel: Scheme drops its run-time state, and
## the live map is rebuilt from the authored .tscn so cut trees, emptied chests
## and dropped logs all return to their starting look. Without the scene swap
## the visuals stayed as stumps even though Scheme had been reset. The player
## keeps the spot they were standing on (portal travel is the only thing that
## moves them across a reload).
func hot_reload() -> void:
	if _reloading:
		return
	_reloading = true
	var keep_pos: Vector2 = player.position if is_instance_valid(player) else Vector2.ZERO
	var map_id := _current_map_id
	Modals.close_all()
	# Await the Scheme reset before re-registering: worker calls are queued in
	# order, so the fresh scene rows land on top of the cleared registry.
	await Game.reload_data()
	Game.send("game:quests")
	await _switch_map(map_id, "")
	if is_instance_valid(player):
		player.position = keep_pos
	# The reload's hp reply lands while the registry is empty; read it again
	# now that the fresh scene has registered a full-health player.
	await Game.call_async("game:hp")
	_refresh_hud()
	_reloading = false

func entity_scene_type(eid: String) -> String:
	return str(_entity_types.get(eid, ""))

func entity_visual_is_tree(eid: String) -> bool:
	var ref: Variant = _entities.get(eid, null)
	if not is_instance_valid(ref) or not (ref is Sprite2D):
		return false
	var sprite := ref as Sprite2D
	# Authored trees vary in scale; the stump swap changes the region, pivot and
	# tint, so those three are the reliable "is it still a tree" signal.
	return sprite.region_rect == TREE_REGION and not sprite.centered \
			and sprite.modulate == Color.WHITE

## On entering a map, teleport every villager whose schedule is here onto their
## anchor and seed their state so they stay put until the schedule changes.
## Anyone scheduled elsewhere is hidden by _move_npcs.
func _place_npcs_on_entry() -> void:
	for row in Game.snapshot.get("people", []):
		if not (row is Array and row.size() == 3) or row[1] == null:
			continue
		var id := str(row[0])
		var at := str(row[1])
		var row_map := at.get_slice(":", 0) if at.contains(":") else _current_map_id
		if row_map != _current_map_id:
			continue
		var npc := _npc_by_id(id)
		if npc == null:
			continue
		var anchor_name := at.get_slice(":", 1) if at.contains(":") else at
		npc.visible = _anchors.has(anchor_name)
		if _anchors.has(anchor_name):
			npc.position = _anchors[anchor_name]
		_npc_state[id] = {
			"anchor": at,
			"activity": str(row[2]),
			"path": PackedVector2Array(),
			"step": 0,
		}

func _setup_camera() -> void:
	var cam: Camera2D = player.get_node_or_null("Camera2D")
	if cam == null:
		cam = Camera2D.new()
		cam.name = "Camera2D"
		player.add_child(cam)
	var z := _fit_zoom()
	cam.zoom = Vector2(z, z)
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = map_w * TILE
	cam.limit_bottom = map_h * TILE
	cam.position_smoothing_enabled = false

## fitZoom: the view always shows at least 20 x 13 tiles.
func _fit_zoom() -> float:
	var vp := get_viewport().get_visible_rect().size
	return clampf(floorf(minf(vp.y / (TILE * 13.0), vp.x / (TILE * 20.0))), 2.0, 4.0)

## Reads the bridge's cached snapshot only — the main thread never touches
## the Scheme VM.
func _refresh_hud() -> void:
	# The old UI/HUD/HUDLabel scene node was removed: status now lives in
	# scripts/hud_bar.gd, which listens to Game.snapshot_changed directly.
	weather.refresh()
	_check_game_over()
	_check_quest_jingle()

## A completion counter comes back with the quest log; play the success cue
## only when it actually grows (reload resets it, which must not play a jingle).
func _check_quest_jingle() -> void:
	var n := int(Game.snapshot.get("quest_completions", 0))
	if n > _last_quest_completions:
		_play_sfx("success")
	_last_quest_completions = n

## Scheme owns the death decision (game:hp carries a down flag). The shell just
## shows the screen once and freezes the world via the modal stack.
func _check_game_over() -> void:
	if game_over_ui == null:
		return
	if bool(Game.snapshot.get("game_over", false)):
		if not game_over_ui.is_open and not _restarting:
			game_over_ui.open()
			_play_sfx("gameover")
	elif game_over_ui.is_open and not _restarting:
		game_over_ui.close()

## Death restarts from the authored start, not from wherever the body fell:
## clear all state on the worker, rebuild the village and stand at the river.
func _restart_game() -> void:
	if _restarting:
		return
	_restarting = true
	_picked_scene_items.clear()
	Game.send("game:story-start")
	Modals.close_all()
	if gm != null:
		gm.reset_speed()
	await Game.reload_data()
	await _switch_map("village", "village:riverbank")
	# The reload clears the entity registry before the new map re-registers the
	# player, so an in-flight hp reply can still say "down". Read it again now
	# that the player entity is back at full health before releasing the guard.
	await Game.call_async("game:hp")
	# Restart is a clean take: stop the old stream and let the map re-arm BGM.
	var bgm: AudioStreamPlayer = get_node_or_null("BGM")
	if bgm != null:
		bgm.stop()
	_current_music = ""
	await _play_music_for_map(_current_map_id)
	_refresh_hud()
	_restarting = false

func _exit_tree() -> void:
	recorder.close()
	# Release the grid explicitly: it is the one RefCounted the scene owns.
	_astar = null

## Footsteps follow distance actually walked, not a timer: standing still or a
## modal panel is silent, scripted walks use the same signal, and a teleport
## (portal / map switch) is ignored instead of firing a burst of steps.
func _track_footsteps() -> void:
	if player == null:
		return
	var moved := player.position.distance_to(_last_player_pos)
	_last_player_pos = player.position
	if not Game.booted or Modals.is_modal_open():
		_step_distance = 0.0
		return
	if moved > 32.0:
		# A portal / map switch moved the node: don't credit that as walking.
		_step_distance = 0.0
		return
	if moved < 0.05:
		# A render frame with no physics step between it and the last one still
		# keeps the accumulated distance, otherwise headless replay (where
		# process frames outnumber physics frames) never reaches a footfall.
		return
	_step_distance += moved
	if _step_distance >= 18.0:
		_step_distance = 0.0
		Audio.play("footstep")

## The story engine uses named places, never pixels: report the nearest anchor
## only when it changes. Same Marker2D names NPC schedules use.
func _track_story_place() -> void:
	if player == null or not Game.booted or _anchors.is_empty():
		return
	var best := ""
	var best_d := 28.0
	for name in _anchors.keys():
		var d: float = player.position.distance_to(_anchors[name] as Vector2)
		if d < best_d:
			best_d = d
			best = str(name)
	if best != _last_story_place:
		_last_story_place = best
		Game.send("game:story-place", [best])

func _process(delta: float) -> void:
	recorder.capture_frame(get_viewport())
	var rate: float = gm.speed() if gm != null else 1.0
	if Game.booted and Game.vm_error == "" and rate > 0.0:
		_tick_accumulator += delta
		var tick_step := TICK_SECONDS / rate
		while _tick_accumulator >= tick_step:
			_tick_accumulator -= tick_step
			Game.send("game:tick")
			# The quest log + xp share the tick cadence, so pickups, deliveries
			# and rewards appear in the J panel and HUD within 0.1s.
			Game.send("game:quests")
		_people_accumulator += delta
		while _people_accumulator >= PEOPLE_SECONDS:
			_people_accumulator -= PEOPLE_SECONDS
			Game.send("game:people")
	# Timed rule effects (a stump growing back) are pulled once per real second,
	# even while the clock is paused: a GM time jump queues them immediately.
	if Game.booted and Game.vm_error == "":
		_effects_accumulator += delta
		while _effects_accumulator >= PEOPLE_SECONDS:
			_effects_accumulator -= PEOPLE_SECONDS
			_poll_effects()
	nav._apply_people(Game.snapshot.get("people", []))
	nav._move_npcs(delta)
	_track_footsteps()
	_track_story_place()
	# The talk panel is authored at layer 10, below this code-built HUD. Hide
	# the HUD while talking so the status cards never sit on top of the dialog.
	if hud_bar != null:
		hud_bar.visible = not dialog_ui.is_open
	_update_verb_hint()
	if player != null and not _portal_traveling and not player.scripted:
		if _portal_wait_release:
			if not _movement_held():
				_portal_wait_release = false
		else:
			var player_cell := Vector2i(floori(player.position.x / TILE), floori(player.position.y / TILE))
			for pid in _portals.keys():
				var portal_cell := Vector2i(floori(_portals[pid].x / TILE), floori(_portals[pid].y / TILE))
				if player_cell == portal_cell:
					_portal_traveling = true
					_enter_portal(pid)
					break
	# Magnet pickup: a dropped thing within reach flies into the bag while a
	# slot takes it. Two tiles, the reach the reference's magnet has.
	if player != null:
		for group in PICKUP_TYPES.keys():
			for node in get_tree().get_nodes_in_group(group):
				if not is_instance_valid(node):
					continue
				if player.position.distance_to(node.position) < PICKUP_REACH:
					_try_pick(node, PICKUP_TYPES[group])

## Hand one dropped thing to Scheme; free the node only when the bag took it.
## A full bag leaves the thing lying on the ground and retries a moment later,
## so standing on it does not flood the logic thread with take requests.
func _try_pick(node: Node2D, type_id: String) -> void:
	if node.has_meta("pick_in_flight"):
		return
	if Time.get_ticks_msec() < int(node.get_meta("pick_ready_at", 0)):
		return
	node.set_meta("pick_in_flight", true)
	var ok: Variant = await Game.call_async("game:take", [type_id])
	if not is_instance_valid(node):
		return
	if bool(ok):
		_picked_scene_items[_pick_key(node)] = true
		Audio.play("pickup")
		# A herb now has a real sprite, so make the moment it vanishes readable
		# too: the HUD hint says what was picked up instead of silently +1.
		if node.is_in_group("herb"):
			_log_line("采到一株草药（已放进背包）")
		# queue_free waits for the end of the frame, so the in-flight mark stays
		# on: the pickup loop must not take the same node twice.
		node.queue_free()
		Game.send("game:bag")
		return
	node.remove_meta("pick_in_flight")
	node.set_meta("pick_ready_at", Time.get_ticks_msec() + PICKUP_RETRY_MS)

## Pull effects queued by Scheme's tick hook (a stump growing back). Runs at
## the same cadence as the people refresh, not every frame.
func _poll_effects() -> void:
	if _effects_polling or not Game.booted:
		return
	_effects_polling = true
	var effects: Variant = await Game.call_async("game:drain-effects")
	_effects_polling = false
	_apply_effects(effects)

func _movement_held() -> bool:
	return Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right") \
		or Input.is_action_pressed("move_up") or Input.is_action_pressed("move_down")

## Called by player.gd: blocked tile grid + NPCs as round obstacles.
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

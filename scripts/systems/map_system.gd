extends Node
## map_system.gd — portal travel, full map swap, hot reload, camera and
## schedule-based NPC entry placement. main.gd keeps thin delegates only.
var main: Node
const TILE := 16
const TREE_REGION := Rect2(0, 32, 48, 48)
## Generated maps are cheap, deterministic rebuilds; only their layouts are
## cached. Scene instances are still dropped on exit (dormant maps unload), and
## all durable state stays in Scheme. KEEP_MAPS mirrors the streaming budget.
const KEEP_MAPS := 8
const FADE_OUT := 0.16
const FADE_IN := 0.18
const FADE_LAYER := 70   # above the HUD (15), the panels (25-28) and model errors (60)
var _traveling := false
var _fade: ColorRect = null
var _layout_cache := {}   # map id -> layout Array from game:map-layout
var _layout_lru := []     # oldest first

func setup(main_node: Node) -> void:
	main = main_node

func transitioning() -> bool:
	return _traveling

## -------------------------------------------------------------- map travel --
## Portals are walkable spots; stepping onto one asks Scheme where it leads and
## swaps the whole map instance. The old map's villagers are simply unloaded
## (dormant); on the new map each villager is placed at its schedule anchor.
##
## A swap is a one-frame hard cut, so travel is played as a beat instead: cover
## the screen, freeze the player (player.gd reads `transitioning()`), let the
## Scheme answer land behind the cover, swap, then reveal on the new map. The
## arrival anchor sits beside the door that leads back, so the reveal never shows
## the player standing in grass with no door in sight.

func enter_portal(portal_id: String) -> void:
	Modals.close_all()
	_traveling = true
	# Ask Scheme first: a locked door is not a trip, so it must not flash the
	# travel cover. Only a real crossing pays for the fade and map swap.
	var result: Variant = await Game.call_async("game:enter-portal", [portal_id])
	if not (result is Array and result.size() >= 2):
		push_warning("[portal] bad reply for " + portal_id)
		main._portal_traveling = false
		# The player stays on the portal cell. runtime.tick() keeps this armed
		# until they step off, otherwise a released key would re-enter forever.
		main._portal_wait_release = true
		_traveling = false
		return
	if str(result[0]) == "locked":
		# Scheme decided the story has not opened this crossing yet. Show its
		# reason in the message stack and stay put — no cover, no fade, no
		# repeated attempt while the player is still standing on the door.
		main.runtime._log_line(str(result[1]))
		main._portal_traveling = false
		main._portal_wait_release = true
		_traveling = false
		return
	await _cover()
	var target_map := str(result[0])
	var target_at := str(result[1])
	await switch_map(target_map, target_at)
	# Do not bounce straight back while a direction is still held. Releasing the
	# movement keys rearms portals; no timing-dependent cooldown is involved.
	main._portal_wait_release = true
	await _reveal()
	_traveling = false
	main._portal_traveling = false
	main.runtime.note_react_event("map-enter", target_map)

## The cover is built on first trip, like the weather fog: a system owns the
## overlay it needs instead of another scene node nobody remembers to update.
func _fade_rect() -> ColorRect:
	if _fade == null:
		var layer := CanvasLayer.new()
		layer.name = "MapFade"
		layer.layer = FADE_LAYER
		main.add_child(layer)
		_fade = ColorRect.new()
		_fade.name = "Cover"
		_fade.color = Color(0.04, 0.05, 0.05, 0.0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_fade)
	return _fade

func _cover() -> void:
	var rect := _fade_rect()
	rect.visible = true
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 1.0, FADE_OUT)
	await tw.finished

func _reveal() -> void:
	var rect := _fade_rect()
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, FADE_IN)
	await tw.finished
	rect.visible = false

## Replace the live map instance with `map_id`'s scene and drop the main.player at
## `at` ("map:anchor"). Rebuilds all per-map state (walkability, anchors,
## portals, main.nav grid, camera) and re-seeds NPC positions from the schedule.
func switch_map(map_id: String, at: String) -> void:
	# The optional dev module may have spawned a test object; the production
	# game has no such object, so this hook is simply absent in a release build.
	if main.mod_dev_on_map_switch.is_valid():
		main.mod_dev_on_map_switch.call()
	main._current_map_id = map_id
	# Teleports (`place` / `goto-map`) skip game:enter-portal, so Scheme must be
	# told the new map too or game:map-name and game:enter-portal keep answering
	# for the old one. Fire-and-forget keeps the switch off the RPC critical path.
	Game.send("game:set-current-map", [map_id])
	# A map swap is not a Scheme status reply, so the HUD's snapshot signal does
	# not fire here. Refresh it explicitly or the place name would lag a door.
	if main.hud_bar != null:
		main.hud_bar.refresh()
	main.weather.refresh_ambience()  # rain is audible outside, muffled indoors
	Modals.close_all()
	var scene_path: String = main._scene_path_cache.get(map_id, "")
	if scene_path == "":
		scene_path = str(await Game.call_async("game:map-scene", [map_id]))
		if scene_path == "":
			push_error("[map] no scene declared for " + map_id)
			return
		main._scene_path_cache[map_id] = scene_path
	if is_instance_valid(main.world):
		# Group membership must end now, not at the frame's deferred free: the new
		# map rebuilds collision/NPC state from scene-tree groups immediately.
		main.remove_child(main.world)
		main.world.queue_free()
	var new_world: Node2D
	if scene_path == "procedural":
		# Scheme owns seed/size/names; Godot builds the tiles and markers.
		# Cache only the data, never the live scene: leaving a map unloads it,
		# but returning reuses its layout instead of asking the VM again.
		var layout: Variant
		if _layout_cache.has(map_id):
			layout = _layout_cache[map_id]
			_layout_lru.erase(map_id)
			_layout_lru.append(map_id)
		else:
			layout = await Game.call_async("game:map-layout", [map_id])
			_layout_cache[map_id] = layout
			_layout_lru.append(map_id)
			while _layout_lru.size() > KEEP_MAPS:
				_layout_cache.erase(_layout_lru.pop_front())
		new_world = main.proc_map_sys.build(map_id, layout)
		if new_world == null:
			push_error("[map] cannot build procedural map " + map_id)
			return
	else:
		var packed: PackedScene = load("res://" + scene_path)
		if packed == null:
			push_error("[map] cannot load scene " + scene_path)
			return
		new_world = packed.instantiate()
		new_world.name = "World"
		main.add_child(new_world)
	main.world = new_world
	main.ground = new_world.get_node_or_null("Ground")
	main.player = new_world.get_node_or_null("Player")
	main.world_sys._setup_world()
	# Drop the main.player at the destination anchor (e.g. "smithy:door").
	var anchor_name := at.get_slice(":", 1) if at.contains(":") else at
	if main.player != null and main._anchors.has(anchor_name):
		main.player.position = main._anchors[anchor_name]
		_snap_camera()
	place_npcs_on_entry()
	main.world_sys._check_anchors()
	Game.send("game:people")
	await main.audio_sys.play_music_for_map(map_id)

## Hot reload is a fresh boot, not travel: Scheme drops its run-time state, and
## the live map is rebuilt from the authored .tscn so cut trees, emptied chests
## and dropped logs all return to their starting look. Without the scene swap
## the visuals stayed as stumps even though Scheme had been reset. The main.player
## keeps the spot they were standing on (portal travel is the only thing that
## moves them across a reload).
func hot_reload() -> void:
	if main._reloading:
		return
	main._reloading = true
	main.runtime.reset_react()
	# Cached layouts may be stale after a data edit; regenerate from the new seed.
	_layout_cache.clear()
	_layout_lru.clear()
	var keep_pos: Vector2 = main.player.position if is_instance_valid(main.player) else Vector2.ZERO
	var map_id: String = main._current_map_id
	Modals.close_all()
	# Await the Scheme reset before re-registering: worker calls are queued in
	# order, so the fresh scene rows land on top of the cleared registry.
	await Game.reload_data()
	Game.send("game:quests")
	await switch_map(map_id, "")
	if is_instance_valid(main.player):
		main.player.position = keep_pos
	# The reload's hp reply lands while the registry is empty; read it again
	# now that the fresh scene has registered a full-health main.player.
	await Game.call_async("game:hp")
	main.runtime._refresh_hud()
	main._reloading = false

func entity_scene_type(eid: String) -> String:
	return str(main._entity_types.get(eid, ""))

func entity_visual_is_tree(eid: String) -> bool:
	var ref: Variant = main._entities.get(eid, null)
	if not is_instance_valid(ref) or not (ref is Sprite2D):
		return false
	var sprite := ref as Sprite2D
	# Authored trees vary in scale; the stump swap changes the region, pivot and
	# tint, so those three are the reliable "is it still a tree" signal.
	var region: Rect2 = sprite.get_meta("tree_region", TREE_REGION)
	var tint: Color = sprite.get_meta("tree_tint", Color.WHITE)
	return sprite.region_rect == region and not sprite.centered \
			and sprite.modulate == tint

## On entering a map, teleport every villager whose schedule is here onto their
## anchor and seed their state so they stay put until the schedule changes.
## Anyone scheduled elsewhere is hidden by _move_npcs.
func place_npcs_on_entry() -> void:
	for row in Game.snapshot.get("people", []):
		# The 4th element is the 熟识度 label; placement only reads the first three.
		if not (row is Array and row.size() >= 3) or row[1] == null:
			continue
		var id := str(row[0])
		var at: String = str(row[1])
		var row_map: String = at.get_slice(":", 0) if at.contains(":") else main._current_map_id
		if row_map != main._current_map_id:
			continue
		var npc: Node2D = main.world_sys._npc_by_id(id)
		if npc == null:
			continue
		var anchor_name := at.get_slice(":", 1) if at.contains(":") else at
		npc.visible = main._anchors.has(anchor_name)
		if main._anchors.has(anchor_name):
			npc.position = main._anchors[anchor_name]
		main._npc_state[id] = {
			"anchor": at,
			"activity": str(row[2]),
			"path": PackedVector2Array(),
			"step": 0,
		}

func setup_camera() -> void:
	var cam: Camera2D = main.player.get_node_or_null("Camera2D")
	if cam == null:
		cam = Camera2D.new()
		cam.name = "Camera2D"
		main.player.add_child(cam)
	var z: float = fit_zoom()
	cam.zoom = Vector2(z, z)
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = main.map_w * TILE
	cam.limit_bottom = main.map_h * TILE
	cam.position_smoothing_enabled = false

## fitZoom: the view always shows at least 20 x 13 tiles.
func fit_zoom() -> float:
	var vp := get_viewport().get_visible_rect().size
	return clampf(floorf(minf(vp.y / (TILE * 13.0), vp.x / (TILE * 20.0))), 2.0, 4.0)

## Framed before the cover lifts: the camera lives on the player, so a swap that
## left it a beat behind would slide the whole map into place as you walked.
func _snap_camera() -> void:
	var cam := main.player.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		return
	cam.make_current()
	cam.reset_smoothing()

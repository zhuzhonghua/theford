extends Node
## world_system.gd — grid/anchors/portals/A*, scene entity registry and target
## queries. State (blocked/_anchors/_entities/...) stays in main so every other
## system keeps working; only the logic moves here.
var main: Node
const TILE := 16
const OreScene := preload("res://scenes/ore.tscn")
const HerbScene := preload("res://scenes/herb.tscn")
const PICKUP_TYPES := {"ore": "item/material/ore", "log": "item/material/log",
	"herb": "item/material/herb", "gel": "item/material/gel"}
const PICKUP_REACH := 32.0
const PICKUP_RETRY_MS := 1000


func setup(main_node: Node) -> void:
	main = main_node

func _pick_key(node: Node2D) -> String:
	return "%s/%s" % [main._current_map_id, node.name]

## Pickups are generated, not authored as sprites in the .tscn: the scene
## holds only named Marker2D positions. Godot owns the geometry, Scheme still
## owns the bag; names double as the cross-map "already taken" keys.
func _spawn_pickups() -> void:
	var marks: Array[Node] = []
	var spawns: Node = main.world.get_node_or_null("SpawnPoints")
	if spawns != null:
		for child in spawns.get_children():
			marks.append(child)
	for name in main._anchors.keys():
		# herb-garden is a region name, not a spawn point: herb-1..6 are six chars.
		if str(name).begins_with("herb-") and str(name).length() == 6 \
				and main.world.has_node("Anchors/" + str(name)):
			marks.append(main.world.get_node("Anchors/" + str(name)))
	for mark in marks:
		var key := _pick_key(mark as Node2D)
		if main._picked_scene_items.has(key):
			continue
		var scene: PackedScene = null
		if str(mark.name).begins_with("ore-"):
			scene = OreScene
		elif str(mark.name).begins_with("herb-"):
			scene = HerbScene
		if scene == null:
			continue
		var item := scene.instantiate() as Node2D
		item.name = mark.name
		item.position = (mark as Node2D).position
		main.world.add_child(item)

func _setup_world() -> void:
	# A static pickup taken earlier must not respawn when Godot rebuilds the
	# map on a portal trip — the scene is re-instantiated from the .tscn.
	for group in PICKUP_TYPES.keys():
		for node in main.get_tree().get_nodes_in_group(group):
			if is_instance_valid(node) and main._picked_scene_items.has(_pick_key(node as Node2D)):
				node.queue_free()
	var used: Rect2i = main.ground.get_used_rect()
	main.map_w = maxi(used.end.x, 1)
	main.map_h = maxi(used.end.y, 1)
	_build_blocked()
	_setup_anchors()
	_spawn_pickups()
	_setup_portals()
	_setup_astar()
	main.player.main = main
	main.map_sys.setup_camera()
	_register_scene_entities()

## Walkability is authored in the editor:
##   * water tiles carry the TileSet custom data flag "blocked"
##   * anything in the "obstacle" group (trees/bushes) blocks the cell it stands on
##   * NPCs block a small circle around themselves
func _build_blocked() -> void:
	main.blocked.clear()
	for cell in main.ground.get_used_cells():
		var data: Variant = main.ground.get_cell_tile_data(cell)
		if data != null and bool(data.get_custom_data("blocked")):
			main.blocked[cell] = true
	for node in main.get_tree().get_nodes_in_group("obstacle"):
		if node is Node2D:
			main.blocked[_foot_cell(node.position)] = true

## Anchor markers (main.world.tscn / Anchors/*) are the only bridge between the
## semantic names Scheme schedules with and actual main.world pixels.
func _setup_anchors() -> void:
	main._anchors.clear()
	var root: Node = main.world.get_node_or_null("Anchors")
	if root == null:
		return
	for node in root.get_children():
		if node is Node2D:
			main._anchors[str(node.name)] = node.position
	# Spawn markers are named places too, so walks/acceptance can target them.
	var spawns: Node = main.world.get_node_or_null("SpawnPoints")
	if spawns != null:
		for node in spawns.get_children():
			if node is Node2D:
				main._anchors[str(node.name)] = node.position

## Portal markers (main.world Portals/*): named like the portal id in data/maps.scm.
## Godot owns the pixel; Scheme only knows (target map, target anchor, label).
func _setup_portals() -> void:
	main._portals.clear()
	var root: Node = main.world.get_node_or_null("Portals")
	if root == null:
		return
	for node in root.get_children():
		if node is Node2D:
			main._portals[str(node.name)] = node.position

## Static grid for NPC paths. Four-way movement only (DIAGONAL_MODE_NEVER):
## villagers walk the roads instead of cutting through tree corners.
func _setup_astar() -> void:
	main._astar.region = Rect2i(0, 0, main.map_w, main.map_h)
	main._astar.cell_size = Vector2(TILE, TILE)
	main._astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	main._astar.update()
	for cell in main.blocked.keys():
		if main._astar.is_in_boundsv(cell):
			main._astar.set_point_solid(cell, true)

## Cross-check both directions once the bridge is up: every map anchor needs a
## Marker2D, and every Marker2D should be named by the map data.
func _check_anchors() -> void:
	var names: Variant = await Game.call_async("game:map-anchors", [])
	if not (names is Array):
		return
	for n in names:
		if not main._anchors.has(str(n)):
			push_warning("[anchors] map anchor has no Marker2D: " + str(n))
	for n in main._anchors.keys():
		if not names.has(str(n)):
			push_warning("[anchors] Marker2D unused by map data: " + str(n))

func _npc_by_id(id: String) -> Node2D:
	for npc in main.get_tree().get_nodes_in_group("npc"):
		if npc.npc_id == id:
			return npc
	return null

## ---- entity registry -------------------------------------------------------
## Godot scans the active scene for things the rule engine should know about
## (trees, signs, chests, NPCs, ...) and sends a flat list to Scheme via
## `game:register-entities`. Entity ids are generated here so Scheme never
## needs to parse Godot node paths — it just uses symbols like
## "tree:village:0" or "npc:smith". The bridge fires once per scene load
## (at the end of _setup_world) so reloading doesn't accumulate duplicates.

func _register_scene_entities() -> void:
	main._entities.clear()
	main._entity_types.clear()
	var rows: Array = []
	# Trees: Sprite2D nodes in the "obstacle" group. Health comes from the type
	# data, so the row carries only per-instance tags/props (empty here).
	var tree_idx: int = 0
	for node in main.get_tree().get_nodes_in_group("obstacle"):
		if node is Sprite2D:
			var eid := "tree:%s:%d" % [main._current_map_id, tree_idx]
			main._entities[eid] = node
			main._entity_types[eid] = "fixture/tree"
			rows.append([eid, "fixture/tree", [], []])
			tree_idx += 1
	# Authored interactables (signs, chests) carry their type and per-instance
	# props as scene metadata; the rule engine receives them as plain data.
	var inter_idx: int = 0
	for node in main.get_tree().get_nodes_in_group("interactable"):
		if not (node is Node2D):
			continue
		var etype := str(node.get_meta("entity_type", ""))
		if etype == "":
			continue
		# Authored clues carry a stable id: quests track them by name, so the
		# registry must not renumber them when another interactable is added.
		var eid := str(node.get_meta("entity_id", ""))
		if eid == "":
			eid = "%s:%s:%d" % [etype.replace("/", "-"), main._current_map_id, inter_idx]
		inter_idx += 1
		main._entities[eid] = node
		main._entity_types[eid] = etype
		var tags: Array = node.get_meta("entity_tags", [])
		var props: Array = node.get_meta("entity_props", [])
		rows.append([eid, etype, tags, props])
	# NPCs — already known to Scheme via people.scm; add the entity layer
	# so rules can match "actor/person/villager" as a host type.
	for npc in main.get_tree().get_nodes_in_group("npc"):
		if npc is Node2D and npc.has_method("get") and str(npc.get("npc_id")) != "":
			var eid := "npc:" + str(npc.get("npc_id"))
			main._entities[eid] = npc
			main._entity_types[eid] = "actor/person/villager"
			rows.append([eid, "actor/person/villager", ["person"], []])
	# The main.player is a real actor so a slime bite is just a strike aimed at an
	# entity. entities.scm keeps its hp across map travel; a reload restores it.
	if is_instance_valid(main.player):
		main._entities["player"] = main.player
		main._entity_types["player"] = "actor/person/player"
		rows.append(["player", "actor/person/player", ["person", "player"], []])
	# Creatures — authored in the scene with the slime sprite. Godot owns their
	# bodies; Scheme gets hp/atk tags so the same rule path can hit and kill them.
	var creature_idx: int = 0
	for node in main.get_tree().get_nodes_in_group("creature"):
		if not (node is Node2D):
			continue
		var eid := "creature:%s:%d" % [main._current_map_id, creature_idx]
		creature_idx += 1
		main._entities[eid] = node
		main._entity_types[eid] = "actor/creature/slime"
		node.set("main", main)
		node.set("creature_id", eid)
		# Nudge a spawn that landed on a tree/water cell to the nearest open
		# one, so a hand-placed sprite can never make the creature stuck.
		var cell := _foot_cell(node.position)
		if main._astar.is_in_boundsv(cell) and main._astar.is_point_solid(cell):
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1),
					Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
				var near: Vector2i = cell + (off as Vector2i)
				if main._astar.is_in_boundsv(near) and not main._astar.is_point_solid(near):
					node.position = main.nav._cell_center(near)
					break
		rows.append([eid, "actor/creature/slime", ["slime", "faction:wild"], []])
	if rows.size() == 0:
		return
	# Fire-and-forget: Scheme has its own registry, nothing to absorb.
	Game.send("game:register-entities", [rows])

## Nearest entity whose registered type is one of `types`, within `max_dist`.
## Returns [entity-id, node] or [null, null].
func _nearest_of_types(pos: Vector2, max_dist: float, types: Array) -> Array:
	var best_id := ""
	var best: Node2D = null
	var best_d: float = max_dist
	for eid in main._entities.keys():
		if not types.has(str(main._entity_types.get(eid, ""))):
			continue
		var node: Variant = main._entities[eid]
		if not is_instance_valid(node):
			continue
		var d: float = pos.distance_to(node.position)
		if d < best_d:
			best_d = d
			best_id = str(eid)
			best = node
	if best != null:
		return [best_id, best]
	return [null, null]

## Nearest sign/chest in reach, or "".
func _fact_true(key: String) -> bool:
	for row in Game.snapshot.get("story_facts", []):
		if row is Array and row.size() >= 2 and str(row[0]) == key:
			return bool(row[1]) or str(row[1]) == "1"
	return false

func _facing_vector() -> Vector2:
	if main.player == null:
		return Vector2.DOWN
	match main.player.facing:
		"left": return Vector2.LEFT
		"right": return Vector2.RIGHT
		"up": return Vector2.UP
		_: return Vector2.DOWN

## One E target for everything nearby. NPCs and authored interactables compete
## on distance, with a small bonus for whatever the main.player is facing — so a
## villager standing beside a sign no longer steals (or loses) the E press.
func _e_target() -> Dictionary:
	var best := {}
	var best_score := INF
	if main.player == null:
		return best
	var front := _facing_vector()
	for eid in main._entities.keys():
		var etype := str(main._entity_types.get(eid, ""))
		# Any registered fixture in the interactable group can answer E. A
		# learned patch can name a brand-new fixture type without editing here.
		if not etype.begins_with("fixture/"):
			continue
		var node: Variant = main._entities[eid]
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		if not (node as Node).is_in_group("interactable"):
			continue
		var delta: Vector2 = (node as Node2D).position - main.player.position
		var d := delta.length()
		if d > 48.0:
			continue
		var score := d
		if d > 0.1 and front.dot(delta.normalized()) > 0.3:
			score -= 6.0
		if score < best_score:
			best_score = score
			best = {"kind": "entity", "id": str(eid)}
	for npc in main.get_tree().get_nodes_in_group("npc"):
		if not (npc is Node2D) or not npc.visible:
			continue
		var delta: Vector2 = npc.position - main.player.position
		var d := delta.length()
		if d > 36.0:
			continue
		var score := d - 3.0  # talking beats a clue at the same distance
		if d > 0.1 and front.dot(delta.normalized()) > 0.3:
			score -= 8.0
		if score < best_score:
			best_score = score
			best = {"kind": "npc", "id": str(npc.get("npc_id")), "node": npc}
	return best

func _nearest_interactable(pos: Vector2, max_dist: float) -> String:
	# Group + registered fixture type, not a hardcoded type list: E on an object
	# whose behaviour comes from a learned rule goes through the same path.
	var nearest := ""
	var best_d := max_dist
	for eid in main._entities.keys():
		var etype := str(main._entity_types.get(eid, ""))
		if not etype.begins_with("fixture/"):
			continue
		var node: Variant = main._entities[eid]
		if not is_instance_valid(node) or not (node as Node).is_in_group("interactable"):
			continue
		var d: float = pos.distance_to((node as Node2D).position)
		if d < best_d:
			best_d = d
			nearest = str(eid)
	return nearest

## Nearest live creature within `radius`, or null. Uses the creature group so
## a despawned slime (freed at the end of the frame) is skipped safely.
func _nearest_creature(pos: Vector2, radius: float) -> Node2D:
	var best: Node2D = null
	var best_d := radius
	for node in main.get_tree().get_nodes_in_group("creature"):
		if not is_instance_valid(node):
			continue
		var d: float = pos.distance_to(node.position)
		if d < best_d:
			best_d = d
			best = node
	return best

## The registry id of a creature node, or "". Needed because F hands Scheme an
## entity id, while the AI only knows its own node.
func _creature_entity_id(node: Node2D) -> String:
	for eid in main._entities.keys():
		if main._entities[eid] == node:
			return str(eid)
	return ""

## HUD verb hint for whatever is in reach. Recomputed every frame and only
## repainted when it changes, so walking past a tree/sign updates the line
## without a snapshot round trip.
func is_walkable(world_pos: Vector2) -> bool:
	var tile := Vector2i(floori(world_pos.x / TILE), floori(world_pos.y / TILE))
	if tile.x < 0 or tile.y < 0 or tile.x >= main.map_w or tile.y >= main.map_h:
		return false
	if main.blocked.get(tile, false):
		return false
	for npc in main.get_tree().get_nodes_in_group("npc"):
		if npc.visible and npc.position.distance_to(world_pos) < 9.0:
			return false
	return true

## Trees/bushes are anchored at the bottom edge of their cell, so the tile the
## main.player collides with is the one just above the node origin.
func _foot_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori((pos.y - 1.0) / TILE))

## Dev-only target for the mod demo: spawned by GM `mod demo`, removed by
## `mod clear` or a map switch. It is not authored in any .tscn, so a normal
## game never sees a test object. The sprite comes from the item catalog, the
## same 16x16 Rock.png the bag uses for stone/ore — no placeholder artwork.
func spawn_mod_target(texture_path: String) -> void:
	if main.world == null or main.world.has_node("ModTarget"):
		return
	var sprite := Sprite2D.new()
	sprite.name = "ModTarget"
	sprite.texture = load("res://" + texture_path)
	sprite.position = Vector2(408, 264)
	sprite.add_to_group("interactable")
	sprite.set_meta("entity_type", "fixture/demo-stone")
	sprite.set_meta("entity_tags", ["stone", "readable"])
	sprite.set_meta("entity_props", [["text", "一块普通石头，什么都不会发生。"]])
	main.world.add_child(sprite)
	main._entities["demo-stone"] = sprite
	main._entity_types["demo-stone"] = "fixture/demo-stone"
	# A dict entry (no Marker2D) is enough for scripted walks and avoids an
	# "unused Marker2D" warning from the authored-anchor check.
	main._anchors["demo-stone"] = sprite.position

func clear_mod_target() -> void:
	if main.world != null:
		var node: Node = main.world.get_node_or_null("ModTarget")
		if node != null:
			node.queue_free()
	main._entities.erase("demo-stone")
	main._entity_types.erase("demo-stone")
	main._anchors.erase("demo-stone")
	Game.send("game:mod-unregister-target", ["demo-stone"])

extends Node
## procedural_map_system.gd — turns a Scheme layout into a live map instance.
##
## Scheme owns the seed, size, semantic names and sign text; this system owns
## every pixel: a TileMapLayer built with the existing world tileset, Marker2D
## anchors / portals / spawn points, and real prop nodes (trees, a readable
## sign, ore). Everything is added to the same groups and metadata the authored
## scenes use, so _setup_world, entity registration and the rule engine need no
## changes at all for a generated map.

const TILE := 16
const WORLD_TILESET := "res://scenes/world_tileset.tres"
const PLAYER_SCENE := "res://scenes/player.tscn"
const NPC_SCENE := "res://scenes/npc.tscn"
const PORTAL_HINT := "res://assets/na/Ui/Arrow.png"
const NATURE_TEX := "res://assets/na/Backgrounds/Tilesets/TilesetNature.png"
const ELEMENT_TEX := "res://assets/na/Backgrounds/Tilesets/TilesetElement.png"
const TREE_REGION := Rect2(0, 32, 48, 48)
const SIGN_REGION := Rect2(176, 16, 48, 20)

var main: Node

func setup(main_node: Node) -> void:
	main = main_node

## layout = (rows anchors portals props), all plain lists from game:map-layout.
## Returns the new World node (already a child of main) or null on bad data.
func build(map_id: String, layout: Variant) -> Node2D:
	if not (layout is Array and layout.size() >= 4):
		push_error("[procedural] bad layout for " + map_id)
		return null
	var rows: Array = layout[0]
	var anchors: Array = layout[1]
	var portals: Array = layout[2]
	var props: Array = layout[3]
	if rows.is_empty():
		push_error("[procedural] empty layout for " + map_id)
		return null

	var world := Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	main.add_child(world)

	var ground := TileMapLayer.new()
	ground.name = "Ground"
	ground.tile_set = load(WORLD_TILESET)
	world.add_child(ground)
	for y in range(rows.size()):
		var row := str(rows[y])
		for x in range(row.length()):
			# Every cell gets a floor tile so get_used_rect() spans the whole
			# grid. Walls are tree sprites (obstacle group) instead of water
			# tiles: same blocked grid, but the forest reads as fog-woods.
			ground.set_cell(Vector2i(x, y), 0, Vector2i(11, 12), 0)
			if row[x] == "#":
				_build_tree(world, "wall-tree-%d-%d" % [x, y], _cell_center(x, y))

	var anchor_root := Node2D.new()
	anchor_root.name = "Anchors"
	world.add_child(anchor_root)
	for a in anchors:
		if not (a is Array and a.size() >= 3):
			continue
		var marker := Marker2D.new()
		marker.name = str(a[0])
		marker.position = _cell_center(int(a[1]), int(a[2]))
		anchor_root.add_child(marker)

	var portal_root := Node2D.new()
	portal_root.name = "Portals"
	world.add_child(portal_root)
	for p in portals:
		if not (p is Array and p.size() >= 3):
			continue
		var marker := Marker2D.new()
		marker.name = str(p[0])
		marker.position = _cell_center(int(p[1]), int(p[2]))
		portal_root.add_child(marker)
		var hint := Sprite2D.new()
		hint.name = "Hint"
		hint.texture = load(PORTAL_HINT)
		hint.modulate = Color(1, 0.85, 0.25, 1)
		hint.position = Vector2(0, -12)
		hint.z_index = 10
		marker.add_child(hint)

	var spawn_root := Node2D.new()
	spawn_root.name = "SpawnPoints"
	world.add_child(spawn_root)
	var npc_scene: PackedScene = load(NPC_SCENE)
	for p in props:
		if not (p is Array and p.size() >= 4):
			continue
		var kind := str(p[0])
		var pos := _cell_center(int(p[2]), int(p[3]))
		if kind == "tree":
			_build_tree(world, str(p[1]), pos)
		elif kind == "sign":
			var sign_node := _build_sign(world, str(p[1]), pos,
					str(p[4]) if p.size() >= 5 else "一块旧木牌。")
			# Stable id for content: a quest can name the generated sign without
			# depending on the seed or on the order interactables are registered.
			sign_node.set_meta("entity_id", map_id + ":sign")
		elif kind == "ore":
			var marker := Marker2D.new()
			marker.name = str(p[1])
			marker.position = pos
			spawn_root.add_child(marker)
		elif kind == "ancient-tree":
			_build_ancient_tree(world, str(p[1]), pos)
		elif kind == "npc":
			var npc: Sprite2D = npc_scene.instantiate() as Sprite2D
			npc.name = "NPC_" + str(p[1])
			npc.npc_id = str(p[1])
			npc.display_name = str(p[4]) if p.size() >= 5 else str(p[1])
			var sheet := str(p[5]) if p.size() >= 6 else ""
			if not sheet.is_empty():
				npc.texture = load("res://" + sheet)
			npc.position = pos
			world.add_child(npc)

	# NPCs travel with the layout (id x y display spritesheet), so building the
	# whole map stays synchronous: no RPC round trip can leave the player walking
	# in before the villagers exist. place_npcs_on_entry moves each to its anchor.

	var player: Node2D = (load(PLAYER_SCENE) as PackedScene).instantiate() as Node2D
	player.name = "Player"
	world.add_child(player)
	return world

func _build_tree(world: Node2D, id: String, pos: Vector2) -> void:
	# Same shape as the authored trees: group "obstacle" feeds both the blocked
	# grid and the entity registry; region_rect/centered are what the rule
	# engine's stump swap checks.
	var tree := Sprite2D.new()
	tree.name = id
	tree.texture = load(NATURE_TEX)
	tree.region_enabled = true
	tree.region_rect = TREE_REGION
	tree.centered = false
	tree.offset = Vector2(-24, -48)
	tree.position = pos
	tree.add_to_group("obstacle")
	world.add_child(tree)

## A landmark with no authored rule: E on it is an undefined event in normal
## play. It joins interactable only (never obstacle), so the entity registry
## keeps its own type instead of treating it as a choppable tree.
func _build_ancient_tree(world: Node2D, id: String, pos: Vector2) -> void:
	var tree := Sprite2D.new()
	tree.name = id
	tree.texture = load(NATURE_TEX)
	tree.region_enabled = true
	tree.region_rect = TREE_REGION
	tree.centered = false
	tree.offset = Vector2(-24, -48)
	tree.scale = Vector2(1.25, 1.25)
	tree.modulate = Color(0.62, 0.78, 0.66, 1)
	tree.position = pos
	tree.add_to_group("interactable")
	tree.set_meta("entity_type", "fixture/ancient-tree")
	tree.set_meta("entity_tags", ["tree", "ancient", "readable"])
	tree.set_meta("entity_props", [["text", "雾林古树：树身上刻着旧渡口的记号。"]])
	world.add_child(tree)

func _build_sign(world: Node2D, id: String, pos: Vector2, text: String) -> Sprite2D:
	var sign := Sprite2D.new()
	sign.name = id
	sign.texture = load(ELEMENT_TEX)
	sign.region_enabled = true
	sign.region_rect = SIGN_REGION
	sign.centered = false
	sign.offset = Vector2(-24, -20)
	sign.position = pos
	sign.add_to_group("interactable")
	sign.set_meta("entity_type", "fixture/sign")
	sign.set_meta("entity_tags", ["wooden", "readable"])
	sign.set_meta("entity_props", [["text", text]])
	world.add_child(sign)
	return sign

func _cell_center(x: int, y: int) -> Vector2:
	return Vector2(x * TILE + TILE / 2.0, y * TILE + TILE / 2.0)

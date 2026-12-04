extends Node
## procedural_map_system.gd — turns a Scheme layout into a live map instance.
##
## Scheme owns the seed, size, semantic names and sign text; this system owns
## every pixel: a TileMapLayer built with the existing world tileset, Marker2D
## anchors / portals / spawn points, and real prop nodes (trees, a readable
## sign, ore, wild creatures). Everything is added to the same groups and metadata the authored
## scenes use, so _setup_world, entity registration and the rule engine need no
## changes at all for a generated map.

const TILE := 16
const WORLD_TILESET := "res://scenes/world_tileset.tres"
const PLAYER_SCENE := "res://scenes/player.tscn"
const NPC_SCENE := "res://scenes/npc.tscn"
const CREATURE_SCENE := "res://scenes/creature.tscn"
const PORTAL_HINT := "res://assets/na/Ui/Arrow.png"
const NATURE_TEX := "res://assets/na/Backgrounds/Tilesets/TilesetNature.png"
const ELEMENT_TEX := "res://assets/na/Backgrounds/Tilesets/TilesetElement.png"
const SIGN_REGION := Rect2(176, 16, 48, 20)

## Look is data-driven from the map row's `theme`, not from the seed. Only
## existing atlas tiles / tree frames are used; a new theme is one data entry
## here plus a `theme = "..."` field on a generated map in data/maps.scm.
## Tree frames are whole 64x48 sprites: the atlas packs trees edge to edge, so
## a narrower window slices a neighbour's canopy into the cell. A floor tile
## must also be registered in scenes/world_tileset.tres — an unregistered atlas
## coord stores the cell but draws nothing.
const THEMES := {
	"forest": {
		"floor_source": 0, "floor_atlas": Vector2i(11, 12),
		"tree_region": Rect2(0, 32, 64, 48), "tree_tint": Color(1, 1, 1, 1),
	},
	# A clearing floor must be a seamless ground tile; the atlas also holds
	# autotile edge pieces (dirt with a bush corner), which tile into a grid of
	# repeated blobs.
	"meadow": {
		"floor_source": 0, "floor_atlas": Vector2i(2, 12),
		"tree_region": Rect2(64, 32, 64, 48), "tree_tint": Color(1, 1, 1, 1),
	},
	"dock": {
		"floor_source": 0, "floor_atlas": Vector2i(12, 15),
		# Single dead bush, not the three-bush clump at (0,80): a border of
		# clumps reads as three stacked wall layers, every other theme stays
		# within two. 32px tall also keeps the wall two tiles high.
		"tree_region": Rect2(64, 0, 32, 32), "tree_tint": Color(0.72, 0.83, 0.94, 1),
	},
	# Far-shore market: plank flooring like the old pier, but green trees in
	# warm light so it reads as a lived-in bazaar, not an abandoned dock.
	"market": {
		"floor_source": 0, "floor_atlas": Vector2i(12, 15),
		"tree_region": Rect2(0, 32, 64, 48), "tree_tint": Color(1, 0.92, 0.78, 1),
	},
}

var main: Node

func setup(main_node: Node) -> void:
	main = main_node

## layout = (rows anchors portals props theme), all plain lists from game:map-layout.
## Returns the new World node (already a child of main) or null on bad data.
func build(map_id: String, layout: Variant) -> Node2D:
	if not (layout is Array and layout.size() >= 4):
		push_error("[procedural] bad layout for " + map_id)
		return null
	var rows: Array = layout[0]
	var anchors: Array = layout[1]
	var portals: Array = layout[2]
	var props: Array = layout[3]
	var theme_name := str(layout[4]) if layout.size() >= 5 else "forest"
	var theme: Dictionary = THEMES.get(theme_name, THEMES["forest"])
	if rows.is_empty():
		push_error("[procedural] empty layout for " + map_id)
		return null
	var width_cells := str(rows[0]).length()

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
			ground.set_cell(Vector2i(x, y), int(theme["floor_source"]),
					theme["floor_atlas"], 0)
			if row[x] == "#":
				_build_tree(world, "wall-tree-%d-%d" % [x, y],
						_cell_center(x, y), theme)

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
		# The arrow marks the walkable trigger tile itself. The old -12px offset
		# put it in the row above the door, so a player aimed at the arrow never
		# stepped onto the portal and the crossing felt slow.
		hint.position = Vector2.ZERO
		# Arrow.png points down; rotate it to the door's exit direction. The
		# authored village doors still use the down arrow, so only generated
		# side doors change.
		var side := str(p[3]) if p.size() >= 4 else "east"
		hint.rotation = PI / 2.0 if side == "west" else -PI / 2.0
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
			_build_tree(world, str(p[1]), pos, theme)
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
			_build_ancient_tree(world, str(p[1]), pos, theme)
		elif kind == "creature":
			# (creature id x y type spritesheet level affix): type/sheet come
			# from the map row, and level/affix are handed to Scheme when the
			# node is registered so the species numbers scale at birth.
			var creature: Sprite2D = (load(CREATURE_SCENE) as PackedScene).instantiate() as Sprite2D
			creature.name = str(p[1])
			creature.set("entity_type", str(p[4]) if p.size() >= 5 else "actor/creature/slime")
			var sheet_c := str(p[5]) if p.size() >= 6 else ""
			if not sheet_c.is_empty():
				creature.texture = load("res://" + sheet_c)
			var lv_v: Variant = p[6] if p.size() >= 7 else 1
			creature.set("creature_level", int(lv_v) if (lv_v is int or lv_v is float) else 1)
			var af_v: Variant = p[7] if p.size() >= 8 else "none"
			creature.set("affix", af_v if af_v is String else "none")
			creature.position = pos
			world.add_child(creature)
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

func _build_tree(world: Node2D, id: String, pos: Vector2, theme: Dictionary) -> void:
	# Same shape as the authored trees: group "obstacle" feeds both the blocked
	# grid and the entity registry; region_rect/centered are what the rule
	# engine's stump swap checks. The frame/tint come from the map's theme.
	var tree := Sprite2D.new()
	tree.name = id
	tree.texture = load(NATURE_TEX)
	tree.region_enabled = true
	tree.region_rect = theme["tree_region"]
	tree.modulate = theme["tree_tint"]
	tree.centered = false
	tree.offset = _tree_pivot(tree.region_rect)
	tree.position = pos
	# Remember the theme so a chopped stump grows back into the same kind of
	# tree, and so acceptance can still tell a canopy from a stump.
	tree.set_meta("tree_region", theme["tree_region"])
	tree.set_meta("tree_tint", theme["tree_tint"])
	tree.add_to_group("obstacle")
	world.add_child(tree)

## A landmark with no authored rule: E on it is an undefined event in normal
## play. It joins interactable only (never obstacle), so the entity registry
## keeps its own type instead of treating it as a choppable tree.
func _build_ancient_tree(world: Node2D, id: String, pos: Vector2, theme: Dictionary) -> void:
	var tree := Sprite2D.new()
	tree.name = id
	tree.texture = load(NATURE_TEX)
	tree.region_enabled = true
	tree.region_rect = theme["tree_region"]
	tree.centered = false
	tree.offset = _tree_pivot(tree.region_rect)
	tree.scale = Vector2(1.25, 1.25)
	var base: Color = theme["tree_tint"]
	tree.modulate = Color(base.r * 0.62, base.g * 0.78, base.b * 0.66, 1)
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

## Pivot that puts a tree's trunk bottom on the cell centre: the frame is
## centred horizontally (so a 64-wide tree is not shifted right like a 48-wide
## one) and lifted by its own height, so a 32px wall frame stands two tiles
## tall while the older 48px frames stay byte-identical.
func _tree_pivot(region: Rect2) -> Vector2:
	return Vector2(-region.size.x / 2.0, -region.size.y)

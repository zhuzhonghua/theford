extends Node
## procedural_map_system.gd — turns a Scheme layout into a live map instance.
##
## Scheme owns the seed, size and semantic names; this system owns every pixel:
## a TileMapLayer built with the existing world tileset, Marker2D anchors/portals
## and a fresh Player. The result is handed to map_system.switch_map, which then
## runs the exact same _setup_world / entity registration path as authored maps.

const TILE := 16
const WORLD_TILESET := "res://scenes/world_tileset.tres"
const PLAYER_SCENE := "res://scenes/player.tscn"
const PORTAL_HINT := "res://assets/na/Ui/Arrow.png"

var main: Node

func setup(main_node: Node) -> void:
	main = main_node

## layout = (rows anchors portals), all plain lists from game:map-layout.
## Returns the new World node (already a child of main) or null on bad data.
func build(map_id: String, layout: Variant) -> Node2D:
	if not (layout is Array and layout.size() == 3):
		push_error("[procedural] bad layout for " + map_id)
		return null
	var rows: Array = layout[0]
	var anchors: Array = layout[1]
	var portals: Array = layout[2]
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
			if row[x] == "#":
				# source 1 / atlas (1,1) is the water tile with blocked=true.
				ground.set_cell(Vector2i(x, y), 1, Vector2i(1, 1), 0)
			else:
				ground.set_cell(Vector2i(x, y), 0, Vector2i(11, 12), 0)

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

	var player: Node2D = (load(PLAYER_SCENE) as PackedScene).instantiate() as Node2D
	player.name = "Player"
	world.add_child(player)
	return world

func _cell_center(x: int, y: int) -> Vector2:
	return Vector2(x * TILE + TILE / 2.0, y * TILE + TILE / 2.0)

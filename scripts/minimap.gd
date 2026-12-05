extends Control
## minimap.gd — top-left canvas mini-map, same idea as the reference project's
## .minimap: terrain/blocked cells + colour dots for entities, click to open the
## full map panel. Geometry is read from the shell; nothing is copied to Scheme.

var main: Node
var _cache: Dictionary = {}

func setup(main_node: Node) -> void:
	main = main_node
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_gui_input)

func refresh() -> void:
	if main == null: return
	_cache = main.minimap_data()
	queue_redraw()

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if main != null and main.input_router != null:
			main.input_router.open_panel("map")

func _draw() -> void:
	if _cache.is_empty():
		return
	var r := get_rect()
	var cells: Array = _cache.get("blocked", [])
	var anchors: Array = _cache.get("anchors", [])
	var npcs: Array = _cache.get("npcs", [])
	var portals: Array = _cache.get("portals", [])
	var player: Variant = _cache.get("player", null)
	var tile := maxf(1.0, float(_cache.get("tile", 16)))
	# Frame the real map, not the drawn dots. Deriving bounds from the dots
	# makes the framing change as NPCs walk around, and the old fixed 40x30
	# preset pinned every smaller map to the top-left corner. The map's own
	# used rect is the stable view; dots outside it (an NPC a step past the
	# edge) only widen it enough to stay on screen.
	var min_x := 0.0
	var min_y := 0.0
	var max_x := maxf(1.0, float(_cache.get("map_w", 0)))
	var max_y := maxf(1.0, float(_cache.get("map_h", 0)))
	for c in cells:
		min_x = mini(min_x, float(c.x)); max_x = maxi(max_x, float(c.x) + 1.0)
		min_y = mini(min_y, float(c.y)); max_y = maxi(max_y, float(c.y) + 1.0)
	for a in anchors:
		var ap: Vector2 = a["pos"]
		min_x = mini(min_x, ap.x / tile); max_x = maxi(max_x, ap.x / tile)
		min_y = mini(min_y, ap.y / tile); max_y = maxi(max_y, ap.y / tile)
	for pt in portals:
		var pp: Vector2 = pt
		min_x = mini(min_x, pp.x / tile); max_x = maxi(max_x, pp.x / tile)
		min_y = mini(min_y, pp.y / tile); max_y = maxi(max_y, pp.y / tile)
	for n in npcs:
		var np: Vector2 = n["pos"]
		min_x = mini(min_x, np.x / tile); max_x = maxi(max_x, np.x / tile)
		min_y = mini(min_y, np.y / tile); max_y = maxi(max_y, np.y / tile)
	if player != null:
		var pl: Vector2 = player
		min_x = mini(min_x, pl.x / tile); max_x = maxi(max_x, pl.x / tile)
		min_y = mini(min_y, pl.y / tile); max_y = maxi(max_y, pl.y / tile)
	# A half-tile margin keeps edge markers off the frame and makes the
	# letterboxed map sit in the middle of the widget on both axes.
	min_x -= 0.5; max_x += 0.5
	min_y -= 0.5; max_y += 0.5
	var span_x := maxf(1.0, max_x - min_x)
	var span_y := maxf(1.0, max_y - min_y)
	var scale := minf(r.size.x / span_x, r.size.y / span_y)
	var ox := (r.size.x - span_x * scale) * 0.5
	var oy := (r.size.y - span_y * scale) * 0.5
	var base := _base_color()
	draw_rect(Rect2(Vector2.ZERO, r.size), base)
	var blocked_color := base.darkened(0.38)
	blocked_color.a = 0.95
	for c in cells:
		var p := Vector2(ox + (float(c.x) - min_x) * scale, oy + (float(c.y) - min_y) * scale)
		draw_rect(Rect2(p, Vector2(scale, scale)), blocked_color)
	for a in anchors:
		var p: Vector2 = a["pos"]
		var s := Vector2(ox + (p.x / tile - min_x) * scale, oy + (p.y / tile - min_y) * scale)
		draw_rect(Rect2(s - Vector2(1.5, 1.5), Vector2(3, 3)), Color(0.77, 0.55, 0.21))
	for p2 in portals:
		var p: Vector2 = p2
		var s := Vector2(ox + (p.x / tile - min_x) * scale, oy + (p.y / tile - min_y) * scale)
		draw_circle(s, 3.0, Color(0.37, 0.94, 1.0))
	for n in npcs:
		var p: Vector2 = n["pos"]
		var s := Vector2(ox + (p.x / tile - min_x) * scale, oy + (p.y / tile - min_y) * scale)
		draw_circle(s, 2.5, Color(0.35, 0.63, 1.0))
	if player != null:
		var p: Vector2 = player
		var s := Vector2(ox + (p.x / tile - min_x) * scale, oy + (p.y / tile - min_y) * scale)
		draw_circle(s, 4.0, Color(0, 0, 0))
		draw_circle(s, 3.0, Color(1, 1, 1))

func _base_color() -> Color:
	# Theme tint for the mini-map background, picked from the current map so an
	# indoor floor isn't rendered as grass. Unknown maps fall back to village grass.
	var id: String = ""
	if main != null:
		id = main.current_map_id()
	match id:
		"smithy":
			return Color(0.52, 0.38, 0.24)   # warm wood floor
		"grove":
			return Color(0.42, 0.55, 0.32)   # deep forest
		"glade":
			return Color(0.68, 0.78, 0.50)   # sunlit meadow
		"oldford":
			return Color(0.62, 0.52, 0.36)   # weathered dock planks
		"farshore":
			return Color(0.66, 0.62, 0.55)   # market cobblestone
		_:
			return Color(0.6, 0.74, 0.48)    # village grass (default)

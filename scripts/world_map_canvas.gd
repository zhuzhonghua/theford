extends Control
## world_map_canvas.gd — read-only overview of every registered map. Scheme
## owns names, connections and door state; this control derives a compact graph
## layout and resolves quest givers through the current NPC schedule snapshot.
## It paints itself like a parchment map: map-paper ground, road edges, pin
## markers and a compass — decoration only, gameplay stays in Scheme/Godot.

signal network_loaded

const MAP_BG := Color(0.93, 0.85, 0.66)       # aged map paper
const MAP_INK := Color(0.318, 0.208, 0.122)
const MAP_FRAME := Color(0.549, 0.298, 0.169)
const MAP_GOLD := Color(0.82, 0.58, 0.22)
const ROAD_EDGE := Color(0.5, 0.34, 0.18)
const ROAD_INNER := Color(0.86, 0.76, 0.56)
const LOCKED := Color(0.5, 0.47, 0.42)

var ui_font: Font
var main: Node
var focus_id := ""

var _nodes: Array = []
var _edges: Array = []
var _positions: Dictionary = {}
var _draw_points: Dictionary = {}
var _markers: Dictionary = {}
var _current := ""
var _loading := false
var _loaded := false
var _generation := 0

func setup(font: Font, main_node: Node) -> void:
	ui_font = font
	main = main_node
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func refresh() -> void:
	if main != null:
		_current = main.current_map_id()
	if not _loaded and not _loading:
		_load_network()
	_update_markers()
	queue_redraw()

func invalidate() -> void:
	# Door facts and map data may have changed while the panel was closed.
	_generation += 1
	_loaded = false

func _load_network() -> void:
	_loading = true
	var generation := _generation
	var view: Variant = await Game.call_async("game:world-map", [])
	_loading = false
	if generation != _generation:
		# A request from before reopen must not overwrite fresh door state.
		refresh()
		return
	if not (view is Array and view.size() >= 3 \
			and view[1] is Array and view[2] is Array):
		return
	_current = str(view[0])
	if main != null:
		_current = main.current_map_id()
	_nodes = view[1].duplicate(true)
	_edges = view[2].duplicate(true)
	_loaded = true
	_layout()
	_update_markers()
	queue_redraw()
	network_loaded.emit()

func _layout() -> void:
	_positions.clear()
	var adjacency: Dictionary = {}
	for row in _nodes:
		if row is Array and not row.is_empty():
			adjacency[str(row[0])] = []
	for edge in _edges:
		if not (edge is Array and edge.size() >= 2):
			continue
		var a := str(edge[0])
		var b := str(edge[1])
		if adjacency.has(a) and adjacency.has(b):
			adjacency[a].append(b)
			adjacency[b].append(a)
	if adjacency.is_empty():
		return
	var depths: Dictionary = {}
	var root := "village" if adjacency.has("village") else str(_nodes[0][0])
	var queue: Array = [root]
	depths[root] = 0
	var cursor := 0
	while cursor < queue.size():
		var id := str(queue[cursor])
		cursor += 1
		for neighbor in adjacency.get(id, []):
			if not depths.has(neighbor):
				depths[neighbor] = int(depths[id]) + 1
				queue.append(neighbor)
	var max_depth := 0
	for depth in depths.values():
		max_depth = maxi(max_depth, int(depth))
	for row in _nodes:
		var id := str(row[0])
		if not depths.has(id):
			max_depth += 1
			depths[id] = max_depth
	var columns: Dictionary = {}
	for row in _nodes:
		var id := str(row[0])
		var depth := int(depths[id])
		if not columns.has(depth):
			columns[depth] = []
		columns[depth].append(id)
	for depth in columns:
		var column: Array = columns[depth]
		for i in column.size():
			_positions[str(column[i])] = Vector2(
					float(depth) * 150.0, (float(i) - float(column.size() - 1) * 0.5) * 110.0)

func _update_markers() -> void:
	_markers.clear()
	var npc_maps: Dictionary = {}
	var people: Variant = Game.snapshot.get("people", [])
	if people is Array:
		for row in people:
			if row is Array and row.size() >= 2:
				var at := str(row[1])
				npc_maps[str(row[0])] = at.get_slice(":", 0)
	var quests: Variant = Game.snapshot.get("quests", [])
	if not (quests is Array):
		return
	for row in quests:
		if not (row is Array and row.size() >= 6):
			continue
		var state := str(row[2])
		if state != "not-offered" and state != "accepted":
			continue
		# A pool of side quests keeps most rows locked behind earlier jobs at
		# the same giver; only the one that NPC can hand out now is an offer.
		var available: bool = row.size() >= 7 and bool(row[6])
		if state == "not-offered" and not available:
			continue
		var giver := str(row[5])
		if not npc_maps.has(giver):
			continue
		var map_id := str(npc_maps[giver])
		if not _markers.has(map_id):
			_markers[map_id] = {"available": 0, "active": 0, "quests": []}
		var key := "available" if state == "not-offered" else "active"
		_markers[map_id][key] = int(_markers[map_id][key]) + 1
		_markers[map_id]["quests"].append({
			"id": str(row[0]), "title": str(row[1]), "state": state, "giver": giver,
		})

func _draw() -> void:
	var view_size := get_rect().size
	_draw_map_frame(view_size)
	if _nodes.is_empty():
		draw_string(ui_font, Vector2(view_size.x * 0.5 - 70, view_size.y * 0.5),
				"正在读取村庄群…", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MAP_INK)
		return
	var span_min := Vector2(INF, INF)
	var span_max := Vector2(-INF, -INF)
	for p in _positions.values():
		span_min.x = minf(span_min.x, p.x)
		span_min.y = minf(span_min.y, p.y)
		span_max.x = maxf(span_max.x, p.x)
		span_max.y = maxf(span_max.y, p.y)
	var span := span_max - span_min
	var factor := minf((view_size.x - 110.0) / maxf(1.0, span.x),
			(view_size.y - 130.0) / maxf(1.0, span.y))
	var origin := Vector2((view_size.x - span.x * factor) * 0.5,
			(view_size.y - span.y * factor) * 0.5 + 22.0)
	_draw_points.clear()
	for id in _positions:
		_draw_points[id] = origin + (_positions[id] - span_min) * factor

	# Roads first so pins sit on top.
	for edge in _edges:
		if not (edge is Array and edge.size() >= 3):
			continue
		var a := str(edge[0])
		var b := str(edge[1])
		if not _draw_points.has(a) or not _draw_points.has(b):
			continue
		_draw_road(_draw_points[a], _draw_points[b], bool(edge[2]))
	for row in _nodes:
		if not (row is Array and row.size() >= 2):
			continue
		var id := str(row[0])
		if not _draw_points.has(id):
			continue
		var p: Vector2 = _draw_points[id]
		_draw_pin(p, id == _current, id == focus_id)
		_draw_label(p + Vector2(0, 24), str(row[1]), id == _current)
		_draw_badges(p, id)
	_draw_compass(view_size)
	_draw_legend(view_size)

func _draw_map_frame(view_size: Vector2) -> void:
	# The wood nine-slice frame around this canvas (the PanelContainer in
	# map_panel) supplies the real game-UI border, so here we just lay down the
	# map paper and a few gold corner ornaments to sell the "map sheet" feel.
	draw_rect(Rect2(Vector2.ZERO, view_size), MAP_BG)
	var m := 12.0
	var corners := [
		Vector2(m, m), Vector2(view_size.x - m, m),
		Vector2(m, view_size.y - m), Vector2(view_size.x - m, view_size.y - m)]
	for c in corners:
		draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), MAP_GOLD, 2.0, true)
		draw_line(c + Vector2(0, -8), c + Vector2(0, 8), MAP_GOLD, 2.0, true)

func _draw_road(a: Vector2, b: Vector2, locked: bool) -> void:
	if locked:
		draw_dashed_line(a, b, LOCKED, 2.5, 7.0)
		_draw_lock((a + b) * 0.5)
		return
	# two-tone dirt road: dark edge then a lighter surface line
	draw_line(a, b, ROAD_EDGE, 6.0, true)
	draw_line(a, b, ROAD_INNER, 2.5, true)

func _draw_lock(p: Vector2) -> void:
	draw_rect(Rect2(p + Vector2(-6, -2), Vector2(12, 9)), LOCKED)
	draw_arc(p + Vector2(0, -2), 4.5, PI, TAU, 14, LOCKED, 2.5, true)

func _draw_pin(p: Vector2, current: bool, focused: bool) -> void:
	# A map tack: triangle spike plus a round head.
	var spike := PackedVector2Array([p + Vector2(0, 16), p + Vector2(-8, 1), p + Vector2(8, 1)])
	var head := Color(0.96, 0.84, 0.62) if current else Color(0.95, 0.91, 0.78)
	var ring := Color(0.78, 0.22, 0.16) if current else MAP_FRAME
	draw_colored_polygon(spike, ring)
	draw_circle(p, 11.5, ring)
	draw_circle(p, 8.5, head)
	draw_circle(p, 3.0, ring)
	if current:
		draw_arc(p, 19.0, 0.0, TAU, 32, Color(0.86, 0.52, 0.16, 0.65), 2.5, true)
	if focused:
		draw_arc(p, 26.0, 0.0, TAU, 32, MAP_GOLD, 2.0, true)

func _draw_label(p: Vector2, text: String, current: bool) -> void:
	# Offset highlight then ink gives the place name a readable edge over paper.
	draw_string(ui_font, p + Vector2(-60, 1), text,
			HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(0.97, 0.93, 0.8))
	draw_string(ui_font, p + Vector2(-60, 0), text,
			HORIZONTAL_ALIGNMENT_CENTER, 120, 14, MAP_GOLD if current else MAP_INK)

func _draw_badges(p: Vector2, map_id: String) -> void:
	var marker: Dictionary = _markers.get(map_id, {})
	var available := int(marker.get("available", 0))
	var active := int(marker.get("active", 0))
	if available > 0:
		var at := p + Vector2(15, -16)
		draw_circle(at, 10.0, Color(0.95, 0.66, 0.16))
		draw_string(ui_font, at + Vector2(-10, 5), "!" if available == 1 else str(available),
				HORIZONTAL_ALIGNMENT_CENTER, 20, 13, Color(0.2, 0.12, 0.04))
	if active > 0:
		var at := p + Vector2(15 if available == 0 else 33, -16)
		draw_circle(at, 10.0, Color(0.3, 0.57, 0.34))
		draw_string(ui_font, at + Vector2(-10, 5), str(active),
				HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color(1, 1, 0.94))

func _draw_compass(view_size: Vector2) -> void:
	var c := Vector2(view_size.x - 36, 54)
	draw_circle(c, 16.0, Color(0.96, 0.9, 0.74))
	draw_arc(c, 16.0, 0.0, TAU, 32, MAP_FRAME, 2.0, true)
	draw_line(c + Vector2(0, -12), c + Vector2(0, 12), MAP_FRAME, 1.5, true)
	draw_line(c + Vector2(-12, 0), c + Vector2(12, 0), MAP_FRAME, 1.5, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -14),
			c + Vector2(-4, -6), c + Vector2(4, -6)]), Color(0.78, 0.22, 0.16))
	draw_string(ui_font, c + Vector2(-5, -19), "N",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MAP_INK)

func _draw_legend(view_size: Vector2) -> void:
	var y := view_size.y - 20
	var x := 16.0
	var swatches: Array = [
		[Color(0.78, 0.22, 0.16), "当前位置"],
		[Color(0.95, 0.66, 0.16), "可接"],
		[Color(0.3, 0.57, 0.34), "进行中"],
		[LOCKED, "未通"]]
	for s in swatches:
		draw_circle(Vector2(x, y), 5.0, s[0])
		draw_string(ui_font, Vector2(x + 9, y + 4), str(s[1]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MAP_INK)
		x += 68.0

func focus(id: String) -> void:
	focus_id = id
	queue_redraw()

func legend_rows() -> Array:
	var rows: Array = []
	for row in _nodes:
		if not (row is Array and row.size() >= 2):
			continue
		var id := str(row[0])
		var marker: Dictionary = _markers.get(id, {})
		rows.append({
			"id": id, "label": str(row[1]), "current": id == _current,
			"available": int(marker.get("available", 0)),
			"active": int(marker.get("active", 0)),
			"quests": marker.get("quests", []),
		})
	return rows

func legend_signature() -> String:
	return str(legend_rows())

func node_count() -> int:
	return _nodes.size()

func is_loaded() -> bool:
	return _loaded

func edge_count() -> int:
	return _edges.size()

func drawn_node_count() -> int:
	return _draw_points.size()

func contains_map(id: String) -> bool:
	return _positions.has(id)

func is_current(id: String) -> bool:
	return _current == id

func edge_status(from_id: String, to_id: String) -> String:
	for edge in _edges:
		if edge is Array and edge.size() >= 3 \
				and ((str(edge[0]) == from_id and str(edge[1]) == to_id) \
				or (str(edge[0]) == to_id and str(edge[1]) == from_id)):
			return "locked" if bool(edge[2]) else "open"
	return ""

func quest_state_at(map_id: String, quest_id: String) -> String:
	var marker: Dictionary = _markers.get(map_id, {})
	for quest in marker.get("quests", []):
		if str(quest.get("id", "")) == quest_id:
			return str(quest.get("state", ""))
	return ""

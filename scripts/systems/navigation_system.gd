extends Node
## navigation_system.gd — A* paths, scripted/player walking, NPC schedules and
## flee behaviour. Owns no world state: grid/anchors/entities stay in main,
## which keeps this system replaceable without touching gameplay modules.
var main: Node
const TILE := 16
const NPC_SPEED := 40.0
const FLEE_RADIUS := 56.0
const FLEE_SPEED := 62.0

func setup(main_node: Node) -> void:
	main = main_node

## A walkable cell centre from which to reach `target`. `avoid` (optional) is a
## position whose own cell must be skipped: walking to an NPC cannot end on the
## NPC, who is a round obstacle for the player.
func approach_point(target: Vector2, radius := 48.0, avoid := Vector2.INF) -> Variant:
	var points := approach_points(target, radius, avoid)
	return points[0] if not points.is_empty() else null

## Every walkable cell centre within `radius` of `target`, nearest offsets first.
## Callers that retry (e.g. an NPC temporarily boxed in) can walk to a different
## candidate instead of failing on the first one.
func approach_points(target: Vector2, radius := 48.0, avoid := Vector2.INF) -> Array:
	var base := Vector2i(floori(target.x / TILE), floori(target.y / TILE))
	var offsets: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(-1, 0),
			Vector2i(1, 0), Vector2i(0, -1)]
	for r in range(2, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				offsets.append(Vector2i(dx, dy))
	var points: Array = []
	for off in offsets:
		var cell: Vector2i = base + off
		if not main._astar.is_in_boundsv(cell) or main._astar.is_point_solid(cell):
			continue
		if _is_portal_cell(cell):
			continue
		var point := _cell_center(cell)
		if avoid.is_finite() and point.distance_to(avoid) <= 12.0:
			continue
		if point.distance_to(target) <= radius:
			points.append(point)
	return points

func _is_portal_cell(cell: Vector2i) -> bool:
	for pid in main._portals.keys():
		var p: Vector2 = main._portals[pid]
		if Vector2i(floori(p.x / TILE), floori(p.y / TILE)) == cell:
			return true
	return false

## Walk the main.player along the grid route villagers use. Acceptance/demo only:
## the caller awaits this, so steps stay visually paced instead of teleporting.
func walk_player_to(goal: Vector2, timeout := 10.0) -> bool:
	if main.player == null:
		return false
	if main.player.position.distance_to(goal) <= 1.5:
		return true
	var path := _path_between(goal, main.player.position, "", true)
	if path.is_empty():
		return false
	for waypoint in path:
		if not await main.player.walk_to(waypoint, timeout):
			return false
	return main.player.position.distance_to(goal) <= 2.0

## Functional-test walker: reach `goal`, but if the exact tile is blocked or
## unreachable, try adjacent walkable cells the way a player steps around an
## obstacle. Prefers the exact goal, so normal steps still land where expected.
func walk_near(goal: Vector2, timeout := 10.0) -> bool:
	if await walk_player_to(goal, timeout):
		return true
	for point in approach_points(goal, 64.0):
		if await walk_player_to(point, timeout):
			return true
	return false

func _cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE * 0.5, cell.y * TILE + TILE * 0.5)

## Cell-centre waypoints from the NPC's cell to the anchor, in world pixels.
## Other villagers' cells are temporarily solid so routes do not start by
## walking straight through someone; they are restored right after the query.
func _path_to_anchor(at: String, from_pos: Vector2, self_id: String = "") -> PackedVector2Array:
	var anchor_name := at.get_slice(":", 1) if at.contains(":") else at
	if not main._anchors.has(anchor_name):
		return PackedVector2Array()
	return _path_between(main._anchors[anchor_name], from_pos, self_id)

## Cell-centre waypoints from `from_pos` to `goal`, in world pixels.
## Other villagers' cells are temporarily solid so routes do not start by
## walking straight through someone; they are restored right after the query.
func _path_between(goal: Vector2, from_pos: Vector2, self_id: String = "",
		avoid_portals := false) -> PackedVector2Array:
	var from_cell := Vector2i(floori(from_pos.x / TILE), floori(from_pos.y / TILE))
	var goal_cell := Vector2i(floori(goal.x / TILE), floori(goal.y / TILE))
	if not main._astar.is_in_boundsv(from_cell) or main._astar.is_point_solid(from_cell):
		return PackedVector2Array()
	if not main._astar.is_in_boundsv(goal_cell) or main._astar.is_point_solid(goal_cell):
		return PackedVector2Array()
	var reserved: Array[Vector2i] = []
	for other in main.get_tree().get_nodes_in_group("npc"):
		if other.npc_id == self_id or not other.visible:
			continue
		var cell := Vector2i(floori(other.position.x / TILE), floori(other.position.y / TILE))
		if cell == from_cell:
			continue
		if main._astar.is_in_boundsv(cell) and not main._astar.is_point_solid(cell):
			main._astar.set_point_solid(cell, true)
			reserved.append(cell)
	if goal_cell in reserved:
		# Someone is already standing there; still allow arriving next to them.
		main._astar.set_point_solid(goal_cell, false)
		reserved.erase(goal_cell)
	# Scripted walking must not fall through a door on the way to something
	# behind it: reserve portal cells so the route steps around them.
	if avoid_portals:
		for pid in main._portals.keys():
			var portal_pos: Vector2 = main._portals[pid]
			var pcell := Vector2i(floori(portal_pos.x / TILE), floori(portal_pos.y / TILE))
			if pcell == from_cell or pcell == goal_cell:
				continue
			if main._astar.is_in_boundsv(pcell) and not main._astar.is_point_solid(pcell):
				main._astar.set_point_solid(pcell, true)
				reserved.append(pcell)
	var cells: Array = main._astar.get_id_path(from_cell, goal_cell)
	for cell in reserved:
		main._astar.set_point_solid(cell, false)
	var path := PackedVector2Array()
	for i in range(1, cells.size()):
		path.append(_cell_center(cells[i]))
	if path.is_empty():
		path.append(goal) # already standing on the anchor
	else:
		path[path.size() - 1] = goal
	return path

## Apply one `game:people` reply: repath only when the anchor changed, so an
## NPC keeps walking when a per-second refresh lands mid-route.
func _apply_people(rows: Array) -> void:
	if main.gm != null:
		rows = main.gm.apply_overrides(rows)
	for row in rows:
		# game:people rows carry a 4th element (熟识度 label); only the first
		# three describe the schedule, so extra columns must not be rejected.
		if not (row is Array and row.size() >= 3) or row[1] == null:
			continue
		var id := str(row[0])
		var at := str(row[1])
		var activity := str(row[2])
		var row_map: String = at.get_slice(":", 0) if at.contains(":") else main.current_map_id()
		if row_map != main.current_map_id():
			# Scheduled on another map: leave its state alone; _move_npcs hides
			# the node from the live snapshot, and re-entry repath it fresh.
			continue
		var npc: Node2D = main.world_sys._npc_by_id(id)
		if npc == null:
			continue
		var state: Dictionary = main._npc_state.get(id, {})
		if str(state.get("anchor", "")) != at:
			state["anchor"] = at
			state["path"] = _path_to_anchor(at, npc.position, id)
			state["step"] = 0
		state["activity"] = activity
		main._npc_state[id] = state

## Walk every villager along its cached path. A villager being talked to holds
## still and resumes afterwards; one whose `sleep` anchor has been reached
## disappears (no interiors yet, so the doorway stands in for the inside).
func _move_npcs(delta: float) -> void:
	for npc in main.get_tree().get_nodes_in_group("npc"):
		# Map membership comes from the live schedule snapshot, not cached state:
		# a villager whose routine moved to another map is dormant here.
		var at: String = main._sched_at(npc.npc_id)
		var row_map: String = at.get_slice(":", 0) if at.contains(":") else main.current_map_id()
		if row_map != main.current_map_id():
			npc.visible = false
			npc.set_walking(false)
			continue
		var state: Dictionary = main._npc_state.get(npc.npc_id, {})
		if state.is_empty():
			continue
		var activity := str(state.get("activity", "idle"))
		var talking: bool = main.dialog_ui.is_open and main.dialog_ui.current_npc_id() == npc.npc_id
		var threat: Node2D = main.world_sys._nearest_creature(npc.position, FLEE_RADIUS)
		var fleeing: bool = threat != null and not talking
		var path: PackedVector2Array
		var step: int
		var travel: float
		if fleeing:
			# A threat overrides the schedule path: run away until the creature
			# is out of sight, then pick the daily route up where it left off.
			if state.get("flee_path") == null or state.get("flee_target") != threat:
				state["flee_path"] = _path_between(
						_flee_point(npc.position, threat.position), npc.position, npc.npc_id)
				state["flee_step"] = 0
				state["flee_target"] = threat
			path = state.get("flee_path", PackedVector2Array())
			step = int(state.get("flee_step", 0))
			travel = FLEE_SPEED * delta
		else:
			if state.has("flee_path"):
				state.erase("flee_path")
				state.erase("flee_step")
				state.erase("flee_target")
			path = state.get("path", PackedVector2Array())
			step = int(state.get("step", 0))
			travel = NPC_SPEED * delta
		if step < path.size() and not talking:
			var target := path[step]
			var d: Vector2 = target - npc.position
			if d.length() <= travel:
				npc.position = target
				step += 1
				if fleeing:
					state["flee_step"] = step
				else:
					state["step"] = step
			else:
				npc.position += d.normalized() * travel
				npc.face_dir(d)
			npc.set_walking(true)
		else:
			npc.set_walking(false)
		var hide := step >= path.size() and activity == "sleep" and not fleeing
		if hide:
			# Only vanish once actually home. A sleep anchor that is unknown or
			# unreachable yields an empty path, and hiding immediately would make
			# villagers pop out of existence wherever they happen to stand.
			var home: Variant = main._anchors.get(str(state.get("anchor", "")).get_slice(":", 1))
			hide = home != null and npc.position.distance_to(home) < 12.0
		npc.visible = not hide

## A walkable point several tiles directly away from a threat. Falls back to
## shorter hops when the ideal cell is a wall, water or a portal.
func _flee_point(from_pos: Vector2, threat_pos: Vector2) -> Vector2:
	var away: Vector2 = from_pos - threat_pos
	if away.length_squared() < 0.001:
		away = Vector2.RIGHT
	away = away.normalized()
	for dist in [64.0, 48.0, 32.0, 16.0]:
		var p: Vector2 = from_pos + away * float(dist)
		var cell := Vector2i(floori(p.x / TILE), floori(p.y / TILE))
		if main._astar.is_in_boundsv(cell) and not main._astar.is_point_solid(cell) \
				and not _is_portal_cell(cell):
			return _cell_center(cell)
	return from_pos

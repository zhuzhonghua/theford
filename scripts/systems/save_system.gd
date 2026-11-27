extends Node
## save_system.gd — F5/F9 save & load, host slot, NPC positions and restart.
## main.gd keeps only thin delegates so panels / GM / start menu have a stable API.
var main: Node
const SAVE_PATH := "user://save1.scm"

func setup(main_node: Node) -> void:
	main = main_node

## ---- save / load -----------------------------------------------------------
## The save file is Scheme source written in the project's `table` DSL. Scheme
## owns every gameplay value; the host contributes only the map and body
## positions, which it passes in when saving and reads back with peek before
## rebuilding the map. A failed read reports a message instead of failing quiet.

func _save_host() -> Array:
	var npcs := []
	for id in main._npc_state.keys():
		var npc: Node2D = main.world_sys._npc_by_id(str(id))
		if npc == null or not is_instance_valid(npc):
			continue
		var st: Dictionary = main._npc_state[id]
		npcs.append([str(id), npc.position.x, npc.position.y, npc.visible,
				str(st.get("anchor", "")), str(st.get("activity", ""))])
	var pos: Vector2 = Vector2.ZERO if not is_instance_valid(main.player) else main.player.position
	return [main.current_map_id(), [pos.x, pos.y], npcs]

func quick_save() -> bool:
	if main._saving or main._loading or not Game.booted:
		return false
	main._saving = true
	var path := ProjectSettings.globalize_path(SAVE_PATH)
	var ok: Variant = await Game.save_state(path, _save_host())
	if ok == null:
		main.runtime._log_line("存档失败：Scheme 写入出错")
		main._saving = false
		return false
	main.runtime._log_line("已存档：" + SAVE_PATH)
	main._saving = false
	return true

func _restore_npc_positions(rows: Variant) -> void:
	if not (rows is Array):
		return
	for row in rows:
		if not (row is Array) or row.size() < 6:
			continue
		var id := str(row[0])
		var npc: Node2D = main.world_sys._npc_by_id(id)
		if npc == null or not is_instance_valid(npc):
			continue
		npc.position = Vector2(float(row[1]), float(row[2]))
		npc.visible = bool(row[3])
		main._npc_state[id] = {
			"anchor": str(row[4]),
			"activity": str(row[5]),
			"path": PackedVector2Array(),
			"step": 0,
		}

func quick_load() -> bool:
	if main._loading or main._saving or not Game.booted:
		return false
	if not FileAccess.file_exists(SAVE_PATH):
		main.runtime._log_line("读档失败：没有存档")
		return false
	var path := ProjectSettings.globalize_path(SAVE_PATH)
	var host: Variant = await Game.peek_save(path)
	if not (host is Array) or (host as Array).size() < 3:
		main.runtime._log_line("读档失败：存档损坏或版本不兼容")
		return false
	main._loading = true
	Modals.close_all()
	# Speed is a debug preference, not main.world state: a load leaves it as the
	# main.player set it (a paused run stays paused after reading a save).
	# Rebuild the map first: registering scene entities clears Scheme's registry,
	# so the saved entity state must land afterwards or a cut tree would spring
	# back. Saved body positions go on top of the freshly instantiated scene.
	var host_rows: Array = host
	var map_id := str(host_rows[0])
	await main.map_sys.switch_map(map_id, "")
	var pp: Variant = host_rows[1]
	if pp is Array and (pp as Array).size() >= 2 and is_instance_valid(main.player):
		main.player.position = Vector2(float(pp[0]), float(pp[1]))
	_restore_npc_positions(host_rows[2])
	var result: Variant = await Game.load_state(path)
	if not (result is Array) or result.is_empty() or not bool(result[0]):
		main.runtime._log_line("读档失败：存档内容不兼容")
		main._loading = false
		return false
	await Game.call_async("game:hp")
	main.runtime._refresh_hud()
	main.runtime._log_line("已读档：第 %d 天 %02d:%02d" % [
		int(Game.snapshot.get("day", 1)), int(Game.snapshot.get("hour", 0)),
		int(Game.snapshot.get("minute", 0))])
	main._loading = false
	return true

func continue_game() -> void:
	Game.send("game:story-start")
	await quick_load()

## Godot-side view of an entity, for acceptance. Scheme's view is read through
## game:debug-entity; this one catches a scene that still paints a stump after
## Scheme already says "tree".
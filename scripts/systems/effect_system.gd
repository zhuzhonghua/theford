extends Node
## effect_system.gd — owns every rule-effect renderer: hit flash, camera shake,
## tree stumps, spawns, vfx, logs, container panels and story scenes.
## main.gd only dispatches through the Effects bus; new effects live here.
var main: Node
const TREE_TEXTURE := "res://assets/na/Backgrounds/Tilesets/TilesetNature.png"
const TREE_REGION := Rect2(0, 32, 48, 48)
const LOG_REGION := Rect2(208, 208, 32, 16)

func setup(main_node: Node) -> void:
	main = main_node
	register_all()

func register_all() -> void:
	Effects.register("hit", _effect_hit)
	Effects.register("transform", _effect_transform)
	Effects.register("spawn", _effect_spawn)
	Effects.register("vfx", _effect_vfx)
	Effects.register("log", _effect_log)
	Effects.register("container", _effect_container)
	Effects.register("despawn", _effect_despawn)
	Effects.register("scene", _effect_scene)
	Effects.register("say", _effect_say)
	Effects.register("mod-request", _effect_mod_request)
	Effects.register("read-request", _effect_read_request)
	Effects.register("craft", _effect_craft)
	Effects.register("board", _effect_board)
	Effects.register("shop", _effect_shop)
	Effects.register("gift", _effect_gift)

## An event with no authored rule asks the mod layer for a patch. Generation is
## async; the bus fires handlers without waiting, so the game keeps running.
func _effect_mod_request(args: Array) -> void:
	if args.size() >= 3:
		await main.runtime._handle_mod_request(args)

## Reading is prose, not a rule patch: open the narrator panel. It shows the
## authored line at once and streams one optional model detail through the
## same token path as NPC chat.
func _effect_read_request(args: Array) -> void:
	if args.size() >= 3:
		main.runtime._handle_read_request(args)

## E on a crafting station: Scheme decided the station, the panel asks craft.scm
## for its recipes. No recipe state lives here either.
func _effect_craft(args: Array) -> void:
	if args.is_empty() or main.craft_ui == null:
		return
	main.craft_ui.open(str(args[0]))

## E on the notice board: the panel pulls the day's rows from commission.scm.
func _effect_board(_args: Array) -> void:
	if main.commission_ui != null:
		main.commission_ui.open()

## The trade choice comes from Scheme's topic menu; the panel reads all prices
## back from Scheme, so no merchant state lives in Godot.
func _effect_shop(args: Array) -> void:
	if args.is_empty() or main.shop_ui == null:
		return
	main.shop_ui.open(str(args[0]))

## The gift choice comes from the same topic menu; the panel reads preferences
## and performs the transfer through Scheme, so Godot keeps no social state.
func _effect_gift(args: Array) -> void:
	if args.is_empty() or main.gift_ui == null:
		return
	# open() is a no-op while the panel is already in the modal stack; rebuild it
	# so a second visit in a later game day repaints the current gifting state.
	if main.gift_ui.is_open:
		main.gift_ui.close()
	main.gift_ui.open(str(args[0]))

## --- effect adapters: (payload args) -> the existing render helpers -----------

## Hits need to be felt, not just read: flash the target and nudge the camera
## when the main.player is hit. Tweens touch only visual properties (modulate /
## camera offset), never gameplay positions owned by main.player/creature scripts.
func _impact_flash(id: String) -> void:
	var ref: Variant = main._entities.get(id, null)
	if ref == null or not is_instance_valid(ref) or not (ref is CanvasItem):
		return
	var node := ref as CanvasItem
	var base := node.modulate
	var tween := main.create_tween()
	tween.set_parallel(false)
	tween.tween_property(node, "modulate", Color(1.0, 0.28, 0.24, 1.0), 0.04)
	tween.tween_property(node, "modulate", base, 0.18)

func _camera_shake() -> void:
	if main.player == null:
		return
	var camera: Variant = main.player.get_node_or_null("Camera2D")
	if camera == null or not (camera is Camera2D):
		return
	var cam := camera as Camera2D
	var base := cam.offset
	var tween := main.create_tween()
	for i in range(3):
		tween.tween_property(cam, "offset", base + Vector2(randf_range(-4, 4), randf_range(-3, 3)), 0.03)
		tween.tween_property(cam, "offset", base, 0.03)
	tween.tween_property(cam, "offset", base, 0.01)

func _effect_hit(args: Array) -> void:
	if args.is_empty():
		return
	var id := str(args[0])
	_vfx_hit(id)
	_impact_flash(id)
	if id == "player":
		_camera_shake()
	# A swing at a tree has its own whoosh; every other blow gets the impact
	# cue. The target's type is still the tree here (transform runs later).
	Audio.play("chop" if main._entity_types.get(id, "") == "fixture/tree" else "hit")
	if args.size() >= 3:
		if id == "player":
			main.runtime._log_line("你受到 %d 点伤害，剩余 %d" % [int(args[1]), int(args[2])])
		else:
			main.runtime._log_line("命中 %s：-%d（剩余 %d）" % [id, int(args[1]), int(args[2])])
	# Player health lives in Scheme; pull it into the snapshot after any blow.
	if id == "player":
		Game.send("game:hp")

func _effect_transform(args: Array) -> void:
	if args.size() >= 2:
		var eid := str(args[0])
		var new_type := str(args[1])
		_transform_entity(eid, new_type)
		if new_type == "fixture/stump":
			main.runtime.note_react_event("tree-felled", "")

func _effect_spawn(args: Array) -> void:
	if args.size() >= 2:
		_spawn_entity(str(args[0]), str(args[1]))

func _effect_vfx(args: Array) -> void:
	if args.size() >= 2:
		_vfx_play(str(args[0]), str(args[1]))

func _effect_log(args: Array) -> void:
	if not args.is_empty():
		main.runtime._log_line(str(args[0]))

func _effect_container(args: Array) -> void:
	if args.size() >= 2:
		_apply_container_effect(str(args[0]), str(args[1]))

## A defeated creature is gone from Scheme already; here we free its sprite and
## drop it from the local registry so F and flee checks stop seeing a corpse.
func _effect_despawn(args: Array) -> void:
	if args.is_empty():
		return
	var eid := str(args[0])
	Audio.play("kill")
	var ref: Variant = main._entities.get(eid, null)
	if is_instance_valid(ref):
		ref.queue_free()
	main._entities.erase(eid)
	main._entity_types.erase(eid)
	if main.last_used_id == eid:
		main.last_used_id = ""

## A story beat hands the shell its lines; the panel owns the pacing. The
## payload is ("scene" title ((speaker text) ...) [beat-id]), plus a single-line
## "say" form from beats with only a `say` field.
func _effect_scene(args: Array) -> void:
	if main.story_ui == null:
		return
	var title := str(args[0]) if args.size() >= 1 else ""
	var lines: Array = []
	if args.size() >= 2 and args[1] is Array:
		for row in args[1]:
			if row is Array and row.size() >= 2:
				lines.append([str(row[0]), str(row[1])])
	if lines.is_empty():
		return
	var beat := str(args[2]) if args.size() >= 3 else ""
	main.runtime._log_line(title if not title.is_empty() else str(lines[0][1]))
	# A beat writes facts before its scene is dispatched; refresh the mirror so
	# state-aware verb hints / quest text catch up immediately.
	Game.send("game:story-status")
	main.story_ui.open(title, lines)
	if not beat.is_empty() and not title.is_empty():
		_request_narration(beat, title, lines)

## The authored lines are the deterministic script; the model may only append
## one closing narration line. It runs on the logic worker while the scene panel
## is up, so it never blocks world input; a late reply (panel already closed) or
## a failed one is simply dropped.
func _request_narration(beat: String, title: String, lines: Array) -> void:
	var plain: Array = []
	for row in lines:
		plain.append(str(row[1]))
	var reply: Variant = await Game.call_async("game:narrate", [beat, title, plain])
	if reply is Array and reply.size() >= 2:
		var text := str(reply[0])
		var source := str(reply[1])
		if not text.is_empty() and main.story_ui != null and main.story_ui.is_open:
			main.story_ui.append_narration(text, source)

func _effect_say(args: Array) -> void:
	if args.is_empty():
		return
	var speaker := str(args[0])
	var text := str(args[1]) if args.size() >= 2 else ""
	_effect_scene(["", [[speaker, text]]])

## `open` effect from the rule engine: show or hide the container panel. The
## container's `open` prop is already set/cleared in Scheme.
func _apply_container_effect(eid: String, state: String) -> void:
	if state == "closed":
		if main.container_ui != null:
			main.container_ui.close()
		_set_chest_open_sprite(eid, false)
		return
	_open_container(eid)

## Ask Scheme for the open container's view, then paint both sides. The reply
## lands in Game.snapshot before this await returns, so the panel can read it.
func _open_container(eid: String) -> void:
	if main.container_ui == null:
		return
	if main.bag_ui != null and main.bag_ui.is_open:
		main.bag_ui.close()
	var view: Variant = await Game.call_async("game:container", [eid])
	if view == null:
		return
	_set_chest_open_sprite(eid, true)
	main.container_ui.open(eid)

## Close the panel from the shell side (Esc / E / the ✕ button) and clear the
## container's open state in Scheme.
func close_container() -> void:
	if main.container_ui == null or not main.container_ui.is_open:
		return
	var eid: String = str(main.container_ui.container_id)
	main.container_ui.close()
	_set_chest_open_sprite(eid, false)
	Game.send("game:close-container", [eid])

## The chest sprite has two frames (closed/open) in its sheet.
func _set_chest_open_sprite(eid: String, open: bool) -> void:
	var ref: Variant = main._entities.get(eid, null)
	if is_instance_valid(ref) and ref is Sprite2D:
		(ref as Sprite2D).frame = 1 if open else 0

## --- effect helpers ----------------------------------------------------------

func _transform_entity(eid: String, new_type: String) -> void:
	var ref: Variant = main._entities.get(eid, null)
	if not is_instance_valid(ref) or not (ref is Node2D):
		return
	var node: Node2D = ref
	var cell: Vector2i = main.world_sys._foot_cell(node.position)
	match new_type:
		"fixture/stump":
			# A squat, dark trunk base instead of the dropped-log art: the log
			# sprite reads as "wood still on the ground", which is confusing
			# next to the two logs that really did get picked up.
			var sprite := node as Sprite2D
			if sprite != null:
				# The log art lives in the nature tileset. A transformed host may
				# carry a different texture (the stele is a 16px rock), so load the
				# tree sheet first: a 32x16 region on a 16x16 sheet renders as a
				# black bar.
				sprite.texture = load(TREE_TEXTURE)
				sprite.region_enabled = true
				sprite.region_rect = LOG_REGION
				sprite.centered = true
				sprite.offset = Vector2(0, -7)
				sprite.scale = Vector2(0.45, 0.9)
				sprite.modulate = Color(0.62, 0.50, 0.40)
				sprite.z_index = 0
			_release_cell(node, cell)
			main._entity_types[eid] = "fixture/stump"
		"fixture/tree":
			# A stump growing back: restore the canopy and the blocking cell.
			var sprite := node as Sprite2D
			if sprite != null:
				# Same reason as the stump above: a 48x48 canopy region only
				# makes sense on the nature sheet, never on a 16px rock.
				sprite.texture = load(TREE_TEXTURE)
				# Generated maps remember their theme's canopy frame/tint on the
				# node, so a regrown tree keeps the look of its own map.
				var region: Rect2 = sprite.get_meta("tree_region", TREE_REGION)
				var tint: Color = sprite.get_meta("tree_tint", Color.WHITE)
				sprite.region_enabled = true
				sprite.region_rect = region
				sprite.centered = false
				# Same pivot rule as procedural_map_system: centre on the frame's
				# own width and lift by its own height, so a short dock wall frame
				# regrows at the same two-tile height instead of floating.
				sprite.offset = Vector2(-region.size.x / 2.0, -region.size.y)
				sprite.scale = Vector2.ONE
				sprite.modulate = tint
			_block_cell(node, cell)
			main._entity_types[eid] = "fixture/tree"
		_:
			main._entity_types[eid] = new_type

func _release_cell(node: Node2D, cell: Vector2i) -> void:
	main.blocked.erase(cell)
	if main._astar != null and main._astar.is_in_boundsv(cell):
		main._astar.set_point_solid(cell, false)
	if node.is_in_group("obstacle"):
		node.remove_from_group("obstacle")

func _block_cell(node: Node2D, cell: Vector2i) -> void:
	main.blocked[cell] = true
	if main._astar != null and main._astar.is_in_boundsv(cell):
		main._astar.set_point_solid(cell, true)
	if not node.is_in_group("obstacle"):
		node.add_to_group("obstacle")

func _spawn_entity(type_str: String, at_id: String) -> void:
	var at_node: Variant = main._entities.get(at_id, null)
	var pos: Vector2 = at_node.position if is_instance_valid(at_node) \
			else (main.player.position if main.player != null else Vector2.ZERO)
	if type_str == "item/material/gel":
		# The same 16x16 house-tileset cell the bag icon uses, dropped nearby.
		var gel := Sprite2D.new()
		gel.name = "Gel"
		gel.texture = load("res://assets/na/Backgrounds/Tilesets/TilesetHouse.png")
		gel.region_enabled = true
		gel.region_rect = Rect2(336, 224, 16, 16)
		gel.centered = false
		gel.offset = Vector2(-8, -8)
		gel.position = pos + Vector2(randf_range(-8.0, 8.0), randf_range(0.0, 6.0))
		gel.add_to_group("gel")
		if main.world != null:
			main.world.add_child(gel)
		else:
			main.add_child(gel)
		return
	if type_str == "item/material/log":
		# A log is the same cut-wood graphic, drawn smaller at the tree base.
		var log := Sprite2D.new()
		log.name = "Log"
		log.texture = load(TREE_TEXTURE)
		log.region_enabled = true
		log.region_rect = LOG_REGION
		log.centered = false
		log.offset = Vector2(-16, -16)
		log.scale = Vector2(0.7, 0.7)
		log.position = pos + Vector2(randf_range(-10.0, 10.0), randf_range(0.0, 8.0))
		log.add_to_group("log")
		if main.world != null:
			main.world.add_child(log)
		else:
			main.add_child(log)
		return
	if type_str == "item/material/stone":
		# Stone reuses the rock art but joins its own group so the magnet maps
		# it to item/material/stone, not to ore.
		var stone := Sprite2D.new()
		stone.name = "Stone"
		stone.texture = load("res://assets/na/Items/Resource/Rock.png")
		stone.position = pos + Vector2(randf_range(-8.0, 8.0), randf_range(0.0, 6.0))
		stone.add_to_group("stone")
		if main.world != null:
			main.world.add_child(stone)
		else:
			main.add_child(stone)
		return
	var scene := _spawn_scene_for_type(type_str)
	if scene == null:
		main.runtime._log_line("[TODO] spawn: no scene for " + type_str)
		return
	var new_node: Node2D = scene.instantiate()
	new_node.position = pos
	if main.world != null:
		main.world.add_child(new_node)
	else:
		main.add_child(new_node)

func _spawn_scene_for_type(type_str: String) -> PackedScene:
	match type_str:
		"item/material/ore":
			return load("res://scenes/ore.tscn")
		"item/material/herb":
			return load("res://scenes/herb.tscn")
		_:
			return null

func _vfx_hit(eid: String) -> void:
	var ref: Variant = main._entities.get(eid, null)
	if not is_instance_valid(ref) or not (ref is Node2D):
		return
	var node: Node2D = ref
	# Tiny horizontal shake as impact cue — good enough for Phase 5.
	var orig: Vector2 = node.position
	var tween := main.create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "position:x", orig.x + 4.0, 0.05) \
			.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(node, "position:x", orig.x - 4.0, 0.05) \
			.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(node, "position:x", orig.x, 0.05)

func _vfx_play(eid: String, fx_name: String) -> void:
	# Phase 5: visual effects are placeholders. Print so the log trace shows
	# them; a particle pass lands later.
	print("[vfx] %s on %s" % [fx_name, eid])

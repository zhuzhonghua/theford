extends Node
## runtime_system.gd — per-frame orchestration, HUD coordination, death/restart,
## footsteps, story-place tracking, magnet pickup and effect polling.
## main.gd stays a framework: assembly + thin forwards only.
var main: Node
const TILE := 16
const TICK_SECONDS := 0.1
const PEOPLE_SECONDS := 1.0
const PICKUP_TYPES := {"ore": "item/material/ore", "log": "item/material/log",
	"herb": "item/material/herb", "gel": "item/material/gel",
	"stone": "item/material/stone"}
const PICKUP_REACH := 32.0
const PICKUP_RETRY_MS := 1000
const GM_PAUSE := 0.8
## A notable event near a villager earns one short comment. Godot decides who
## is near and what happened (it owns positions and scenes); Scheme writes the
## line with the same LLM + learned cache as chat. Narration only.
const REACT_RADIUS := 112.0
const REACT_COOLDOWN_MS := 12000
const REACT_BUBBLE_MS := 6000
var _mod_busy := false
var _react_suppressed := false
var _react_busy := false
var _react_last_ms := -1000000
var _react_seen := {}
var _react_bubble := {}
var _last_react_weather := ""
var _last_react_quests := {}
## 今日村中事: one village event per game day, announced once.
var _last_life_day := -1
var _life_announced := -1
var _life_busy := false
var _life_suppressed := false


func setup(main_node: Node) -> void:
	main = main_node

func _target_feedback(target_id: String, moved: bool) -> String:
	if moved:
		match target_id:
			"winch": return "缆绳接好了！去告诉老王，渡船可以下了。"
			"axun": return "阿笋终于说出实情。"
			"river-mud": return "泥印记下了，再去看看断缆。"
			"rope-end": return "断口是刀割的，线索齐了。"
			_: return "任务进展：" + target_id
	match target_id:
		"winch": return "绞盘还缺一截缆绳。先找阿笋问清旧缆绳的事（按 J 看任务）。"
		"axun": return "阿笋把绳头往怀里藏，再跟他搭句话试试。"
		_: return ""

func update_verb_hint() -> void:
	var hint := ""
	if main.player != null and Game.booted:
		hint = Modals.verb_hint()
		if hint == "":
			var tool_in_hand := str(Game.snapshot.get("held", "")) != ""
			var creature := _nearest_creature(main.player.position, 40.0)
			if creature != null:
				# Species name comes from the same type row as the body numbers;
				# no hardcoded "史莱姆" for every wild thing in the world.
				var species := str(creature.get("display_name"))
				if species == "":
					species = "生物"
				hint = "F 攻击" + species if tool_in_hand else "F 需要装备武器（I 装备）"
			else:
				var tree: Array = _nearest_of_types(main.player.position, 48.0, ["fixture/tree"])
				if tree[0] != null:
					hint = "F 砍树" if tool_in_hand else "F 需要装备斧头（I 装备）"
				else:
					# Same target as the real E press, so the hint never lies.
					var pick: Dictionary = main.world_sys._e_target()
					match pick.get("kind", ""):
						"entity":
							var inter := str(pick.get("id", ""))
							var itype := str(main._entity_types.get(inter, ""))
							if itype == "fixture/sign":
								hint = "E 阅读木牌"
							elif itype == "fixture/container/chest":
								hint = "E 打开箱子"
							elif itype == "fixture/board":
								hint = "E 看委托"
							elif inter == "winch":
								hint = "E 查看渡船" if _fact_true("ford.ferry-open") else "E 接缆绳"
							elif inter == "axun":
								hint = "E 问阿笋"
							elif itype == "fixture/mortar":
								hint = "E 调药"
							else:
								hint = "E 查看线索"
						"npc":
							var npc: Node2D = pick.get("node") as Node2D
							if npc != null:
								var display := str(npc.get("display_name"))
								hint = "E 与%s交谈" % display if display != "" else "E 交谈"
	if hint != main._verb_hint:
		main._verb_hint = hint
		main.runtime._refresh_hud()
		if main.hud_bar != null:
			main.hud_bar.set_hint(hint)

## F key — use whatever tool the main.player carries on the nearest tree. Scheme
## decides whether the bag holds an axe; without one no rule matches and the
## effect list comes back empty (the "no axe, no effect" check is structural).
func _fire_use_action() -> void:
	if main.player == null:
		return
	# A creature in melee range takes priority over a tree: in a fight F means
	# "swing at the thing that is biting you". Otherwise the verb is unchanged.
	var target_id := ""
	var creature := _nearest_creature(main.player.position, 48.0)
	if creature != null:
		target_id = _creature_entity_id(creature)
	if target_id == "":
		var hit: Array = _nearest_of_types(main.player.position, 48.0, ["fixture/tree"])
		target_id = str(hit[0]) if hit[0] != null else ""
	if target_id == "":
		return
	main.last_used_id = target_id
	var effects: Variant = await Game.call_async("game:use", ["player", target_id])
	_apply_effects(effects)
	# A blow may have killed the creature (spawning loot); refresh the bag view.
	Game.send("game:bag")

## E helper: fire impulse/handle on a sign or chest. The rule decides whether
## that means reading or opening.
func _interact_entity(target_id: String) -> void:
	main.last_used_id = target_id
	var effects: Variant = await Game.call_async("game:handle", ["player", target_id])
	_apply_effects(effects)

## Bind each effect kind to the system that renders it. Adding an effect no
## longer means editing a match in this file — the owning system registers its
## handler, and the bus routes payloads to it.
## Execute a list of effect tuples returned by the rule engine. Scheme has
## already updated its state; the registered handlers only render.
func _apply_effects(effects: Variant) -> void:
	Effects.dispatch(effects, after_effects)

## A rule-free interaction reaches here via the "mod-request" effect. The
## proposal runs on the logic worker, so the main thread keeps rendering; once
## validated the event is replayed and its effects are dispatched normally.
## A compact, deterministic snapshot of the world around the host. Godot owns
## positions and geometry, so it builds this; Scheme only turns it into prompt
## text. Kept small (6 nearest entities) so it fits the model's context.
func mod_scenario(host_id: String) -> Array:
	var out: Array = []
	out.append("map=%s" % str(main._current_map_id))
	var s := Game.snapshot
	out.append("clock=%d/%02d:%02d" % [
			int(s.get("day", 1)), int(s.get("hour", 8)), int(s.get("minute", 0))])
	out.append("weather=%s" % str(s.get("weather", "sun")))
	var near: Array = []
	if main.player != null:
		for eid in main._entities.keys():
			if str(eid) == host_id or str(eid) == "player":
				continue
			var node: Variant = main._entities[eid]
			if not is_instance_valid(node) or not (node is Node2D):
				continue
			var d: float = main.player.position.distance_to((node as Node2D).position)
			if d <= 80.0:
				near.append("%s@%d" % [str(main._entity_types.get(eid, "?")), int(d / 16.0)])
				if near.size() >= 6:
					break
	if near.is_empty():
		near.append("none")
	out.append("nearby=" + ", ".join(PackedStringArray(near)))
	return out

func _handle_read_request(args: Array) -> void:
	if args.size() < 3 or main.dialog_ui == null:
		return
	if main.dialog_ui.is_open:
		return
	main.dialog_ui.open_lore(str(args[0]), str(args[1]), str(args[2]))

func _handle_mod_request(args: Array) -> void:
	if _mod_busy or args.size() < 3:
		return
	_mod_busy = true
	var typ := str(args[0])
	var host := str(args[1])
	var kind := str(args[2])
	_log_line("LLM 提议中：给 %s 的 %s 补一条规则…" % [typ, kind])
	var scenario: Array = mod_scenario(host)
	var reply: Variant = await Game.call_async("game:mod-propose", [typ, host, kind, scenario])
	if reply is Array and reply.size() >= 4:
		var tries: int = int(reply[4]) if reply.size() >= 5 else 1
		var retry_note := "" if tries <= 1 else "（重试 %d 次）" % [tries - 1]
		if bool(reply[0]):
			_log_line("规则已学会：%s%s（LLM 提议，Scheme 决断）" % [str(reply[3]), retry_note])
			if main.hud_bar != null:
				main.hud_bar.show_learned(str(reply[3]) + retry_note, true)
		else:
			var errs := ""
			if reply[1] is Array:
				errs = ", ".join(PackedStringArray(reply[1]))
			_log_line("提案被拒%s：%s" % [retry_note, errs])
			if main.hud_bar != null:
				main.hud_bar.show_learned("校验未通过" + retry_note, false)
	var fresh: Variant = await Game.call_async("game:mod-rules", [])
	if main.hud_bar != null and not bool(reply[0] if reply is Array and reply.size() >= 4 else false) \
			and fresh is Array and fresh.is_empty():
		main.hud_bar.clear_learned()
	var replay: Variant = await Game.call_async("game:mod-replay", [kind, host])
	if replay is Array:
		Effects.dispatch(replay)
	_mod_busy = false

## Kept as a stable callback for the container panel's ✕ button; the logic
## lives in the effect system with the rest of the effect handlers.
func _close_container() -> void:
	if main.effects != null:
		main.effects.close_container()

## World/entity logic lives in WorldSystem; these are stable shell hooks.
func _pick_key(node: Node2D) -> String:
	return main.world_sys._pick_key(node)

func _spawn_pickups() -> void:
	main.world_sys._spawn_pickups()
func _setup_world() -> void:
	main.world_sys._setup_world()
func _build_blocked() -> void:
	main.world_sys._build_blocked()
func _setup_anchors() -> void:
	main.world_sys._setup_anchors()
func _setup_portals() -> void:
	main.world_sys._setup_portals()
func _setup_astar() -> void:
	main.world_sys._setup_astar()
func _check_anchors() -> void:
	main.world_sys._check_anchors()
func _npc_by_id(id: String) -> Node2D:
	return main.world_sys._npc_by_id(id)

func _register_scene_entities() -> void:
	main.world_sys._register_scene_entities()
func _nearest_of_types(pos: Vector2, max_dist: float, types: Array) -> Array:
	return main.world_sys._nearest_of_types(pos, max_dist, types)

func _fact_true(key: String) -> bool:
	return main.world_sys._fact_true(key)

func _facing_vector() -> Vector2:
	return main.world_sys._facing_vector()

func _e_target() -> Dictionary:
	return main.world_sys._e_target()

func _nearest_interactable(pos: Vector2, max_dist: float) -> String:
	return main.world_sys._nearest_interactable(pos, max_dist)

func _nearest_creature(pos: Vector2, radius: float) -> Node2D:
	return main.world_sys._nearest_creature(pos, radius)

func _creature_entity_id(node: Node2D) -> String:
	return main.world_sys._creature_entity_id(node)

func is_walkable(world_pos: Vector2) -> bool:
	return main.world_sys.is_walkable(world_pos)

func _foot_cell(pos: Vector2) -> Vector2i:
	return main.world_sys._foot_cell(pos)

## Thin shell hooks: map logic lives in MapSystem.
func _switch_map(map_id: String, at: String) -> void:
	await main.map_sys.switch_map(map_id, at)

func hot_reload() -> void:
	await main.map_sys.hot_reload()

func map_transitioning() -> bool:
	return main.map_sys.transitioning()

func _enter_portal(portal_id: String) -> void:
	await main.map_sys.enter_portal(portal_id)

func _setup_camera() -> void:
	main.map_sys.setup_camera()

func _place_npcs_on_entry() -> void:
	main.map_sys.place_npcs_on_entry()

func entity_scene_type(eid: String) -> String:
	return main.map_sys.entity_scene_type(eid)

func entity_visual_is_tree(eid: String) -> bool:
	return main.map_sys.entity_visual_is_tree(eid)

func verb_hint() -> String:
	return main.input_router.verb_hint()

func panel_named(name: String) -> Variant:
	return main.input_router.panel_named(name)

func open_panel(which: String) -> void:
	main.input_router.open_panel(which)

## Stable hooks for panels / GM / acceptance; logic lives in the systems.
func quick_save() -> bool:
	return await main.saver.quick_save()

func quick_load() -> bool:
	return await main.saver.quick_load()

func _continue_game() -> void:
	await main.saver.continue_game()

## Stable hooks for the acceptance runner / GM module; logic lives in main.nav.
func walk_player_to(goal: Vector2, timeout := 10.0) -> bool:
	return await main.nav.walk_player_to(goal, timeout)

func approach_point(target: Vector2, radius := 48.0) -> Variant:
	return main.nav.approach_point(target, radius)

## Shared post-effect refresh: held-tool hints and bag rows live in Scheme.
func after_effects() -> void:
	Game.send("game:bag")

func _log_line(text: String) -> void:
	if text == "":
		return
	# Messages live in the log panel now; the HUD no longer flashes them for
	# five seconds and discards them.
	main._log_history.append(text)
	while main._log_history.size() > 20:
		main._log_history.pop_front()
	if main.hud_bar != null:
		main.hud_bar.push_message(text)
	Game.snapshot_changed.emit()

## Current "map:anchor" for an NPC straight from the people snapshot, or "".
func _refresh_hud() -> void:
	# The old UI/HUD/HUDLabel scene node was removed: status now lives in
	# scripts/main.hud_bar.gd, which listens to Game.snapshot_changed directly.
	main.weather.refresh()
	main.runtime._check_game_over()
	main.runtime._check_quest_jingle()

## A completion counter comes back with the quest log; play the success cue
## only when it actually grows (reload resets it, which must not play a jingle).
func _check_quest_jingle() -> void:
	var n := int(Game.snapshot.get("quest_completions", 0))
	if n > main._last_quest_completions:
		main.audio_sys.play_sfx("success")
	main._last_quest_completions = n

## The bridge announces real level-ups (a load is resynced silently). The
## message names the two things a level changes: the body and the swing, and
## the HUD card is the moment itself (the log line is the permanent record).
func _on_level_up(level: int, max_hp: int) -> void:
	var power := int(Game.snapshot.get("attack_power", 0))
	if main.hud_bar != null:
		main.hud_bar.show_level_up(level, max_hp, power)
	_log_line("升到 %d 级：生命上限 %d，挥击 +%d" % [level, max_hp, power])
	main.audio_sys.play_sfx("levelup")

## The xp half of the same loop: a quest turn-in shows "+30 经验" where the
## numbers live, so the gain is seen before the level-up card follows it.
func _on_xp_gained(delta: int, _total: int) -> void:
	if main.hud_bar != null:
		main.hud_bar.show_xp_gain(delta)

## Scheme owns the death decision (game:hp carries a down flag). The shell just
## shows the screen once and freezes the main.world via the modal stack.
func _check_game_over() -> void:
	if main.game_over_ui == null:
		return
	if bool(Game.snapshot.get("game_over", false)):
		if not main.game_over_ui.is_open and not main._restarting:
			main.game_over_ui.open()
			main.audio_sys.play_sfx("gameover")
	elif main.game_over_ui.is_open and not main._restarting:
		main.game_over_ui.close()

## Death restarts from the authored start, not from wherever the body fell:
## clear all state on the worker, rebuild the village and stand at the river.
func _restart_game() -> void:
	if main._restarting:
		return
	main._restarting = true
	main._picked_scene_items.clear()
	main.runtime.reset_react()
	Game.send("game:story-start")
	Modals.close_all()
	if main.gm != null:
		main.gm.reset_speed()
	await Game.reload_data()
	await main.map_sys.switch_map("village", "village:riverbank")
	# The reload clears the entity registry before the new map re-registers the
	# main.player, so an in-flight hp reply can still say "down". Read it again now
	# that the main.player entity is back at full health before releasing the guard.
	await Game.call_async("game:hp")
	# Restart is a clean take: stop the old stream and let the map re-arm BGM.
	var bgm: AudioStreamPlayer = get_node_or_null("BGM")
	if bgm != null:
		bgm.stop()
	main._current_music = ""
	await main.audio_sys.play_music_for_map(main._current_map_id)
	main.runtime._refresh_hud()
	main._restarting = false

## Footsteps follow distance actually walked, not a timer: standing still or a
## modal panel is silent, scripted walks use the same signal, and a teleport
## (portal / map switch) is ignored instead of firing a burst of steps.
func track_footsteps() -> void:
	if main.player == null:
		return
	var moved: float = main.player.position.distance_to(main._last_player_pos)
	main._last_player_pos = main.player.position
	if not Game.booted or Modals.is_modal_open():
		main._step_distance = 0.0
		return
	if moved > 32.0:
		# A portal / map switch moved the node: don't credit that as walking.
		main._step_distance = 0.0
		return
	if moved < 0.05:
		# A render frame with no physics step between it and the last one still
		# keeps the accumulated distance, otherwise headless replay (where
		# process frames outnumber physics frames) never reaches a footfall.
		return
	main._step_distance += moved
	if main._step_distance >= 18.0:
		main._step_distance = 0.0
		Audio.play("footstep")

## The story engine uses named places, never pixels: report the nearest anchor
## only when it changes. Same Marker2D names NPC schedules use.
func track_story_place() -> void:
	if main.player == null or not Game.booted or main._anchors.is_empty():
		return
	var best := ""
	var best_d := 28.0
	for name in main._anchors.keys():
		var d: float = main.player.position.distance_to(main._anchors[name] as Vector2)
		if d < best_d:
			best_d = d
			best = str(name)
	if best != main._last_story_place:
		main._last_story_place = best
		Game.send("game:story-place", [best])

func tick(delta: float) -> void:
	main.recorder.capture_frame(get_viewport())
	var rate: float = main.gm.speed() if main.gm != null else 1.0
	if Game.booted and Game.vm_error == "" and rate > 0.0:
		main._tick_accumulator += delta
		var tick_step := TICK_SECONDS / rate
		while main._tick_accumulator >= tick_step:
			main._tick_accumulator -= tick_step
			Game.send("game:tick")
			# The quest log + xp share the tick cadence, so pickups, deliveries
			# and rewards appear in the J panel and HUD within 0.1s.
			Game.send("game:quests")
		main._people_accumulator += delta
		while main._people_accumulator >= PEOPLE_SECONDS:
			main._people_accumulator -= PEOPLE_SECONDS
			Game.send("game:people")
	# Timed rule main.effects (a stump growing back) are pulled once per real second,
	# even while the clock is paused: a GM time jump queues them immediately.
	if Game.booted and Game.vm_error == "":
		main._effects_accumulator += delta
		while main._effects_accumulator >= PEOPLE_SECONDS:
			main._effects_accumulator -= PEOPLE_SECONDS
			main.runtime._poll_effects()
	main.nav._apply_people(Game.snapshot.get("people", []))
	main.nav._move_npcs(delta)
	_poll_react_events()
	_tick_react_bubble()
	track_footsteps()
	track_story_place()
	# The talk panel is authored at layer 10, below this code-built HUD. Hide
	# the HUD while talking so the status cards never sit on top of the dialog.
	if main.hud_bar != null:
		main.hud_bar.visible = not main.dialog_ui.is_open
	update_verb_hint()
	if main.player != null and not main._portal_traveling and not main.player.scripted:
		var player_cell := Vector2i(floori(main.player.position.x / TILE), floori(main.player.position.y / TILE))
		var portal_id := ""
		for pid in main._portals.keys():
			var portal_cell := Vector2i(floori(main._portals[pid].x / TILE), floori(main._portals[pid].y / TILE))
			if player_cell == portal_cell:
				portal_id = str(pid)
				break
		if main._portal_wait_release:
			# A refused or just-used door leaves the player on its cell. Clearing
			# on key-up alone would immediately re-enter it and flash the cover
			# forever; wait until they actually walk off the tile.
			if portal_id == "" and not movement_held():
				main._portal_wait_release = false
		elif portal_id != "":
			main._portal_traveling = true
			main.map_sys.enter_portal(portal_id)
	# Magnet pickup: a dropped thing within reach flies into the bag while a
	# slot takes it. Two tiles, the reach the reference's magnet has.
	if main.player != null:
		for group in PICKUP_TYPES.keys():
			for node in main.get_tree().get_nodes_in_group(group):
				if not is_instance_valid(node):
					continue
				if main.player.position.distance_to(node.position) < PICKUP_REACH:
					main.runtime._try_pick(node, PICKUP_TYPES[group])

## Hand one dropped thing to Scheme; free the node only when the bag took it.
## A full bag leaves the thing lying on the ground and retries a moment later,
## so standing on it does not flood the logic thread with take requests.
func _try_pick(node: Node2D, type_id: String) -> void:
	if node.has_meta("pick_in_flight"):
		return
	if Time.get_ticks_msec() < int(node.get_meta("pick_ready_at", 0)):
		return
	node.set_meta("pick_in_flight", true)
	var ok: Variant = await Game.call_async("game:take", [type_id])
	if not is_instance_valid(node):
		return
	if bool(ok):
		main._picked_scene_items[_pick_key(node)] = true
		Audio.play("pickup")
		# A herb now has a real sprite, so make the moment it vanishes readable
		# too: the HUD hint says what was picked up instead of silently +1.
		if node.is_in_group("herb"):
			main.runtime._log_line("采到一株草药（已放进背包）")
		# queue_free waits for the end of the frame, so the in-flight mark stays
		# on: the pickup loop must not take the same node twice.
		node.queue_free()
		Game.send("game:bag")
		return
	node.remove_meta("pick_in_flight")
	node.set_meta("pick_ready_at", Time.get_ticks_msec() + PICKUP_RETRY_MS)

## Pull main.effects queued by Scheme's tick hook (a stump growing back). Runs at
## the same cadence as the people refresh, not every frame.
func _poll_effects() -> void:
	if main._effects_polling or not Game.booted:
		return
	main._effects_polling = true
	var effects: Variant = await Game.call_async("game:drain-effects")
	main._effects_polling = false
	_apply_effects(effects)

## ---- 今日村中事 (today's village event) --------------------------------------
## Called when the game day changes. Scheme owns the cast (day + world seed ->
## a villager and a place from data/life-events.scm) and the wording (the local
## model, cached per day); this only asks once and shows the line. Pure
## narration: nothing here touches quests, items, schedules or hp. `force` lets
## an acceptance replay drive the same path while ambient events are muted.
func request_life_event(force := false) -> void:
	if _life_busy or not Game.booted:
		return
	if _life_suppressed and not force:
		return
	_life_busy = true
	var reply: Variant = await Game.call_async("game:life", [])
	_life_busy = false
	if not (reply is Array) or reply.size() < 2:
		return
	var text := str(reply[0])
	if text == "":
		return
	# One announcement per game day: a second ask replays the cache.
	var today := int(Game.snapshot.get("day", 1))
	if today == _life_announced:
		return
	_life_announced = today
	# Pin it for the log panel: the rolling history would drop it after 20
	# messages, and this is the one line worth re-reading later.
	if main != null:
		main._life_pinned = text
	_log_line("今日村中事：" + text)

## ---- NPC reactions ----------------------------------------------------------
## Events come from the systems that own them (a felled tree, a finished quest,
## a door, the weather). Polling the two state-driven ones here keeps the hook
## points small: the shell compares the snapshot it already has, Scheme never
## learns about pixels. One reaction at a time, one line per event per NPC, and
## a global cooldown keep generation from queueing up behind gameplay.

func _poll_react_events() -> void:
	if not Game.booted:
		return
	# A new game day is one piece of village news. Compared from the snapshot
	# the shell already has; Scheme picks the cast and writes the line.
	var today := int(Game.snapshot.get("day", 1))
	if _last_life_day < 0:
		_last_life_day = today
	elif today != _last_life_day:
		_last_life_day = today
		request_life_event()
	var weather := str(Game.snapshot.get("weather", "sun"))
	if _last_react_weather == "":
		_last_react_weather = weather
	elif weather != _last_react_weather:
		_last_react_weather = weather
		note_react_event("weather", weather)
	var states := {}
	for row in Game.snapshot.get("quests", []):
		if row is Array and row.size() >= 3:
			states[str(row[0])] = str(row[2])
	if _last_react_quests.is_empty():
		_last_react_quests = states
		return
	for qid in states.keys():
		var was := str(_last_react_quests.get(qid, ""))
		# Only the completion moment: accepted/reload resets would chatter.
		if str(states[qid]) == "completed" and was != "completed":
			note_react_event("quest", str(qid))
	_last_react_quests = states

## Called by the systems that observe an event. Silent when a panel is open,
## during a map fade, while an acceptance replay runs, or when the cooldown or
## the per-NPC dedupe says this villager already said what they had to say.
func note_react_event(event: String, detail: String = "") -> void:
	if _react_suppressed or _react_busy or not Game.booted:
		return
	if Modals.is_modal_open() or map_transitioning():
		return
	if Time.get_ticks_msec() - _react_last_ms < REACT_COOLDOWN_MS:
		return
	var npc := _nearest_visible_npc(REACT_RADIUS)
	if npc == null:
		return
	var npc_id := str(npc.get("npc_id"))
	var key := event + ":" + npc_id
	if _react_seen.has(key):
		return
	_react_seen[key] = true
	_request_reaction(event, npc, detail)

## Explicit trigger for the GM console and acceptance: bypasses cooldown and
## dedupe so a replay can exercise the same request/bubble path on demand.
func force_react(event: String, npc_id: String = "", detail: String = "") -> bool:
	var npc: Node2D = null
	if npc_id != "":
		npc = main.world_sys._npc_by_id(npc_id)
	if npc == null:
		npc = _nearest_visible_npc(99999.0)
	if npc == null:
		return false
	return await _request_reaction(event, npc, detail)

func _nearest_visible_npc(radius: float) -> Node2D:
	if main.player == null:
		return null
	var best: Node2D = null
	var best_d := radius
	for node in main.get_tree().get_nodes_in_group("npc"):
		if not (node is Node2D) or not node.visible:
			continue
		var d: float = main.player.position.distance_to((node as Node2D).position)
		if d <= best_d:
			best_d = d
			best = node
	return best

func _request_reaction(event: String, npc: Node2D, detail: String) -> bool:
	if _react_busy:
		return false
	_react_busy = true
	_react_last_ms = Time.get_ticks_msec()
	var npc_id := str(npc.get("npc_id"))
	var reply: Variant = await Game.call_async("game:react", [event, npc_id, detail])
	_react_busy = false
	if not is_instance_valid(npc):
		return false
	if reply is Array and reply.size() >= 2:
		var text := str(reply[0])
		var source := str(reply[1])
		if text != "":
			_show_react_bubble(npc, event, text, source)
			return true
	return false

## A parchment chip above the villager's head. It is a child of the NPC, so it
## follows them and hides with them; only the last one exists at a time. The
## background is the game's own choice-box nine-patch (same parchment/orange
## border as the dialogue UI), it hugs its text, and a small tail points at the
## speaker so it reads as speech rather than a floating window.
func _show_react_bubble(npc: Node2D, event: String, text: String, source: String) -> void:
	_clear_react_bubble()
	var bubble := PanelContainer.new()
	bubble.name = "ReactBubble"
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.z_index = 20
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/na/Ui/Dialog/ChoiceBox.png")
	style.texture_margin_left = 6
	style.texture_margin_top = 5
	style.texture_margin_right = 6
	style.texture_margin_bottom = 5
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	bubble.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 104
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(0.32, 0.2, 0.12))
	bubble.add_child(label)
	npc.add_child(bubble)
	var panel_size: Vector2 = bubble.get_combined_minimum_size()
	bubble.size = panel_size
	# Sit right above the name tag (-22..-10), centred on the villager.
	bubble.position = Vector2(-panel_size.x / 2.0, -26.0 - panel_size.y)
	# Outlined tail: a frame-coloured triangle with a parchment one inside.
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(-5, 0), Vector2(5, 0), Vector2(0, 6)])
	tail.color = Color(0.549, 0.298, 0.169)
	tail.position = Vector2(panel_size.x / 2.0, panel_size.y - 1.0)
	bubble.add_child(tail)
	var tail_inner := Polygon2D.new()
	tail_inner.polygon = PackedVector2Array([Vector2(-3, 0), Vector2(3, 0), Vector2(0, 4)])
	tail_inner.color = Color(0.973, 0.875, 0.671)
	tail_inner.position = Vector2(panel_size.x / 2.0, panel_size.y)
	bubble.add_child(tail_inner)
	# Pop in from the tail: something appeared, not a label toggled on.
	bubble.pivot_offset = Vector2(panel_size.x / 2.0, panel_size.y)
	bubble.scale = Vector2(0.86, 0.86)
	bubble.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(bubble, "modulate:a", 1.0, 0.12)
	tween.tween_property(bubble, "scale", Vector2.ONE, 0.18) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_react_bubble = {
		"npc": str(npc.get("npc_id")), "event": event, "text": text,
		"source": source, "node": bubble,
		"panel_h": panel_size.y, "text_h": label.get_minimum_size().y,
		"expires": Time.get_ticks_msec() + REACT_BUBBLE_MS,
	}

func _tick_react_bubble() -> void:
	if _react_bubble.is_empty():
		return
	var node: Variant = _react_bubble.get("node")
	if not is_instance_valid(node):
		_react_bubble = {}
		return
	if int(_react_bubble.get("expires", 0)) > Time.get_ticks_msec():
		return
	if bool(_react_bubble.get("fading", false)):
		return
	# Fade out instead of vanishing on a frame boundary. The callback only
	# clears the bubble it started fading; a newer one may have replaced it.
	_react_bubble["fading"] = true
	var tween := create_tween()
	tween.tween_property(node, "modulate:a", 0.0, 0.25)
	tween.tween_callback(_clear_react_bubble_if.bind(node))

func _clear_react_bubble_if(node: Node) -> void:
	if _react_bubble.get("node") == node:
		_clear_react_bubble()

func _clear_react_bubble() -> void:
	var node: Variant = _react_bubble.get("node")
	if is_instance_valid(node):
		(node as Node).queue_free()
	_react_bubble = {}

## Acceptance view of the live bubble (text/source/event/npc + layout metrics).
func react_bubble() -> Dictionary:
	if _react_bubble.is_empty():
		return {}
	return {
		"npc": str(_react_bubble.get("npc", "")),
		"event": str(_react_bubble.get("event", "")),
		"text": str(_react_bubble.get("text", "")),
		"source": str(_react_bubble.get("source", "")),
		"panel_h": float(_react_bubble.get("panel_h", 0.0)),
		"text_h": float(_react_bubble.get("text_h", 0.0)),
	}

## Acceptance replays turn ambient reactions off (generation would queue in
## front of every scripted RPC); the replay's own `react` step calls force_react.
func react_suppress(on: bool) -> void:
	_react_suppressed = on
	# The daily event runs on the same ambient timer, so a replay mutes it too
	# and drives it explicitly through the `life` step instead.
	_life_suppressed = on

## A restart/hot reload is a fresh take: forget what each villager already said.
func reset_react() -> void:
	_clear_react_bubble()
	_react_seen.clear()
	_last_react_weather = ""
	_last_react_quests = {}
	_last_life_day = -1
	_life_announced = -1
	if main != null:
		main._life_pinned = ""
	_life_busy = false
	_react_busy = false
	_react_last_ms = -1000000

func movement_held() -> bool:
	return Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right") \
		or Input.is_action_pressed("move_up") or Input.is_action_pressed("move_down")

## Called by main.player.gd: main.blocked tile grid + NPCs as round obstacles.
func close() -> void:
	if main.recorder != null:
		main.recorder.close()
	# Release the grid explicitly: it is the one RefCounted the scene owns.
	main._astar = null

extends RefCounted
const MOVE_ACTIONS := ["move_up", "move_down", "move_left", "move_right"]
const STEP_PAUSE := 0.45
const ACTION_PAUSE := 0.9
const GM_PAUSE := 0.8
const WALK_PAUSE := 0.4
## Acceptance op handlers (action). Generated from the former single match;
## ctx is the runner, giving access to main / _current / _pause / helpers.
const OPS := {
	"pace": "op_pace",
	"note": "op_note",
	"clear-log": "op_clear_log",
	"sync-people": "op_sync_people",
	"gm": "op_gm",
	"move": "op_move",
	"wait": "op_wait",
	"goto-map": "op_goto_map",
	"place": "op_place",
	"walk": "op_walk",
	"walk-interact": "op_walk_interact",
	"walk-use": "op_walk_use",
	"use": "op_use",
	"interact": "op_interact",
	"inspect-target": "op_inspect_target",
	"drain": "op_drain",
	"walk-to-creature": "op_walk_to_creature",
	"walk-to-npc": "op_walk_to_npc",
	"step-away": "op_step_away",
	"walk-attack": "op_walk_attack",
	"hunt-gel": "op_hunt_gel",
	"attack": "op_attack",
	"click-bag-until-full": "op_click_bag_until_full",
	"set-map-title": "op_set_map_title",
	"mod-eval": "op_mod_eval",
	"react": "op_react",
	"life": "op_life",
	"relation": "op_relation",
}

func handle(op: String, step: Array, ctx: Object) -> Variant:
	var method: String = OPS.get(op, "")
	if method == "":
		return "__NO_OP__"
	return await call(method, step, ctx)

func op_pace(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "pace 缺少倍率"
	ctx._pace = maxf(0.2, float(step[1]))
	ctx._current.text = "回放节奏 ×%.2f" % ctx._pace
	return ""

func op_note(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "note 缺少说明"
	var text := str(step[1])
	# Read time scales with the text; the script's own value is a floor.
	var hold := clampf(0.9 + float(text.length()) * 0.12, 1.4, 4.5)
	if step.size() >= 3:
		hold = maxf(hold, float(step[2]))
	ctx._current.text = text
	await ctx._pause(hold)
	return ""

## Clear the message-stack history so log-count assertions are independent of
## earlier `load <script>` replays in the same window.
func op_clear_log(_step: Array, ctx: Object) -> String:
	ctx.main._log_history.clear()
	ctx._current.text = "清空消息历史"
	return ""

func op_gm(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "ctx.gm 缺少指令"
	var command := str(step[1])
	ctx._current.text = "GM > " + command
	var out: String = await ctx.gm.execute(command)
	if out != "":
		ctx._current.text += "\n" + out
	# 让用户看到 GM 指令生效的结果，再往下走。
	await ctx._pause(GM_PAUSE)
	return ""

func op_move(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "move 需要 action 与目标地图"
	var action := str(step[1])
	var target := str(step[2])
	if not MOVE_ACTIONS.has(action):
		return "move 仅支持方向动作：" + action
	ctx._current.text = "持续输入 %s → %s" % [action, target]
	Input.action_press(action)
	var elapsed := 0.0
	while ctx.main.current_map_id() != target or ctx.main.map_sys.transitioning():
		if not ctx._active:
			Input.action_release(action)
			return "已中止"
		await ctx.get_tree().process_frame
		elapsed += ctx.get_process_delta_time()
		if elapsed > 6.0:
			Input.action_release(action)
			return "移动超时，未到地图 " + target
	Input.action_release(action)
	# Let the normal portal pass observe the release and rearm.
	await ctx._pause(0.2)
	return ""

func op_wait(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "wait 缺少秒数"
	var seconds := float(step[1])
	ctx._current.text = "观察画面（%.1f 秒）" % seconds
	if ctx.fast_headless:
		# Keep a short real interval: story beats and timed effects run
		# on game ticks, which still advance at normal wall-clock speed.
		await ctx.get_tree().create_timer(minf(seconds, 1.2)).timeout
	else:
		await ctx._pause(seconds)
	return ""

## Pull a fresh `game:people` reply and place current-map villagers on their
## schedule anchors before an assertion. A GM `load` runs in a live world, so
## the snapshot left by an earlier session (or by a map transition whose reply
## arrived late) can still hold an old anchor even after the clock was reset.
func op_sync_people(_step: Array, ctx: Object) -> String:
	ctx._current.text = "同步 NPC 日程快照"
	await Game.call_async("game:people", [])
	ctx.main.map_sys.place_npcs_on_entry()
	await ctx.get_tree().process_frame
	return ""

func op_goto_map(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "goto-map 需要地图与锚点"
	var map_id := str(step[1])
	var at := str(step[2])
	if map_id == ctx.main.current_map_id():
		# Same map: walk, do not teleport. Cross-map stays a door cut.
		var gm_bare := at.get_slice(":", 1) if at.contains(":") else at
		var gm_point: Variant = ctx.main._anchors.get(gm_bare)
		if gm_point == null:
			return "当前地图没有锚点：" + at
		ctx._current.text = "走向 %s:%s" % [map_id, at]
		if not await ctx.main.nav.walk_near(gm_point, 12.0):
			return "走不到 %s:%s" % [map_id, at]
		await ctx._pause(WALK_PAUSE)
	else:
		ctx._current.text = "切换地图 → %s:%s" % [map_id, at]
		await ctx.main.map_sys.switch_map(map_id, at)
		await ctx._pause(0.5)
	return ""

func op_place(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "place 需要地图与锚点"
	var pmap := str(step[1])
	var pat := str(step[2])
	var pb := pat.get_slice(":", 1) if pat.contains(":") else pat
	if pmap != ctx.main.current_map_id():
		ctx._current.text = "把玩家放到 %s:%s" % [pmap, pat]
		await ctx.main.map_sys.switch_map(pmap, pat)
	else:
		var pp: Variant = ctx.main._anchors.get(pb)
		if pp == null:
			return "当前地图没有锚点：" + pat
		ctx._current.text = "把玩家放到 %s:%s" % [pmap, pat]
		ctx.main.player.stop_scripted()
		ctx.main.player.position = pp
	await ctx._pause(0.5)
	return ""

func op_walk(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "walk 缺少锚点"
	var anchor := str(step[1])
	var walk_bare := anchor.get_slice(":", 1) if anchor.contains(":") else anchor
	var walk_point: Variant = ctx.main._anchors.get(walk_bare)
	if walk_point == null:
		walk_point = ctx.main._portals.get(walk_bare)
	if walk_point == null:
		return "当前地图没有锚点或 portal：" + anchor
	ctx._current.text = "走向 " + anchor
	if not await ctx.main.nav.walk_near(walk_point, 12.0):
		return "走不到 " + anchor
	await ctx._pause(WALK_PAUSE)
	return ""

func op_walk_interact(step: Array, ctx: Object) -> String:
	ctx._current.text = "寻找附近的可互动物体"
	var wi_target: String = ctx.main.world_sys._nearest_interactable(ctx.main.player.position, 480.0)
	if wi_target == "":
		return "附近没有可互动物体"
	if not await ctx._approach(wi_target):
		return "走不到可互动物体：" + wi_target
	ctx._current.text = "E：与 %s 互动" % wi_target
	await ctx.main.runtime._interact_entity(wi_target)
	await ctx._pause(ACTION_PAUSE)
	return ""

func op_walk_use(step: Array, ctx: Object) -> String:
	ctx._current.text = "寻找附近能砍的树"
	var wu_tree: Array = ctx.main.world_sys._nearest_of_types(ctx.main.player.position, 480.0, ["fixture/tree"])
	if wu_tree[0] == null:
		return "附近没有树"
	if not await ctx._approach(str(wu_tree[0])):
		return "走不到树：" + str(wu_tree[0])
	ctx._current.text = "F：用手持工具砍树"
	await ctx.main.runtime._fire_use_action()
	await ctx._pause(ACTION_PAUSE)
	return ""

func op_use(step: Array, ctx: Object) -> String:
	ctx._current.text = "F：使用手持工具"
	var use_tree: Array = ctx.main.world_sys._nearest_of_types(ctx.main.player.position, 480.0, ["fixture/tree"])
	if use_tree[0] == null:
		return "附近没有树"
	if ctx.main.player.position.distance_to(use_tree[1].position) > 48.0:
		if not await ctx._approach(str(use_tree[0])):
			return "走不到树：" + str(use_tree[0])
	await ctx.main.runtime._fire_use_action()
	await ctx._pause(ACTION_PAUSE)
	return ""

func op_interact(step: Array, ctx: Object) -> String:
	ctx._current.text = "E：与最近的可互动物体互动"
	var in_target: String = ctx.main.world_sys._nearest_interactable(ctx.main.player.position, 480.0)
	if in_target == "":
		return "附近没有可互动物体"
	var in_node: Node2D = ctx.main.entity_node(in_target)
	if in_node != null and ctx.main.player.position.distance_to(in_node.position) > 48.0:
		if not await ctx._approach(in_target):
			return "走不到可互动物体：" + in_target
	await ctx.main.runtime._interact_entity(in_target)
	await ctx._pause(ACTION_PAUSE)
	return ""

## Walk up to the closest fixture and use E on it, then ping the quest with
## the authored target id. Generated maps put their sign/tree on a blocked
## cell, so `walk <anchor>` cannot stand on it; this uses the same approach
## helper as a player walking to the object's side instead.
func op_inspect_target(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "inspect-target 需要任务目标 id"
	var target := str(step[1])
	var eid: String = target
	if not ctx.main._entities.has(eid):
		# Generated ancient trees have no authored entity id: resolve by type.
		var want_type := "fixture/ancient-tree" if target.find("ancient-tree") >= 0 else ""
		for candidate in ctx.main._entities.keys():
			if want_type != "" and str(ctx.main._entity_types.get(candidate, "")) == want_type:
				eid = str(candidate)
				break
	if not ctx.main._entities.has(eid):
		eid = ctx.main.world_sys._nearest_interactable(ctx.main.player.position, 480.0)
	if eid == "":
		return "附近没有可查看的目标"
	if not await ctx._approach(eid):
		# A creature or a fence can block the direct route; try whichever other
		# fixture is within reach before giving up.
		var fallback: String = ctx.main.world_sys._nearest_interactable(ctx.main.player.position, 480.0)
		if fallback == "" or fallback == eid or not await ctx._approach(fallback):
			return "走不到目标：" + eid
		eid = fallback
	ctx._current.text = "E：查看 " + target
	await ctx.main.runtime._interact_entity(eid)
	await Game.call_async("game:quest-target", [target])
	await ctx._pause(ACTION_PAUSE)
	return ""

func op_drain(step: Array, ctx: Object) -> String:
	ctx._current.text = "取回规则引擎排队的延时效果"
	var drained: Variant = await Game.call_async("game:drain-effects", [])
	ctx.main.runtime._apply_effects(drained)
	await ctx._pause(0.3)
	return ""

func op_walk_to_creature(step: Array, ctx: Object) -> String:
	# Approach the nearest creature without swinging — used to let it bite.
	# An optional type argument picks the species, so scripts can hunt a
	# specific one instead of whichever happens to spawn closest.
	var approach_type := str(step[1]) if step.size() >= 2 else ""
	var approach_foe: Node2D = ctx.main.world_sys._nearest_creature(
			ctx.main.player.position, 480.0, approach_type)
	if approach_foe == null:
		return "附近没有%s" % ("史莱姆" if approach_type == "" else approach_type)
	var approach_id: String = ctx.main.world_sys._creature_entity_id(approach_foe)
	if approach_id == "":
		return "生物没有注册到实体表"
	ctx._current.text = "走向生物"
	if not await ctx._approach(approach_id):
		return "走不到史莱姆：" + approach_id
	await ctx._pause(WALK_PAUSE)
	return ""

## Walk to a villager's side like a player would (no teleport), so a replay
## actually shows the NPC that is about to speak. The approach cell must not be
## the NPC's own cell: villagers are round obstacles to the player.
func op_walk_to_npc(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "walk-to-npc 需要 NPC id"
	var npc_id := str(step[1])
	var npc: Node2D = ctx.main.npc_node(npc_id)
	if npc == null or not npc.visible:
		return "NPC 不存在或不可见：" + npc_id
	if ctx.main.player.position.distance_to(npc.position) <= 40.0:
		ctx._current.text = "已在 %s 旁边" % npc_id
		return ""
	# 一个落脚格可能刚好被别的村民/箱子临时占住，首选点未必走得通。
	# 按玩家的做法换周围其他格子重试，而不是一次失败就中断整条回放。
	var points: Array = ctx.main.nav.approach_points(npc.position, 64.0, npc.position)
	if points.is_empty():
		return "NPC 周围没有可站的格子：" + npc_id
	for i in range(points.size()):
		var point: Vector2 = points[i]
		ctx._current.text = "走向 %s 旁边（候选落脚点 %d/%d）" % [npc_id, i + 1, points.size()]
		if await ctx.main.nav.walk_player_to(point, 15.0):
			await ctx._pause(WALK_PAUSE)
			return ""
	return "走不到 NPC 旁：" + npc_id

## After a scripted talk the player can stand on the far side of a villager:
## the NPC cell is temporarily solid to the pathfinder, so a later `walk` to a
## nearby target can be unreachable. Walk a step back along the same vector a
## real player would use to get around them. Still ordinary grid walking.
func op_step_away(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "step-away 需要 NPC id"
	var npc_id := str(step[1])
	var npc: Node2D = ctx.main.npc_node(npc_id)
	if npc == null or not npc.visible:
		return "NPC 不存在或不可见：" + npc_id
	var away: Vector2 = ctx.main.player.position - npc.position
	if away.length() < 1.0:
		away = Vector2.RIGHT
	var goal: Vector2 = npc.position + away.normalized() * 96.0
	var point: Variant = ctx.main.nav.approach_point(goal, 40.0, npc.position)
	ctx._current.text = "从 %s 身边退开一步" % npc_id
	var moved := false
	if point != null:
		moved = await ctx.main.nav.walk_player_to(point, 8.0)
	if not moved:
		# A helper, never a hard failure: a short step in a open direction is
		# what a player does when the far side of a villager is blocked.
		Input.action_press("move_down")
		await ctx.get_tree().create_timer(0.35).timeout
		Input.action_release("move_down")
	await ctx._pause(WALK_PAUSE)
	return ""

func op_walk_attack(step: Array, ctx: Object) -> String:
	# Find the nearest slime, walk to it like a player would, then swing.
	var foe: Node2D = ctx.main.world_sys._nearest_creature(ctx.main.player.position, 480.0)
	if foe == null:
		return "附近没有史莱姆"
	var foe_id: String = ctx.main.world_sys._creature_entity_id(foe)
	if foe_id == "":
		return "史莱姆没有注册到实体表：" + str(foe.name)
	ctx._current.text = "走向史莱姆并攻击"
	if not await ctx._approach(foe_id):
		return "走不到史莱姆：" + foe_id
	await ctx.main.runtime._fire_use_action()
	await ctx._pause(ACTION_PAUSE)
	return ""

## Hunt until the bag has enough gel. Level growth changes swing power, so a
## fixed "three hits per slime" script breaks later in a run: this walks up to
## the nearest creature and swings like a player, re-checking the loot each time.
func op_hunt_gel(step: Array, ctx: Object) -> String:
	var want := int(step[1]) if step.size() >= 2 else 1
	for _attempt in range(14):
		var bag_view: Variant = await Game.call_async("game:bag", [])
		var have := 0
		if bag_view is Array and bag_view.size() >= 1 and bag_view[0] is Array:
			for row in bag_view[0]:
				if row is Array and row.size() >= 2 \
						and str(row[0]) == "item/material/gel":
					have = int(row[1])
		if have >= want:
			ctx._current.text = "凝胶攒够 %d 份" % have
			return ""
		var foe: Node2D = ctx.main.world_sys._nearest_creature(ctx.main.player.position, 480.0)
		if foe == null:
			return "附近没有史莱姆"
		var eid: String = ctx.main.world_sys._creature_entity_id(foe)
		if eid == "":
			return "生物没有注册到实体表"
		if not await ctx._approach(eid):
			return "走不到生物：" + eid
		# `_approach` stops at the edge of arm's reach; F's own check is a
		# strict 48 px, so close the last few pixels the way a player would.
		if ctx.main.player.position.distance_to(foe.position) > 32.0:
			var dir: Vector2 = ctx.main.player.position - foe.position
			if dir.length() < 1.0:
				dir = Vector2.RIGHT
			var near: Vector2 = foe.position + dir.normalized() * 24.0
			await ctx.main.nav.walk_player_to(near, 8.0)
		ctx._current.text = "F：挥斧打史莱姆（距离 %.1f）" % [
				ctx.main.player.position.distance_to(foe.position)]
		await ctx.main.runtime._fire_use_action()
		await ctx._pause(0.6)
	return "打怪超时，凝胶不足 %d 份" % want

func op_attack(step: Array, ctx: Object) -> String:
	# Swing at a slime already in reach (walk-attack handles approach).
	var near_foe: Node2D = ctx.main.world_sys._nearest_creature(ctx.main.player.position, 48.0)
	if near_foe == null:
		return "手边没有史莱姆"
	ctx._current.text = "F：攻击史莱姆"
	await ctx.main.runtime._fire_use_action()
	await ctx._pause(ACTION_PAUSE)
	return ""

## Click a bag cell until the player is full. A player eats several mouthfuls
## when one is not enough, so the replay does the same instead of assuming one
## heal always caps out. Stops as soon as game:hp reports hp == max.
func op_click_bag_until_full(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "click-bag-until-full 需要类型"
	if ctx.main.bag_ui == null or not ctx.main.bag_ui.is_open:
		return "背包面板没有打开"
	var type_id := str(step[1])
	ctx._current.text = "点 %s 直到回满" % type_id
	for _attempt in range(8):
		var hp_view: Variant = await Game.call_async("game:hp", [])
		if not (hp_view is Array and hp_view.size() >= 2):
			return "game:hp 没有返回"
		if int(hp_view[0]) >= int(hp_view[1]):
			return ""
		await ctx.main.bag_ui.click_slot(type_id)
		await ctx._pause(0.35)
	return "点了 8 次仍未回满"

## Seed a generated map's place name before walking there. The Scheme cache
## entry is a high-tier stub, so the replay never depends on model wording.
func op_set_map_title(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "set-map-title 需要地图 id 与地名"
	var reply: Variant = await Game.call_async("game:debug-set-map-title",
			[str(step[1]), str(step[2])])
	if not (reply is Array and reply.size() >= 2):
		return "game:debug-set-map-title 没有返回"
	ctx._current.text = "注入地名：%s → %s" % [str(step[1]), str(step[2])]
	return ""

## Trigger one NPC reaction through the real request/bubble path. Explicit
## debug trigger: it bypasses the ambient cooldown and per-NPC dedupe so a
## replay can test the stub, the model and the cache back to back.
func op_react(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "react 缺事件"
	var event := str(step[1])
	var npc := str(step[2]) if step.size() >= 3 else ""
	var detail := str(step[3]) if step.size() >= 4 else ""
	ctx._current.text = "触发 NPC 反应：" + event
	var ok: bool = await ctx.main.runtime.force_react(event, npc, detail)
	await ctx._pause(0.3)
	return "" if ok else "没有 NPC 作出反应（气泡为空）"

## Ask for today's village event through the real path (same request and message
## stack as the ambient day-change trigger). Forced, because a replay mutes
## ambient events; the assertions read the message stack afterwards.
func op_life(_step: Array, ctx: Object) -> String:
	ctx._current.text = "今日村中事：请村里说一件小事"
	await ctx.main.runtime.request_life_event(true)
	await ctx._pause(0.4)
	return ""

## (relation <npc> <n>) — put a villager at an exact 交道 counter. A replay can
## then stand one step below a tier and cross it with one real conversation,
## instead of chatting four times just to reach the edge.
func op_relation(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "relation 需要 npc 与次数"
	var label: Variant = await Game.call_async("game:debug-set-relation",
			[str(step[1]), int(step[2])])
	if not (label is String):
		return "relation 没有返回档位"
	Game.send("game:people")
	await ctx._pause(0.2)
	return ""

## Dev-only capability probe: N constrained generations on the current model,
## printing parse/validation counts so 0.6B and 1.7B can be compared.
func op_mod_eval(step: Array, ctx: Object) -> String:
	var n := int(step[1]) if step.size() >= 2 else 5
	var result: Variant = await Game.call_async("game:mod-eval", [n])
	if not (result is Array and result.size() >= 3):
		return "mod-eval 没有返回结果"
	print("[mod-eval] n=%d parsed=%d valid=%d samples=%s" % [
			n, int(result[1]), int(result[0]), str(result[2])])
	return ""

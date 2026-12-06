extends RefCounted
const MOVE_ACTIONS := ["move_up", "move_down", "move_left", "move_right"]
const STEP_PAUSE := 0.45
const ACTION_PAUSE := 0.9
const GM_PAUSE := 0.8
const WALK_PAUSE := 0.4
## Acceptance op handlers (assert). Generated from the former single match;
## ctx is the runner, giving access to main / _current / _pause / helpers.
const OPS := {
	"assert-quest": "op_assert_quest",
	"assert-quest-count": "op_assert_quest_count",
	"assert-quest-available": "op_assert_quest_available",
	"assert-hud-quest": "op_assert_hud_quest",
	"assert-quest-progress": "op_assert_quest_progress",
	"assert-xp": "op_assert_xp",
	"assert-level": "op_assert_level",
	"assert-quest-panel": "op_assert_quest_panel",
	"assert-quest-panel-state": "op_assert_quest_panel_state",
	"assert-quest-panel-text": "op_assert_quest_panel_text",
	"assert-map": "op_assert_map",
	"assert-map-name": "op_assert_map_name",
	"assert-map-layout": "op_assert_map_layout",
	"assert-map-theme": "op_assert_map_theme",
	"assert-map-title": "op_assert_map_title",
	"assert-map-title-prompt": "op_assert_map_title_prompt",
	"assert-map-title-live": "op_assert_map_title_live",
	"assert-portal-hint": "op_assert_portal_hint",
	"assert-near": "op_assert_near",
	"assert-npc": "op_assert_npc",
	"assert-npc-plan": "op_assert_npc_plan",
	"assert-faceset": "op_assert_faceset",
	"assert-last-entity-type": "op_assert_last_entity_type",
	"assert-last-entity-hp": "op_assert_last_entity_hp",
	"assert-scene-entity": "op_assert_scene_entity",
	"assert-near-entity": "op_assert_near_entity",
	"assert-bag": "op_assert_bag",
	"assert-bag-at-most": "op_assert_bag_at_most",
	"assert-held": "op_assert_held",
	"assert-bag-slots": "op_assert_bag_slots",
	"assert-panel": "op_assert_panel",
	"assert-craft-panel": "op_assert_craft_panel",
	"assert-recipe": "op_assert_recipe",
	"assert-craft-needs": "op_assert_craft_needs",
	"assert-craft-rows": "op_assert_craft_rows",
	"assert-craft-icons": "op_assert_craft_icons",
	"assert-craft-button-stable": "op_assert_craft_button_stable",
	"assert-board": "op_assert_board",
	"assert-commission": "op_assert_commission",
	"assert-commission-rows": "op_assert_commission_rows",
	"assert-dialog": "op_assert_dialog",
	"assert-read-panel": "op_assert_read_panel",
	"assert-dialog-text": "op_assert_dialog_text",
	"assert-dialog-fit": "op_assert_dialog_fit",
	"assert-tidy": "op_assert_tidy",
	"assert-react": "op_assert_react",
	"assert-react-prompt": "op_assert_react_prompt",
	"assert-panel-item": "op_assert_panel_item",
	"assert-panel-slots": "op_assert_panel_slots",
	"assert-panel-icons": "op_assert_panel_icons",
	"assert-container": "op_assert_container",
	"assert-container-item": "op_assert_container_item",
	"assert-container-slots": "op_assert_container_slots",
	"assert-container-icons": "op_assert_container_icons",
	"assert-hp": "op_assert_hp",
	"assert-hp-max": "op_assert_hp_max",
	"assert-hp-at-most": "op_assert_hp_at_most",
	"assert-game-over": "op_assert_game_over",
	"assert-creature-count": "op_assert_creature_count",
	"assert-creature-body": "op_assert_creature_body",
	"assert-creature-body-data": "op_assert_creature_body_data",
	"assert-creature-stats-data": "op_assert_creature_stats_data",
	"assert-creature-tier": "op_assert_creature_tier",
	"assert-verb-hint": "op_assert_verb_hint",
	"assert-npc-from-creature": "op_assert_npc_from_creature",
	"assert-group-count": "op_assert_group_count",
	"assert-log": "op_assert_log",
	"assert-log-count": "op_assert_log_count",
	"assert-relation": "op_assert_relation",
	"assert-relation-count": "op_assert_relation_count",
	"assert-dialog-name": "op_assert_dialog_name",
	"assert-story-fact": "op_assert_story_fact",
	"assert-hud-message": "op_assert_hud_message",
	"assert-levelup": "op_assert_levelup",
	"assert-ui-panel": "op_assert_ui_panel",
	"assert-close-even": "op_assert_close_even",
	"assert-gm-catalog": "op_assert_gm_catalog",
	"assert-coins": "op_assert_coins",
	"assert-shop": "op_assert_shop",
	"assert-shop-price": "op_assert_shop_price",
	"assert-shop-status": "op_assert_shop_status",
	"assert-shop-topic": "op_assert_shop_topic",
	"assert-economy-audit": "op_assert_economy_audit",
	"assert-gift": "op_assert_gift",
	"assert-gift-row": "op_assert_gift_row",
	"assert-gift-status": "op_assert_gift_status",
	"assert-gift-button": "op_assert_gift_button",
	"assert-gift-topic": "op_assert_gift_topic",
	"assert-log-panel-text": "op_assert_log_panel_text",
	"assert-map-panel-items": "op_assert_map_panel_items",
	"assert-world-map": "op_assert_world_map",
	"assert-story-fact-absent": "op_assert_story_fact_absent",
	"assert-story-beat": "op_assert_story_beat",
	"assert-story-panel": "op_assert_story_panel",
	"assert-story-line": "op_assert_story_line",
	"assert-story-narration": "op_assert_story_narration",
	"assert-story-narration-live": "op_assert_story_narration_live",
	"assert-audio": "op_assert_audio",
	"assert-ambience": "op_assert_ambience",
	"assert-volume-panel": "op_assert_volume_panel",
	"assert-volume": "op_assert_volume",
	"assert-volume-saved": "op_assert_volume_saved",
	"assert-ai-quality": "op_assert_ai_quality",
	"assert-start-ai-quality": "op_assert_start_ai_quality",
	"assert-turn-source": "op_assert_turn_source",
	"assert-prompt-contains": "op_assert_prompt_contains",
	"assert-prompt-not-contains": "op_assert_prompt_not_contains",
	"assert-prompt-changed": "op_assert_prompt_changed",
	"assert-rumor": "op_assert_rumor",
	"assert-no-rumor": "op_assert_no_rumor",
	"assert-save-exists": "op_assert_save_exists",
	"assert-save-text": "op_assert_save_text",
	"assert-clock": "op_assert_clock",
	"assert-mod-check": "op_assert_mod_check",
	"assert-mod-rules": "op_assert_mod_rules",
	"assert-fire": "op_assert_fire",
	"assert-mod-restore": "op_assert_mod_restore",
	"assert-learned-banner": "op_assert_learned_banner",
	"assert-mod-vocab": "op_assert_mod_vocab",
	"assert-not-mod-vocab": "op_assert_not_mod_vocab",
	"assert-mod-prompt": "op_assert_mod_prompt",
	"assert-mod-sandbox": "op_assert_mod_sandbox",
	"assert-mod-sandbox-demo": "op_assert_mod_sandbox_demo",
	"assert-mod-attempts": "op_assert_mod_attempts",
	"assert-mod-leaf": "op_assert_mod_leaf",
	"assert-mod-test": "op_assert_mod_test",
	"mod-add-host": "op_mod_add_host",
}

func handle(op: String, step: Array, ctx: Object) -> Variant:
	var method: String = OPS.get(op, "")
	if method == "":
		return "__NO_OP__"
	return await call(method, step, ctx)

func op_assert_quest(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-quest 需要 quest id 与状态"
	var qid := str(step[1])
	var want_state := str(step[2])
	var qrows: Array = await ctx._quest_rows()
	var have_state := ""
	for row in qrows:
		if row is Array and row.size() >= 3 and str(row[0]) == qid:
			have_state = str(row[2])
	ctx._current.text = "断言：任务 %s = %s" % [qid, want_state]
	if have_state != want_state:
		return "期望 %s，实际 %s" % [want_state, have_state]
	return ""

func op_assert_quest_count(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-quest-count 需要任务条数"
	var want := int(step[1])
	var qrows: Array = await ctx._quest_rows()
	ctx._current.text = "断言：任务池 %d 条" % want
	if qrows.size() != want:
		return "期望 %d 条，实际 %d 条" % [want, qrows.size()]
	return ""

func op_assert_quest_available(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-quest-available 需要任务 id 与 0/1"
	var qid := str(step[1])
	var want := int(step[2]) == 1
	var got := false
	for row in await ctx._quest_rows():
		if row is Array and row.size() >= 7 and str(row[0]) == qid:
			got = bool(row[6])
	ctx._current.text = "断言：%s 当前可接 = %s" % [qid, str(want)]
	if got != want:
		return "期望 %s，实际 %s" % [str(want), str(got)]
	return ""

func op_assert_hud_quest(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-hud-quest 需要文本片段"
	if ctx.main.hud_bar == null:
		return "HUD 任务追踪框不存在"
	var needle := str(step[1])
	var text: String = ctx.main.hud_bar.tracked_quest_text()
	ctx._current.text = "断言：任务追踪含「%s」" % needle
	if not needle in text:
		return "任务追踪里没有「%s」：%s" % [needle, text]
	return ""

func op_assert_quest_progress(step: Array, ctx: Object) -> String:
	if step.size() < 4:
		return "assert-quest-progress 需要 id、目标序号与完成数"
	var qid2 := str(step[1])
	var obj_index := int(step[2])
	var want_done := int(step[3])
	var want_need := int(step[4]) if step.size() >= 5 else -1
	var have_done := -1
	var have_need := -1
	for row in await ctx._quest_rows():
		if row is Array and row.size() >= 5 and str(row[0]) == qid2:
			var objs: Variant = row[4]
			if objs is Array and obj_index < objs.size() \
					and objs[obj_index] is Array and objs[obj_index].size() >= 3:
				have_done = int(objs[obj_index][1])
				have_need = int(objs[obj_index][2])
	ctx._current.text = "断言：%s 目标 %d = %d/%d" % [qid2, obj_index, want_done, want_need]
	if have_done != want_done:
		return "完成数期望 %d，实际 %d" % [want_done, have_done]
	if want_need >= 0 and have_need != want_need:
		return "需求数期望 %d，实际 %d" % [want_need, have_need]
	return ""

func op_assert_xp(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-xp 缺少经验值"
	var view: Variant = await Game.call_async("game:quests", [])
	var have_xp := int(view[0]) if view is Array and view.size() >= 1 else -1
	var want_xp := int(step[1])
	ctx._current.text = "断言：经验 %d" % want_xp
	if have_xp != want_xp:
		return "经验期望 %d，实际 %d" % [want_xp, have_xp]
	return ""

## The level is derived by Scheme from the xp curve; this reads the field the
## quest log reply carries (index 3).
func op_assert_level(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-level 缺少等级"
	var view: Variant = await Game.call_async("game:quests", [])
	var have_level := int(view[3]) if view is Array and view.size() >= 4 else -1
	var want_level := int(step[1])
	ctx._current.text = "断言：等级 %d" % want_level
	if have_level != want_level:
		return "等级期望 %d，实际 %d" % [want_level, have_level]
	return ""

func op_assert_hp_max(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-hp-max 缺少生命上限"
	var view: Variant = await Game.call_async("game:hp", [])
	var have_max := int(view[1]) if view is Array and view.size() >= 2 else -1
	var want_max := int(step[1])
	ctx._current.text = "断言：生命上限 = " + str(want_max)
	if have_max != want_max:
		return "生命上限期望 %s，实际 %s" % [str(want_max), str(have_max)]
	return ""

func op_assert_quest_panel(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-quest-panel 需要 open|closed"
	if ctx.main.quest_ui == null:
		return "任务日志面板不可用"
	var want_open := str(step[1]) == "open"
	ctx._current.text = "断言：任务日志%s" % ("打开" if want_open else "关闭")
	if ctx.main.quest_ui.is_open != want_open:
		return "期望%s，实际%s" % [
				"打开" if want_open else "关闭",
				"打开" if ctx.main.quest_ui.is_open else "关闭"]
	return ""

func op_assert_quest_panel_state(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-quest-panel-state 需要 id 与状态"
	if ctx.main.quest_ui == null or not ctx.main.quest_ui.is_open:
		return "任务日志面板没有打开"
	var qid3 := str(step[1])
	var want3 := str(step[2])
	var have3: String = str(ctx.main.quest_ui.state_for(qid3))
	ctx._current.text = "断言：日志 %s = %s" % [qid3, want3]
	if have3 != want3:
		return "期望 %s，实际 %s" % [want3, have3]
	return ""

func op_assert_quest_panel_text(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-quest-panel-text 需要 id 与文本片段"
	if ctx.main.quest_ui == null or not ctx.main.quest_ui.is_open:
		return "任务日志面板没有打开"
	var qid4 := str(step[1])
	var needle := str(step[2])
	var panel_text: String = str(ctx.main.quest_ui.text_for(qid4))
	ctx._current.text = "断言：日志 %s 含『%s』" % [qid4, needle]
	if not panel_text.contains(needle):
		return "日志没有显示『%s』：%s" % [needle, panel_text]
	return ""

func op_assert_map(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-map 缺少地图名"
	var expected := str(step[1])
	ctx._current.text = "断言：当前地图 = " + expected
	if ctx.main.current_map_id() != expected:
		return "期望 %s，实际 %s" % [expected, ctx.main.current_map_id()]
	return ""

## The always-on HUD place label must agree with the current map's display
## name from data (not the raw id). The name arrives asynchronously, so the
## assertion runs after the map has settled rather than on the same frame.
func op_assert_map_name(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-map-name 需要地图名"
	var expected := str(step[1])
	ctx._current.text = "断言：HUD 地图名 = " + expected
	if ctx.main.hud_bar == null:
		return "HUD 不存在"
	var got: String = ctx.main.hud_bar.map_name_text()
	if not expected in got:
		return "HUD 地图名没有『%s』：%s" % [expected, got]
	return ""

## Generated place names are narrative state in Scheme. Read the cache through
## the bridge so the assertion covers the real value the read panel will use.
func op_assert_map_title(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-map-title 需要地图 id 与期望地名"
	var out: Variant = await Game.call_async("game:debug-map-title", [str(step[1])])
	if not (out is Array and out.size() >= 2):
		return "game:debug-map-title 没有返回"
	var title := str(out[0])
	var source := str(out[1])
	var want := str(step[2])
	ctx._current.text = "断言：%s 地名 = %s（%s）" % [str(step[1]), want, source]
	# "*" checks the source only: a reload may prime a fresh generated name.
	if want != "*" and title != want:
		return "地名期望『%s』，实际『%s』" % [want, title]
	if step.size() >= 4:
		var want_source := str(step[3])
		if want_source.begins_with("!"):
			if source == want_source.substr(1):
				return "地名来源不应为 %s" % source
		elif source != want_source:
			return "地名来源期望 %s，实际 %s" % [want_source, source]
	return ""

## Same contract as assert-prompt-contains but for the title generator: the
## prompt must carry the author name and the theme, otherwise the model is
## naming a map it knows nothing about.
func op_assert_map_title_prompt(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-map-title-prompt 需要地图 id 与文本片段"
	var prompt: Variant = await Game.call_async("game:debug-map-title-prompt", [str(step[1])])
	if not (prompt is String):
		return "没有取到地名 prompt"
	var want := str(step[2])
	ctx._current.text = "断言：地名 prompt 含「%s」" % want
	if not prompt.contains(want):
		return "地名 prompt 里没有「%s」\n%s" % [want, str(prompt)]
	return ""

## Real-model smoke: an unstubbed generated map must produce a non-empty name
## from the local model. Never asserted word-for-word.
func op_assert_map_title_live(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-map-title-live 需要地图 id"
	var out: Variant = await Game.call_async("game:debug-gen-map-title", [str(step[1])])
	if not (out is Array and out.size() >= 2):
		return "game:debug-gen-map-title 没有返回"
	var title := str(out[0])
	var source := str(out[1])
	ctx._current.text = "真模型题名：%s（%s）" % [title, source]
	if title.is_empty() or source != "llm":
		return "真模型地名生成失败：『%s』 source=%s" % [title, source]
	return ""

## Procedural maps: the same map id must always yield the same layout, and
## every row must be equally wide. Both are properties of the Scheme generator,
## so the assertion calls it directly instead of guessing wall coordinates.
func op_assert_map_layout(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-map-layout 需要地图名"
	var map_id := str(step[1])
	var first: Variant = await Game.call_async("game:map-layout", [map_id])
	var second: Variant = await Game.call_async("game:map-layout", [map_id])
	if not (first is Array and second is Array):
		return "game:map-layout 没有返回布局"
	if str(first) != str(second):
		return "同 seed 两次布局不一致"
	var rows: Array = first[0]
	if rows.is_empty():
		return "布局没有行"
	var width := str(rows[0]).length()
	for row in rows:
		if str(row).length() != width:
			return "布局行宽不一致"
	ctx._current.text = "断言：%s 布局稳定 %dx%d" % [map_id, width, rows.size()]
	return ""

## Generated maps must not all look alike: the layout carries the map's theme
## and the live TileMapLayer must use that theme's floor atlas tile.
func op_assert_map_theme(step: Array, ctx: Object) -> String:
	if step.size() < 5:
		return "assert-map-theme 需要 map id、主题名与地板格 x y"
	var map_id := str(step[1])
	var expected := str(step[2])
	var atlas := Vector2i(int(step[3]), int(step[4]))
	var layout: Variant = await Game.call_async("game:map-layout", [map_id])
	if not (layout is Array) or layout.size() < 5:
		return "布局缺少主题字段：" + map_id
	if str(layout[4]) != expected:
		return "布局主题期望 %s，实际 %s" % [expected, str(layout[4])]
	if ctx.main.current_map_id() != map_id or ctx.main.ground == null:
		return ""
	var source := ctx.main.ground.tile_set.get_source(0) as TileSetAtlasSource
	if source == null or not source.has_tile(atlas):
		return "地板格 %s 没有在 world_tileset.tres 注册，会画成空白" % str(atlas)
	var cell: Vector2i = ctx.main.ground.get_cell_atlas_coords(Vector2i(1, 1))
	if cell != atlas:
		return "地板格期望 %s，实际 %s" % [str(atlas), str(cell)]
	# Optional wall frame x y w h: keeps the border from growing back into a
	# three-layer thicket (a frame taller than two 16px tiles is rejected).
	if step.size() >= 9:
		var want_frame := Rect2(float(step[5]), float(step[6]),
				float(step[7]), float(step[8]))
		var wall_tree: Sprite2D = null
		if ctx.main.world != null:
			for node in ctx.main.world.get_children():
				if node is Sprite2D and str(node.name).begins_with("wall-tree-"):
					wall_tree = node as Sprite2D
					break
		if wall_tree == null:
			return "场景里没有墙树节点"
		if wall_tree.region_rect != want_frame:
			return "墙树帧期望 %s，实际 %s" % [str(want_frame), str(wall_tree.region_rect)]
		if wall_tree.region_rect.size.y > 32.0:
			return "墙树高 %dpx，超过两层（32px）" % int(wall_tree.region_rect.size.y)
	return ""

## Generated doors must show their arrow on the tile that actually triggers
## travel, pointing out of the map. This catches the old -12px offset that put
## the hint in the row above the door and made the crossing feel unresponsive.
func op_assert_portal_hint(step: Array, ctx: Object) -> String:
	var wanted_id := str(step[1]) if step.size() >= 2 else ""
	var wanted_side := str(step[2]) if step.size() >= 3 else ""
	var root: Node = null
	if ctx.main.world != null:
		root = ctx.main.world.get_node_or_null("Portals")
	if root == null:
		return "当前地图没有 Portals 节点"
	var sides := {}
	var layout: Variant = await Game.call_async("game:map-layout", [ctx.main.current_map_id()])
	if layout is Array and layout.size() >= 3 and layout[2] is Array:
		for row in layout[2]:
			if row is Array and row.size() >= 4:
				sides[str(row[0])] = str(row[3])
	var checked := 0
	for node in root.get_children():
		if not node is Node2D:
			continue
		var pid := str(node.name)
		if wanted_id != "" and pid != wanted_id:
			continue
		var hint := node.get_node_or_null("Hint") as Sprite2D
		if hint == null:
			return pid + " 没有箭头"
		if hint.position.length() > 1.0:
			return "%s 箭头偏离触发格：%s" % [pid, str(hint.position)]
		var side := str(sides.get(pid, ""))
		if wanted_side != "" and side != wanted_side:
			return "%s 门方向期望 %s，实际 %s" % [pid, wanted_side, side]
		var want_rotation := 0.0
		if side == "west":
			want_rotation = PI / 2.0
		elif side == "east":
			want_rotation = -PI / 2.0
		else:
			return pid + " 的门布局没有 side 字段"
		if absf(hint.rotation - want_rotation) > 0.01:
			return "%s 箭头方向不对：%.2f，期望 %.2f" % [pid, hint.rotation, want_rotation]
		checked += 1
	if checked == 0:
		return "没有找到门 " + wanted_id
	ctx._current.text = "断言：门箭头落在触发格且朝外"
	return ""

func op_assert_mod_check(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-mod-check 需要补丁名与期望 ok|reject"
	var result: Variant = await Game.call_async("game:debug-mod-check", [str(step[1])])
	if not (result is Array and result.size() >= 2):
		return "没有拿到校验结果"
	var want_ok := str(step[2]) == "ok"
	if bool(result[0]) != want_ok:
		return "期望 %s，实际 %s（%s）" % [
				step[2], "ok" if bool(result[0]) else "reject", str(result[1])]
	ctx._current.text = "断言：补丁 %s 被%s" % [str(step[1]), "接受" if want_ok else "拒绝"]
	return ""

func op_assert_mod_rules(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-mod-rules 需要条数"
	var ids: Variant = await Game.call_async("game:mod-rules", [])
	var count: int = ids.size() if ids is Array else -1
	ctx._current.text = "断言：learned 规则 %d 条" % int(step[1])
	if count != int(step[1]):
		return "期望 %d 条，实际 %d" % [int(step[1]), count]
	return ""

## Fire a rule event directly so a learned patch can be checked before and
## after installation, without depending on where the player happens to stand.
## Dev check for save-time revalidation: one legal + one illegal stored rule
## must restore to exactly one learned rule.
## Assert the mod vocabulary/grammar/prompt contains a string, proving it was
## generated from data/mod.scm rather than hardcoded in source.
func op_assert_mod_vocab(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-mod-vocab 需要字段名与文本片段"
	var vocab: Variant = await Game.call_async("game:debug-mod-vocab", [])
	if not (vocab is Array):
		return "没有取到 mod 词表"
	var field := str(step[1])
	var needle := str(step[2])
	var value := ""
	for pair in vocab:
		if pair is Array and pair.size() >= 2 and str(pair[0]) == field:
			value = str(pair[1])
	# The bridge marshals a Scheme list of symbols as an Array of strings;
	# str(Array) yields ["fixture/stele", ...], so substring matching works.
	ctx._current.text = "断言：mod %s 含「%s」" % [field, needle]
	if not needle in value:
		return "%s 里没有「%s」" % [field, needle]
	return ""

## Assert the real scene snapshot and authored rules reached the mod prompt.
## step: [op, host-type, host-id, kind, fragment]
func op_assert_mod_test(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-mod-test 需要 good|bad"
	var good := str(step[1]) == "good"
	var result: Variant = await Game.call_async(
			"game:debug-mod-test-good" if good else "game:debug-mod-test-bad", [])
	if not (result is Array and result.size() >= 3):
		return "自带测试没有返回结果"
	ctx._current.text = "断言：%s 自带测试 %s" % [step[1], "通过" if good else "失败"]
	if bool(result[0]) != good:
		return "期望 %s，实际 %s（%s）" % [good, result[0], str(result[1])]
	return ""

func op_assert_mod_leaf(step: Array, ctx: Object) -> String:
	var result: Variant = await Game.call_async("game:debug-mod-occupied-leaf", [])
	if not (result is Array and result.size() >= 2):
		return "开放叶校验没有返回结果"
	ctx._current.text = "断言：占据作者规则叶的补丁被拒"
	if bool(result[0]):
		return "补丁应被拒但通过了：" + str(result[1])
	return ""

func op_assert_mod_attempts(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-mod-attempts 需要次数"
	var got: Variant = await Game.call_async("game:debug-mod-attempts", [])
	ctx._current.text = "断言：上次提议尝试 %d 次" % int(got)
	if int(got) != int(step[1]):
		return "期望 %d 次，实际 %s" % [int(step[1]), str(got)]
	return ""

func op_assert_mod_sandbox_demo(step: Array, ctx: Object) -> String:
	var result: Variant = await Game.call_async("game:debug-mod-sandbox-demo", [])
	ctx._current.text = "沙箱 demo=" + str(result)
	if not (result is Array and result.size() >= 2):
		return "沙箱没有返回结果"
	if not bool(result[0]):
		return "合法补丁被沙箱拒绝：" + str(result[1])
	return ""

func op_assert_mod_sandbox(step: Array, ctx: Object) -> String:
	var result: Variant = await Game.call_async("game:debug-mod-endless", [])
	if not (result is Array and result.size() >= 2):
		return "沙箱没有返回结果"
	var want_ok := str(step[1]) == "ok" if step.size() >= 2 else false
	ctx._current.text = "断言：无限产出补丁被沙箱%s" % ("接受" if want_ok else "拒绝")
	if bool(result[0]) != want_ok:
		return "期望 %s，实际 %s（%s）" % [str(step[1]), str(result[0]), str(result[1])]
	return ""

func op_assert_mod_prompt(step: Array, ctx: Object) -> String:
	if step.size() < 5:
		return "assert-mod-prompt 需要 host-type、host-id、kind 与片段"
	var scenario: Array = ctx.main.runtime.mod_scenario(str(step[2]))
	var prompt: Variant = await Game.call_async("game:debug-mod-prompt",
			[str(step[1]), str(step[2]), str(step[3]), scenario])
	if not (prompt is String):
		return "没有取到 mod prompt：" + str(prompt)
	var fragment := str(step[4])
	ctx._current.text = "断言：mod prompt 含「%s」" % fragment
	if not fragment in prompt:
		return "mod prompt 里没有「%s」\n%s" % [fragment, prompt]
	return ""

func op_assert_not_mod_vocab(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-not-mod-vocab 需要字段名与文本片段"
	var vocab2: Variant = await Game.call_async("game:debug-mod-vocab", [])
	if not (vocab2 is Array):
		return "没有取到 mod 词表"
	var field2 := str(step[1])
	var needle2 := str(step[2])
	var value2 := ""
	for pair in vocab2:
		if pair is Array and pair.size() >= 2 and str(pair[0]) == field2:
			value2 = str(pair[1])
	ctx._current.text = "断言：mod %s 不含「%s」" % [field2, needle2]
	if needle2 in value2:
		return "%s 里仍有「%s」" % [field2, needle2]
	return ""

func op_mod_add_host(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "mod-add-host 需要类型与情境"
	var n: Variant = await Game.call_async("game:debug-mod-add-host", [str(step[1]), str(step[2])])
	return "" if n is int else "mod-add-host 没有返回数量"

func op_assert_learned_banner(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-learned-banner 需要文本片段"
	if ctx.main.hud_bar == null or not ctx.main.hud_bar.learned_visible():
		return "学会规则横幅没有显示"
	var needle := str(step[1])
	ctx._current.text = "断言：横幅含 " + needle
	if not needle in ctx.main.hud_bar.learned_text():
		return "横幅里没有「%s」：%s" % [needle, ctx.main.hud_bar.learned_text()]
	return ""

func op_assert_mod_restore(step: Array, ctx: Object) -> String:
	var want_keep := int(step[1]) if step.size() >= 2 else 1
	var want_drop := int(step[2]) if step.size() >= 3 else 1
	var result: Variant = await Game.call_async("game:mod-restore-test", [])
	if not (result is Array and result.size() >= 2):
		return "mod-restore-test 没有返回结果"
	ctx._current.text = "断言：读档重校验保留 %d、丢弃 %d" % [want_keep, want_drop]
	if int(result[0]) != want_keep or int(result[1]) != want_drop:
		return "期望保留 %d 丢弃 %d，实际 %s" % [want_keep, want_drop, str(result)]
	return ""

func op_assert_fire(step: Array, ctx: Object) -> String:
	if step.size() < 5:
		return "assert-fire 需要 kind、target、效果名与数量"
	var kind := str(step[1])
	var target := str(step[2])
	var effect := str(step[3])
	var want := int(step[4])
	# debug-fire uses the instrument as host; E on a fixture is fired with the
	# fixture as host, so pass the target as instrument to mirror a real E press.
	var reply: Variant = await Game.call_async("game:debug-fire",
			[kind, "player", target, target, []])
	if not (reply is Array and reply.size() >= 2 and reply[1] is Array):
		return "debug-fire 没有返回效果"
	var count := 0
	var effects: Array = reply[1]
	for e in effects:
		if e is Array and not e.is_empty() and str(e[0]) == effect:
			count += 1
	ctx._current.text = "断言：%s → %s 效果 %d 个" % [kind, effect, want]
	if count != want:
		return "期望 %d 个 %s，实际 %d" % [want, effect, count]
	return ""

func op_assert_near(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-near 缺少 anchor"
	var tol := float(step[2]) if step.size() >= 3 else 12.0
	return ctx._assert_near(ctx.main.player, str(step[1]), "玩家", tol)
	return ""

func op_assert_npc(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-npc 需要 NPC id 与 anchor"
	var id_text := str(step[1])
	var npc: Node2D = ctx.main.npc_node(id_text)
	if npc == null or not npc.visible:
		return "NPC 不存在或不可见：" + id_text
	# Optional 4th arg = px tolerance. Wild creatures make villagers flee off
	# their post; use it when the assertion is about "alive and on this map",
	# and pair it with assert-npc-plan for the exact schedule anchor.
	var tol := float(step[3]) if step.size() >= 4 else 12.0
	return ctx._assert_near(npc, str(step[2]), id_text, tol)

## Exact schedule anchor from game:people — unaffected by fleeing or walking.
func op_assert_npc_plan(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-npc-plan 需要 NPC id 与 map:anchor"
	var id_text := str(step[1])
	var want := str(step[2])
	var rows: Variant = await Game.call_async("game:people", [])
	if not (rows is Array):
		return "game:people 没有返回日程"
	for row in rows:
		if row is Array and row.size() >= 2 and str(row[0]) == id_text:
			var got := str(row[1])
			if got != want:
				return "%s 日程锚点期望 %s，实际 %s" % [id_text, want, got]
			ctx._current.text = "断言：%s 日程 = %s" % [id_text, want]
			return ""
	return "game:people 没有 " + id_text

## A talk panel must show a real, loadable portrait for the NPC it names —
## an empty catalog faceset used to leave the previous speaker's face on screen.
func op_assert_faceset(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-faceset 需要 NPC id"
	var npc_id := str(step[1])
	var path: Variant = await Game.call_async("game:catalog-faceset", [npc_id])
	if path == null or str(path) == "":
		return "NPC 没有登记立绘：" + npc_id
	var res := load("res://" + str(path))
	if res == null:
		return "立绘加载失败：" + str(path)
	if ctx.main.dialog_ui.is_open and ctx.main.dialog_ui._portrait.texture == null:
		return "对话面板立绘为空：" + npc_id
	ctx._current.text = "断言：%s 立绘 = %s" % [npc_id, str(path)]
	return ""

func op_assert_last_entity_type(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-last-entity-type 缺少类型"
	var want_type := str(step[1])
	var entry: Variant = await Game.call_async("game:debug-entity", [ctx.main.last_used_id])
	if not (entry is Array) or entry.size() < 1:
		return "最近实体不存在：" + str(ctx.main.last_used_id)
	ctx._current.text = "断言：最近实体类型 = " + want_type
	if str(entry[0]) != want_type:
		return "期望 %s，实际 %s" % [want_type, str(entry[0])]
	return ""

func op_assert_last_entity_hp(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-last-entity-hp 缺少生命值"
	var want_hp := int(step[1])
	var entry_hp: Variant = await Game.call_async("game:debug-entity", [ctx.main.last_used_id])
	if not (entry_hp is Array) or entry_hp.size() < 2:
		return "最近实体不存在：" + str(ctx.main.last_used_id)
	ctx._current.text = "断言：最近实体 HP = %d" % want_hp
	if int(entry_hp[1]) != want_hp:
		return "期望 %d，实际 %d" % [want_hp, int(entry_hp[1])]
	return ""

func op_assert_scene_entity(step: Array, ctx: Object) -> String:
	# Godot's registry + sprite state, not Scheme's: catches a stump that
	# survived a reload after Scheme already reports a healthy tree.
	if step.size() < 2:
		return "assert-scene-entity 缺少类型"
	var want_scene := str(step[1])
	ctx._current.text = "断言：场景实体类型 = " + want_scene
	var have_scene: String = ctx.main.map_sys.entity_scene_type(ctx.main.last_used_id)
	if have_scene != want_scene:
		return "期望 %s，实际 %s" % [want_scene, have_scene]
	if want_scene == "fixture/tree" and not ctx.main.map_sys.entity_visual_is_tree(ctx.main.last_used_id):
		return "场景里还是树桩（精灵图/缩放未恢复）"
	return ""

func op_assert_near_entity(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-near-entity 缺少实体 id"
	var near_id := str(step[1])
	if near_id == "last":
		near_id = ctx.main.last_used_id
	var near_node: Node2D = ctx.main.entity_node(near_id)
	if near_node == null:
		return "场景里没有实体：" + near_id
	var near_limit := 48.0
	if step.size() >= 3:
		near_limit = float(step[2])
	ctx._current.text = "断言：玩家仍在 %s 旁" % near_id
	var near_d: float = ctx.main.player.position.distance_to(near_node.position)
	if near_d > near_limit:
		return "距 %s 为 %.1f px（上限 %.1f）" % [near_id, near_d, near_limit]
	return ""

func op_assert_bag(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-bag 需要类型与数量"
	var want_item := str(step[1])
	var want_n := int(step[2])
	var bag_view: Variant = await Game.call_async("game:bag", [])
	var have := 0
	if bag_view is Array and bag_view.size() >= 1 and bag_view[0] is Array:
		for row in bag_view[0]:
			if row is Array and row.size() >= 2 and str(row[0]) == want_item:
				have = int(row[1])
	ctx._current.text = "断言：背包 %s x%d" % [want_item, want_n]
	if have != want_n:
		return "期望 %s x%d，实际 x%d" % [want_item, want_n, have]
	return ""

## Upper bound on a stack. Healing may take several mouthfuls depending on
## how many bites landed, so the script checks "at least one was used" (count
## <= initial - 1) instead of pinning an exact count.
func op_assert_bag_at_most(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-bag-at-most 需要类型与上限"
	var cap_item := str(step[1])
	var cap_n := int(step[2])
	var cap_view: Variant = await Game.call_async("game:bag", [])
	var cap_have := 0
	if cap_view is Array and cap_view.size() >= 1 and cap_view[0] is Array:
		for row in cap_view[0]:
			if row is Array and row.size() >= 2 and str(row[0]) == cap_item:
				cap_have = int(row[1])
	ctx._current.text = "断言：背包 %s ≤ %d" % [cap_item, cap_n]
	if cap_have > cap_n:
		return "%s 有 x%d，超过上限 %d" % [cap_item, cap_have, cap_n]
	return ""

func op_assert_held(step: Array, ctx: Object) -> String:
	# The equipped hand-slot tool: "" means nothing in hand, which is
	# exactly the state where F cannot chop. Read from Scheme's view.
	if step.size() < 2:
		return "assert-held 缺少工具类型（空串表示未装备）"
	var want_held := str(step[1])
	var held_view: Variant = await Game.call_async("game:bag", [])
	var have_held := ""
	if held_view is Array and held_view.size() >= 2:
		have_held = str(held_view[1])
	ctx._current.text = "断言：手持装备 = " + (want_held if want_held != "" else "（空）")
	if have_held != want_held:
		return "期望 %s，实际 %s" % [want_held, have_held]
	return ""

func op_assert_bag_slots(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-bag-slots 缺少槽位数"
	var want_slots := int(step[1])
	var slots_view: Variant = await Game.call_async("game:bag", [])
	var used_slots := -1
	if slots_view is Array and slots_view.size() >= 4:
		used_slots = int(slots_view[3])
	ctx._current.text = "断言：背包占用 %d 格" % want_slots
	if used_slots != want_slots:
		return "期望 %d 格，实际 %d 格" % [want_slots, used_slots]
	return ""

func op_assert_panel(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-panel 需要 open|closed"
	if ctx.main.bag_ui == null:
		return "背包面板不可用"
	var want_open := str(step[1]) == "open"
	ctx._current.text = "断言：背包面板%s" % ("打开" if want_open else "关闭")
	if ctx.main.bag_ui.is_open != want_open:
		return "期望%s，实际%s" % [
				"打开" if want_open else "关闭",
				"打开" if ctx.main.bag_ui.is_open else "关闭"]
	return ""

func op_assert_craft_panel(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-craft-panel 需要 open|closed"
	if ctx.main.craft_ui == null:
		return "打造面板不可用"
	var want_craft_open := str(step[1]) == "open"
	ctx._current.text = "断言：打造面板%s" % ("打开" if want_craft_open else "关闭")
	if bool(ctx.main.craft_ui.is_open) != want_craft_open:
		return "期望%s，实际%s" % [
				"打开" if want_craft_open else "关闭",
				"打开" if bool(ctx.main.craft_ui.is_open) else "关闭"]
	return ""

func op_assert_recipe(step: Array, ctx: Object) -> String:
	# step: [op, recipe-id, can|short]; `can` is Scheme's own answer (needs +
	# bag room), read from the rows the panel painted.
	if step.size() < 3:
		return "assert-recipe 需要配方 id 与 can|short"
	if ctx.main.craft_ui == null or not ctx.main.craft_ui.is_open:
		return "打造面板没有打开"
	var want_recipe := str(step[1])
	var want_state := str(step[2]) == "can"
	ctx._current.text = "断言：配方 %s = %s" % [want_recipe, step[2]]
	if not ctx.main.craft_ui.has_recipe(want_recipe):
		return "面板里没有配方 %s（有：%s）" % [want_recipe,
				", ".join(ctx.main.craft_ui.recipe_ids())]
	if bool(ctx.main.craft_ui.can_make(want_recipe)) != want_state:
		return "配方状态不符：%s 需要 %s，实际 %s" % [
				want_recipe, step[2], "can" if bool(ctx.main.craft_ui.can_make(want_recipe)) else "short"]
	return ""

func op_assert_craft_needs(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-craft-needs 需要配方 id 与文本片段"
	if ctx.main.craft_ui == null or not ctx.main.craft_ui.is_open:
		return "打造面板没有打开"
	var need_recipe := str(step[1])
	var needle_need := str(step[2])
	var text_need: String = str(ctx.main.craft_ui.needs_text(need_recipe))
	ctx._current.text = "断言：%s 材料行含「%s」" % [need_recipe, needle_need]
	if not needle_need in text_need:
		return "材料行里没有「%s」：%s" % [needle_need, text_need]
	return ""

func op_assert_craft_rows(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-craft-rows 需要行数"
	if ctx.main.craft_ui == null or not ctx.main.craft_ui.is_open:
		return "打造面板没有打开"
	var cr_want := int(step[1])
	var cr_have: int = ctx.main.craft_ui.painted_rows()
	ctx._current.text = "断言：面板上真的画了 %d 行" % cr_want
	if cr_have != cr_want:
		return "期望 %d 行在树上，实际 %d 行" % [cr_want, cr_have]
	return ""

func op_assert_craft_icons(step: Array, ctx: Object) -> String:
	if ctx.main.craft_ui == null or not ctx.main.craft_ui.is_open:
		return "打造面板没有打开"
	ctx._current.text = "断言：每个配方都加载出图标"
	var craft_missing: Array = []
	for attempt in range(20):
		craft_missing = ctx.main.craft_ui.missing_icons()
		if craft_missing.is_empty():
			break
		await ctx._pause(0.1)
	if not craft_missing.is_empty():
		return "缺图标：" + ", ".join(craft_missing)
	return ""

## The panel repaints on snapshot_changed several times a second. This asserts
## the row's button survives one of those refreshes unchanged, which is the
## regression guard for the hover blink (old code rebuilt the button each time).
func op_assert_craft_button_stable(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-craft-button-stable 需要配方 id"
	if ctx.main.craft_ui == null or not ctx.main.craft_ui.is_open:
		return "打造面板没有打开"
	var recipe := str(step[1])
	var before: int = ctx.main.craft_ui.button_id(recipe)
	ctx._current.text = "断言：快照刷新不重建「%s」按钮" % recipe
	if before == 0:
		return "找不到配方按钮：%s" % recipe
	await ctx._pause(0.35)
	var after: int = ctx.main.craft_ui.button_id(recipe)
	if after == 0:
		return "刷新后按钮消失：%s" % recipe
	if before != after:
		return "按钮被重建（会闪）：%s" % recipe
	return ""

func op_assert_board(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-board 需要 open|closed"
	if ctx.main.commission_ui == null:
		return "委托板面板不可用"
	var want_board_open := str(step[1]) == "open"
	ctx._current.text = "断言：委托板%s" % ("打开" if want_board_open else "关闭")
	if bool(ctx.main.commission_ui.is_open) != want_board_open:
		return "期望%s，实际%s" % [
				"打开" if want_board_open else "关闭",
				"打开" if bool(ctx.main.commission_ui.is_open) else "关闭"]
	return ""

func op_assert_commission(step: Array, ctx: Object) -> String:
	# step: [op, id, offer|accepted|ready|claimed]
	if step.size() < 3:
		return "assert-commission 需要 id 与状态"
	if ctx.main.commission_ui == null or not ctx.main.commission_ui.is_open:
		return "委托板没有打开"
	var commission_id := str(step[1])
	var want_status := str(step[2])
	var have_status: String = ctx.main.commission_ui.status_of(commission_id)
	ctx._current.text = "断言：委托 %s = %s" % [commission_id, want_status]
	if have_status == "":
		return "板上没有委托 %s（有：%s）" % [commission_id,
				", ".join(ctx.main.commission_ui.row_ids())]
	if have_status != want_status:
		return "期望 %s，实际 %s" % [want_status, have_status]
	return ""

func op_assert_commission_rows(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-commission-rows 需要行数"
	if ctx.main.commission_ui == null or not ctx.main.commission_ui.is_open:
		return "委托板没有打开"
	var want_rows := int(step[1])
	var have_rows: int = ctx.main.commission_ui.painted_rows()
	ctx._current.text = "断言：委托板上真的画了 %d 行" % want_rows
	if have_rows != want_rows:
		return "期望 %d 行在树上，实际 %d 行" % [want_rows, have_rows]
	return ""

func op_assert_dialog(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-dialog 需要 open|closed"
	if ctx.main.dialog_ui == null:
		return "对话框不可用"
	var want_open := str(step[1]) == "open"
	ctx._current.text = "断言：对话框%s" % ("打开" if want_open else "关闭")
	if ctx.main.dialog_ui.is_open != want_open:
		return "期望%s，实际%s" % [
				"打开" if want_open else "关闭",
				"打开" if ctx.main.dialog_ui.is_open else "关闭"]
	return ""

## Readable fixtures now use the centred scrollable panel. Optional third arg
## "scroll" requires the body to be taller than the frame (long prose case).
func op_assert_read_panel(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-read-panel 需要 open|closed"
	if ctx.main.dialog_ui == null:
		return "阅读面板不可用"
	var want_open := str(step[1]) == "open"
	var have_open: bool = bool(ctx.main.dialog_ui.lore_panel_open())
	if have_open != want_open:
		return "阅读面板期望%s，实际%s" % [
			String("打开") if want_open else String("关闭"),
			String("打开") if have_open else String("关闭")]
	if not want_open:
		return ""
	ctx._current.text = "断言：阅读面板已打开"
	for i in range(2, step.size()):
		var extra := str(step[i])
		if extra == "scroll":
			if int(ctx.main.dialog_ui.lore_scroll_max()) <= 0:
				return "阅读面板没有滚动空间，长文会被截断"
		elif extra.begins_with("title:"):
			var needle := extra.substr(6)
			var title := str(ctx.main.dialog_ui.lore_title())
			if not needle in title:
				return "阅读面板标题期望含「%s」，实际「%s」" % [needle, title]
		elif extra.begins_with("skin:"):
			var want_skin := extra.substr(5)
			var have_skin := str(ctx.main.dialog_ui.lore_frame_path())
			if not have_skin.ends_with(want_skin):
				return "阅读面板外框期望 %s，实际 %s" % [want_skin, have_skin]
		elif extra == "close:clear":
			# The X button and the gold rule used to touch, so the rule caught
			# hover on the button's bottom edge and made the X flicker.
			var metrics: Dictionary = ctx.main.dialog_ui.lore_close_metrics()
			if metrics.is_empty():
				return "阅读面板没有关闭按钮布局数据"
			var button: Rect2 = metrics.get("button", Rect2())
			var rule: Rect2 = metrics.get("rule", Rect2())
			if metrics.get("size", Vector2.ZERO) != Vector2(36, 36):
				return "关闭按钮尺寸与其他面板不一致：%s" % str(metrics.get("size", Vector2.ZERO))
			if not bool(metrics.get("hover_distinct", false)):
				return "关闭按钮 hover 与普通状态同色，鼠标移上去看不到反馈"
			if rule.position.y < button.end.y + 8.0:
				return "关闭按钮与分隔线太近或重叠：按钮底 %.0f，分隔线顶 %.0f" % [
					button.end.y, rule.position.y]
			var blockers: Array = metrics.get("blockers", [])
			if not blockers.is_empty():
				return "关闭按钮被上层控件挡住鼠标：%s" % str(blockers)
	return ""

func op_assert_dialog_text(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-dialog-text 缺少文本"
	if ctx.main.dialog_ui == null or not ctx.main.dialog_ui.is_open:
		return "叙述框没有打开"
	var needle := str(step[1])
	ctx._current.text = "断言：叙述框含 " + needle
	var have: String = ctx.main.dialog_ui.dialog_text()
	if not needle in have:
		return "叙述框里没有「%s」：%s" % [needle, have]
	return ""

func op_assert_dialog_fit(step: Array, ctx: Object) -> String:
	# The dialogue parchment must hug a short line and cap a long one. This is
	# the regression guard for the "big empty hole / text spilling out" report:
	# it asserts the measured content, the frame height and the scrollbar agree.
	if step.size() < 2:
		return "assert-dialog-fit 需要 short|long"
	if ctx.main.dialog_ui == null:
		return "对话框不可用"
	var want := str(step[1])
	var m: Dictionary = ctx.main.dialog_ui.layout_metrics()
	var content_h := float(m.content_h)
	var text_h := float(m.text_h)
	var box_h := float(m.box_h)
	ctx._current.text = "断言：对话框排版 %s（内容 %.0f / 文本 %.0f / 框 %.0f）" % [want, content_h, text_h, box_h]
	# The text must always stay inside the parchment, above the source tag.
	if float(m.text_bottom) + 16.0 > box_h:
		return "文本压到来源栏：text_bottom=%.0f box=%.0f" % [float(m.text_bottom), box_h]
	if content_h > text_h + 0.5 and not bool(m.scroll_active):
		return "内容被裁掉却没有滚动条（content=%.0f text=%.0f）" % [content_h, text_h]
	if want == "long":
		if int(m.pages) <= 1:
			return "期望长文分页，实际只有 %d 页" % int(m.pages)
		if bool(m.scroll_active):
			return "长文不该靠隐藏滚动条阅读"
		if text_h > float(m.max_h) + 1.0:
			return "长文页超出上限：text=%.0f max=%.0f" % [text_h, float(m.max_h)]
	elif want == "short":
		if int(m.pages) != 1:
			return "期望短文单页，实际 %d 页" % int(m.pages)
		if content_h > float(m.min_h) + 0.5:
			return "期望一行短文：content=%.0f min=%.0f 文本=%s" % [content_h, float(m.min_h),
					ctx.main.dialog_ui.dialog_text()]
		if absf(text_h - float(m.min_h)) > 1.0:
			return "短文没有收到最小高度：text=%.0f min=%.0f" % [text_h, float(m.min_h)]
	else:
		return "assert-dialog-fit 需要 short|long"
	return ""

func op_assert_tidy(step: Array, ctx: Object) -> String:
	# Scheme decides what the model's text actually becomes: one short line.
	if step.size() < 3:
		return "assert-tidy 需要原文与期望台词"
	var raw := str(step[1])
	var want := str(step[2])
	var out: Variant = await Game.call_async("game:debug-tidy", [raw])
	if not (out is String):
		return "没有取到台词清理结果（%s）" % str(out)
	var got := str(out)
	ctx._current.text = "断言：长文被收成一句「%s」" % got
	if got != want:
		return "清理结果期望「%s」，实际「%s」" % [want, got]
	return ""

## [op, text-fragment, source?, event?, npc?, fit?] against the live speech
## bubble. An empty fragment checks only the metadata (used for a model/cache
## smoke); `fit` also asserts the panel hugs its text instead of leaving a
## fixed-height blank area above a short line.
func op_assert_react(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-react 缺少文本"
	if ctx.main.runtime == null:
		return "运行时不可用"
	var bubble: Dictionary = ctx.main.runtime.react_bubble()
	if bubble.is_empty():
		return "没有 NPC 气泡"
	var needle := str(step[1])
	var want_source := str(step[2]) if step.size() >= 3 else ""
	var want_event := str(step[3]) if step.size() >= 4 else ""
	var want_npc := str(step[4]) if step.size() >= 5 else ""
	ctx._current.text = "断言：NPC 气泡「%s」（来源 %s）" % [needle, want_source]
	if needle != "" and not needle in str(bubble.get("text", "")):
		return "气泡里没有「%s」：%s" % [needle, str(bubble.get("text", ""))]
	if want_source != "" and str(bubble.get("source", "")) != want_source:
		return "来源期望 %s，实际 %s" % [want_source, str(bubble.get("source", ""))]
	if want_event != "" and str(bubble.get("event", "")) != want_event:
		return "事件期望 %s，实际 %s" % [want_event, str(bubble.get("event", ""))]
	if want_npc != "" and str(bubble.get("npc", "")) != want_npc:
		return "NPC 期望 %s，实际 %s" % [want_npc, str(bubble.get("npc", ""))]
	if step.size() >= 6 and str(step[5]) == "fit":
		var panel_h := float(bubble.get("panel_h", 0.0))
		var text_h := float(bubble.get("text_h", 0.0))
		if panel_h - text_h > 12.0:
			return "气泡没有贴合文字：面板 %.0fpx，文字 %.0fpx（上方留白过大）" % [panel_h, text_h]
	return ""

## [op, event, npc, detail, fragment] on the reaction prompt, without running
## the model or changing state.
func op_assert_react_prompt(step: Array, ctx: Object) -> String:
	if step.size() < 5:
		return "assert-react-prompt 需要 event、npc、detail 与片段"
	var prompt: Variant = await Game.call_async("game:debug-react-prompt",
			[str(step[1]), str(step[2]), str(step[3])])
	if not (prompt is String):
		return "没有取到反应 prompt"
	var needle := str(step[4])
	ctx._current.text = "断言：反应 prompt 含「%s」" % needle
	if not needle in str(prompt):
		return "反应 prompt 里没有「%s」\n%s" % [needle, str(prompt)]
	return ""

func op_assert_panel_item(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-panel-item 需要类型与数量"
	if ctx.main.bag_ui == null or not ctx.main.bag_ui.is_open:
		return "背包面板没有打开"
	var pi_type := str(step[1])
	var pi_want := int(step[2])
	var pi_have: int = ctx.main.bag_ui.slot_total(pi_type)
	ctx._current.text = "断言：面板 %s x%d" % [pi_type, pi_want]
	if pi_have != pi_want:
		return "期望 %s x%d，实际 x%d" % [pi_type, pi_want, pi_have]
	return ""

func op_assert_panel_slots(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-panel-slots 缺少格数"
	if ctx.main.bag_ui == null or not ctx.main.bag_ui.is_open:
		return "背包面板没有打开"
	var ps_want := int(step[1])
	var ps_have: int = ctx.main.bag_ui.filled_slots()
	ctx._current.text = "断言：面板占用 %d 格" % ps_want
	if ps_have != ps_want:
		return "期望 %d 格，实际 %d 格" % [ps_want, ps_have]
	return ""

func op_assert_panel_icons(step: Array, ctx: Object) -> String:
	if ctx.main.bag_ui == null or not ctx.main.bag_ui.is_open:
		return "背包面板没有打开"
	ctx._current.text = "断言：每个物品都加载出图标"
	# Icons resolve through the logic thread, so give the first round
	# trip a moment instead of depending on one fixed wait in the script.
	var missing: Array = []
	for attempt in range(20):
		missing = ctx.main.bag_ui.missing_icons()
		if missing.is_empty():
			break
		await ctx._pause(0.1)
	if not missing.is_empty():
		return "缺图标：" + ", ".join(missing)
	return ""

func op_assert_container(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-container 需要 open|closed"
	if ctx.main.container_ui == null:
		return "容器面板不可用"
	var want_box_open := str(step[1]) == "open"
	ctx._current.text = "断言：容器面板%s" % ("打开" if want_box_open else "关闭")
	if ctx.main.container_ui.is_open != want_box_open:
		return "期望%s，实际%s" % [
				"打开" if want_box_open else "关闭",
				"打开" if ctx.main.container_ui.is_open else "关闭"]
	return ""

func op_assert_container_item(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-container-item 需要类型与数量"
	if ctx.main.container_ui == null or not ctx.main.container_ui.is_open:
		return "容器面板没有打开"
	var ci_type := str(step[1])
	var ci_want := int(step[2])
	var ci_have: int = ctx.main.container_ui.slot_total("chest", ci_type)
	ctx._current.text = "断言：箱子 %s x%d" % [ci_type, ci_want]
	if ci_have != ci_want:
		return "期望 %s x%d，实际 x%d" % [ci_type, ci_want, ci_have]
	return ""

func op_assert_container_slots(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-container-slots 缺少格数"
	if ctx.main.container_ui == null or not ctx.main.container_ui.is_open:
		return "容器面板没有打开"
	var cs_want := int(step[1])
	var cs_have: int = ctx.main.container_ui.filled_slots("chest")
	ctx._current.text = "断言：箱子占用 %d 格" % cs_want
	if cs_have != cs_want:
		return "期望 %d 格，实际 %d 格" % [cs_want, cs_have]
	return ""

func op_assert_container_icons(step: Array, ctx: Object) -> String:
	if ctx.main.container_ui == null or not ctx.main.container_ui.is_open:
		return "容器面板没有打开"
	ctx._current.text = "断言：箱子里的物品都加载出图标"
	var box_missing: Array = []
	for attempt in range(20):
		box_missing = ctx.main.container_ui.missing_icons("chest")
		if box_missing.is_empty():
			break
		await ctx._pause(0.1)
	if not box_missing.is_empty():
		return "缺图标：" + ", ".join(box_missing)
	return ""

func op_assert_hp(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-hp 缺少生命值"
	var hp_view: Variant = await Game.call_async("game:hp", [])
	var have_hp := int(hp_view[0]) if hp_view is Array and hp_view.size() >= 1 else -1
	ctx._current.text = "断言：生命 = " + str(step[1])
	if have_hp != int(step[1]):
		return "期望生命 %s，实际 %s" % [str(step[1]), str(have_hp)]
	return ""

func op_assert_hp_at_most(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-hp-at-most 缺少上限"
	var cap_view: Variant = await Game.call_async("game:hp", [])
	var cap_have := int(cap_view[0]) if cap_view is Array and cap_view.size() >= 1 else -1
	ctx._current.text = "断言：生命 ≤ " + str(step[1])
	if cap_have > int(step[1]):
		return "生命 %d 高于上限 %s" % [cap_have, str(step[1])]
	return ""

func op_assert_game_over(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-game-over 需要 open|closed"
	if ctx.main.game_over_ui == null:
		return "结束画面不可用"
	var want_death := str(step[1]) == "open"
	ctx._current.text = "断言：结束画面%s" % ("出现" if want_death else "未出现")
	if ctx.main.game_over_ui.is_open != want_death:
		return "结束画面状态不符"
	return ""

func op_assert_creature_count(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-creature-count 缺少数量"
	# Optional third arg narrows the count to one species, so a map can hold
	# several kinds without the script depending on which is nearest.
	var want_type := str(step[2]) if step.size() >= 3 else ""
	var live := 0
	for c in ctx.get_tree().get_nodes_in_group("creature"):
		if not is_instance_valid(c):
			continue
		if want_type != "" and str(c.get("entity_type")) != want_type:
			continue
		live += 1
	var label := "生物" if want_type == "" else want_type.get_file()
	ctx._current.text = "断言：%s 数量 = %s" % [label, str(step[1])]
	if live != int(step[1]):
		return "期望 %s 只%s，实际 %d 只" % [str(step[1]), label, live]
	return ""

func op_assert_npc_from_creature(step: Array, ctx: Object) -> String:
	# Threat flee: the villager must end up at least `min` px away from
	# the nearest live slime.
	if step.size() < 3:
		return "assert-npc-from-creature 需要 npc-id 与距离"
	var flee_npc: Node2D = ctx.main.npc_node(str(step[1]))
	if flee_npc == null:
		return "找不到 NPC：" + str(step[1])
	var flee_foe: Node2D = ctx.main.world_sys._nearest_creature(flee_npc.position, 9999.0)
	if flee_foe == null:
		return "附近没有史莱姆"
	var flee_d: float = flee_npc.position.distance_to(flee_foe.position)
	ctx._current.text = "断言：%s 距史莱姆 ≥ %s px" % [str(step[1]), str(step[2])]
	if flee_d < float(step[2]):
		return "距离只有 %.1f px" % flee_d
	return ""

func op_assert_group_count(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-group-count 需要组名与数量"
	var group := str(step[1])
	var want_cnt := int(step[2])
	var have_cnt: int = ctx.get_tree().get_nodes_in_group(group).size()
	ctx._current.text = "断言：组 %s 数量 = %d" % [group, want_cnt]
	if have_cnt != want_cnt:
		return "期望 %d，实际 %d" % [want_cnt, have_cnt]
	return ""

func op_assert_log(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-log 缺少文本"
	var needle := str(step[1])
	ctx._current.text = "断言：消息出现 → " + needle
	var found := false
	for line_text in ctx.main._log_history:
		if needle in str(line_text):
			found = true
			break
	if not found:
		return "消息未出现：" + needle
	return ""

## (assert-relation <npc> <label>) — 熟识度档位（生疏 / 熟识 / 亲近）。
func op_assert_relation(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-relation 需要 npc 与档位"
	var view: Variant = await Game.call_async("game:relation", [str(step[1])])
	if not (view is Array and view.size() >= 3):
		return "熟识度不可用"
	var have := str(view[1])
	ctx._current.text = "断言：%s 熟识度 %s" % [str(step[1]), str(step[2])]
	if have != str(step[2]):
		return "%s 熟识度期望 %s，实际 %s" % [str(step[1]), str(step[2]), have]
	return ""

## (assert-relation-count <npc> <n>) — 交道次数。档位由计数派生，两者分开断。
func op_assert_relation_count(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-relation-count 需要 npc 与次数"
	var view: Variant = await Game.call_async("game:relation", [str(step[1])])
	if not (view is Array and view.size() >= 3):
		return "熟识度不可用"
	var have := int(view[0])
	ctx._current.text = "断言：%s 交道 %d 次" % [str(step[1]), int(step[2])]
	if have != int(step[2]):
		return "%s 交道次数期望 %d，实际 %d" % [str(step[1]), int(step[2]), have]
	return ""

## (assert-dialog-name <text>) — 对话框名牌（含熟识度后缀与「记住了」标记）。
func op_assert_dialog_name(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-dialog-name 缺少文本"
	if ctx.main.dialog_ui == null or not ctx.main.dialog_ui.is_open:
		return "对话框没有打开"
	var needle := str(step[1])
	ctx._current.text = "断言：名牌含 " + needle
	var have: String = ctx.main.dialog_ui.name_text()
	if not needle in have:
		return "名牌里没有「%s」：%s" % [needle, have]
	return ""

## (assert-log-count <needle> <count>) — count matching message-stack lines.
## Catches a refused portal re-entering itself every frame while the player is
## still standing on its cell.
func op_assert_log_count(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-log-count 需要文本和次数"
	var needle := str(step[1])
	var want := int(step[2])
	ctx._current.text = "断言：消息 %s 出现 %d 次" % [needle, want]
	var count := 0
	for line_text in ctx.main._log_history:
		if needle in str(line_text):
			count += 1
	if count != want:
		return "消息次数不符：%s 实际 %d 次，期望 %d 次" % [needle, count, want]
	return ""

func op_assert_story_fact(step: Array, ctx: Object) -> String:
	# (assert-story-fact key [value]) — read Scheme's fact bag through
	# the bridge mirror, not a shell-local copy.
	if step.size() < 2:
		return "assert-story-fact 缺少 fact id"
	var fact_key := str(step[1])
	var facts_v: Variant = await Game.call_async("game:story-facts", [])
	var found_v: Variant = null
	var found_fact := false
	if facts_v is Array:
		for row in facts_v:
			if row is Array and row.size() >= 2 and str(row[0]) == fact_key:
				found_v = row[1]
				found_fact = true
				break
	ctx._current.text = "断言：剧情 fact " + fact_key
	if not found_fact:
		return "fact 不存在：" + fact_key
	if step.size() >= 3 and str(found_v) != str(step[2]):
		return "fact 期望 %s，实际 %s" % [str(step[2]), str(found_v)]
	return ""

func op_assert_hud_message(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-hud-message 缺少文本"
	if ctx.main.hud_bar == null:
		return "HUD 不可用"
	var needle_hud := str(step[1])
	ctx._current.text = "断言：消息栈含 " + needle_hud
	if not needle_hud in ctx.main.hud_bar.messages_text():
		return "消息栈未包含：" + needle_hud
	return ""

func op_assert_levelup(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-levelup 缺少文本"
	if ctx.main.hud_bar == null:
		return "HUD 不可用"
	var needle_lv := str(step[1])
	ctx._current.text = "断言：升级卡片 " + needle_lv
	var card: String = str(ctx.main.hud_bar.levelup_text())
	if card == "":
		return "升级卡片没有显示（期望包含 " + needle_lv + "）"
	if not needle_lv in card:
		return "升级卡片为「%s」，未包含 %s" % [card, needle_lv]
	return ""

func op_assert_ui_panel(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-ui-panel 需要面板名与 open|closed"
	var which_panel := str(step[1])
	var want_panel_open := str(step[2]) == "open"
	var target_panel: Variant = ctx.main.input_router.panel_named(which_panel)
	if target_panel == null:
		return "未知面板：" + which_panel
	if target_panel == null:
		return "面板不可用：" + which_panel
	ctx._current.text = "断言：面板 %s %s" % [which_panel, "打开" if want_panel_open else "关闭"]
	if bool(target_panel.is_open) != want_panel_open:
		return "期望%s，实际%s" % [
			"打开" if want_panel_open else "关闭",
			"打开" if bool(target_panel.is_open) else "关闭"]
	return ""

## Every modal's top-right X must sit the same distance from the frame's top
## and right edges. This guards the shared PanelUtil close-button layout.
func op_assert_close_even(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-close-even 需要面板名"
	var panel: Variant = ctx.main.input_router.panel_named(str(step[1]))
	if panel == null:
		return "未知面板：" + str(step[1])
	var util := load("res://scripts/panel_util.gd")
	var frame: Control = util.find_frame(panel)
	var button: Button = util.find_close_button(panel)
	if frame == null or button == null:
		return "面板没有可测的关闭按钮：" + str(step[1])
	var frame_rect: Rect2 = frame.get_global_rect()
	var button_rect: Rect2 = button.get_global_rect()
	var top_gap: float = button_rect.position.y - frame_rect.position.y
	var right_gap: float = frame_rect.end.x - button_rect.end.x
	ctx._current.text = "断言：%s 关闭按钮上/右等距" % str(step[1])
	if absf(top_gap - right_gap) > 1.0:
		return "关闭按钮距上 %.0f、距右 %.0f，不相等" % [top_gap, right_gap]
	return ""

## GM panel browser regression: mode = open|closed|complete|contains|close-button.
## `complete` is the important one — every verb in the interpreter's list and
## every acceptance script on disk must be present in the rendered browser.
func op_assert_gm_catalog(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-gm-catalog 需要模式"
	if ctx.main.gm == null:
		return "GM 模块不可用"
	var gm: CanvasLayer = ctx.main.gm
	var mode := str(step[1])
	match mode:
		"open", "closed":
			var want := mode == "open"
			ctx._current.text = "断言：GM 面板%s" % ("打开" if want else "关闭")
			if bool(gm.is_open) != want:
				return "期望%s，实际%s" % ["打开" if want else "关闭",
						"打开" if gm.is_open else "关闭"]
		"contains":
			if step.size() < 3:
				return "assert-gm-catalog contains 需要文本"
			var needle := str(step[2])
			ctx._current.text = "断言：GM 指令手册含 " + needle
			if not needle in str(gm.catalog_text()):
				return "指令手册未包含：" + needle
		"complete":
			ctx._current.text = "断言：GM 指令手册列出全部指令与脚本"
			var text := str(gm.catalog_text())
			for verb in gm.command_verbs():
				if not str(verb) in text:
					return "指令手册缺少指令：" + str(verb)
			for group in gm.group_names():
				if not str(group) in text:
					return "指令手册缺少分组：" + str(group)
			for name in gm.script_names():
				if not str(name) in text:
					return "指令手册缺少验收脚本：" + str(name)
			if not "示例：" in text or not "说明：" in text:
				return "指令手册缺少用法 / 说明"
		"close-button":
			var util := load("res://scripts/panel_util.gd")
			var frame: Control = util.find_frame(gm)
			var button: Button = util.find_close_button(gm)
			if frame == null or button == null:
				return "GM 面板没有可测的关闭按钮"
			var top_gap: float = button.get_global_rect().position.y - frame.get_global_rect().position.y
			var right_gap: float = frame.get_global_rect().end.x - button.get_global_rect().end.x
			ctx._current.text = "断言：GM 面板关闭按钮上/右等距"
			if absf(top_gap - right_gap) > 1.0:
				return "关闭按钮距上 %.0f、距右 %.0f，不相等" % [top_gap, right_gap]
		_:
			return "未知 assert-gm-catalog 模式：" + mode
	return ""

func op_assert_log_panel_text(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-log-panel-text 缺少文本"
	if ctx.main.log_panel == null or not ctx.main.log_panel.is_open:
		return "日志面板没有打开"
	var needle_log := str(step[1])
	ctx._current.text = "断言：日志面板含 " + needle_log
	if not needle_log in ctx.main.log_panel.log_text():
		return "日志面板未包含：" + needle_log
	return ""

func op_assert_map_panel_items(step: Array, ctx: Object) -> String:
	if ctx.main.map_panel == null or not ctx.main.map_panel.is_open:
		return "地图面板没有打开"
	var count_map: int = ctx.main.map_panel.item_count()
	ctx._current.text = "断言：地图上有至少 %d 个标记" % int(step[1]) if step.size() >= 2 else "断言：地图有标记"
	var need_map := int(step[1]) if step.size() >= 2 else 1
	if count_map < need_map:
		return "地图标记不足：%d < %d" % [count_map, need_map]
	return ""

func op_assert_world_map(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-world-map 需要检查项与期望值"
	if ctx.main.map_panel == null or not ctx.main.map_panel.is_open:
		return "地图面板没有打开"
	var panel: CanvasLayer = ctx.main.map_panel
	var canvas: Control = panel.overview()
	var kind := str(step[1])
	var want := str(step[2])
	ctx._current.text = "断言：村庄群 %s = %s" % [kind, want]
	if kind == "view":
		var have_view: String = panel.current_view()
		return "" if have_view == want else "视图期望 %s，实际 %s" % [want, have_view]
	var last_actual := ""
	for _attempt in range(30):
		if not canvas.is_loaded():
			await ctx.get_tree().create_timer(0.05).timeout
			continue
		var matched := false
		var actual := ""
		match kind:
			"nodes":
				actual = str(canvas.node_count())
				matched = int(actual) == int(want)
			"edges":
				actual = str(canvas.edge_count())
				matched = int(actual) == int(want)
			"drawn":
				actual = str(canvas.drawn_node_count())
				matched = int(actual) == int(want)
			"current":
				actual = "yes" if canvas.is_current(want) else "no"
				matched = canvas.node_count() > 0 and canvas.is_current(want)
			"edge":
				if step.size() < 5:
					return "assert-world-map edge 需要 from、to、locked|open"
				actual = canvas.edge_status(want, str(step[3]))
				matched = actual == str(step[4])
			"quest":
				if step.size() < 5:
					return "assert-world-map quest 需要 map、quest id、状态"
				actual = canvas.quest_state_at(want, str(step[3]))
				matched = actual == str(step[4])
			_:
				return "未知世界地图检查项：" + kind
		if matched:
			return ""
		last_actual = actual
		await ctx.get_tree().create_timer(0.05).timeout
	return "世界地图 %s 期望 %s，实际 %s；节点 %d，边 %d，已绘制 %d" % [
			kind, want, last_actual, canvas.node_count(), canvas.edge_count(), canvas.drawn_node_count()]

func op_assert_story_fact_absent(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-story-fact-absent 缺少 fact id"
	var absent_key := str(step[1])
	var facts_absent: Variant = await Game.call_async("game:story-facts", [])
	var present_absent := false
	if facts_absent is Array:
		for row in facts_absent:
			if row is Array and row.size() >= 1 and str(row[0]) == absent_key:
				present_absent = true
				break
	ctx._current.text = "断言：剧情 fact 不存在 " + absent_key
	if present_absent:
		return "fact 仍存在：" + absent_key
	return ""

func op_assert_story_beat(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-story-beat 缺少 beat id"
	var beat_v: Variant = await Game.call_async("game:story-status", [])
	var last_beat := str(beat_v[2]) if beat_v is Array and beat_v.size() >= 3 else ""
	ctx._current.text = "断言：最近 beat " + str(step[1])
	if last_beat != str(step[1]):
		return "最近 beat 期望 %s，实际 %s" % [str(step[1]), last_beat]
	return ""

func op_assert_story_panel(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-story-panel 需要 open|closed"
	if ctx.main.story_ui == null:
		return "剧情演出面板不可用"
	var want_story_open := str(step[1]) == "open"
	ctx._current.text = "断言：剧情面板%s" % ("打开" if want_story_open else "关闭")
	if ctx.main.story_ui.is_open != want_story_open:
		return "期望%s，实际%s" % [
				"打开" if want_story_open else "关闭",
				"打开" if ctx.main.story_ui.is_open else "关闭"]
	return ""

func op_assert_story_line(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-story-line 缺少文本"
	if ctx.main.story_ui == null or not ctx.main.story_ui.is_open:
		return "剧情面板没有打开"
	var needle_story := str(step[1])
	var line_story: String = ctx.main.story_ui.current_line()
	ctx._current.text = "断言：剧情台词包含 " + needle_story
	if not needle_story in line_story:
		return "台词不匹配：" + line_story
	return ""

func op_assert_story_narration(step: Array, ctx: Object) -> String:
	# The model-written closing line is appended after the authored script; it
	# never replaces a key line. Optional second arg pins its source.
	if step.size() < 2:
		return "assert-story-narration 缺少文本"
	if ctx.main.story_ui == null or not ctx.main.story_ui.is_open:
		return "剧情面板没有打开"
	var needle_nar := str(step[1])
	var want_src := str(step[2]) if step.size() >= 3 else ""
	ctx._current.text = "断言：剧情旁白包含 " + needle_nar
	if not ctx.main.story_ui.has_line(needle_nar, want_src):
		return "没有找到旁白：%s（来源 %s）" % [needle_nar, want_src]
	return ""

func op_assert_story_narration_live(step: Array, ctx: Object) -> String:
	# Real-model smoke: a line came back from the model or the village cache.
	if ctx.main.story_ui == null or not ctx.main.story_ui.is_open:
		return "剧情面板没有打开"
	var src_live: String = ctx.main.story_ui.narration_source()
	ctx._current.text = "断言：旁白来自 LLM（实际 %s）" % src_live
	if src_live != "llm" and src_live != "cache":
		return "旁白来源期望 llm/cache，实际 " + src_live
	return ""

func op_assert_audio(step: Array, ctx: Object) -> String:
	# Counts cues that actually reached a player. Cue paths resolve on
	# the logic worker the first time a key is used, so a short pause
	# before the assertion lets an in-flight lookup land.
	if step.size() < 2:
		return "assert-audio 缺少音效键"
	var cue := str(step[1])
	var want_cue := int(step[2]) if step.size() >= 3 else 1
	var have_cue := int(Audio.played.get(cue, 0))
	ctx._current.text = "断言：音效 %s 播放 ≥ %d 次" % [cue, want_cue]
	if have_cue < want_cue:
		return "期望 %s 至少 %d 次，实际 %d 次" % [cue, want_cue, have_cue]
	return ""

func op_assert_ambience(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-ambience 需要键与 on|off"
	var amb_key := str(step[1])
	var want_on := str(step[2]).to_lower() == "on"
	var have_on := bool(Audio.ambience.get(amb_key, false))
	ctx._current.text = "断言：环境音 %s = %s" % [amb_key, "on" if want_on else "off"]
	if have_on != want_on:
		return "期望 %s=%s，实际 %s" % [amb_key, want_on, have_on]
	return ""

func op_assert_volume_panel(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-volume-panel 需要 open|closed"
	if ctx.main.volume_ui == null:
		return "音量面板不可用"
	var want_vol_open := str(step[1]).to_lower() == "open"
	ctx._current.text = "断言：音量面板%s" % ("打开" if want_vol_open else "关闭")
	if ctx.main.volume_ui.is_open != want_vol_open:
		return "期望%s，实际%s" % [
				"打开" if want_vol_open else "关闭",
				"打开" if ctx.main.volume_ui.is_open else "关闭"]
	return ""

func op_assert_volume(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-volume 需要通道与 0-1 的值"
	var av_key := str(step[1]).to_lower()
	var av_bus := Audio.bus_for_key(av_key)
	if av_bus == "":
		return "未知音量通道：" + av_key
	var av_want := clampf(float(step[2]), 0.0, 1.0)
	var av_have := Audio.get_bus_volume(av_bus)
	ctx._current.text = "断言：%s 音量 = %d%%" % [av_key, roundi(av_want * 100.0)]
	if absf(av_have - av_want) > 0.02:
		return "期望 %s=%.2f，实际 %.2f" % [av_key, av_want, av_have]
	var av_text: String = str(ctx.main.volume_ui.percent_text(av_key)) if ctx.main.volume_ui != null else ""
	if av_text != "" and av_text != ("%d%%" % roundi(av_want * 100.0)):
		return "滑条显示 %s，期望 %d%%" % [av_text, roundi(av_want * 100.0)]
	return ""

func op_assert_volume_saved(step: Array, ctx: Object) -> String:
	Audio.save_settings()
	var vol_cfg := ConfigFile.new()
	if vol_cfg.load("user://settings.cfg") != OK:
		return "读不到 user://settings.cfg"
	if not Audio.volume_saved:
		return "音量写入配置失败"
	for vol_pair in [["master", "Master"], ["music", "Music"], ["sfx", "SFX"]]:
		var saved := float(vol_cfg.get_value("audio", vol_pair[0], -1.0))
		var live := Audio.get_bus_volume(str(vol_pair[1]))
		if absf(saved - live) > 0.001:
			return "%s 存盘 %.3f，实际 %.3f" % [vol_pair[0], saved, live]
	ctx._current.text = "断言：三个音量都已写入 settings.cfg 且与总线一致"
	return ""

func op_assert_ai_quality(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-ai-quality 缺少档位"
	var want_ai := str(step[1]).to_lower()
	var have_ai := str(Game.snapshot.get("ai_quality", ""))
	ctx._current.text = "断言：AI 档位 = %s" % want_ai
	if have_ai != want_ai:
		return "期望 %s，实际 %s" % [want_ai, have_ai]
	return ""

func op_assert_start_ai_quality(step: Array, ctx: Object) -> String:
	# The startup level comes from THEFORD_AI_QUALITY; empty means
	# medium. Checking it here (before any GM switch) proves the env
	# var was applied, without hard-coding which level the run uses.
	var env_raw := OS.get_environment("THEFORD_AI_QUALITY").strip_edges().to_lower()
	var want_start := "medium"
	match env_raw:
		"", "2", "medium": want_start = "medium"
		"0", "off", "1", "low": want_start = "low"
		"1", "low": want_start = "low"
		"3", "high": want_start = "high"
	var have_start := str(Game.snapshot.get("ai_quality", ""))
	ctx._current.text = "断言：启动档位与环境变量一致（%s）" % want_start
	if have_start != want_start:
		return "THEFORD_AI_QUALITY=%s 应得到 %s，实际 %s" % [env_raw, want_start, have_start]
	return ""

func op_assert_turn_source(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-turn-source 缺少来源（llm|cache|canned|fallback）"
	var want_src := str(step[1]).to_lower()
	var turn: Dictionary = Game.snapshot.get("last_turn", {})
	var have_src := str(turn.get("source", "")) if turn is Dictionary else ""
	ctx._current.text = "断言：上一轮台词来源 = %s" % want_src
	if have_src != want_src:
		return "期望 %s，实际 %s" % [want_src, have_src if have_src != "" else "（还没有对话）"]
	return ""

func op_assert_prompt_contains(step: Array, ctx: Object) -> String:
	# Phase 10.5: the prompt is assembled on the logic thread. Fetch the
	# exact string a turn would build, without running the model.
	if step.size() < 4:
		return "assert-prompt-contains 需要 npc、topic 与文本片段"
	var prompt: Variant = await Game.call_async("game:debug-talk-prompt",
			[str(step[1]), str(step[2])])
	if not (prompt is String):
		return "没有取到 prompt（%s）" % str(prompt)
	ctx._last_prompt = prompt
	var want_frag := str(step[3])
	ctx._current.text = "断言：prompt 含「%s」" % want_frag
	if not prompt.contains(want_frag):
		return "prompt 里没有「%s」\n%s" % [want_frag, ctx._prompt_context(prompt)]
	return ""

func op_assert_prompt_changed(step: Array, ctx: Object) -> String:
	# Same npc/topic, new clock or weather: the injected situation line
	# must differ, otherwise a cached reply could never mention it.
	if step.size() < 3:
		return "assert-prompt-changed 需要 npc 与 topic"
	var prompt2: Variant = await Game.call_async("game:debug-talk-prompt",
			[str(step[1]), str(step[2])])
	if not (prompt2 is String):
		return "没有取到 prompt（%s）" % str(prompt2)
	var before: String = ctx._prompt_context(ctx._last_prompt)
	var after: String = ctx._prompt_context(prompt2)
	ctx._last_prompt = prompt2
	ctx._current.text = "断言：情境行已变化\n%s → %s" % [before, after]
	if before == "" or before == after:
		return "情境行没有变化（%s）" % after
	return ""

func op_assert_prompt_not_contains(step: Array, ctx: Object) -> String:
	# The negative twin of assert-prompt-contains: proves a rumor or situation
	# did NOT leak into a prompt (wrong listener, wrong weather bucket, ...).
	if step.size() < 4:
		return "assert-prompt-not-contains 需要 npc、topic 与文本片段"
	var prompt: Variant = await Game.call_async("game:debug-talk-prompt",
			[str(step[1]), str(step[2])])
	if not (prompt is String):
		return "没有取到 prompt（%s）" % str(prompt)
	var unwanted := str(step[3])
	ctx._current.text = "断言：prompt 不含「%s」" % unwanted
	if prompt.contains(unwanted):
		return "prompt 里不该出现「%s」\n%s" % [unwanted, ctx._prompt_context(prompt)]
	return ""

func op_assert_rumor(step: Array, ctx: Object) -> String:
	# Deterministic rumor lookup: (source-id line) for this listener/topic, or
	# empty. This is the exact value the prompt builder would quote.
	if step.size() < 5:
		return "assert-rumor 需要 target、topic、source 与台词"
	var target := str(step[1])
	var topic := str(step[2])
	var want_source := str(step[3])
	var want_line := str(step[4])
	var row: Variant = await Game.call_async("game:debug-rumor", [target, topic])
	ctx._current.text = "断言：%s 从传闻里听到 %s 的那句" % [target, want_source]
	if not (row is Array) or row.size() < 2:
		return "没有传闻（期望来自 %s）" % want_source
	if str(row[0]) != want_source:
		return "来源期望 %s，实际 %s" % [want_source, str(row[0])]
	if str(row[1]) != want_line:
		return "台词期望「%s」，实际「%s」" % [want_line, str(row[1])]
	return ""

func op_assert_no_rumor(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-no-rumor 需要 target 与 topic"
	var target2 := str(step[1])
	var topic2 := str(step[2])
	var row2: Variant = await Game.call_async("game:debug-rumor", [target2, topic2])
	ctx._current.text = "断言：%s 没有收到传闻" % target2
	if not (row2 is Array):
		return "没有取到传闻查询结果（%s）" % str(row2)
	if not row2.is_empty():
		return "不该有传闻，实际得到 %s" % str(row2)
	return ""

func op_assert_save_exists(step: Array, ctx: Object) -> String:
	var save_path := "user://save1.scm"
	if step.size() >= 2:
		save_path = str(step[1])
	ctx._current.text = "断言：存档存在 " + save_path
	if not FileAccess.file_exists(save_path):
		return "存档不存在：" + save_path
	return ""

func op_assert_save_text(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-save-text 需要片段"
	var sf := FileAccess.open("user://save1.scm", FileAccess.READ)
	if sf == null:
		return "读不到存档"
	var save_text := sf.get_as_text()
	sf.close()
	var fragment := str(step[1])
	ctx._current.text = "断言：存档源码含「%s」" % fragment
	if not save_text.contains(fragment):
		return "存档里没有「%s」" % fragment
	return ""

func op_assert_clock(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-clock 缺少时间"
	var wd := -1
	var wh := -1
	var wm := -1
	if step.size() >= 4:
		wd = int(step[1]); wh = int(step[2]); wm = int(step[3])
	else:
		var parts := str(step[1]).split(":")
		if parts.size() >= 2:
			wh = int(parts[0]); wm = int(parts[1])
		else:
			# Hour-only check: GM reload briefly resumes time before a
			# later `speed 0` lands, so the minute may have ticked on.
			wh = int(parts[0])
		if step.size() >= 3:
			wd = int(step[2])
	var hd := int(Game.snapshot.get("day", 1))
	var hh := int(Game.snapshot.get("hour", 0))
	var hm := int(Game.snapshot.get("minute", 0))
	ctx._current.text = "断言：时钟 = 第 %d 天 %02d:%02d" % [hd, hh, hm]
	if wd >= 0 and hd != wd:
		return "期望第 %d 天，实际第 %d 天" % [wd, hd]
	if wh >= 0 and hh != wh:
		return "期望 %d 点，实际 %d 点" % [wh, hh]
	if wm >= 0 and hm != wm:
		return "期望 %d 分，实际 %d 分" % [wm, hm]
	return ""

## Body geometry is declared on the species row (data/types.scm) and applied to
## the Godot sprite. Assert both halves: the bridge row proves the data contract,
## the node's exported values prove the body actually picked it up.
func op_assert_creature_body_data(step: Array, ctx: Object) -> String:
	# (assert-creature-body-data <type-id> <display-name>)
	if step.size() < 3:
		return "assert-creature-body-data 需要 类型 与 显示名"
	var type_id := str(step[1])
	var want_name := str(step[2])
	var body: Variant = await Game.call_async("game:creature-body", [type_id])
	ctx._current.text = "断言：%s 身体数据 → %s" % [type_id.get_file(), want_name]
	if not (body is Array) or body.size() < 6:
		return "类型 %s 没有身体数据行" % type_id
	if str(body[5]) != want_name:
		return "显示名期望 %s，实际 %s" % [want_name, str(body[5])]
	for i in range(5):
		if not (body[i] is float or body[i] is int):
			return "身体参数 %d 不是数字" % i
	return ""

func op_assert_creature_body(step: Array, ctx: Object) -> String:
	# (assert-creature-body <type-id> <speed> <sight> <leash> <reach> <cooldown>)
	if step.size() < 7:
		return "assert-creature-body 需要 类型 与 5 个身体参数"
	var want_type := str(step[1])
	var want := [float(step[2]), float(step[3]), float(step[4]), float(step[5]), float(step[6])]
	var keys := ["speed", "sight", "leash", "bite_reach", "bite_cooldown"]
	for c in ctx.get_tree().get_nodes_in_group("creature"):
		if not is_instance_valid(c) or str(c.get("entity_type")) != want_type:
			continue
		var got := []
		for key in keys:
			got.append(float(c.get(key)))
		ctx._current.text = "断言：%s 身体参数 = %s" % [want_type.get_file(), str(got)]
		if got != want:
			return "身体参数期望 %s，实际 %s" % [str(want), str(got)]
		return ""
	return "场上没有 %s 生物" % want_type

## Level/affix scaling is pure data: ask Scheme for the derived row and compare
## it without running a model or changing state. Mirrors the body-data op so a
## "numbers declared but not applied" bug is caught by the real combat below.
func op_assert_creature_stats_data(step: Array, ctx: Object) -> String:
	# (assert-creature-stats-data <type-id> <level> <affix>
	#                             <hp> <atk> <xp> <drop> <display-name> [speed%])
	if step.size() < 9:
		return "assert-creature-stats-data 需要 类型/等级/词缀 与 5 项派生值"
	var type_id := str(step[1])
	var lv := int(step[2])
	var af := str(step[3])
	var want := [int(step[4]), int(step[5]), int(step[6]), int(step[7]), str(step[8])]
	var want_speed := int(step[9]) if step.size() >= 10 else 100
	var stats: Variant = await Game.call_async("game:creature-stats", [type_id, lv, af])
	ctx._current.text = "断言：%s Lv.%d %s 派生数值" % [type_id.get_file(), lv, af]
	if not (stats is Array) or stats.size() < 6:
		return "类型 %s 没有等级派生行" % type_id
	var got := [int(stats[0]), int(stats[1]), int(stats[2]), int(stats[3]), str(stats[4])]
	if got != want:
		return "派生数值期望 %s，实际 %s" % [str(want), str(got)]
	if int(stats[5]) != want_speed:
		return "速度倍率期望 %d%%，实际 %d%%" % [want_speed, int(stats[5])]
	return ""

func op_assert_creature_tier(step: Array, ctx: Object) -> String:
	# (assert-creature-tier <type-id> <level> <affix>) — the node carries the
	# authored spec that world_system forwards into Scheme's registration.
	if step.size() < 4:
		return "assert-creature-tier 需要 类型/等级/词缀"
	var want_type := str(step[1])
	var want_lv := int(step[2])
	var want_af := str(step[3])
	for c in ctx.get_tree().get_nodes_in_group("creature"):
		if not is_instance_valid(c) or str(c.get("entity_type")) != want_type:
			continue
		var lv_v: Variant = c.get("creature_level")
		var af_v: Variant = c.get("affix")
		var got_lv := int(lv_v) if (lv_v is int or lv_v is float) else 1
		var got_af := str(af_v) if af_v is String else "none"
		ctx._current.text = "断言：%s 等级/词缀 = %d/%s" % [want_type.get_file(), got_lv, got_af]
		if got_lv != want_lv or got_af != want_af:
			return "等级/词缀期望 %d/%s，实际 %d/%s" % [want_lv, want_af, got_lv, got_af]
		return ""
	return "场上没有 %s 生物" % want_type

## (assert-coins <n>) — Scheme 的钱袋，不是面板缓存。
func op_assert_coins(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-coins 需要文数"
	var view: Variant = await Game.call_async("game:coins", [])
	var have := int(view) if view is int or view is float else -1
	ctx._current.text = "断言：钱袋 %d 文" % int(step[1])
	if have != int(step[1]):
		return "铜钱期望 %d，实际 %d" % [int(step[1]), have]
	return ""

## (assert-shop <npc> [painted-rows]) — 面板真的画出了 Scheme 返回的货单。
func op_assert_shop(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-shop 需要 npc id"
	var npc := str(step[1])
	if ctx.main.shop_ui == null or not ctx.main.shop_ui.is_open:
		return "货摊面板没有打开"
	var view: Variant = await Game.call_async("game:shop", [npc])
	if not (view is Array and view.size() >= 4):
		return "没有这位商贩：" + npc
	var rows: Array = view[3] if view[3] is Array else []
	var painted: int = ctx.main.shop_ui.painted_rows()
	ctx._current.text = "断言：%s 货单 %d 行（画出 %d 行）" % [npc, rows.size(), painted]
	if step.size() >= 3 and painted != int(step[2]):
		return "货摊画出 %d 行，期望 %d 行" % [painted, int(step[2])]
	if painted != rows.size():
		return "货摊画出 %d 行，Scheme 货单有 %d 行" % [painted, rows.size()]
	return ""

## (assert-shop-price <npc> <item> <buy> <sell> [可买 yes|no] [可卖 yes|no])
## 单价由 Scheme 推导；后两个可选参数锁住按钮态，防止货单两边不一致。
func op_assert_shop_price(step: Array, ctx: Object) -> String:
	if step.size() < 5:
		return "assert-shop-price 需要 npc / 物品 / 买价 / 卖价"
	var view: Variant = await Game.call_async("game:shop", [str(step[1])])
	if not (view is Array and view.size() >= 4):
		return "没有这位商贩：" + str(step[1])
	var found: Array = []
	for row in view[3]:
		if row is Array and row.size() >= 8 and str(row[0]) == str(step[2]):
			found = row
			break
	if found.is_empty():
		return "货单上没有 " + str(step[2])
	ctx._current.text = "断言：%s 买 %d 卖 %d" % [str(step[2]), int(found[3]), int(found[4])]
	if int(found[3]) != int(step[3]) or int(found[4]) != int(step[4]):
		return "%s 价格期望 %d/%d，实际 %d/%d" % [str(step[2]), int(step[3]),
				int(step[4]), int(found[3]), int(found[4])]
	if step.size() >= 7:
		var want_buy := str(step[5]) == "yes"
		var want_sell := str(step[6]) == "yes"
		if bool(found[6]) != want_buy or bool(found[7]) != want_sell:
			return "%s 按钮期望 买%s/卖%s，实际 买%s/卖%s" % [str(step[2]),
					"yes" if want_buy else "no", "yes" if want_sell else "no",
					"yes" if bool(found[6]) else "no",
					"yes" if bool(found[7]) else "no"]
	return ""

## (assert-shop-status <文本片段>) — 面板必须把钱袋与当前折扣画出来。
func op_assert_shop_status(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-shop-status 需要文本片段"
	if ctx.main.shop_ui == null or not ctx.main.shop_ui.is_open:
		return "货摊面板没有打开"
	var text := str(ctx.main.shop_ui.status_text())
	ctx._current.text = "断言：货摊状态含「%s」" % str(step[1])
	if str(step[1]) not in text:
		return "货摊状态「%s」不含「%s」" % [text, str(step[1])]
	return ""

## (assert-shop-topic <npc>) — 只有商贩的菜单里有「看看货」。
func op_assert_shop_topic(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-shop-topic 需要 npc 与有/无"
	var view: Variant = await Game.call_async("game:topics", [str(step[1])])
	var has_trade := false
	if view is Array:
		for t in view:
			if t is Array and str(t[0]) == "trade":
				has_trade = true
				break
	var want := str(step[2]) == "yes"
	ctx._current.text = "断言：%s 的生意话题 = %s" % [str(step[1]), str(step[2])]
	if has_trade != want:
		return "%s 的生意话题期望 %s，实际 %s" % [str(step[1]),
				str(step[2]), "yes" if has_trade else "no"]
	return ""

## (assert-gift <npc> [painted-rows]) — 送礼面板画出的就是 Scheme 的背包行。
func op_assert_gift(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-gift 需要 npc id"
	var npc := str(step[1])
	if ctx.main.gift_ui == null or not ctx.main.gift_ui.is_open:
		return "送礼面板没有打开"
	var view: Variant = await Game.call_async("game:gifts", [npc])
	if not (view is Array and view.size() >= 5):
		return "没有这位住民：" + npc
	var rows: Array = view[4] if view[4] is Array else []
	var painted: int = ctx.main.gift_ui.painted_rows()
	ctx._current.text = "断言：%s 的礼物 %d 行（画出 %d 行）" % [npc, rows.size(), painted]
	if step.size() >= 3 and painted != int(step[2]):
		return "送礼面板画出 %d 行，期望 %d 行" % [painted, int(step[2])]
	if painted != rows.size():
		return "送礼面板画出 %d 行，Scheme 有 %d 行" % [painted, rows.size()]
	return ""

## (assert-gift-row <npc> <item> <feeling> [can-give yes|no])
## 家族与偏好都从 Scheme 来，面板只照画；这里同时断言两者的行数据。
func op_assert_gift_row(step: Array, ctx: Object) -> String:
	if step.size() < 4:
		return "assert-gift-row 需要 npc / 物品 / 偏好"
	var view: Variant = await Game.call_async("game:gifts", [str(step[1])])
	if not (view is Array and view.size() >= 5):
		return "没有这位住民：" + str(step[1])
	var found: Array = []
	for row in view[4]:
		if row is Array and row.size() >= 7 and str(row[0]) == str(step[2]):
			found = row
			break
	if found.is_empty():
		return "背包里没有 " + str(step[2])
	ctx._current.text = "断言：%s 对 %s 的偏好 = %s" % [str(step[1]), str(step[2]), str(step[3])]
	if str(found[4]) != str(step[3]):
		return "%s 对 %s 的偏好期望 %s，实际 %s" % [str(step[1]), str(step[2]),
				str(step[3]), str(found[4])]
	if step.size() >= 5:
		var want := str(step[4]) == "yes"
		if bool(found[6]) != want:
			return "%s 的送出按钮期望 %s，实际 %s" % [str(step[2]),
					"yes" if want else "no", "yes" if bool(found[6]) else "no"]
	return ""

## (assert-gift-status <片段>) — 面板必须写出当前档位与今天是否收过礼。
func op_assert_gift_status(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-gift-status 需要文本片段"
	if ctx.main.gift_ui == null or not ctx.main.gift_ui.is_open:
		return "送礼面板没有打开"
	var text := str(ctx.main.gift_ui.status_text())
	ctx._current.text = "断言：送礼状态含「%s」" % str(step[1])
	if str(step[1]) not in text:
		return "送礼状态「%s」不含「%s」" % [text, str(step[1])]
	return ""

## (assert-gift-button <文本> [行号]) — 送礼按钮必须说明“送出”还是“明日再来”。
func op_assert_gift_button(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-gift-button 需要文本片段"
	if ctx.main.gift_ui == null or not ctx.main.gift_ui.is_open:
		return "送礼面板没有打开"
	var row := int(step[2]) if step.size() >= 3 else 0
	var text := str(ctx.main.gift_ui.give_button_text(row))
	ctx._current.text = "断言：送礼按钮含「%s」" % str(step[1])
	if str(step[1]) not in text:
		return "送礼按钮「%s」不含「%s」" % [text, str(step[1])]
	return ""

## (assert-gift-topic <npc> yes|no) — 每位住民都有「送点东西」这一条真实入口。
func op_assert_gift_topic(step: Array, ctx: Object) -> String:
	if step.size() < 3:
		return "assert-gift-topic 需要 npc 与有/无"
	var view: Variant = await Game.call_async("game:topics", [str(step[1])])
	var has_gift := false
	if view is Array:
		for t in view:
			if t is Array and str(t[0]) == "gift":
				has_gift = true
				break
	var want := str(step[2]) == "yes"
	ctx._current.text = "断言：%s 的送礼话题 = %s" % [str(step[1]), str(step[2])]
	if has_gift != want:
		return "%s 的送礼话题期望 %s，实际 %s" % [str(step[1]), str(step[2]),
				"yes" if has_gift else "no"]
	return ""

## (assert-economy-audit [min-rows]) — 买原料→打造→卖成品不赚钱。
func op_assert_economy_audit(step: Array, ctx: Object) -> String:
	var view: Variant = await Game.call_async("game:economy-audit", [])
	if not (view is Array):
		return "经济审计不可用"
	var min_rows := int(step[1]) if step.size() >= 2 else 1
	ctx._current.text = "断言：%d 条配方全部无套利" % view.size()
	if view.size() < min_rows:
		return "审计只有 %d 行，期望至少 %d 行" % [view.size(), min_rows]
	for row in view:
		if row is Array and row.size() >= 4 and not bool(row[3]):
			return "%s 存在买→做→卖套利（成品卖 %d，原料买 %d）" % [
					str(row[0]), int(row[1]), int(row[2])]
	return ""

func op_assert_verb_hint(step: Array, ctx: Object) -> String:
	if step.size() < 2:
		return "assert-verb-hint 缺少提示文本"
	var want := str(step[1])
	var got := str(ctx.main._verb_hint)
	ctx._current.text = "断言：动词提示 → " + want
	if want not in got:
		return "动词提示期望含 %s，实际 %s" % [want, got]
	return ""


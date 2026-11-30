extends RefCounted
## mod_dev.gd — OPTIONAL dev commands for the mod pipeline (lives in scripts/gm/).
##
## Delete scripts/gm/ to ship a build with no test object and no stub patches.
## The production game learns rules only through the LLM on undefined events at
## real authored landmarks (the stele, the ancient tree). Everything here is a
## GM convenience: install a fixed patch, spawn a throwaway test stone, pick a
## stub mode, inspect generated grammar/prompt, measure generation success.

var main: Node

func setup(main_node: Node) -> void:
	main = main_node
	# The core map system does not know about this optional module; register a
	# hook so a GM-spawned test object never leaks into another map.
	main.mod_dev_on_map_switch = Callable(self, "clear_target")

## The test stone is never authored in a .tscn. GM creates it on demand and
## removes it on `mod clear` / a map switch, so normal play never sees it.
func _spawn_target() -> void:
	var entry: Variant = await Game.call_async("game:catalog-item", ["item:stone"])
	var tex_path := str(entry[0]) if entry is Array and not entry.is_empty() \
			else "assets/na/Items/Resource/Rock.png"
	if main.world == null or main.world.has_node("ModTarget"):
		return
	var sprite := Sprite2D.new()
	sprite.name = "ModTarget"
	sprite.texture = load("res://" + tex_path)
	sprite.position = Vector2(408, 264)
	sprite.add_to_group("interactable")
	# A dev-only type id; it is NOT in data/types.scm, so a release build never
	# has this type. The debug module registers it directly in the entity table.
	sprite.set_meta("entity_type", "fixture/demo-stone")
	sprite.set_meta("entity_tags", ["stone", "readable"])
	sprite.set_meta("entity_props", [["text", "一块普通石头，什么都不会发生。"]])
	main.world.add_child(sprite)
	# Dict-level registry only: no Marker2D, so the authored-anchor check stays
	# quiet. A real map switch frees the node, and clear_target drops this entry.
	main._entities["demo-stone"] = sprite
	main._entity_types["demo-stone"] = "fixture/demo-stone"
	main._anchors["demo-stone"] = sprite.position
	await Game.call_async("game:mod-register-target", ["demo-stone"])

func clear_target() -> void:
	if main.world != null:
		var node: Node = main.world.get_node_or_null("ModTarget")
		if node != null:
			node.queue_free()
	main._entities.erase("demo-stone")
	main._entity_types.erase("demo-stone")
	main._anchors.erase("demo-stone")
	Game.send("game:mod-unregister-target", ["demo-stone"])

func handle(args: PackedStringArray) -> String:
	var sub := str(args[0]).to_lower() if args.size() >= 1 else ""
	match sub:
		"demo", "bad", "transform", "spawn", "emit", "stele", "ancient":
			var result: Variant = await Game.call_async("game:mod-install-named", [sub])
			if not (result is Array and result.size() >= 3):
				return "mod 没有返回结果（需要可选模块 mod_debug.scm）"
			if bool(result[0]):
				if sub in ["demo", "bad", "transform", "spawn", "emit"]:
					await _spawn_target()
					return "已安装 learned 规则（共 %d 条），并临时放了一块试炼石：按 E 看变化" % int(result[2])
				return "已安装 learned 规则（共 %d 条）" % int(result[2])
			return "补丁被拒绝：" + "; ".join(PackedStringArray(result[1]))
		"spawn", "target":
			if sub == "spawn":
				var r2: Variant = await Game.call_async("game:mod-install-named", ["spawn"])
				if not (r2 is Array and r2.size() >= 3 and bool(r2[0])):
					return "spawn 补丁被拒：" + str(r2[1])
			await _spawn_target()
			return "已临时生成试炼石%s。按 E 看效果。" % (
					"（含掉矿规则）" if sub == "spawn" else "（无规则）")
		"clear":
			var left: Variant = await Game.call_async("game:mod-clear", [])
			clear_target()
			if main.hud_bar != null:
				main.hud_bar.clear_learned()
			return "已清空 learned 规则（原有 %d 条），试炼石已移除" % int(left)
		"rules":
			var ids: Variant = await Game.call_async("game:mod-rules", [])
			if ids is Array and not ids.is_empty():
				return "learned 规则：" + ", ".join(PackedStringArray(ids))
			return "learned 规则库为空"
		"mode":
			if args.size() < 2:
				var st: Variant = await Game.call_async("game:mod-status", [])
				return "当前模式：%s，模型：%s" % [str(st[0]), str(st[1])]
			var m: Variant = await Game.call_async("game:mod-set-mode", [str(args[1]).to_lower()])
			return "补丁生成模式：" + str(m)
		"status":
			var st2: Variant = await Game.call_async("game:mod-status", [])
			return "模式 %s · 模型 %s · learned %d · 待答 %d" % [
					str(st2[0]), str(st2[1]), int(st2[2]), int(st2[3])]
		"gen":
			var raw: Variant = await Game.call_async("game:mod-raw-propose",
					["fixture/stele", "ferry-stele", "impulse/handle"])
			return "模型原始输出：" + str(raw)
		_:
			return "用法：mod demo | bad | transform | spawn | target | rules | clear | mode | status | gen"

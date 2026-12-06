extends RefCounted
## gm_commands.gd — deterministic GM command interpreter.
##
## Part of the optional GM module (scripts/gm/). Everything here is dev-only:
## clock jumps, time scale, weather, NPC overrides, teleport and reload.
## Unrecognised input is translated by the local model into one of these
## commands (game:gm-plan) and then executed through the same deterministic
## path.
##
## This file talks to the rest of the game through a small read-only interface
## on main.gd (npc_node / npc_progress / anchor_names / anchor_position) plus
## the public player, dialog_ui and Game.snapshot. Removing scripts/gm/ leaves
## the shell working unchanged.

const WEATHER_NAMES := {
	"sun": "晴", "cloud": "阴", "rain": "雨", "storm": "暴雨", "fog": "雾",
}

## Structured command catalogue — the single source of truth for the F8 browser.
## The accepted verb list and `help` output are derived from it, so a new verb
## can no longer exist while being absent from the panel. Fields:
##   verb / usage / desc / example / detail / subs / console_only
## `subs` rows are {usage, desc, example}; `console_only` commands are handled
## by gm_console.gd itself and are never sent to the deterministic interpreter.
const COMMAND_GROUPS: Array = [
	{
		"name": "通用 / 控制台",
		"commands": [
			{"verb": "help", "usage": "help / ?", "desc": "打印全部指令速查", "example": "help",
				"detail": "面板里可按分组浏览、搜索；命令行输入 help 仍会打印完整清单。", "console_only": true},
			{"verb": "clear", "usage": "clear", "desc": "清空 GM 日志", "example": "clear",
				"detail": "只清日志，不改世界状态。", "console_only": true},
			{"verb": "nl", "usage": "nl <自然语言>", "desc": "强制把一句话交给本地模型翻译成指令", "example": "nl 让老王去酒馆",
				"detail": "输入非指令文本时也会自动走这条路径；模型只选指令形状，状态仍由确定性代码修改。"},
			{"verb": "load", "usage": "load <脚本名>", "desc": "播放 SCM 验收脚本（Esc 中止）", "example": "load portal",
				"detail": "脚本名见面板「验收脚本」分组；加载期间输入锁定，播放时自动收起面板。", "console_only": true},
			{"verb": "state", "usage": "state", "desc": "总览时钟、天气、任务、矿石、速度、覆盖与 AI 档位", "example": "state", "keep_open": true},
		],
	},
	{
		"name": "时间 / 天气",
		"commands": [
			{"verb": "time", "usage": "time [HH:MM | +分钟]", "desc": "查看或跳转游戏时钟", "example": "time 18:30",
				"detail": "跳到已过去的时刻会自动顺延到明天；GM 跳时钟同样会触发树桩再生等 tick hook。",
				"subs": [
					{"usage": "time", "desc": "查看当前时刻与时间倍率", "example": "time"},
					{"usage": "time 18:30", "desc": "跳到 18:30（已过则明天）", "example": "time 18:30"},
					{"usage": "time +90", "desc": "前进 90 游戏分钟", "example": "time +90"},
				]},
			{"verb": "day", "usage": "day <天数>", "desc": "跳到指定天的同一时刻", "example": "day 2",
				"detail": "从第 1 天开始；用于跨日天气、任务与剧情条件。"},
			{"verb": "speed", "usage": "speed <倍率>", "desc": "设置时间倍率 0–60", "example": "speed 10",
				"detail": "1 正常，0 暂停（适合截图和读面板）。read 存档保留 GM 速度，reload 会恢复到 1。"},
			{"verb": "weather", "usage": "weather <sun|cloud|rain|storm|fog|auto>", "desc": "强制天气或恢复自动", "example": "weather rain",
				"detail": "auto 回到按 seed 的天气计划；强制天气会进入对话 prompt。",
				"subs": [
					{"usage": "weather rain", "desc": "强制雨（另有 sun/cloud/storm/fog）", "example": "weather rain"},
					{"usage": "weather auto", "desc": "取消强制，恢复按 seed 的天气", "example": "weather auto"},
				]},
		],
	},
	{
		"name": "世界 / NPC",
		"commands": [
			{"verb": "people", "usage": "people", "desc": "列出 NPC 日程锚点、活动、坐标、寻路进度与可见性", "example": "people", "keep_open": true},
			{"verb": "npc", "usage": "npc [id <锚点> [活动] | id auto | clear]", "desc": "查看 / 设置 / 清除 NPC 日程覆盖", "example": "npc smith inn-yard drinking",
				"detail": "短锚点自动补 village: 前缀；覆盖只改 Godot 侧的日程行，不写 Scheme 状态。",
				"subs": [
					{"usage": "npc", "desc": "查看当前所有覆盖", "example": "npc"},
					{"usage": "npc smith inn-yard drinking", "desc": "强制老王去酒馆后院歇脚", "example": "npc smith inn-yard drinking"},
					{"usage": "npc smith auto", "desc": "取消老王的覆盖", "example": "npc smith auto"},
					{"usage": "npc clear", "desc": "取消全部覆盖", "example": "npc clear"},
				]},
			{"verb": "tp", "usage": "tp <npc-id | 锚点>", "desc": "传送到 NPC 身边或锚点", "example": "tp smith",
				"detail": "快速到达对话 / 战斗现场；既有 NPC 也有锚点时优先锚点。"},
			{"verb": "goto", "usage": "goto <锚点>", "desc": "只传送到锚点", "example": "goto smithy-door"},
			{"verb": "anchors", "usage": "anchors", "desc": "列出当前地图全部锚点与坐标", "example": "anchors", "keep_open": true},
			{"verb": "talk", "usage": "talk <npc-id>", "desc": "传送到 NPC 旁并打开对话", "example": "talk smith",
				"detail": "会先收起所有面板；测对话入口与面板暂停/恢复。"},
			{"verb": "react", "usage": "react <事件> [npc] [detail]", "desc": "让最近/指定村民对事件冒一句气泡", "example": "react tree-felled",
				"detail": "事件：notice / tree-felled / map-enter / weather / quest。与真实反应共用 LLM + learned 缓存，不改变玩法状态。"},
			{"verb": "bubble", "usage": "bubble [npc]", "desc": "强制最近/指定村民冒一句气泡", "example": "bubble",
				"detail": "等价于 react notice [npc]；最省事的观察入口，不改变玩法状态。"},
			{"verb": "relation", "usage": "relation [<npc-id> <次数>]", "desc": "查看 / 设定村民熟识度", "example": "relation",
				"detail": "熟识度只由真的聊过几次与交掉的任务推进（生疏 0 / 熟识 4 / 亲近 12），决定对话 prompt 的语气与台词缓存分桶；这里直接设计数，用于观察不同档位的台词。",
				"subs": [
					{"usage": "relation", "desc": "列出十位住民的交道次数与档位", "example": "relation"},
					{"usage": "relation smith 12", "desc": "把老王设到 12 次（亲近档）", "example": "relation smith 12"},
				]},
		],
	},
	{
		"name": "物品 / 装备",
		"commands": [
			{"verb": "give", "usage": "give <物品类型> [数量]", "desc": "往背包塞物品", "example": "give ore 3",
				"detail": "简写：ore/log/stone/gel/herb/meat/salve/sword/axe；其它用完整 id，如 give item/tool/iron-axe。背包满时留在包外。"},
			{"verb": "equip", "usage": "equip <物品类型>", "desc": "把背包里的工具/武器放进手槽", "example": "equip axe",
				"detail": "物品仍在背包；手槽只决定 F 动词。装备后金边高亮。"},
			{"verb": "unequip", "usage": "unequip", "desc": "卸下手槽装备", "example": "unequip"},
			{"verb": "bag", "usage": "bag [open|close|toggle]", "desc": "开关背包面板（等同 I 键）", "example": "bag open",
				"subs": [
					{"usage": "bag", "desc": "切换背包面板", "example": "bag"},
					{"usage": "bag open / bag close", "desc": "明确打开 / 关闭", "example": "bag open"},
				]},
			{"verb": "coin", "usage": "coin [文数]", "desc": "查看 / 设定铜钱（经济验收用）", "example": "coin 100",
				"detail": "钱数只存在 economy.scm 的存档槽里；买卖价格与交易判定都归 Scheme。",
				"subs": [
					{"usage": "coin", "desc": "查看钱袋", "example": "coin"},
					{"usage": "coin 100", "desc": "把铜钱设为 100 文", "example": "coin 100"},
				]},
			{"verb": "shop", "usage": "shop [npc-id]", "desc": "打开商贩货摊（默认张掌柜）", "example": "shop merchant",
				"detail": "四位商贩：innkeeper / apothecary / smith / merchant；货单与价格全从 Scheme 读。"},
			{"verb": "gift", "usage": "gift [npc-id]", "desc": "打开村民的送礼面板（默认老王）", "example": "gift smith",
				"detail": "十位住民各有喜欢 / 还行 / 不收的物品家族；一天只收一件，喜欢的加 2 点熟识度、还行加 1 点。不收的东西不会被拿走。"},
		],
	},
	{
		"name": "战斗 / 成长",
		"commands": [
			{"verb": "hp", "usage": "hp", "desc": "查看生命、上限与是否倒下", "example": "hp", "keep_open": true},
			{"verb": "hurt", "usage": "hurt <点数>", "desc": "对玩家造成伤害（至少 1 点）", "example": "hurt 3",
				"detail": "走与生物咬人相同的伤害路径；归零会出现结束画面。"},
			{"verb": "heal", "usage": "heal", "desc": "回满生命", "example": "heal"},
			{"verb": "god", "usage": "god [on|off]", "desc": "开关免伤（只挡生物咬伤）", "example": "god on",
				"detail": "给不测战斗的验收脚本用；不影响 hurt，restart/热重载自动关。"},
			{"verb": "xp", "usage": "xp <点数>", "desc": "加经验，跨阈值会升级并回满生命", "example": "xp 40",
				"detail": "等级与生命上限由 data/progress.scm 推导，不在 GM 侧写死。"},
			{"verb": "slime", "usage": "slime <npc-id>", "desc": "把最近一只史莱姆引到村民身旁", "example": "slime smith",
				"detail": "用于测村民发现威胁后逃跑；村民仍自行判定，不是直接改状态。"},
			{"verb": "restart", "usage": "restart", "desc": "从渡口重新开始", "example": "restart"},
		],
	},
	{
		"name": "任务 / 音频 / AI",
		"commands": [
			{"verb": "quest", "usage": "quest [open|close]", "desc": "查看任务进度或开关任务日志（等同 J 键）", "example": "quest",
				"subs": [
					{"usage": "quest", "desc": "打印任务进度与经验", "example": "quest"},
					{"usage": "quest open / quest close", "desc": "打开 / 关闭任务日志", "example": "quest open"},
				]},
			{"verb": "volume", "usage": "volume [master|music|sfx <0-100> | open|close|reload]", "desc": "查看 / 设置三总线音量", "example": "volume master 50",
				"detail": "改动实时生效并写入 user://settings.cfg；reload 从配置重读。",
				"subs": [
					{"usage": "volume", "desc": "查看三档音量", "example": "volume"},
					{"usage": "volume master 50", "desc": "设主音量（也支持 music / sfx）", "example": "volume master 50"},
					{"usage": "volume open / close / reload", "desc": "开关滑条面板 / 重读配置", "example": "volume reload"},
				]},
			{"verb": "quality", "usage": "quality [low|medium|high|1-3]", "desc": "查看 / 切换 AI 生成档位", "example": "quality low",
				"detail": "档位是玩家偏好，不进存档；没有 off 档。",
				"subs": [
					{"usage": "quality", "desc": "查看当前档位", "example": "quality"},
					{"usage": "quality low / medium / high", "desc": "切换档位（1–3 也接受）", "example": "quality low"},
				]},
		],
	},
	{
		"name": "剧情 / 规则 / Prompt",
		"commands": [
			{"verb": "story", "usage": "story [facts|beat <id>|place <锚点>|fact <key> <value>]", "desc": "查看剧情事实或手动写调试状态", "example": "story",
				"detail": "ford. 等保护前缀的 fact 会被 Scheme 拒绝，控制台无法伪造剧情进度。",
				"subs": [
					{"usage": "story / story facts", "desc": "查看事实、位置与最近 beat", "example": "story"},
					{"usage": "story beat <id>", "desc": "手动触发一个 beat", "example": "story beat arrive"},
					{"usage": "story place <anchor>", "desc": "覆盖玩家所在锚点", "example": "story place village-gate"},
					{"usage": "story fact <key> <value>", "desc": "写非保护 fact", "example": "story fact clue lantern"},
				]},
			{"verb": "mod", "usage": "mod <子命令>", "desc": "动态规则补丁调试（试炼石 / learned 规则）", "example": "mod demo",
				"detail": "试炼石只在当前地图临时存在，切图或 mod clear 会移除。",
				"subs": [
					{"usage": "mod demo", "desc": "安装合法示例补丁并放试炼石", "example": "mod demo"},
					{"usage": "mod bad", "desc": "安装非法示例，测拒绝路径", "example": "mod bad"},
					{"usage": "mod transform / spawn / emit", "desc": "变形 / 掉矿 / 冲击玩家的补丁", "example": "mod transform"},
					{"usage": "mod stele / ancient", "desc": "安装规则并放试炼石（真实地点变体）", "example": "mod stele"},
					{"usage": "mod target", "desc": "只放一块无规则试炼石", "example": "mod target"},
					{"usage": "mod rules / clear", "desc": "列出 / 清空 learned 规则", "example": "mod rules"},
					{"usage": "mod mode [值]", "desc": "查看 / 切换补丁生成模式", "example": "mod mode"},
					{"usage": "mod status / gen", "desc": "查看队列状态 / 看模型原始输出", "example": "mod status"},
				]},
			{"verb": "prompt", "usage": "prompt <npc> [topic]", "desc": "打印该回合送进 LLM 的完整 prompt", "example": "prompt smith village", "keep_open": true,
				"detail": "全文打到引擎控制台，GM 日志只留「当前情境」行；改天气/时钟后再打一次便于对比。"},
			{"verb": "learn", "usage": "learn <npc> <topic> <台词>", "desc": "往 learned 缓存塞一句台词", "example": "learn smith village 炉火真旺",
				"detail": "用于测传闻传播，不必等模型真的生成。"},
		],
	},
	{
		"name": "存档 / 重载",
		"commands": [
			{"verb": "save", "usage": "save", "desc": "快存到 user://save1.scm（等同 F5）", "example": "save"},
			{"verb": "loadgame", "usage": "loadgame", "desc": "从存档读档（等同 F9）", "example": "loadgame",
				"detail": "读档会清掉 NPC 覆盖；GM 速度作为调试设置保留。"},
			{"verb": "reload", "usage": "reload", "desc": "热重载：时钟、任务、背包与当前场景回到开局", "example": "reload",
				"detail": "F5 已让给存档，重载只走这条命令；会恢复树/箱子/掉落物并保留玩家站位。"},
		],
	},
]

## Verbs accepted by the deterministic interpreter, derived from the catalogue.
static func _catalog_verbs() -> PackedStringArray:
	var out := PackedStringArray()
	for group in COMMAND_GROUPS:
		for entry in group.get("commands", []):
			if bool(entry.get("console_only", false)):
				continue
			var verb := str(entry.get("verb", ""))
			if verb != "" and not out.has(verb):
				out.append(verb)
	return out

var gm_verbs: PackedStringArray = _catalog_verbs()

## Short names the GM `give` command accepts; anything else is treated as a
## full type id ("item/material/ore").
const ITEM_ALIASES := {
	"ore": "item/material/ore",
	"log": "item/material/log",
	"stone": "item/material/stone",
	"gel": "item/material/gel",
	"herb": "item/material/herb",
	"meat": "item/food/meat",
	"salve": "item/medicine/salve",
	"sword": "item/weapon/iron-sword",
	"axe": "item/tool/axe",
}

var main: Node
var tick_rate := 1.0     # 1 normal, 0 paused, 20 = 20x
var overrides := {}      # npc id -> {anchor, activity}, applied over game:people

func _init(main_node: Node) -> void:
	main = main_node

func catalog() -> Array:
	return COMMAND_GROUPS

func help_text() -> String:
	## Render the same catalogue the F8 browser uses, so `help` in the console
	## can never be shorter than what the panel shows.
	var lines: PackedStringArray = []
	lines.append("GM 指令（F8 开关）— %d 条，另可直接输入中文交给 LLM" % gm_verbs.size())
	for group in COMMAND_GROUPS:
		lines.append("")
		lines.append("【%s】" % str(group.get("name", "")))
		for entry in group.get("commands", []):
			lines.append("  %-42s %s" % [str(entry.get("usage", "")), str(entry.get("desc", ""))])
			for sub in entry.get("subs", []):
				lines.append("      %-38s %s" % [str(sub.get("usage", "")), str(sub.get("desc", ""))])
	lines.append("")
	lines.append("验收脚本：F8 面板左侧「验收脚本」分组列出全部脚本（load <脚本名> 播放）。")
	return "\n".join(lines)

func is_gm_command(word: String) -> bool:
	return gm_verbs.has(word.to_lower())

## Query-only commands whose answer would be hidden by closing the panel.
## Action commands default to closing it, so their world change is visible
## without a manual F8.
func keeps_open(verb: String) -> bool:
	for group in COMMAND_GROUPS:
		for entry in group.get("commands", []):
			if str(entry.get("verb", "")) == verb:
				return bool(entry.get("keep_open", false))
	return false

## Rewrite one `game:people` row with any active GM override. Called by main
## before it repaths or displays villagers, so overriding never mutates state
## inside the shell itself.
func apply_overrides(rows: Array) -> Array:
	if overrides.is_empty():
		return rows
	var out: Array = []
	for row in rows:
		if row is Array and row.size() >= 3:
			var ov: Dictionary = overrides.get(str(row[0]), {})
			if not ov.is_empty():
				var rewritten := [row[0], ov.get("anchor", row[1]), ov.get("activity", row[2])]
				# Keep the 熟识度 label (4th element) so the status panel still
				# shows the tier while a GM schedule override is active.
				if row.size() >= 4:
					rewritten.append(row[3])
				row = rewritten
		out.append(row)
	return out

func execute(line: String) -> String:
	var args := line.strip_edges().split(" ", false)
	if args.is_empty():
		return ""
	var cmd := args[0].to_lower()
	var rest := args.slice(1)
	if cmd == "nl":
		return await _natural(" ".join(rest))
	if not gm_verbs.has(cmd):
		return await _natural(line.strip_edges())
	return await _direct(cmd, rest)

func _direct(cmd: String, rest: PackedStringArray) -> String:
	match cmd:
		"state": return _state()
		"time": return await _time(rest)
		"day": return await _day(rest)
		"speed": return _speed(rest)
		"weather": return await _weather(rest)
		"people": return _people()
		"npc": return _npc(rest)
		"tp": return _teleport(rest, false)
		"goto": return _teleport(rest, true)
		"anchors": return _anchors()
		"talk": return await _talk(rest)
		"react": return await _react(rest)
		"bubble": return await _bubble(rest)
		"relation": return await _relation(rest)
		"reload": return await _reload()
		"save": return await _save_game()
		"loadgame": return await _load_game()
		"bag": return _bag(rest)
		"coin": return await _coin(rest)
		"shop": return await _shop_command(rest)
		"gift": return await _gift_command(rest)
		"quest": return _quest(rest)
		"volume": return await _volume(rest)
		"quality": return await _quality(rest)
		"story": return await _story(rest)
		"mod": return await _mod(rest)
		"prompt": return await _prompt(rest)
		"give": return await _give(rest)
		"learn": return await _learn(rest)
		"equip": return await _equip(rest)
		"unequip": return await _unequip()
		"hp": return await _hp()
		"hurt": return await _hurt(rest)
		"heal": return await _heal()
		"god": return await _god(rest)
		"xp": return await _xp(rest)
		"restart": return await _restart()
		"slime": return _move_slime(rest)
	return "未知指令：%s（help 查看）" % cmd

## Free-form Chinese -> one command via the local model. Scheme builds the
## prompt, grammar-constrains the output, and returns a command line; this
## side only validates the verb and runs it through the deterministic path.
func _natural(text: String) -> String:
	if text.strip_edges() == "":
		return "用法：nl <自然语言>"
	var plan: Variant = await Game.call_async("game:gm-plan", [text])
	var line := str(plan).strip_edges() if plan != null else ""
	if line == "":
		return "LLM 没有给出指令（模型未加载或生成失败）；可以直接输入 help 查看指令"
	var head := line.split(" ", false)
	if head.is_empty() or not gm_verbs.has(head[0].to_lower()):
		return "LLM 返回了无法执行的指令：%s" % line
	var out: String = await _direct(head[0].to_lower(), head.slice(1))
	return "LLM → %s\n%s" % [line, out]

func _clock_text(result: Variant) -> String:
	if result is Array and result.size() == 6:
		return "第 %d 天 %02d:%02d  天气：%s" % [
			int(result[2]), int(result[3]), int(result[4]),
			_weather_name(str(result[5]))]
	return "（无回复）"

func _weather_name(w: String) -> String:
	return str(WEATHER_NAMES.get(w, w))

func _state() -> String:
	var s := Game.snapshot
	var override := "无"
	if not overrides.is_empty():
		var ids: Array = overrides.keys()
		ids.sort()
		var bits: PackedStringArray = []
		for id in ids:
			var o: Dictionary = overrides[id]
			bits.append("%s=%s" % [id, o.get("anchor", "")])
		override = ", ".join(bits)
	return "第 %d 天 %02d:%02d   天气：%s\n%s   矿石 x%d\n时间速度：x%.1f\nGM 覆盖：%s\nAI 档位：%s" % [
			int(s.get("day", 1)), int(s.get("hour", 8)), int(s.get("minute", 0)),
			_weather_name(str(s.get("weather", "sun"))),
			str(s.get("quest_text", "")), int(s.get("carried", 0)),
			tick_rate, override, _quality_name()]

func _time(args: PackedStringArray) -> String:
	var s := Game.snapshot
	var now_day := int(s.get("day", 1))
	var now_h := int(s.get("hour", 8))
	var now_m := int(s.get("minute", 0))
	if args.is_empty():
		return "第 %d 天 %02d:%02d   时间速度 x%.1f（time HH:MM / time +分钟）" % [
			now_day, now_h, now_m, tick_rate]
	var a := args[0]
	if a.begins_with("+"):
		var minutes := int(a.substr(1))
		if minutes <= 0:
			return "用法：time +90"
		var advanced: Variant = await Game.call_async("game:debug-advance", [minutes])
		return "时间前进 %d 分钟 → %s" % [minutes, _clock_text(advanced)]
	if not a.contains(":"):
		return "用法：time [HH:MM | +分钟]"
	var hm := a.split(":")
	var h := int(hm[0])
	var m := int(hm[1]) if hm.size() > 1 else 0
	if h < 0 or h > 23 or m < 0 or m > 59:
		return "时间不合法：%s" % a
	var day := now_day
	if h * 60 + m <= now_h * 60 + now_m:
		day += 1
	var result: Variant = await Game.call_async("game:debug-set-time", [day, h, m])
	return "跳到 %s" % _clock_text(result)

func _day(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：day 2"
	var d := int(args[0])
	if d < 1:
		return "天从 1 开始"
	var s := Game.snapshot
	var result: Variant = await Game.call_async("game:debug-set-time",
			[d, int(s.get("hour", 8)), int(s.get("minute", 0))])
	return "跳到 %s" % _clock_text(result)

func _speed(args: PackedStringArray) -> String:
	if args.is_empty():
		return "时间速度 x%.1f（1 正常，0 暂停）" % tick_rate
	tick_rate = clampf(float(args[0]), 0.0, 60.0)
	return "时间速度 x%.1f%s" % [tick_rate, "（暂停）" if tick_rate == 0.0 else ""]

func _weather(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：weather sun|cloud|rain|storm|fog|auto"
	var w := args[0].to_lower()
	if w == "auto":
		w = ""
	if w != "" and not WEATHER_NAMES.has(w):
		return "未知天气：%s" % w
	var result: Variant = await Game.call_async("game:debug-set-weather", [w])
	return "天气 → %s" % _clock_text(result)

func _people() -> String:
	var lines: PackedStringArray = []
	for row in Game.snapshot.get("people", []):
		if not (row is Array and row.size() >= 3):
			continue
		var id := str(row[0])
		var at := str(row[1])
		var ov: Dictionary = overrides.get(id, {})
		if not ov.is_empty():
			at = str(ov.get("anchor", at))
		var npc: Node2D = main.npc_node(id)
		var state: Dictionary = main._npc_state.get(id)
		var path: PackedVector2Array = state.get("path", PackedVector2Array())
		var pos: Vector2 = npc.position if npc != null else Vector2.ZERO
		var gm_tag := " [GM]" if overrides.has(id) else ""
		lines.append("%s  %s/%s  pos=(%d,%d)  step=%d/%d  vis=%s%s" % [
			id, at, str(state.get("activity", row[2])),
			int(pos.x), int(pos.y), int(state.get("step", 0)), path.size(),
			"是" if npc != null and npc.visible else "否", gm_tag])
	if lines.is_empty():
		return "（还没有 game:people 回复）"
	return "\n".join(lines)

func _npc(args: PackedStringArray) -> String:
	if args.is_empty():
		if overrides.is_empty():
			return "没有 GM 覆盖"
		var lines: PackedStringArray = []
		for id in overrides:
			var o: Dictionary = overrides[id]
			lines.append("%s → %s / %s" % [id, o.get("anchor", ""), o.get("activity", "")])
		return "\n".join(lines)
	if args[0] == "clear":
		overrides.clear()
		return "已清除全部 GM 覆盖"
	var id := args[0]
	if main.npc_node(id) == null:
		return "未知 NPC：%s" % id
	if args.size() >= 2 and args[1] == "auto":
		overrides.erase(id)
		return "%s 恢复日程" % id
	if args.size() < 2:
		return "用法：npc <id> <anchor|auto> [activity]"
	var at := args[1]
	if not at.contains(":"):
		at = "village:" + at
	if main._anchors.get(str(at.get_slice(":", 1))) == null:
		return "未知锚点：%s" % args[1]
	var activity := args[2] if args.size() >= 3 else "idle"
	overrides[id] = {"anchor": at, "activity": activity}
	return "%s → %s / %s" % [id, at, activity]

func _teleport(args: PackedStringArray, anchor_only: bool) -> String:
	if args.is_empty():
		return "用法：%s <npc-id|anchor>" % ("goto" if anchor_only else "tp")
	var target := args[0]
	var anchor: Variant = main._anchors.get(target)
	if anchor != null:
		main.player.position = anchor
		return "传送到锚点 %s" % target
	if not anchor_only:
		var npc: Node2D = main.npc_node(target)
		if npc != null:
			main.player.position = npc.position + Vector2(20, 0)
			return "传送到 %s 身边" % npc.display_name
	return "找不到%s：%s" % ["锚点" if anchor_only else " NPC 或锚点", target]

func _anchors() -> String:
	var names: Array = main._anchors.keys()
	names.sort()
	var lines: PackedStringArray = []
	for n in names:
		var p: Vector2 = main._anchors.get(n)
		lines.append("%s (%d,%d)" % [n, int(p.x), int(p.y)])
	return "\n".join(lines)

func _talk(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：talk <npc-id>"
	var npc: Node2D = main.npc_node(args[0])
	if npc == null:
		return "未知 NPC：%s" % args[0]
	main.player.position = npc.position + Vector2(20, 0)
	# One stack-wide call: no need to know which panels might be open.
	Modals.close_all()
	await main.dialog_ui.open_npc(npc)
	return "已打开 %s 的对话" % npc.display_name

## Explicit reaction trigger for manual testing: same request and bubble path
## as an ambient event, but bypasses cooldown/dedupe so it can be repeated.
func _react(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：react <tree-felled|map-enter|weather|quest> [npc] [detail]"
	var event := args[0]
	var npc := args[1] if args.size() >= 2 else ""
	var detail := args[2] if args.size() >= 3 else ""
	var ok: bool = await main.runtime.force_react(event, npc, detail)
	if not ok:
		return "没有 NPC 作出反应（附近没有可见村民，或生成失败）"
	var bubble: Dictionary = main.runtime.react_bubble()
	return "%s（%s）：%s" % [
		str(bubble.get("npc", "")), str(bubble.get("source", "")),
		str(bubble.get("text", ""))]

## Shortest observation entry: force the nearest (or named) villager to bubble.
func _bubble(args: PackedStringArray) -> String:
	var npc := args[0] if args.size() >= 1 else ""
	var ok: bool = await main.runtime.force_react("notice", npc, "")
	if not ok:
		return "没有 NPC 作出反应（附近没有可见村民，或生成失败）"
	var bubble: Dictionary = main.runtime.react_bubble()
	return "%s（%s）：%s" % [
		str(bubble.get("npc", "")), str(bubble.get("source", "")),
		str(bubble.get("text", ""))]

## 熟识度：只读列表 / 直接设定。计数只由对话与交任务推进，这里给作者与验收
## 一个确定的起点（设定档位是为了听到不同语气的台词）。
func _relation(args: PackedStringArray) -> String:
	if args.is_empty():
		var rows: Variant = await Game.call_async("game:relations", [])
		var parts: Array[String] = []
		if rows is Array:
			for row in rows:
				if row is Array and row.size() >= 4:
					parts.append("%s %s %d次·%s" % [str(row[0]), str(row[1]),
							int(row[2]), str(row[3])])
		return "熟识度：%s" % ("；".join(parts) if not parts.is_empty() else "（无住民）")
	if args.size() < 2:
		return "用法：relation [<npc-id> <次数>]"
	var label: Variant = await Game.call_async("game:debug-set-relation",
			[args[0].to_lower(), int(args[1])])
	Game.send("game:people")
	return "%s 交道次数设为 %s → %s" % [args[0], args[1], str(label)]

func _reload() -> String:
	overrides.clear()
	tick_rate = 1.0
	await main.map_sys.hot_reload()
	return "已热重载：时钟、任务、背包与当前场景都回到开局"

func _save_game() -> String:
	var ok: bool = await main.saver.quick_save()
	return "已存档到 user://save1.scm" if ok else "存档失败"

func _load_game() -> String:
	var ok: bool = await main.saver.quick_load()
	overrides.clear()
	return "已读档" if ok else "读档失败（没有存档或格式不兼容）"

## Open/close the inventory panel from the console. Same panel the I key
## toggles; useful for acceptance scripts and screenshots.
func _bag(args: PackedStringArray) -> String:
	if main.bag_ui == null:
		return "背包面板不可用"
	var mode := args[0].to_lower() if args.size() >= 1 else "toggle"
	match mode:
		"open":
			Modals.close_all()
			main.bag_ui.open()
			return "背包面板：打开"
		"close":
			main.bag_ui.close()
			return "背包面板：关闭"
		_:
			main.bag_ui.toggle()
			return "背包面板：%s" % ("打开" if main.bag_ui.is_open else "关闭")

## Quest log from the console: no args prints the live snapshot, open/close
## drives the same modal panel the J key toggles.
func _quest(args: PackedStringArray) -> String:
	if main.quest_ui == null:
		return "任务日志不可用"
	var mode := args[0].to_lower() if args.size() >= 1 else "toggle"
	match mode:
		"open":
			Modals.close_all()
			main.quest_ui.open()
			return "任务日志：打开"
		"close":
			main.quest_ui.close()
			return "任务日志：关闭"
	if not args.is_empty():
		main.quest_ui.toggle()
		return "任务日志：%s" % ("打开" if main.quest_ui.is_open else "关闭")
	var lines: PackedStringArray = []
	lines.append("经验 %d" % int(Game.snapshot.get("xp", 0)))
	for row in Game.snapshot.get("quests", []):
		if row is Array and row.size() >= 5:
			var objs: Array = []
			for obj in row[4]:
				if obj is Array and obj.size() >= 3:
					objs.append("%s %d/%d" % [str(obj[0]), int(obj[1]), int(obj[2])])
			lines.append("%s [%s] %s：%s" % [str(row[0]), str(row[2]), str(row[1]), ", ".join(objs)])
	return "\n".join(lines) if lines.size() > 1 else "（还没有任务）"

## Three audio buses share one tiny API on the Audio autoload. This command is
## the deterministic twin of dragging a slider in the O panel; `volume reload`
## re-reads user://settings.cfg, which is also how acceptance proves a restart
## would keep the mix.
func _volume(args: PackedStringArray) -> String:
	if main.volume_ui == null:
		return "音量面板不可用"
	if args.is_empty():
		return _volume_state()
	var mode := args[0].to_lower()
	match mode:
		"open":
			Modals.close_all()
			main.volume_ui.open()
			return "音量设置：打开"
		"close":
			main.volume_ui.close()
			return "音量设置：关闭"
		"toggle":
			main.volume_ui.toggle()
			return "音量设置：%s" % ("打开" if main.volume_ui.is_open else "关闭")
		"reload":
			Audio.reload_settings()
			main.volume_ui.refresh()
			return "已从 settings.cfg 重读音量\n" + _volume_state()
	var bus := Audio.bus_for_key(mode)
	if bus == "":
		return "用法：volume <master|music|sfx> <0-100> | volume open|close|reload"
	if args.size() < 2:
		return "用法：volume %s <0-100>" % mode
	var percent := clampf(float(args[1]), 0.0, 100.0)
	# Go through the slider so a GM change and a mouse drag share one path.
	main.volume_ui.set_slider(mode, percent / 100.0)
	Audio.save_settings()
	return _volume_state()

func _volume_state() -> String:
	var lines: PackedStringArray = []
	for pair in [["master", "主音量"], ["music", "音乐"], ["sfx", "音效"]]:
		var key: String = pair[0]
		var bus: String = Audio.bus_for_key(key)
		lines.append("%s %d%%" % [pair[1], roundi(Audio.get_bus_volume(bus) * 100.0)])
	return "\n".join(lines) + ("（已存盘）" if Audio.volume_saved else "")

## AI quality is the player's setting, not save state: it comes from
## THEFORD_AI_QUALITY at boot and can be switched here (a deterministic twin of
## the options screens the reference keeps outside saves). There is no off
## tier: the GGUF always loads; switching only changes token budget / tier replay.
func _quality(args: PackedStringArray) -> String:
	if args.is_empty():
		return "AI 档位：%s（quality low|medium|high；1-3 也可）" % _quality_name()
	var q := args[0].to_lower()
	match q:
		"0", "off", "1": q = "low"
		"2": q = "medium"
		"3": q = "high"
	if not ["low", "medium", "high"].has(q):
		return "用法：quality [low|medium|high|1-3]（没有 off 档）"
	var info: Variant = await Game.call_async("game:set-ai-quality", [q])
	if not (info is Array):
		return "AI 档位切换失败"
	var loaded := "模型已加载" if bool(info[1]) else "模型未加载"
	return "AI 档位 → %s（%s）" % [_quality_name(), loaded]

func _quality_name() -> String:
	return str(Game.snapshot.get("ai_quality", "medium"))

## Print the exact prompt a dialogue turn would build. The full text goes to
## the engine console (RichTextLabel would bury it); the GM log keeps just the
## injected situation line so weather/time changes are easy to compare.
func _prompt(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：prompt <npc> [topic]（如 prompt smith village）"
	var npc := args[0].to_lower()
	var topic := args[1].to_lower() if args.size() >= 2 else "village"
	var built: Variant = await Game.call_async("game:debug-talk-prompt", [npc, topic])
	if not (built is String):
		return "取不到 prompt：" + str(built)
	print("\n===== talk prompt: %s / %s =====\n%s\n===== end =====" % [npc, topic, built])
	var i: int = built.find("当前情境：")
	var situation := "（prompt 里没有情境行）"
	if i >= 0:
		var tail: String = built.substr(i)
		var e: int = tail.find("\n")
		situation = tail if e < 0 else tail.substr(0, e)
	return "已把完整 prompt 打到控制台。\n%s\n改天气 / 时钟后再输一次，对比这一行" % situation

## Mod dev commands live in the optional mod_dev.gd next to this file, so a
## release build can delete scripts/gm/ without losing the production pipeline.
var _mod_dev: RefCounted = null

func _mod(args: PackedStringArray) -> String:
	if _mod_dev == null:
		var path := "res://scripts/gm/mod_dev.gd"
		if not ResourceLoader.exists(path):
			return "mod 调试模块不可用（发布版不含 scripts/gm/）"
		_mod_dev = (load(path) as Script).new()
		_mod_dev.setup(main)
	return await _mod_dev.handle(args)

func _coin(args: PackedStringArray) -> String:
	if args.is_empty():
		var n: Variant = await Game.call_async("game:coins", [])
		return "钱袋：%d 文" % int(n)
	var amount := maxi(0, int(args[0]))
	var result: Variant = await Game.call_async("game:debug-coins", [amount])
	return "钱袋设为 %d 文" % int(result)

func _shop_command(args: PackedStringArray) -> String:
	var npc := "innkeeper" if args.is_empty() else str(args[0]).to_lower()
	var view: Variant = await Game.call_async("game:shop", [npc])
	if not (view is Array) or str(view[1]) == "":
		return "没有这位商贩：%s" % npc
	Effects.dispatch([["shop", npc]])
	return "打开货摊：%s" % str(view[1])

func _gift_command(args: PackedStringArray) -> String:
	var npc := "smith" if args.is_empty() else str(args[0]).to_lower()
	var view: Variant = await Game.call_async("game:gifts", [npc])
	if not (view is Array) or str(view[1]) == "":
		return "没有这位住民：%s" % npc
	Effects.dispatch([["gift", npc]])
	return "打开礼物：%s" % str(view[1])

func _give(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：give <item-type> [n]（如 give ore 3）"
	var item := str(ITEM_ALIASES.get(args[0].to_lower(), args[0]))
	var n := int(args[1]) if args.size() >= 2 else 1
	if n <= 0:
		return "数量要大于 0"
	var left: Variant = await Game.call_async("game:debug-give", [item, n])
	if not (left is int or left is float):
		return "背包放不下 %s x%d" % [item, n]
	# The panel and HUD read the bridge snapshot, so ask for a fresh bag view.
	Game.send("game:bag")
	return "背包 ← %s x%d（该栈共 %d）" % [item, n, int(left)]

## Seed the learned cache with one line — the deterministic twin of a real turn.
## Acceptance uses it to test rumor propagation without running the model.
func _learn(args: PackedStringArray) -> String:
	if args.size() < 3:
		return "用法：learn <npc> <topic> <台词>（如 learn smith village 炉火真旺）"
	var npc := args[0].to_lower()
	var topic := args[1].to_lower()
	var line := " ".join(args.slice(2))
	var ok: Variant = await Game.call_async("game:debug-learn", [npc, topic, line])
	if not bool(ok):
		return "learned 缓存写入失败"
	return "learned ← %s/%s：%s" % [npc, topic, line]

## Equip a carried tool into the hand slot — the deterministic twin of clicking
## a tool cell in the bag panel. Only pieces (tool/weapon) can be equipped; the
## item stays in the bag, the slot just decides what F swings.
func _equip(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：equip <item-type>（如 equip axe）"
	var item := str(ITEM_ALIASES.get(args[0].to_lower(), args[0]))
	var ok: Variant = await Game.call_async("game:equip", [item])
	Game.send("game:bag")
	if not bool(ok):
		return "无法装备 %s：背包里没有，或它不是工具" % item
	return "已装备：" + item + "（F 现在可用）"

func _unequip() -> String:
	var old: Variant = await Game.call_async("game:unequip", [])
	Game.send("game:bag")
	var name := str(old) if old != null else ""
	return ("已卸下：" + name + "（物品仍在背包）") if name != "" else "手上没有装备"

## --- story debug ------------------------------------------------------------
## The story engine owns its facts; these commands are read-only except for the
## explicit debug writes. Protected prefixes (seen./ford./...) are refused by
## Scheme, so a console command cannot forge story progress.

func _story(args: PackedStringArray) -> String:
	if args.is_empty() or args[0] == "facts":
		var facts: Variant = await Game.call_async("game:story-facts", [])
		var status: Variant = await Game.call_async("game:story-status", [])
		var place := str(status[1]) if status is Array and status.size() >= 2 else ""
		var last := str(status[2]) if status is Array and status.size() >= 3 else ""
		var parts: Array[String] = []
		if facts is Array:
			for row in facts:
				if row is Array and row.size() >= 2:
					parts.append("%s=%s" % [str(row[0]), str(row[1])])
		return "剧情：位置=%s，最近=%s\n事实：%s" % [
				place, last if last != "" else "无",
				"、".join(parts) if not parts.is_empty() else "（暂无）"]
	match args[0]:
		"beat":
			if args.size() < 2:
				return "用法：story beat <arrive|winch-ready|...>"
			var fired: Variant = await Game.call_async("game:debug-story-beat", [args[1]])
			Game.send("game:story-status")
			main.runtime._poll_effects()
			return ("已触发 beat：" + args[1]) if bool(fired) else ("beat 不存在或已播过：" + args[1])
		"place":
			if args.size() < 2:
				return "用法：story place <anchor>"
			var place: Variant = await Game.call_async("game:story-place", [args[1]])
			Game.send("game:story-status")
			return "剧情位置：" + str(place)
		"fact":
			if args.size() < 3:
				return "用法：story fact <key> <value>"
			var ok: Variant = await Game.call_async("game:debug-set-fact", [args[1], args[2]])
			Game.send("game:story-status")
			return "写入 fact %s=%s%s" % [args[1], args[2], "" if bool(ok) else "（被拒绝：受保护前缀）"]
	return "用法：story [facts|beat <id>|place <anchor>|fact <key> <value>]"

## --- combat debug -----------------------------------------------------------
## Health lives in Scheme's entity registry; these commands only ask for a view
## or apply a blow through the same path a creature bite uses.

func _hp() -> String:
	var view: Variant = await Game.call_async("game:hp", [])
	if not (view is Array and view.size() >= 2):
		return "还没有生命值状态"
	return "生命 ♥ %d/%d%s" % [int(view[0]), int(view[1]),
			"（已倒下）" if bool(view[2]) else ""]

func _hurt(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：hurt <点数>"
	var n := maxi(1, int(args[0]))
	var effects: Variant = await Game.call_async("game:debug-hurt", [n])
	main.runtime._apply_effects(effects)
	Game.send("game:hp")
	return "受到 %d 点伤害" % n

func _heal() -> String:
	var view: Variant = await Game.call_async("game:hp", [])
	var max_hp := int(view[1]) if view is Array and view.size() >= 2 else 10
	await Game.call_async("game:debug-heal", [])
	Game.send("game:hp")
	return "生命恢复至 %d/%d" % [max_hp, max_hp]

## GM-only damage shield. Deliberately does NOT touch `hurt`: scripts that do
## verify wounds/death keep their deterministic damage source. The Scheme flag
## resets on reload/restart, so it cannot leak into normal play.
func _god(args: PackedStringArray) -> String:
	var mode := "on"
	if not args.is_empty():
		mode = str(args[0]).to_lower()
	if mode != "on" and mode != "off":
		return "用法：god [on|off]"
	var enabled: Variant = await Game.call_async("game:debug-godmode", [mode])
	return "免伤已开启（只挡生物咬伤；hurt 仍有效）" if bool(enabled) else "免伤已关闭"

## Deterministic experience for acceptance/GM. The level is always derived by
## Scheme (data/progress.scm), never written here; a threshold crossing goes
## through the same reward path a quest uses.
func _xp(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：xp <点数>（如 xp 40）"
	var n := int(args[0])
	var view: Variant = await Game.call_async("game:debug-xp", [n])
	Game.send("game:quests")
	Game.send("game:hp")
	var xp_total := int(view[0]) if view is Array and view.size() >= 1 else 0
	var level := int(view[1]) if view is Array and view.size() >= 2 else 1
	return "经验 +%d → 共 %d（Lv.%d）" % [n, xp_total, level]

func _restart() -> String:
	await main.runtime._restart_game()
	return "已从渡口重新开始"

## Move a slime next to a named villager (and re-home it there). A deterministic
## setup for the threat-flee acceptance — the same kind of shortcut as `tp` or
## `time`; the villager still has to notice and run on its own.
func _move_slime(args: PackedStringArray) -> String:
	if args.is_empty():
		return "用法：slime <npc-id>（把一只史莱姆引到村民旁）"
	var npc: Node2D = main.npc_node(args[0])
	if npc == null:
		return "未知 NPC：" + args[0]
	var foe: Node2D = null
	var best := 99999.0
	for node in main.get_tree().get_nodes_in_group("creature"):
		if not is_instance_valid(node):
			continue
		var d: float = node.position.distance_to(npc.position)
		if d < best:
			best = d
			foe = node
	if foe == null:
		return "当前地图没有史莱姆"
	var spot := npc.position + Vector2(26.0, 8.0)
	foe.position = spot
	foe.set("home", spot)
	return "史莱姆已引到 %s 身旁" % npc.display_name

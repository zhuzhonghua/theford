extends Node
## input_router.gd — all keyboard/GUI routing. main.gd only forwards the two
## Godot callbacks here, so new hotkeys or panels never touch the shell.
var main: Node
const PANEL_KEYS := {
	KEY_I: "bag", KEY_J: "quest", KEY_O: "volume",
	KEY_C: "status", KEY_L: "log", KEY_M: "map", KEY_H: "help",
}


func setup(main_node: Node) -> void:
	main = main_node

## ------------------------------------------------------------------ input --

## GM console toggle. `_input` (not `_unhandled_input`) so the key still closes
## the console while its LineEdit has focus.
func handle_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			if main.gm != null:
				# _input runs before gui_input so the key still works with the
				# console's LineEdit focused. Closing gets one stack-wide call.
				if main.gm.is_open:
					main.gm.toggle()
				else:
					Modals.close_all()
					main.gm.toggle()
				main.get_viewport().set_input_as_handled()

func verb_hint() -> String:
	return main._verb_hint

## The HUD bar's buttons go through here; every destination is the same panel
## the hotkey opens, so there is no button-only code path to keep in sync.
func panel_named(name: String) -> Variant:
	return main._panels.get(name, null)

func open_panel(which: String) -> void:
	if main._panels.has(which):
		_toggle_panel(main._panels[which])
		return
	match which:
		"main.mech":
			if main.mech != null:
				main.mech.toggle_visible()
		"save": main.saver.quick_save()
		"load": main.saver.quick_load()
		"main.gm":
			if main.gm != null:
				if main.gm.is_open:
					main.gm.toggle()
				else:
					Modals.close_all()
					main.gm.toggle()

## New panels toggle with their own key; an already-open panel consumes that
## key in modal_input() and closes itself, so this only handles the opening half.
func _toggle_panel(panel: Variant) -> void:
	if panel == null:
		return
	if bool(panel.is_open):
		panel.close()
	elif not Modals.is_modal_open():
		panel.open()

func handle_unhandled(event: InputEvent) -> void:
	if main.model_error != null and main.model_error.is_open:
		main.get_viewport().set_input_as_handled()
		return
	# Open panels own their keys, top of the stack first. A new panel only has
	# to push itself and implement modal_input() — there is no branch to add
	# here, and no close call to add to travel/reload below.
	if Modals.handle_input(event):
		main.get_viewport().set_input_as_handled()
		return
	# System hotkeys stay global; world verbs only when no panel is up.
	if event is InputEventKey and event.pressed and not event.echo:
		var panel_name: String = PANEL_KEYS.get(event.keycode, "")
		if panel_name != "":
			if not Modals.is_modal_open():
				open_panel(panel_name)
			main.get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F1:
			if main.mech != null:
				main.mech.toggle_visible()
			main.get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F5:
			# Fire-and-forget: the file lands on the worker's next batch.
			main.saver.quick_save()
			main.get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F9:
			main.saver.quick_load()
			main.get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F and not Modals.is_modal_open():
			main.runtime._fire_use_action()
			main.get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("interact") and not Modals.is_modal_open():
		# One target wins: the closest villager / sign / clue in front of the
		# main.player. No more "I meant to talk to Lao Wang but got the sign".
		var pick: Dictionary = main.world_sys._e_target()
		var target_id := str(pick.get("id", "")) if pick.has("id") else ""
		if pick.get("kind", "") == "entity" and target_id != "":
			main.runtime._interact_entity(target_id)
			# Quests may track a world target by its entity id. Wait for the
			# verdict and say so out loud — otherwise "按了 E 只出个提示"
			# makes a quest step feel broken even when it advanced.
			var moved: Variant = await Game.call_async("game:quest-target", [target_id])
			var feedback: String = main.runtime._target_feedback(target_id, bool(moved))
			if feedback != "":
				main.runtime._log_line(feedback)
		elif pick.get("kind", "") == "npc":
			var npc: Node2D = pick.get("node") as Node2D
			if npc != null:
				# A `target` objective may point at an NPC (阿笋 in the finale).
				# The dialog opens just as it always does; Scheme decides
				# whether this interaction advances anything.
				main.dialog_ui.open_npc(npc)
				# Fire-and-forget: awaiting this RPC would delay the dialog
				# opening by a worker round-trip and scripts pressing E then a
				# topic would race it. Feedback still arrives via the reply.
				var npc_id := str(npc.get("npc_id"))
				# Quest data may name either the dialogue actor (npc:axun) or
				# the authored clue with the bare id (axun); both are cheap no-ops
				# when they do not match the current objective.
				Game.send("game:quest-target", [npc_id])
				Game.send("game:quest-target", ["npc:" + npc_id])
		main.get_viewport().set_input_as_handled()

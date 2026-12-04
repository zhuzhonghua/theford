extends Sprite2D
## creature.gd — one wild creature body, shared by every species.
##
## Split of responsibilities mirrors the villagers: Scheme owns the creature's
## hp, atk, xp and loot (the data/types.scm row) and decides what a blow or a
## bite means (rules.scm); this script owns the body — which sheet to flap,
## wandering, chasing, keeping to its home range and the bite cadence. That is
## why speed/sight/leash live here: they are geometry, not game rules.
##
## `entity_type` says which species this is: the export default on hand-placed
## instances, set by the layout builder on generated maps. Scheme registers the
## node under that type, so adding a species never edits this script.
##
## It never touches the VM directly except to hand a bite to game:creature-bite.
##
## Behaviour follows the reference creature loop: wander near home, chase a
## player that comes into sight while the creature is still on its leash, bite
## at melee range on a cooldown, and return home if it strays too far.

@export var creature_id := ""
@export var entity_type := "actor/creature/slime"
@export var speed := 28.0        # pixels / second
@export var sight := 64.0        # 4 tiles
@export var leash := 80.0        # 5 tiles from the spawn cell
@export var bite_reach := 18.0   # adjacent
@export var bite_cooldown := 1.4 # ~14 ticks at 10 ticks / minute
## Authored on the generated node from the map's creature spec. Scheme derives
## the scaled hp/atk/xp/loot; here they only affect the name and body speed.
@export var creature_level := 1
@export var affix := "none"

## Filled from the species row on the Scheme side. Body geometry is declared in
## data/types.scm and applied here, so adding a species never edits this script.
var display_name := ""

var main: Node2D
var home := Vector2.ZERO

var _state := "wander"   # wander | chase | return
var _target := Vector2.ZERO
var _pause := 0.0
var _bite_ready_at := 0.0
var _biting := false
var _anim_t := 0.0
## A wall between the creature and the player must not turn a chase into an
## in-place flap. Reuse the villagers' A* grid when the straight axis-step is
## blocked, and keep a short return lock at the leash edge so chase/return
## cannot flip-flop every frame.
var _path := PackedVector2Array()
var _path_step := 0
var _path_for := Vector2.ZERO
var _path_at_msec := 0
var _return_lock_until_msec := 0

func _ready() -> void:
	add_to_group("creature")
	# Short species group keeps "slime" (and any future species) findable
	# without the rest of the code knowing the species list. get_file() is the
	# last "/" segment; get_slice("/", -1) returns "" in Godot 4.
	var species := entity_type.get_file()
	if species != "":
		add_to_group(species)
	# Body geometry comes from the type row, not from these exported defaults.
	# The reply is awaited without blocking: the first frames may run on the
	# defaults, which are the slime's, and then the species values take over.
	var body: Variant = await Game.call_async("game:creature-body", [entity_type])
	if body is Array and body.size() >= 6:
		speed = float(body[0])
		sight = float(body[1])
		leash = float(body[2])
		bite_reach = float(body[3])
		bite_cooldown = float(body[4])
		display_name = str(body[5])
	# The derived row carries the affixed name and a speed multiplier. Stats
	# like hp/xp stay in Scheme's entity registry; only the body-facing fields
	# are applied here. "none" keeps the species' authored speed unchanged.
	var stats: Variant = await Game.call_async("game:creature-stats",
			[entity_type, creature_level, affix])
	if stats is Array and stats.size() >= 6:
		display_name = str(stats[4])
		speed = speed * float(stats[5]) / 100.0
	hframes = 4
	vframes = 4
	home = position
	_target = position

func _process(delta: float) -> void:
	if main == null:
		return
	# A modal panel or the death screen freezes the world, just like player.gd.
	if Modals.is_modal_open() or bool(Game.snapshot.get("game_over", false)):
		_animate(delta, false)
		return
	var player: Node2D = main.player if is_instance_valid(main.player) else null
	if player == null:
		return
	var to_player: Vector2 = player.position - position
	var dist_player: float = to_player.length()
	var from_home: float = position.distance_to(home)

	var now_msec := Time.get_ticks_msec()
	if _return_lock_until_msec > 0 and now_msec >= _return_lock_until_msec:
		_return_lock_until_msec = 0

	if from_home > leash:
		# Hysteresis: once the leash snaps, finish going home instead of
		# re-entering chase the instant one step brings us back inside it.
		if _state != "return":
			_return_lock_until_msec = now_msec + 2000
		_state = "return"
		_target = home
	elif _state == "return":
		if from_home <= 4.0 or _return_lock_until_msec == 0:
			_state = "wander"
		else:
			_target = home
	elif dist_player <= sight:
		_state = "chase"
		_target = player.position
	else:
		_state = "wander"
	if _state != "return":
		_return_lock_until_msec = 0

	if _state == "chase" and dist_player <= bite_reach:
		_try_bite()
		_animate(delta, false)
		return

	if _pause > 0.0:
		_pause -= delta
		_animate(delta, false)
		return
	if _target_settled():
		if _state == "wander":
			_pause = randf_range(0.4, 1.2)
			_target = _wander_point()
		else:
			_animate(delta, false)
			return
	var step := speed * delta if _state == "chase" else speed * 0.6 * delta
	if _state == "wander":
		# Short hops inside the spawn clearing need no path query.
		_path.clear()
		if not _move_towards(_target, step):
			_pause = 0.3
			_target = _wander_point()
		_animate(delta, true)
		return

	# Chase/return may run into the wall ring around a door. Axis-stepping
	# straight at the player would slide against it forever and flap in place,
	# so follow the same A* grid the villagers use; refresh it as the player
	# moves or when a waypoint turns out to be blocked.
	var need_path := _path.is_empty() \
			or _path_for.distance_squared_to(_target) > 144.0 \
			or now_msec - _path_at_msec > 400
	if need_path and main.nav != null:
		_path = main.nav._path_between(_target, position)
		_path_step = 0
		_path_for = _target
		_path_at_msec = now_msec
	if not _path.is_empty():
		while _path_step < _path.size() - 1 \
				and position.distance_to(_path[_path_step]) <= 2.0:
			_path_step += 1
		if not _move_towards(_path[_path_step], step):
			_pause = 0.2
			_path.clear()
		_animate(delta, true)
		return
	if not _move_towards(_target, step):
		_pause = 0.3
		_target = _wander_point()
	_animate(delta, true)

func _target_settled() -> bool:
	return position.distance_to(_target) <= 1.0

## A random walkable cell within two tiles of home. Keeps the creature near
## its spawn without Scheme ever learning a coordinate.
func _wander_point() -> Vector2:
	for _i in range(12):
		var cell := Vector2i(floori(home.x / 16.0), floori(home.y / 16.0))
		cell += Vector2i(randi_range(-2, 2), randi_range(-2, 2))
		var p := Vector2(cell.x * 16.0 + 8.0, cell.y * 16.0 + 8.0)
		if p.distance_to(home) <= leash and main.world_sys.is_walkable(p):
			return p
	return home

## Axis-separated step, the same "read before write" walkability the player
## uses. Returns false when neither axis could advance.
func _move_towards(goal: Vector2, amount: float) -> bool:
	var delta: Vector2 = goal - position
	if delta.length_squared() < 0.001:
		return false
	var moved := false
	if absf(delta.x) >= absf(delta.y):
		moved = _try_axis(Vector2(signf(delta.x) * amount, 0.0))
		moved = _try_axis(Vector2(0.0, signf(delta.y) * amount)) or moved
	else:
		moved = _try_axis(Vector2(0.0, signf(delta.y) * amount))
		moved = _try_axis(Vector2(signf(delta.x) * amount, 0.0)) or moved
	return moved

func _try_axis(disp: Vector2) -> bool:
	if disp == Vector2.ZERO:
		return false
	var next := position + disp
	if main.world_sys.is_walkable(next):
		position = next
		return true
	return false

func _try_bite() -> void:
	if _biting or Time.get_ticks_msec() < _bite_ready_at:
		return
	_biting = true
	_bite_ready_at = Time.get_ticks_msec() + int(bite_cooldown * 1000.0)
	var effects: Variant = await Game.call_async(
			"game:creature-bite", [creature_id, "player"])
	_biting = false
	main.runtime._apply_effects(effects)
	# Hurt / death live in Scheme; pull the fresh health into the snapshot.
	Game.send("game:hp")

func _animate(delta: float, moving: bool) -> void:
	if moving:
		_anim_t += delta * 8.0
		frame = int(_anim_t) % 16
	else:
		_anim_t = 0.0
		frame = 0

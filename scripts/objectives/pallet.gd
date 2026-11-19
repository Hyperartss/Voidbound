class_name Pallet
extends MapObject
## A wooden pallet standing beside a gap. A survivor in the gap holds E to throw
## it down: a killer under it is stunned. Down, it blocks the gap: survivors
## vault it, the killer has to break it.

enum { UP, DOWN, BROKEN }

const WOOD := Color(0.45, 0.32, 0.2)

var state := UP
var _pivot: Node3D
var _fall := 0.0          # 0 = standing, 1 = down (animated)


func _ready() -> void:
	add_to_group("pallets")
	# the board turns down from its hinge on the +X side of the gap
	_pivot = Node3D.new()
	_pivot.position = Vector3(1.25, 0, 0)
	add_child(_pivot)
	var board := Node3D.new()
	board.position = Vector3(-1.25, 0, 0)
	_pivot.add_child(board)
	for y in [0.15, 0.55, 0.95]:
		add_box(Vector3(2.3, 0.22, 0.06), Vector3(0, y, 0.05), WOOD, board)
	for x in [-1.0, 0.0, 1.0]:
		add_box(Vector3(0.12, 1.1, 0.1), Vector3(x, 0.55, -0.03), WOOD.darkened(0.25), board)
	add_solid(Vector3(2.3, 1.1, 0.3), Vector3(0, 0.55, 0))
	set_solid(false)
	use_style("pallet")
	_show(true)


func survivor_action(s) -> Dictionary:
	match state:
		UP:
			if near(s.global_position, 1.2, 0.9):
				return {"kind": "drop", "time": Game.PALLET_DROP_TIME, "prio": 2}
		DOWN:
			if near(s.global_position, 1.2, 1.5, 0.25):
				return {"kind": "vault", "time": 0.0, "prio": 2}
	return {}


func killer_action(_k) -> Dictionary:
	if state == DOWN and near(_k.global_position, 1.4, 1.7):
		return {"kind": "break", "time": Game.PALLET_BREAK_TIME, "prio": 1}
	return {}


func finish(actor, kind: String) -> void:
	match kind:
		"drop":
			if state != UP:
				return
			state = DOWN
			set_solid(true)
			m().play_sound_at(global_position, "pallet", 0.0)
			# whoever stands under it is pushed out to their side; the killer is stunned
			for a in m().actors:
				var l := local(a.global_position)
				if absf(l.x) > 1.3 or absf(l.z) > 0.7 or absf(l.y) > 1.5 or not a.free_moving():
					continue
				var side := 1.0 if l.z >= 0.0 else -1.0
				var out: Vector3 = global_transform * Vector3(l.x, 0, side * 0.85)
				a.teleport(Vector3(out.x, a.global_position.y, out.z))
				if a is Killer:
					a.stun(Game.PALLET_STUN, "pallet")
					actor.score.pallet_stuns += 1
					m().feed("%s stunned %s with a pallet!" % [actor.display_name, a.display_name])
					actor.perk_event("pallet_stun", {"killer": a})
		"break":
			if state != DOWN:
				return
			state = BROKEN
			set_solid(false)
			actor.stats.breaks += 1
			m().play_sound_at(global_position, "break", 0.0)
			m().fx_burst(global_position + Vector3.UP * 0.6, WOOD)


func blocks_path() -> bool:
	return state == DOWN


func pass_half_width() -> float:
	return 1.15


func snap_state() -> int:
	return state


func apply_state(v: int) -> void:
	if v != state:
		state = v
		set_solid(state == DOWN)


func _process(delta: float) -> void:
	var goal := 1.0 if state == DOWN else 0.0
	if state == BROKEN:
		_show(false)
		return
	_fall = move_toward(_fall, goal, delta * 4.0)
	# standing: tipped up on its hinge, leaning on the side of the gap
	_pivot.rotation.z = lerpf(-PI * 0.46, 0.0, _fall)
	if look:
		look.set_amount("fall", _fall)


func _show(on: bool) -> void:
	if _pivot:
		_pivot.visible = on
	if look:
		look.visible = on

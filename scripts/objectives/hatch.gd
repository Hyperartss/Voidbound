class_name Hatch
extends MapObject
## The hatch. Hidden until only one survivor is left, then it opens: that
## survivor can jump in and escape. The killer can slam it shut, which powers
## the exit gates. One hatch spot per match is picked at random.

enum { HIDDEN, OPEN, CLOSED }

var state := HIDDEN
var _lid: Node3D
var _glow: OmniLight3D
var _frame: Node3D


func _ready() -> void:
	add_to_group("hatches")
	_frame = Node3D.new()
	add_child(_frame)
	for p in [[Vector3(1.2, 0.08, 0.1), Vector3(0, 0.04, 0.55)], [Vector3(1.2, 0.08, 0.1), Vector3(0, 0.04, -0.55)],
			[Vector3(0.1, 0.08, 1.2), Vector3(0.55, 0.04, 0)], [Vector3(0.1, 0.08, 1.2), Vector3(-0.55, 0.04, 0)]]:
		add_box(p[0], p[1], Color(0.25, 0.25, 0.27), _frame, 0.5)
	add_box(Vector3(1.0, 0.02, 1.0), Vector3(0, 0.005, 0), Color(0.02, 0.02, 0.03), _frame)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.06, 0.5)
	_frame.add_child(_lid)
	add_box(Vector3(1.0, 0.05, 1.0), Vector3(0, 0, -0.5), Color(0.35, 0.33, 0.3), _lid, 0.5)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.6, 0.8, 1.0)
	_glow.omni_range = 4.0
	_glow.light_energy = 1.2
	_glow.position = Vector3(0, 0.4, 0)
	add_child(_glow)
	use_style("hatch")
	_apply()


func reveal() -> void:
	if state == HIDDEN:
		state = OPEN
		_apply()


func approach_points() -> Array:
	return [Vector3(0, 0, -0.5), Vector3(0, 0, 0.5), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0)]


func survivor_action(s) -> Dictionary:
	if state == OPEN and near(s.global_position, 0.9, 0.9):
		return {"kind": "jump", "time": Game.HATCH_JUMP_TIME, "prio": 0}
	return {}


func killer_action(k) -> Dictionary:
	if state == OPEN and not k.is_carrying() and near(k.global_position, 1.3, 1.3):
		return {"kind": "close", "time": Game.HATCH_CLOSE_TIME, "prio": 0}
	return {}


func finish(actor, kind: String) -> void:
	match kind:
		"jump":
			if state == OPEN:
				m().feed("%s jumped into the hatch!" % actor.display_name)
				actor.escape()
		"close":
			if state == OPEN:
				state = CLOSED
				_apply()
				m().on_hatch_closed()


func snap_state() -> int:
	return state


func apply_state(v: int) -> void:
	if v != state:
		state = v
		_apply()


func _apply() -> void:
	_frame.visible = state != HIDDEN
	_glow.visible = state == OPEN
	_lid.rotation.x = 1.9 if state == OPEN else 0.0
	if look:
		look.visible = state != HIDDEN
		look.set_amount("open", 1.0 if state == OPEN else 0.0)

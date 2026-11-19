class_name Locker
extends MapObject
## A locker. A survivor holds E at its door to hide inside (and again to come
## out). The killer can open it: whoever is hiding there is grabbed and carried.

const METAL := Color(0.32, 0.36, 0.38)

var occupant = null        # Survivor (host)
var occupied := false      # replicated
var _door: Node3D
var _door_t := 0.0         # seconds the door stays open (visual)


func _ready() -> void:
	add_to_group("lockers")
	add_box(Vector3(1.0, 2.1, 0.08), Vector3(0, 1.05, 0.31), METAL)       # back
	for x in [-0.48, 0.48]:
		add_box(Vector3(0.05, 2.1, 0.66), Vector3(x, 1.05, 0), METAL)     # sides
	add_box(Vector3(1.0, 0.06, 0.66), Vector3(0, 2.1, 0), METAL)          # top
	add_box(Vector3(1.0, 0.06, 0.66), Vector3(0, 0.03, 0), METAL)         # floor
	_door = Node3D.new()
	_door.position = Vector3(-0.48, 0, -0.33)
	add_child(_door)
	add_box(Vector3(0.96, 2.05, 0.04), Vector3(0.48, 1.05, 0), METAL.lightened(0.08), _door)
	for y in [1.7, 1.78, 1.86]:
		add_box(Vector3(0.6, 0.03, 0.02), Vector3(0.48, y, -0.03), METAL.darkened(0.4), _door)
	add_solid(Vector3(1.0, 2.1, 0.7), Vector3(0, 1.05, 0))
	use_style("locker")


## Where a hidden survivor stands.
func inside_point() -> Vector3:
	return global_transform * Vector3(0, 0.05, 0.02)


## Where they step out to.
func exit_point() -> Vector3:
	var p: Vector3 = global_transform * Vector3(0, 0, -0.95)
	return m().snap_to_nav(p, p) if m() else p


func approach_points() -> Array:
	return [Vector3(0, 0, -0.8)]


func _front(p: Vector3) -> bool:
	var l := local(p)
	return absf(l.x) < 0.7 and l.z < -0.2 and l.z > -1.4 and absf(l.y) < 1.6


func survivor_action(s) -> Dictionary:
	if s.hidden_in() == self:
		return {"kind": "leave", "time": Game.LOCKER_EXIT_TIME, "prio": 0}
	if not occupied and occupant == null and not s.is_hidden() and _front(s.global_position):
		return {"kind": "hide", "time": Game.LOCKER_ENTER_TIME, "prio": 3}
	return {}


func killer_action(k) -> Dictionary:
	if not k.is_carrying() and _front(k.global_position):
		return {"kind": "search", "time": Game.LOCKER_SEARCH_TIME, "prio": 1}
	return {}


func finish(actor, kind: String) -> void:
	_door_t = 0.6
	match kind:
		"hide":
			if occupant == null:
				actor.enter_locker(self)
		"leave":
			actor.leave_locker()
		"search":
			if occupant:
				var s = occupant
				s.leave_locker()
				actor.carried = s
				s.pick_up(actor)
				m().feed("%s pulled %s out of a locker!" % [actor.display_name, s.display_name])
	occupied = occupant != null


func snap_state() -> int:
	return int(occupant != null) | (int(_door_t > 0.0) << 1)


func apply_state(v: int) -> void:
	occupied = v & 1 != 0
	if v & 2 != 0:
		_door_t = maxf(_door_t, 0.2)


func _process(delta: float) -> void:
	_door_t = maxf(0.0, _door_t - delta)
	_door.rotation.y = lerp_angle(_door.rotation.y, 1.9 if _door_t > 0.0 else 0.0, clampf(delta * 12.0, 0, 1))
	if look:
		look.set_amount("door", _door.rotation.y / 1.9)

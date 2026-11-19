class_name VaultWindow
extends MapObject
## A window: a low wall in a frame. Survivors vault it (fast when sprinting, and
## loud), the killer climbs through slowly. Build the wall around it yourself.

const FRAME := Color(0.33, 0.27, 0.22)
const WALL := Color(0.42, 0.4, 0.38)


func _ready() -> void:
	add_to_group("windows")
	add_box(Vector3(1.7, 0.95, 0.35), Vector3(0, 0.475, 0), WALL)
	add_box(Vector3(1.85, 0.08, 0.42), Vector3(0, 0.97, 0), FRAME)
	for x in [-0.95, 0.95]:
		add_box(Vector3(0.2, 2.5, 0.38), Vector3(x, 1.25, 0), FRAME)
	add_box(Vector3(2.1, 0.25, 0.38), Vector3(0, 2.45, 0), FRAME)
	add_solid(Vector3(1.7, 0.95, 0.35), Vector3(0, 0.475, 0))
	for x in [-0.95, 0.95]:
		add_solid(Vector3(0.2, 2.5, 0.38), Vector3(x, 1.25, 0))
	add_solid(Vector3(2.1, 0.25, 0.38), Vector3(0, 2.45, 0))
	use_style("window")


func survivor_action(s) -> Dictionary:
	if near(s.global_position, 0.8, 1.3, 0.15):
		return {"kind": "vault", "time": 0.0, "prio": 2}
	return {}


func killer_action(k) -> Dictionary:
	if not k.is_carrying() and near(k.global_position, 0.8, 1.5, 0.15):
		return {"kind": "vault", "time": 0.0, "prio": 2}
	return {}


func blocks_path() -> bool:
	return true


func pass_half_width() -> float:
	return 0.8

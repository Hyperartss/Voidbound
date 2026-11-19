class_name Chest
extends MapObject
## A chest. A survivor holds E to search it and comes away with a random chip
## (it replaces the one they carry). Each chest opens once.

const WOOD := Color(0.4, 0.26, 0.14)
const BAND := Color(0.55, 0.48, 0.3)

var opened := false
var _lid: Node3D


func _ready() -> void:
	add_to_group("chests")
	add_box(Vector3(1.1, 0.5, 0.65), Vector3(0, 0.25, 0), WOOD)
	for x in [-0.42, 0.42]:
		add_box(Vector3(0.06, 0.52, 0.67), Vector3(x, 0.26, 0), BAND, null, 0.4)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.5, 0.32)
	add_child(_lid)
	add_box(Vector3(1.1, 0.14, 0.65), Vector3(0, 0.07, -0.32), WOOD.lightened(0.08), _lid)
	add_box(Vector3(0.14, 0.12, 0.04), Vector3(0, 0.0, -0.66), BAND, _lid, 0.4)
	add_solid(Vector3(1.1, 0.64, 0.65), Vector3(0, 0.32, 0))
	use_style("chest")


func approach_points() -> Array:
	return [Vector3(0, 0, -0.8), Vector3(0, 0, 0.8), Vector3(0.95, 0, 0), Vector3(-0.95, 0, 0)]


func survivor_action(s) -> Dictionary:
	if not opened and near(s.global_position, 1.1, 1.0):
		return {"kind": "search", "time": Game.CHEST_TIME, "prio": 3}
	return {}


func finish(actor, kind: String) -> void:
	if kind != "search" or opened:
		return
	opened = true
	actor.score.chests += 1
	m().give_random_item(actor)


func snap_state() -> int:
	return int(opened)


func apply_state(v: int) -> void:
	opened = v != 0


func _process(delta: float) -> void:
	_lid.rotation.x = lerpf(_lid.rotation.x, 1.6 if opened else 0.0, clampf(delta * 6.0, 0, 1))
	if look:
		look.set_amount("lid", _lid.rotation.x / 1.6)

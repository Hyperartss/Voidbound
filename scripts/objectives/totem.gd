class_name Totem
extends MapObject
## A totem: a skull on a bundle of bones with candles. Survivors hold E to
## cleanse it. Killer perks hear about it (perk event "totem_cleansed").

const BONE := Color(0.82, 0.78, 0.66)

var cleansed := false
var _light: OmniLight3D
var _flames: Array = []


func _ready() -> void:
	add_to_group("totems")
	for i in 5:
		var a := TAU * i / 5.0
		var b := add_box(Vector3(0.06, 0.7, 0.06), Vector3(cos(a) * 0.12, 0.3, sin(a) * 0.12), BONE)
		b.rotation = Vector3(sin(a) * 0.35, 0, cos(a) * 0.35)
	var skull := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.27
	skull.mesh = sm
	skull.position = Vector3(0, 0.75, 0)
	skull.material_override = Game.make_mat(BONE)
	add_child(skull)
	for x in [-0.06, 0.06]:
		add_box(Vector3(0.05, 0.05, 0.02), Vector3(x, 0.77, -0.135), Color(0.05, 0.03, 0.03))
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var p := Vector3(cos(a) * 0.38, 0.0, sin(a) * 0.38)
		add_box(Vector3(0.06, 0.18, 0.06), p + Vector3(0, 0.09, 0), Color(0.9, 0.88, 0.8))
		var f := add_box(Vector3(0.03, 0.05, 0.03), p + Vector3(0, 0.21, 0), Color(1.0, 0.6, 0.2))
		f.material_override = Game.make_mat(Color(1.0, 0.6, 0.2), 3.0)
		_flames.append(f)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.3)
	_light.omni_range = 3.5
	_light.light_energy = 0.8
	_light.position = Vector3(0, 0.5, 0)
	add_child(_light)
	use_style("totem")
	if look:
		look.set_on("lit", true)


func approach_points() -> Array:
	return [Vector3(0, 0, -0.65), Vector3(0, 0, 0.65), Vector3(0.65, 0, 0), Vector3(-0.65, 0, 0)]


func survivor_action(s) -> Dictionary:
	if not cleansed and near(s.global_position, 1.0, 1.0):
		return {"kind": "cleanse", "time": Game.TOTEM_TIME, "prio": 3}
	return {}


func finish(actor, kind: String) -> void:
	if kind != "cleanse" or cleansed:
		return
	cleansed = true
	actor.score.totems += 1
	m().feed("%s cleansed a totem." % actor.display_name)
	if m().killer:
		m().killer.perk_event("totem_cleansed", {"totem": self, "by": actor})
	_lit(false)


func snap_state() -> int:
	return int(cleansed)


func apply_state(v: int) -> void:
	if (v != 0) != cleansed:
		cleansed = v != 0
		_lit(not cleansed)


func _lit(on: bool) -> void:
	_light.visible = on
	if look:
		look.set_on("lit", on)
		if look.style.hide_builtin:
			return              # the model has its own candles
	for f in _flames:
		(f as Node3D).visible = on

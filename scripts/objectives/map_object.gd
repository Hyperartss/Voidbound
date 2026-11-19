class_name MapObject
extends Node3D
## Base for the smaller DBD map pieces: pallets, windows, lockers, chests,
## totems and the hatch. Each one says what a survivor or the killer standing
## next to it can do (survivor_action / killer_action); the actor holds E and,
## when the time is up, calls finish(). The host runs the rules; clients mirror
## snap_state().
##
## Local frame of every piece: it faces -Z (the marker's arrow). Pallets and
## windows are passed through along Z: you vault from one side (z > 0) to the
## other (z < 0) or back.

var index := 0
var _body: StaticBody3D
## The model and animations from the Workshop's OBJECTS tab (null = built-in look).
var look: ObjectLook = null
var _builtin := []        # the built-in look's meshes (hidden when there's a model)


func m():
	return Game.current_match


## {"kind", "time", "prio"} for a survivor here, or {}.
func survivor_action(_s) -> Dictionary:
	return {}


## {"kind", "time", "prio"} for the killer here, or {}.
func killer_action(_k) -> Dictionary:
	return {}


## Host: an action of `kind` has finished.
func finish(_actor, _kind: String) -> void:
	pass


## True when it stands in the way (bots vault it or break it instead of walking into it).
func blocks_path() -> bool:
	return false


## Half the width of the gap a pallet / window is passed through (local X).
func pass_half_width() -> float:
	return 0.0


## Bots: where to stand to use this, in its own frame (best first). They try the
## ones that are open floor and walk the last bit straight at it.
func approach_points() -> Array:
	return [Vector3(0, 0, -0.85), Vector3(0, 0, 0.85), Vector3(0.9, 0, 0), Vector3(-0.9, 0, 0)]


func snap_state() -> int:
	return 0


func apply_state(_v: int) -> void:
	pass


# ---------------------------------------------------------------- helpers
## `p` in this piece's frame.
func local(p: Vector3) -> Vector3:
	return global_transform.affine_inverse() * p


## In reach: within half-widths (x, z) of the piece's middle, at about the same height.
func near(p: Vector3, half_x: float, half_z: float, z_min := 0.0) -> bool:
	var l := local(p)
	return absf(l.x) <= half_x and absf(l.z) <= half_z and absf(l.z) >= z_min and absf(l.y) < 1.6


## The other side of a pallet / window from `p`, `depth` metres out.
func vault_target(p: Vector3, depth: float) -> Vector3:
	var l := local(p)
	var side := -1.0 if l.z >= 0.0 else 1.0
	var t: Vector3 = global_transform * Vector3(clampf(l.x, -0.5, 0.5), 0.0, side * depth)
	return Vector3(t.x, p.y, t.z)


func add_box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null, rough := 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = Game.make_mat(color, 0.0, rough)
	(parent if parent else self).add_child(mi)
	_builtin.append(mi)
	return mi


## Swap in the model made for this kind in the Workshop, if there is one.
## Call at the end of _ready, once the built-in look is built.
func use_style(kind: String) -> void:
	look = ObjectLook.attach(self, kind, _builtin)


## A solid box the actors bump into (layer: world).
func add_solid(size: Vector3, pos: Vector3) -> CollisionShape3D:
	if _body == null:
		_body = StaticBody3D.new()
		_body.collision_layer = Game.L_WORLD
		_body.collision_mask = 0
		add_child(_body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	_body.add_child(cs)
	return cs


func set_solid(on: bool) -> void:
	if _body:
		_body.collision_layer = Game.L_WORLD if on else 0

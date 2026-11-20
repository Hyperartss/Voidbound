class_name LobbyWheel
extends Node3D
## The casino's own roulette wheel.
##
## In the room model the wheel is painted on a flat 28-inch disc lying in the
## roulette table near the middle of the floor (mesh `__auto_3`, art in
## `casino_tex/__auto_3.png`). This lifts those triangles out of the room mesh
## into a pivot of their own - put back exactly where they were - so the painted
## wheel can really turn when the host spins for the map.

signal landed()

## Disc centre and size in the model's own units (SketchUp Z-up inches).
const DISC_CENTRE := Vector3(-755.2, -13.9, -235.3)
const DISC_R := 14.5
## Where the wheel art sits in the 1024² atlas (Godot's UVs are flipped in V,
## so both readings are accepted).
const DISC_UV := Vector2(0.771, 0.532)
const DISC_UV_R := 0.150
## The ball: an ivory sphere that runs the other way round the rim, hops a few
## times and drops into the outer track as the wheel stops.
const BALL_R := 0.65
const BALL_Z := 1.2
const BALL_START_R := DISC_R * 0.98
const BALL_END_R := DISC_R * 0.72

var found := false
var _spinner: Node3D
var _ball: Node3D
var _ball_angle := 0.0
var _ball_tween: Tween
var _turning := false


func is_turning() -> bool:
	return _turning


## Cuts the wheel out of the room mesh under `casino` and parents it to a pivot.
func build(casino: Node3D) -> void:
	found = false
	var mi := _room_mesh(casino)
	if mi == null:
		push_warning("[LobbyWheel] room mesh not found")
		return
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs = arrays[Mesh.ARRAY_TEX_UV]
	if uvs == null:
		push_warning("[LobbyWheel] room mesh has no UVs")
		return
	# the SketchUp export is a triangle soup without an index buffer; Number each
	# vertex so both halves can be rebuilt as normal indexed surfaces.
	var ii: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if ii.is_empty():
		ii.resize(verts.size())
		for i in verts.size():
			ii[i] = i
	var wheel_idx := PackedInt32Array()
	var room_idx := PackedInt32Array()
	for t in range(0, ii.size() - 2, 3):
		var a := ii[t]
		var b := ii[t + 1]
		var c := ii[t + 2]
		var target := wheel_idx if _on_art(a, b, c, uvs, verts) else room_idx
		target.append(a)
		target.append(b)
		target.append(c)
	if wheel_idx.size() < 300:
		push_warning("[LobbyWheel] painted wheel not found (%d triangles)" % (wheel_idx.size() / 3))
		return
	var mat := mi.mesh.surface_get_material(0)
	# the room keeps every triangle that is not the wheel
	var room_arrays := arrays.duplicate(true)
	room_arrays[Mesh.ARRAY_INDEX] = room_idx
	var room_mesh := ArrayMesh.new()
	room_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, room_arrays)
	room_mesh.surface_set_material(0, mat)
	mi.mesh = room_mesh
	# the wheel becomes its own mesh, centred on the pivot
	var wheel_arrays := arrays.duplicate(true)
	wheel_arrays[Mesh.ARRAY_INDEX] = wheel_idx
	var wv: PackedVector3Array = wheel_arrays[Mesh.ARRAY_VERTEX]
	for i in wv.size():
		wv[i] = wv[i] - DISC_CENTRE
	wheel_arrays[Mesh.ARRAY_VERTEX] = wv
	var wheel_mesh := ArrayMesh.new()
	wheel_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wheel_arrays)
	wheel_mesh.surface_set_material(0, mat)
	transform = Transform3D(casino.transform.basis, casino.transform * DISC_CENTRE)
	_spinner = Node3D.new()
	add_child(_spinner)
	var node := MeshInstance3D.new()
	node.mesh = wheel_mesh
	_spinner.add_child(node)
	_make_ball()
	found = true


## Turns the wheel a few times and eases to a stop. The lobby names the winner.
func spin(turns := 4.0, duration := 3.2) -> void:
	if _spinner == null or _turning:
		return
	_turning = true
	var target: float = _spinner.rotation.z + turns * TAU + randf_range(0.0, TAU)
	var tw := create_tween()
	var turn := tw.tween_property(_spinner, "rotation:z", target, duration)
	turn.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_spin_ball(turns, duration)
	tw.tween_callback(func() -> void:
		_turning = false
		landed.emit())


# ---------------------------------------------------------------- internals
## The ivory ball sitting in the pivot, on the disc's plane.
func _make_ball() -> void:
	_ball = Node3D.new()
	add_child(_ball)
	var node := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = BALL_R
	sphere.height = BALL_R * 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	node.mesh = sphere
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.96, 0.94, 0.88)
	m.roughness = 0.22
	m.emission_enabled = true
	m.emission = Color(1.0, 0.96, 0.85)
	m.emission_energy_multiplier = 0.4
	node.material_override = m
	_ball.add_child(node)
	_place_ball(0.0, BALL_START_R)


func _place_ball(angle: float, radius: float) -> void:
	if _ball == null:
		return
	_ball.position = Vector3(cos(angle) * radius, sin(angle) * radius, BALL_Z)


## The ball keeps its own orbit: the disc turns one way, the ball the other.
func _spin_ball(turns: float, duration: float) -> void:
	if _ball == null:
		return
	if _ball_tween != null and _ball_tween.is_valid():
		_ball_tween.kill()
	var from := _ball_angle
	var to := from - turns * 1.5 * TAU - randf_range(0.3, 1.8)
	var hops := randf_range(4.0, 6.0)
	_ball_tween = create_tween()
	_ball_tween.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_ball_tween.tween_method(func(k: float) -> void:
		_ball_angle = lerpf(from, to, k)
		var drop := lerpf(BALL_START_R, BALL_END_R, k)
		var hop: float = absf(sin(k * PI * hops)) * (1.0 - k) * 0.6
		_place_ball(_ball_angle, drop + hop), 0.0, 1.0, duration)


## The mesh instance that carries the room's `__auto_3` texture (the wheel art).
func _room_mesh(casino: Node3D) -> MeshInstance3D:
	var by_name: MeshInstance3D = null
	for n in casino.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		# the surface that carries the wheel art (careful: __auto_34 is another one)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null and m.resource_name == "__auto_3":
				return mi
		if by_name == null and (mi.name == "__auto_3_0" or mi.name.begins_with("__auto_3_")):
			by_name = mi
	return by_name


func _on_art(a: int, b: int, c: int, uvs, verts: PackedVector3Array) -> bool:
	var flipped := Vector2(DISC_UV.x, 1.0 - DISC_UV.y)
	for i in [a, b, c]:
		var p: Vector2 = uvs[i]
		if p.distance_to(DISC_UV) > DISC_UV_R and p.distance_to(flipped) > DISC_UV_R:
			return false
	# a painted disc, not some big surface the atlas happens to stretch over
	var longest := maxf(verts[a].distance_to(verts[b]), verts[b].distance_to(verts[c]))
	longest = maxf(longest, verts[a].distance_to(verts[c]))
	if longest > 12.0:
		return false
	var centre: Vector3 = (verts[a] + verts[b] + verts[c]) / 3.0
	var flat := Vector2(centre.x - DISC_CENTRE.x, centre.y - DISC_CENTRE.y).length()
	return flat < DISC_R and absf(centre.z - DISC_CENTRE.z) < 3.0

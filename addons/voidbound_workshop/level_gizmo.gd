@tool
extends Node3D
## The level editor's transform gizmo: arrows to move (plus a square to slide
## along the floor), rings to turn, and cube-tipped handles to resize. Drawn on
## top of everything and kept the same size on screen. The level editor does
## the dragging; this draws the handles and says which one is under the mouse.

const AX := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const COL := [Color(0.95, 0.3, 0.3), Color(0.45, 0.9, 0.35), Color(0.35, 0.6, 1.0)]
const HOT := Color(1.0, 0.9, 0.3)
const SIZE_ON_SCREEN := 0.16       # gizmo length as a share of the distance to the camera

var mode := "move"                 # move / rotate / scale
var target: Node3D
var cam: Camera3D
var allow_scale := true
var yaw_only := false              # spots only turn around Y
var hover := ""
var _parts := {}                   # handle id -> [MeshInstance3D...]
var _mats := {}


func _ready() -> void:
	_build()


func set_mode(m: String) -> void:
	mode = m
	_build()


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.render_priority = 120
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _add(id: String, mesh: Mesh, xf: Transform3D, c: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = _mat(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if not _parts.has(id):
		_parts[id] = []
		_mats[id] = c
	_parts[id].append(mi)


## Turn a mesh made along +Y to point along `axis`.
static func _along(axis: Vector3) -> Basis:
	if axis == Vector3.UP:
		return Basis.IDENTITY
	if axis == Vector3.RIGHT:
		return Basis(Vector3.BACK, -PI * 0.5)
	return Basis(Vector3.RIGHT, PI * 0.5)


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_parts.clear()
	_mats.clear()
	var names := ["x", "y", "z"]
	match mode:
		"move":
			for i in 3:
				if yaw_only and i == 1:
					continue
				var b := _along(AX[i])
				var shaft := CylinderMesh.new()
				shaft.top_radius = 0.018
				shaft.bottom_radius = 0.018
				shaft.height = 0.95
				_add("m" + names[i], shaft, Transform3D(b, AX[i] * 0.6), COL[i])
				var tip := CylinderMesh.new()
				tip.top_radius = 0.0
				tip.bottom_radius = 0.07
				tip.height = 0.22
				_add("m" + names[i], tip, Transform3D(b, AX[i] * 1.18), COL[i])
			var q := QuadMesh.new()
			q.size = Vector2(0.26, 0.26)
			_add("pxz", q, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.38, 0, 0.38)), Color(1.0, 0.85, 0.3, 0.55))
		"rotate":
			for i in 3:
				if yaw_only and i != 1:
					continue
				var t := TorusMesh.new()
				t.inner_radius = 0.96
				t.outer_radius = 1.0
				t.rings = 48
				t.ring_segments = 6
				_add("r" + names[i], t, Transform3D(_along(AX[i]), Vector3.ZERO), COL[i])
		"scale":
			if not allow_scale:
				return
			for i in 3:
				var b2 := _along(AX[i])
				var shaft2 := CylinderMesh.new()
				shaft2.top_radius = 0.016
				shaft2.bottom_radius = 0.016
				shaft2.height = 0.95
				_add("s" + names[i], shaft2, Transform3D(b2, AX[i] * 0.6), COL[i])
				var cube := BoxMesh.new()
				cube.size = Vector3.ONE * 0.12
				_add("s" + names[i], cube, Transform3D(Basis.IDENTITY, AX[i] * 1.12), COL[i])
			var mid := BoxMesh.new()
			mid.size = Vector3.ONE * 0.16
			_add("su", mid, Transform3D(), Color(0.9, 0.9, 0.9))
	_paint()


## World units per gizmo unit (keeps it the same size on screen).
func unit() -> float:
	if cam == null or target == null:
		return 1.0
	return maxf(0.05, cam.global_position.distance_to(target.global_position) * SIZE_ON_SCREEN)


## The axes the handles use: the world's for moving / turning, the thing's own for resizing.
func axes() -> Array:
	if mode == "scale" and target:
		var b := target.global_basis.orthonormalized()
		return [b.x, b.y, b.z]
	return AX


func refresh() -> void:
	visible = target != null and is_instance_valid(target) and target.is_inside_tree() and cam != null
	if not visible:
		return
	var u := unit()
	var b := Basis.IDENTITY
	if mode == "scale":
		b = target.global_basis.orthonormalized()
	global_transform = Transform3D(b.scaled(Vector3.ONE * u), target.global_position)


func set_hover(id: String) -> void:
	if id == hover:
		return
	hover = id
	_paint()


func _paint() -> void:
	for id in _parts:
		for mi in _parts[id]:
			var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
			m.albedo_color = HOT if id == hover else _mats[id]


## The handle under the mouse ("" = none). Hit-testing is done on screen.
func hit(screen: Vector2) -> String:
	if not visible or cam == null:
		return ""
	var best := ""
	var bd := 11.0
	var o := global_position
	var u := unit()
	var ax := axes()
	var names := ["x", "y", "z"]
	for id in _parts:
		var d := INF
		match id[0]:
			"m", "s":
				if id == "su":
					d = _screen_dist_point(o, screen) - 4.0
				else:
					var i := names.find(id.substr(1, 1))
					d = _screen_dist_segment(o + ax[i] * u * 0.15, o + ax[i] * u * 1.3, screen)
			"p":
				var c := [Vector3(0.25, 0, 0.25), Vector3(0.51, 0, 0.25), Vector3(0.51, 0, 0.51), Vector3(0.25, 0, 0.51)]
				var poly := PackedVector2Array()
				for p in c:
					if cam.is_position_behind(o + p * u):
						poly.clear()
						break
					poly.append(cam.unproject_position(o + p * u))
				if poly.size() == 4 and Geometry2D.is_point_in_polygon(screen, poly):
					d = 0.0
			"r":
				var axis: Vector3 = AX[names.find(id.substr(1, 1))]
				var e1 := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
				var e2 := axis.cross(e1).normalized()
				var prev := Vector3.INF
				for k in 49:
					var a := TAU * k / 48.0
					var p2 := o + (e1 * cos(a) + e2 * sin(a)) * u * 0.98
					if prev != Vector3.INF:
						d = minf(d, _screen_dist_segment(prev, p2, screen))
					prev = p2
		if d < bd:
			bd = d
			best = id
	return best


func _screen_dist_point(p: Vector3, screen: Vector2) -> float:
	if cam.is_position_behind(p):
		return INF
	return cam.unproject_position(p).distance_to(screen)


func _screen_dist_segment(a: Vector3, b: Vector3, screen: Vector2) -> float:
	if cam.is_position_behind(a) or cam.is_position_behind(b):
		return INF
	var a2 := cam.unproject_position(a)
	var b2 := cam.unproject_position(b)
	return Geometry2D.get_closest_point_to_segment(screen, a2, b2).distance_to(screen)

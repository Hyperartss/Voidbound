@tool
extends EditorNode3DGizmoPlugin
## Draws the match spots in the 3D view: survivor / killer spawns as bodies,
## generators, hooks and exit gates as their rough shapes, plus an arrow for
## the way each one faces (for a gate: the way out).

const LOOK := {
	"spot_survivor": Color(0.3, 0.55, 1.0),
	"spot_killer": Color(1.0, 0.2, 0.2),
	"spot_generator": Color(1.0, 0.85, 0.3),
	"spot_hook": Color(0.9, 0.4, 0.25),
	"spot_gate": Color(0.4, 1.0, 0.55),
	"spot_pallet": Color(0.85, 0.6, 0.3),
	"spot_window": Color(0.6, 0.8, 1.0),
	"spot_locker": Color(0.55, 0.65, 0.7),
	"spot_chest": Color(0.95, 0.75, 0.35),
	"spot_totem": Color(0.95, 0.95, 0.8),
	"spot_hatch": Color(0.5, 0.7, 1.0),
}


func _init() -> void:
	for g in LOOK:
		create_material(g, LOOK[g], false, true)


func _get_gizmo_name() -> String:
	return "Voidbound spots"


func _has_gizmo(node: Node3D) -> bool:
	return node is Marker3D and spot_type(node) != ""


static func spot_type(node: Node) -> String:
	for g in LOOK:
		if node.is_in_group(g):
			return g
	return ""


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var n := gizmo.get_node_3d()
	var t := spot_type(n)
	if t == "":
		return
	var l := []          # plain Array: shared with the helpers below
	match t:
		"spot_survivor":
			_box(l, Vector3(0, 0.9, 0), Vector3(0.6, 1.8, 0.6))
		"spot_killer":
			_box(l, Vector3(0, 1.15, 0), Vector3(0.8, 2.3, 0.8))
		"spot_generator":
			_box(l, Vector3(0, 0.55, 0), Vector3(1.3, 1.1, 0.8))
		"spot_hook":
			_box(l, Vector3(0, 1.3, 0), Vector3(0.15, 2.6, 0.15))
			_line(l, Vector3(0, 2.5, 0), Vector3(0, 2.5, -0.6))
		"spot_gate":
			_box(l, Vector3(-2, 2, 0), Vector3(0.4, 4, 0.4))
			_box(l, Vector3(2, 2, 0), Vector3(0.4, 4, 0.4))
			_box(l, Vector3(0, 4.1, 0), Vector3(4.4, 0.4, 0.4))
		"spot_pallet":
			_box(l, Vector3(0, 0.55, 0), Vector3(2.3, 1.1, 0.2))
		"spot_window":
			_box(l, Vector3(0, 0.475, 0), Vector3(1.7, 0.95, 0.35))
			_box(l, Vector3(0, 1.25, 0), Vector3(2.1, 2.5, 0.38))
		"spot_locker":
			_box(l, Vector3(0, 1.05, 0), Vector3(1.0, 2.1, 0.7))
		"spot_chest":
			_box(l, Vector3(0, 0.32, 0), Vector3(1.1, 0.64, 0.65))
		"spot_totem":
			_box(l, Vector3(0, 0.45, 0), Vector3(0.4, 0.9, 0.4))
		"spot_hatch":
			_box(l, Vector3(0, 0.04, 0), Vector3(1.2, 0.08, 1.2))
	# facing arrow (-Z); a gate's arrow points out of the map (+Z)
	var dir := Vector3.BACK if t == "spot_gate" else Vector3.FORWARD
	var a := Vector3(0, 0.1, 0)
	var b := a + dir * 1.4
	_line(l, a, b)
	_line(l, b, b - dir * 0.35 + Vector3.RIGHT * 0.25)
	_line(l, b, b - dir * 0.35 - Vector3.RIGHT * 0.25)
	gizmo.add_lines(PackedVector3Array(l), get_material(t, gizmo))


static func _line(l: Array, a: Vector3, b: Vector3) -> void:
	l.append(a)
	l.append(b)


static func _box(l: Array, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	var p := []
	for i in 8:
		p.append(c + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		l.append(p[e[0]])
		l.append(p[e[1]])

class_name MapTools
extends RefCounted
## Helpers shared by the match and the offline map tools:
## collision from render meshes and navigation-mesh baking.


## Give every MeshInstance3D under `root` a trimesh collider (layer 1).
static func add_collision(root: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "MapCollision"
	body.collision_layer = Game.L_WORLD
	body.collision_mask = 0
	root.add_child(body)
	var inv := root.global_transform.affine_inverse()
	var boxed := {}          # library props set to "box": one box each
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var hidden_wall: bool = String(mi.name).begins_with("collision_only") or String(mi.get_parent().name).begins_with("collision_only")
		if mi.mesh == null or (not mi.is_visible_in_tree() and not hidden_wall):
			continue
		# props from the library can ask for a box, or for nothing (grass, decals)
		var holder := _prop_holder(mi, root)
		if holder:
			var mode := str(holder.get_meta("vb_collision", "mesh"))
			if mode == "none":
				continue
			if mode == "box":
				boxed[holder] = true
				continue
		var shape := mi.mesh.create_trimesh_shape() as ConcavePolygonShape3D
		if shape == null:
			continue
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = inv * mi.global_transform
		body.add_child(cs)
		if hidden_wall:
			mi.visible = false     # invisible walls from the original level: solid but not drawn
	for h in boxed:
		var box := _box_of(h)
		if box.size.length() < 0.01:
			continue
		var gx: Transform3D = inv * (h as Node3D).global_transform
		var cs2 := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = box.size * gx.basis.get_scale()     # collision shapes don't like being scaled
		cs2.shape = bs
		cs2.transform = Transform3D(gx.basis.orthonormalized(), gx * box.get_center())
		body.add_child(cs2)
	return body


## The library prop a mesh belongs to (a node with "vb_collision" set), or null.
static func _prop_holder(n: Node, root: Node) -> Node3D:
	var p := n
	while p and p != root:
		if p.has_meta("vb_collision"):
			return p as Node3D
		p = p.get_parent()
	return null


## A node's meshes' bounds, in its own space (scale included via the shape transform).
static func _box_of(n: Node3D) -> AABB:
	var acc := {"box": AABB(), "any": false}
	_grow(n, Transform3D.IDENTITY, acc, true)
	return acc.box


static func _grow(n: Node, xf: Transform3D, acc: Dictionary, top: bool) -> void:
	var here: Transform3D = xf
	if not top and n is Node3D:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var b: AABB = here * (n as MeshInstance3D).mesh.get_aabb()
		acc.box = (acc.box as AABB).merge(b) if acc.any else b
		acc.any = true
	for c in n.get_children():
		_grow(c, here, acc, false)


static func new_navmesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.45
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 46.0
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.region_min_size = 4.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Game.L_WORLD
	return nm


## Bake synchronously from the colliders under `root`.
static func bake(root: Node3D, nm: NavigationMesh = null) -> NavigationMesh:
	if nm == null:
		nm = new_navmesh()
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	return nm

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
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var hidden_wall: bool = String(mi.name).begins_with("collision_only") or String(mi.get_parent().name).begins_with("collision_only")
		if mi.mesh == null or (not mi.is_visible_in_tree() and not hidden_wall):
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
	return body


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

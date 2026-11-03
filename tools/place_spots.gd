extends SceneTree
## Offline: (re)place generator / hook / gate markers of a map scene on spots
## that bots and players can actually reach from the survivor spawn.
## The first marker of each group (the one from the Unity scene) is kept.
##   -- <map.tscn> [seed]
var rng := RandomNumberGenerator.new()

func _init():
	var a := OS.get_cmdline_user_args()
	var path := a[0]
	rng.seed = int(a[1]) if a.size() > 1 else 7
	var scene: Node3D = load(path).instantiate()
	root.add_child(scene)
	await process_frame
	MapTools.add_collision(scene.get_node("Model"))
	await physics_frame
	var nav_map := scene.get_world_3d().navigation_map
	while NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		await physics_frame
	await physics_frame
	var markers := scene.get_node("Markers")
	var spawn: Vector3 = markers.get_node("Survivor1").global_position
	var kspawn: Vector3 = markers.get_node("Killer1").global_position
	var space := scene.get_world_3d().direct_space_state
	var cands := []
	for i in 9000:
		var p := NavigationServer3D.map_get_random_point(nav_map, 1, true)
		if not _reachable(nav_map, spawn, p):
			continue
		cands.append(p)
	print("reachable candidates: ", cands.size())
	var keep := func(group: String) -> Array:
		var out := []
		for n in markers.get_children():
			if n.is_in_group(group):
				out.append(n)
		return out
	var gens: Array = keep.call("spot_generator")
	var hooks: Array = keep.call("spot_hook")
	var gates: Array = keep.call("spot_gate")
	var survs: Array = keep.call("spot_survivor").map(func(n): return n.global_position)
	var center := Vector3.ZERO
	for n in survs:
		center += n
	center = (center / survs.size() + kspawn) * 0.5
	# the Unity originals stay, nudged onto the nearest reachable spot if needed
	for g in [gens[0], hooks[0], gates[0]]:
		var ok := _reachable(nav_map, spawn, g.global_position)
		if not ok:
			var best = null
			var bd := INF
			for c in cands:
				var d: float = (c as Vector3).distance_to(g.global_position)
				if d < bd and _clear(space, c, 1.3):
					bd = d
					best = c
			if best != null:
				g.global_position = best
		print("%s reachable=%s%s" % [g.name, ok, "" if ok else " -> moved to %s" % g.global_position.snapped(Vector3.ONE * 0.1)])
	var taken: Array = [kspawn] + survs
	var gen_pts := _fps(cands.filter(func(p): return _clear(space, p, 1.4)), [gens[0].global_position], gens.size(), 9.0, taken, 6.0)
	taken += gen_pts
	var gy: float = gates[0].global_position.y
	var gate_pts := _fps(cands.filter(func(p): return absf(p.y - gy) < 1.5 and _clear(space, p, 2.4)), [gates[0].global_position], gates.size(), 20.0, taken, 9.0)
	taken += gate_pts
	var hook_pts := _fps(cands.filter(func(p): return _clear(space, p, 1.2)), [hooks[0].global_position], hooks.size(), 8.0, taken, 4.0)
	for list in [[gens, gen_pts], [hooks, hook_pts], [gates, gate_pts]]:
		var nodes: Array = list[0]
		var pts: Array = list[1]
		for i in range(1, mini(nodes.size(), pts.size())):
			var p: Vector3 = pts[i]
			var d := center - p
			nodes[i].global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), p)
			print("  %s -> %s" % [nodes[i].name, p.snapped(Vector3.ONE * 0.1)])
	# write back
	for n in scene.get_children():
		_own(n, scene)
	var ps := PackedScene.new()
	ps.pack(scene)
	var model_backup = null
	print("save: ", ResourceSaver.save(ps, path))
	quit()

func _own(n: Node, o: Node) -> void:
	if n.name == "MapCollision":
		n.get_parent().remove_child(n)
		n.free()
		return
	if n.owner == null and n != o:
		n.owner = o
	if n.scene_file_path != "":
		return
	for c in n.get_children():
		_own(c, o)

func _reachable(nav_map: RID, from: Vector3, to: Vector3) -> bool:
	var pth := NavigationServer3D.map_get_path(nav_map, from, to, true)
	return pth.size() > 0 and pth[pth.size() - 1].distance_to(to) < 0.5

## Flat floor all around p (raycasts), nothing in the way at body height.
func _clear(space: PhysicsDirectSpaceState3D, p: Vector3, r: float) -> bool:
	for i in 10:
		var ang := TAU * i / 10.0
		for rr: float in [r * 0.5, r]:
			var q := p + Vector3(cos(ang), 0, sin(ang)) * rr
			var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.2, q + Vector3.DOWN * 1.0)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or absf((hit.position as Vector3).y - p.y) > 0.35:
				return false
			var side := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, q + Vector3.UP * 1.0)
			if not space.intersect_ray(side).is_empty():
				return false
	return true

func _fps(cands: Array, seeds: Array, k: int, min_d: float, avoid: Array, avoid_d: float) -> Array:
	var chosen := seeds.duplicate()
	var pool := cands.filter(func(c): return avoid.all(func(a): return _hd(a, c) >= avoid_d))
	while chosen.size() < k and not pool.is_empty():
		var best = null
		var bd := -1.0
		for c in pool:
			var d := INF
			for s in chosen:
				d = minf(d, _hd(c, s) + absf((c as Vector3).y - (s as Vector3).y) * 3.0)
			if d > bd:
				bd = d
				best = c
		if bd < min_d:
			break
		chosen.append(best)
	print("  picked %d / %d (pool %d)" % [chosen.size(), k, pool.size()])
	return chosen

func _hd(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

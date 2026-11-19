class_name MapTools
extends RefCounted
## Helpers shared by the match and the offline map tools:
## collision from render meshes and navigation-mesh baking.


## Give every MeshInstance3D under `root` a trimesh collider (layer 1).
## Invisible walls (blocks marked "vb_invisible", meshes named collision_only*)
## are solid but not drawn: hidden here unless `hide_invisible` is off (the
## editors build collision for baking without hiding things in the open map).
static func add_collision(root: Node3D, hide_invisible := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "MapCollision"
	body.collision_layer = Game.L_WORLD
	body.collision_mask = 0
	root.add_child(body)
	var inv := root.global_transform.affine_inverse()
	var boxed := {}          # library props set to "box": one box each
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var hidden_wall: bool = mi.has_meta("vb_invisible") or String(mi.name).begins_with("collision_only") or String(mi.get_parent().name).begins_with("collision_only")
		if mi.mesh == null or (not mi.is_visible_in_tree() and not hidden_wall):
			continue
		# Props from the library say how they're bumped into: the whole prop
		# (its card), or a single part (set in the Workshop's part editor).
		var holder := _prop_holder(mi, root)
		if holder:
			var own: bool = mi != holder and mi.has_meta("vb_collision")
			var mode := str(mi.get_meta("vb_collision")) if own else str(holder.get_meta("vb_collision", "mesh"))
			if mode == "none":
				continue
			if mode == "box":
				if own:
					_add_box(body, mi, inv)
				else:
					boxed[holder] = true
				continue
			if mode == "hull" and _add_hull(body, mi, inv):
				continue
			if mode == "mesh" and _hull_safe(mi, inv) and _add_hull(body, mi, inv):
				# Rubbing along a prop's exact triangles is slow (measured on RPD's
				# props, per character per tick: a 2.4k-triangle bin 6.2 ms, a rail
				# 5.5 ms, even a 288-triangle bench 1.7 ms; the open floor 0.16 ms).
				# Wrapped in a simple hull: 0.14-0.33 ms. Only when the hull can't
				# fill a space a person could stand in (an arch, a doorway, a bus
				# shelter keep their exact shape, so they stay open).
				continue
			if mode == "mesh" and _add_piece_hulls(body, mi, inv):
				# It has room in it (a pallet leaning over a gap, a doorframe of
				# posts and a beam): each loose piece gets its own hull, so the
				# gaps between them stay open and it's still fast.
				continue
		elif mi.has_meta("vb_collision"):
			# a part of the map's own model, set in the Workshop's "Edit map parts"
			var pm := str(mi.get_meta("vb_collision"))
			if pm == "none":
				continue
			if pm == "box":
				_add_box(body, mi, inv)
				continue
			if pm == "hull" and _add_hull(body, mi, inv):
				continue
		var shape := mi.mesh.create_trimesh_shape() as ConcavePolygonShape3D
		if shape == null:
			continue
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = inv * mi.global_transform
		body.add_child(cs)
		if hidden_wall and hide_invisible:
			mi.visible = false     # invisible walls: solid but not drawn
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


## The library prop a mesh belongs to (a node placed from the library), or null.
## (A part's own "vb_collision" doesn't make it a prop.)
static func _prop_holder(n: Node, root: Node) -> Node3D:
	var p := n
	while p and p != root:
		if p.has_meta("vb_prop"):
			return p as Node3D
		p = p.get_parent()
	p = n.get_parent()
	while p and p != root:
		if p.has_meta("vb_collision") and not (p is MeshInstance3D):
			return p as Node3D
		p = p.get_parent()
	return null


## Old rule (kept for the tools that show it): parts with more triangles than
## this that are smaller than SMALL_PART metres.
const HULL_ABOVE := 4000
const SMALL_PART := 3.0

## Prop parts up to this big (metres) get a wrapped hull when it's safe; bigger
## ones (buildings, entrances) keep their exact shape.
const HULL_MAX := 6.0
## The space a person needs, for "could someone stand inside it?" (a little
## smaller than a survivor, so a tight gap still counts as one).
const PERSON_W := 0.45
const PERSON_H := 1.2
const VOX := 0.15
static var _safe_cache := {}


## Can this part be wrapped in a hull without filling a space a person could be
## in? Low parts (benches, bins, pallets, rails) always can. Taller ones are
## checked: their triangles are marked in a 15 cm grid, the space reachable
## from outside is flooded, and if a person-sized column of it fits inside the
## part's box (an arch, a doorframe, a shelter, a corner) it keeps its exact
## shape. Space shut in on every side (inside a closed box) doesn't count.
static func _hull_safe(mi: MeshInstance3D, inv: Transform3D) -> bool:
	# measured the way it was modelled (its own axes, at its size): a hull turns
	# with the prop, so a leaning or turned prop fills no more than an upright one
	var sxf := _own_axes(inv * mi.global_transform)
	var b: AABB = sxf * mi.get_aabb()
	if maxf(b.size.x, maxf(b.size.y, b.size.z)) > HULL_MAX:
		return false
	if b.size.y < PERSON_H + 0.45:
		return true            # too low to walk under or through
	var key := "%d|%s" % [mi.mesh.get_instance_id(), str(sxf.basis.get_scale().snapped(Vector3.ONE * 0.01))]
	if _safe_cache.has(key):
		return _safe_cache[key]
	var faces := mi.mesh.get_faces()
	var ok := _convex(faces) or not _room_inside(faces, sxf, b)
	_safe_cache[key] = ok
	return ok


## The part's loose pieces, each wrapped in a hull when that's safe (else its
## exact triangles). False when it's one piece, or too many to bother.
static var _piece_cache := {}
static func _add_piece_hulls(body: StaticBody3D, mi: MeshInstance3D, inv: Transform3D) -> bool:
	var xf: Transform3D = inv * mi.global_transform
	var b: AABB = xf * mi.get_aabb()
	if maxf(b.size.x, maxf(b.size.y, b.size.z)) > HULL_MAX:
		return false
	var key := "%d|%s" % [mi.mesh.get_instance_id(), str(xf.basis)]
	if not _piece_cache.has(key):
		var shapes := []          # [shape, is_hull]
		var pieces := _loose_pieces(mi.mesh.get_faces(), mi.get_aabb(), 64)
		if pieces.size() >= 2:
			var sxf := _own_axes(xf)
			for f in pieces:
				var pf: PackedVector3Array = f
				var pb := AABB(sxf * pf[0], Vector3.ZERO)
				for v in pf:
					pb = pb.expand(sxf * v)
				var hull_ok := maxf(pb.size.x, maxf(pb.size.y, pb.size.z)) <= HULL_MAX and (pb.size.y < PERSON_H + 0.45 or _convex(pf) or not _room_inside(pf, sxf, pb))
				if hull_ok:
					var pts := PackedVector3Array()
					var seen := {}
					for v in pf:
						if not seen.has(v):
							seen[v] = true
							pts.append(xf.basis * v)
					var cv := ConvexPolygonShape3D.new()
					cv.points = pts
					shapes.append([cv, true])
				else:
					var cc := ConcavePolygonShape3D.new()
					cc.set_faces(pf)
					cc.backface_collision = true
					shapes.append([cc, false])
		_piece_cache[key] = shapes
	var list: Array = _piece_cache[key]
	if list.is_empty():
		return false
	for e in list:
		var cs := CollisionShape3D.new()
		cs.shape = e[0]
		if e[1]:
			cs.position = xf.origin       # hull points already have the turn and size in them
		else:
			cs.transform = xf
		body.add_child(cs)
	return true


## Faces grouped into loose pieces (triangles sharing a corner stay together);
## [] when there are more than `most`.
static func _loose_pieces(faces: PackedVector3Array, box: AABB, most: int) -> Array:
	var q := 1.0 / maxf(box.size.length() * 0.00001, 0.000001)
	var weld := {}
	var ids := PackedInt32Array()
	ids.resize(faces.size())
	var parent := PackedInt32Array()
	for i in faces.size():
		var k := Vector3i((faces[i] * q).round())
		var w: int = weld.get(k, -1)
		if w < 0:
			w = parent.size()
			weld[k] = w
			parent.append(w)
		ids[i] = w
	for t in range(0, faces.size() - 2, 3):
		var a := _find(parent, ids[t])
		for j in [1, 2]:
			var c := _find(parent, ids[t + j])
			if a != c:
				parent[c] = a
	var groups := {}
	for t in range(0, faces.size() - 2, 3):
		var r := _find(parent, ids[t])
		if not groups.has(r):
			if groups.size() >= most:
				return []
			groups[r] = PackedVector3Array()
		var g: PackedVector3Array = groups[r]
		g.append(faces[t])
		g.append(faces[t + 1])
		g.append(faces[t + 2])
		groups[r] = g
	return groups.values()


## Just the size of a placement (no turn, no position).
static func _own_axes(xf: Transform3D) -> Transform3D:
	var sc := xf.basis.get_scale().abs()
	return Transform3D(Basis.from_scale(sc), Vector3.ZERO)


## Is it already convex (a board, a block, a beam)? Then its hull fills nothing.
## Every corner is on the inside of every triangle's plane (a little slack for
## rounding). Big meshes aren't checked (too slow; they get the room test).
static func _convex(faces: PackedVector3Array) -> bool:
	if faces.size() > 600 * 3 or faces.size() < 12:
		return false
	var pts := {}
	for v in faces:
		pts[v] = true
	var box := AABB(faces[0], Vector3.ZERO)
	for v in faces:
		box = box.expand(v)
	var slack := box.size.length() * 0.01
	for t in range(0, faces.size() - 2, 3):
		var n := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t])
		if n.length_squared() < 1e-12:
			continue
		var pl := Plane(n.normalized(), faces[t])
		var above := false
		var below := false
		for v in pts:
			var d := pl.distance_to(v)
			if d > slack:
				above = true
			elif d < -slack:
				below = true
			if above and below:
				return false
	return true


static func _find(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


static func _room_inside(faces: PackedVector3Array, xf: Transform3D, b: AABB) -> bool:
	var nx := maxi(1, ceili(b.size.x / VOX))
	var ny := maxi(1, ceili(b.size.y / VOX))
	var nz := maxi(1, ceili(b.size.z / VOX))
	var grid := PackedByteArray()          # 1 = something there, 2 = open air reachable from outside
	grid.resize(nx * ny * nz)
	var o := b.position
	var step := VOX * 0.5
	for i in range(0, faces.size() - 2, 3):
		var a: Vector3 = xf * faces[i]
		var e1: Vector3 = xf * faces[i + 1] - a
		var e2: Vector3 = xf * faces[i + 2] - a
		var k := maxi(1, ceili(maxf(e1.length(), maxf(e2.length(), (e2 - e1).length())) / step))
		for u in k + 1:
			for v in k + 1 - u:
				var p: Vector3 = a + e1 * (float(u) / k) + e2 * (float(v) / k) - o
				var ix := clampi(int(p.x / VOX), 0, nx - 1)
				var iy := clampi(int(p.y / VOX), 0, ny - 1)
				var iz := clampi(int(p.z / VOX), 0, nz - 1)
				grid[(iy * nz + iz) * nx + ix] = 1
	# flood the open air in from the box's sides
	var q := PackedInt32Array()
	for iy in ny:
		for iz in nz:
			for ix in nx:
				if ix == 0 or iy == 0 or iz == 0 or ix == nx - 1 or iy == ny - 1 or iz == nz - 1:
					var c := (iy * nz + iz) * nx + ix
					if grid[c] == 0:
						grid[c] = 2
						q.append(c)
	var h := 0
	while h < q.size():
		var c := q[h]
		h += 1
		var ix := c % nx
		var iz := (c / nx) % nz
		var iy := c / (nx * nz)
		for d in [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]:
			var jx: int = ix + d[0]
			var jy: int = iy + d[1]
			var jz: int = iz + d[2]
			if jx < 0 or jy < 0 or jz < 0 or jx >= nx or jy >= ny or jz >= nz:
				continue
			var cj := (jy * nz + jz) * nx + jx
			if grid[cj] == 0:
				grid[cj] = 2
				q.append(cj)
	var fw := maxi(1, int(PERSON_W / VOX))
	var fh := maxi(1, int(PERSON_H / VOX))
	if ny < fh:
		return false
	# a person-sized opening straight through it (a doorframe, an arch, under a sign)
	for along_z in [true, false]:
		var w := nx if along_z else nz
		var d := nz if along_z else nx
		if w < fw:
			continue
		var sums := PackedInt32Array()      # 2D sums of "open all the way through here"
		sums.resize((w + 1) * (ny + 1))
		for iy in ny:
			for i in w:
				var through := 1
				for j in d:
					var c := (iy * nz + j) * nx + i if along_z else (iy * nz + i) * nx + j
					if grid[c] == 1:
						through = 0
						break
				sums[(iy + 1) * (w + 1) + i + 1] = through + sums[iy * (w + 1) + i + 1] + sums[(iy + 1) * (w + 1) + i] - sums[iy * (w + 1) + i]
		for iy in ny - fh + 1:
			for i in w - fw + 1:
				if sums[(iy + fh) * (w + 1) + i + fw] - sums[iy * (w + 1) + i + fw] - sums[(iy + fh) * (w + 1) + i] + sums[iy * (w + 1) + i] == fw * fh:
					return true
	# a person-sized column of that air inside the box (a shelter, a corner)?
	if nx < fw or nz < fw:
		return false
	var run := PackedInt32Array()           # open air going up from each cell
	run.resize(nx * ny * nz)
	for iy in range(ny - 1, -1, -1):
		for iz in nz:
			for ix in nx:
				var c := (iy * nz + iz) * nx + ix
				if grid[c] == 2:
					run[c] = 1 + (run[((iy + 1) * nz + iz) * nx + ix] if iy + 1 < ny else 0)
	# only columns standing in the part's middle, not just air beside it at the box's edge
	for iy in ny - fh + 1:
		var tall := PackedInt32Array()      # 2D sums of "a column starts here"
		tall.resize((nx + 1) * (nz + 1))
		for iz in nz:
			for ix in nx:
				var on := 1 if run[(iy * nz + iz) * nx + ix] >= fh else 0
				tall[(iz + 1) * (nx + 1) + ix + 1] = on + tall[iz * (nx + 1) + ix + 1] + tall[(iz + 1) * (nx + 1) + ix] - tall[iz * (nx + 1) + ix]
		for iz in range(1, nz - fw):
			for ix in range(1, nx - fw):
				var s := tall[(iz + fw) * (nx + 1) + ix + fw] - tall[iz * (nx + 1) + ix + fw] - tall[(iz + fw) * (nx + 1) + ix] + tall[iz * (nx + 1) + ix]
				if s == fw * fw:
					return true
	return false


static func _small_and_dense(mi: MeshInstance3D, inv: Transform3D) -> bool:
	if _triangles(mi.mesh) <= HULL_ABOVE:
		return false
	var b: AABB = (inv * mi.global_transform) * mi.get_aabb()
	return maxf(b.size.x, maxf(b.size.y, b.size.z)) < SMALL_PART


## A box around one part, its turn kept and its size baked in.
static func _add_box(body: StaticBody3D, mi: MeshInstance3D, inv: Transform3D) -> void:
	var a := mi.get_aabb()
	if a.size.length() < 0.01:
		return
	var gx: Transform3D = inv * mi.global_transform
	var bs := BoxShape3D.new()
	bs.size = a.size * gx.basis.get_scale()
	var cs := CollisionShape3D.new()
	cs.shape = bs
	cs.transform = Transform3D(gx.basis.orthonormalized(), gx * a.get_center())
	body.add_child(cs)


static func _triangles(mesh: Mesh) -> int:
	var n := 0
	if mesh is ArrayMesh:
		for s in mesh.get_surface_count():
			var idx := (mesh as ArrayMesh).surface_get_array_index_len(s)
			n += (idx if idx > 0 else (mesh as ArrayMesh).surface_get_array_len(s)) / 3
		return n
	return mesh.get_faces().size() / 3


## A simple wrapped hull around one mesh, its turn and size baked into the
## points (collision shapes don't like being scaled). False if it couldn't.
static func _add_hull(body: StaticBody3D, mi: MeshInstance3D, inv: Transform3D) -> bool:
	var hull := mi.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
	if hull == null or hull.points.size() < 4:
		return false
	var xf: Transform3D = inv * mi.global_transform
	var pts := PackedVector3Array()
	pts.resize(hull.points.size())
	for i in hull.points.size():
		pts[i] = xf.basis * hull.points[i]
	hull.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = hull
	cs.position = xf.origin
	body.add_child(cs)
	return true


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


## Bot navigation settings. The finer 0.15 m grid lets bots through ordinary
## doorways (tested: a 1.14 m doorway is closed on the old 0.25 m grid, open on
## this one). Radius, height and climb are whole grid cells (Godot rounds them
## up otherwise, with a warning); climb = the characters' step height.
static func new_navmesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.15
	nm.cell_height = 0.15
	nm.agent_radius = nm.cell_size * 3.0       # 0.45 m
	nm.agent_height = nm.cell_height * 12.0    # 1.8 m
	nm.agent_max_climb = nm.cell_height * 3.0  # 0.45 m = the characters' step height
	nm.agent_max_slope = 46.0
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

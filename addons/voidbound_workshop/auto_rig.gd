@tool
extends RefCounted
## Auto-rig: gives a model with no skeleton (a statue-like mesh, a ripped game
## model, a sculpt ...) a humanoid skeleton the game's CharacterRig understands
## (Hips, Spine, Chest, Head, LeftArm, LeftForeArm, LeftHand, LeftUpLeg, LeftLeg,
## LeftFoot ... the Mixamo names) and skins the mesh to it, so the procedural walk,
## crouch, repair, hooked ... and the Workshop's animation clips move it.
##
## The joints come from the shape of the mesh: the head is found at the top, the
## feet at the bottom, the arms either straight out (T / A pose) or hanging at the
## sides. A separate piece of the mesh (low-poly models are often built from
## pieces: upper arm, forearm, thigh ...) moves stiffly with the bone it sits on;
## a long piece bends with its own limb's bones only; one-piece meshes follow the
## nearest bone, blended a little into the bones next to it at the joints.
##
## Expects a standing humanoid. The model must face +Z after `yaw_deg` (the
## Workshop's "Model faces" setting), so left and right come out right.

const BONES := [
	["Hips", ""], ["Spine", "Hips"], ["Chest", "Spine"], ["Neck", "Chest"], ["Head", "Neck"], ["HeadTop", "Head"],
	["LeftArm", "Chest"], ["LeftForeArm", "LeftArm"], ["LeftHand", "LeftForeArm"], ["LeftHandEnd", "LeftHand"],
	["RightArm", "Chest"], ["RightForeArm", "RightArm"], ["RightHand", "RightForeArm"], ["RightHandEnd", "RightHand"],
	["LeftUpLeg", "Hips"], ["LeftLeg", "LeftUpLeg"], ["LeftFoot", "LeftLeg"], ["LeftToe", "LeftFoot"],
	["RightUpLeg", "Hips"], ["RightLeg", "RightUpLeg"], ["RightFoot", "RightLeg"], ["RightToe", "RightFoot"],
]

## Bones that hold vertices: bone -> [the joint it reaches to, thickness (share of
## the height), how far below its joint it starts (share of the height)].
const SEGS := {
	"Hips": ["Spine", 0.13, 0.06], "Spine": ["Chest", 0.13, 0.0], "Chest": ["Neck", 0.13, 0.0],
	"Neck": ["Head", 0.05, 0.0], "Head": ["HeadTop", 0.08, 0.0],
	"LeftArm": ["LeftForeArm", 0.05, 0.0], "LeftForeArm": ["LeftHand", 0.045, 0.0], "LeftHand": ["LeftHandEnd", 0.04, 0.0],
	"RightArm": ["RightForeArm", 0.05, 0.0], "RightForeArm": ["RightHand", 0.045, 0.0], "RightHand": ["RightHandEnd", 0.04, 0.0],
	"LeftUpLeg": ["LeftLeg", 0.07, 0.0], "LeftLeg": ["LeftFoot", 0.055, 0.0], "LeftFoot": ["LeftToe", 0.05, 0.0],
	"RightUpLeg": ["RightLeg", 0.07, 0.0], "RightLeg": ["RightFoot", 0.055, 0.0], "RightFoot": ["RightToe", 0.05, 0.0],
}

## Which part of the body each bone is in.
const GROUP := {
	"Hips": "core", "Spine": "core", "Chest": "core", "Neck": "core", "Head": "core",
	"LeftArm": "l_arm", "LeftForeArm": "l_arm", "LeftHand": "l_arm",
	"RightArm": "r_arm", "RightForeArm": "r_arm", "RightHand": "r_arm",
	"LeftUpLeg": "l_leg", "LeftLeg": "l_leg", "LeftFoot": "l_leg",
	"RightUpLeg": "r_leg", "RightLeg": "r_leg", "RightFoot": "r_leg",
}

## A piece of the mesh moves with one bone when at least this share of it is closest to it.
const RIGID_SHARE := 0.75
## A separate piece no bigger than this (share of the height, from its middle) moves stiffly.
const RIGID_SPAN := 0.2
## How quickly a vertex stops following the 2nd, 3rd ... nearest bone.
const SOFTNESS := 6.0


## Returns a new Node3D (Skeleton3D + skinned meshes, the model's own space) or
## null when there is no mesh to rig. `raw` is left as it is.
static func rig(raw: Node3D, yaw_deg := 0.0, source := "") -> Node3D:
	var parts: Array = []
	_collect(raw, Transform3D.IDENTITY, parts, false)
	if parts.is_empty():
		return null
	# every vertex, turned so the model faces +Z (the "fit" frame)
	var to_fit := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var pts := PackedVector3Array()
	for p in parts:
		for v in (p.arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			pts.append(to_fit * v)
	if pts.size() < 8:
		return null
	var j := joints(pts)
	if j.is_empty():
		return null
	var h: float = j["_height"]
	j.erase("_height")
	var back := to_fit.inverse()
	for k in j.keys():
		j[k] = back * (j[k] as Vector3)
	# weights
	var seg_names: Array = SEGS.keys()
	var seg_a := []
	var seg_b := []
	var seg_r := []
	for n in seg_names:
		var a: Vector3 = j[n]
		a.y -= float(SEGS[n][2]) * h       # (the model's own up is +Y)
		seg_a.append(a)
		seg_b.append(j[SEGS[n][0]])
		seg_r.append(maxf(float(SEGS[n][1]) * h, 0.0001))
	var all_pts := PackedVector3Array()
	for p in parts:
		all_pts.append_array(p.arrays[Mesh.ARRAY_VERTEX])
	var nearest := PackedInt32Array()
	nearest.resize(all_pts.size())
	var dists: Array = []                  # per vertex: PackedFloat32Array (one per bone)
	dists.resize(all_pts.size())
	for vi in all_pts.size():
		var d := PackedFloat32Array()
		d.resize(seg_names.size())
		var best := 0
		for si in seg_names.size():
			d[si] = _seg_dist(all_pts[vi], seg_a[si], seg_b[si]) / seg_r[si]
			if d[si] < d[best]:
				best = si
		dists[vi] = d
		nearest[vi] = best
	var n_all := all_pts.size()
	var seg_index := {}
	for si in seg_names.size():
		seg_index[seg_names[si]] = si
	var pieces := _pieces(parts, all_pts, h)
	# Low-poly models are often built from separate pieces (an upper arm, a forearm
	# with its hand, a thigh ...). A compact piece moves stiffly with the bone it
	# sits on, so nothing stretches. A long piece (a whole arm) bends, but only
	# with the bones of its own limb: a hand hanging beside the thigh must not
	# follow the leg.
	var rigid_bone := PackedInt32Array()
	rigid_bone.resize(n_all)
	rigid_bone.fill(-1)
	for comp in pieces:
		if comp.size() >= 0.5 * n_all:
			continue                      # the main body: every vertex decides alone
		var c := Vector3.ZERO
		for vi in comp:
			c += all_pts[vi]
		c /= comp.size()
		var span := 0.0
		for vi in comp:
			span = maxf(span, all_pts[vi].distance_to(c))
		var best := 0
		var best_d := INF
		for si in seg_names.size():
			var dd := _seg_dist(c, seg_a[si], seg_b[si])
			if dd < best_d:
				best_d = dd
				best = si
		if span <= RIGID_SPAN * h:
			for vi in comp:
				rigid_bone[vi] = best
				nearest[vi] = best
			continue
		var g: String = GROUP[seg_names[best]]
		if g == "core":
			continue                      # body pieces may hold a shoulder or a thigh
		var ok := PackedInt32Array()
		for si in seg_names.size():
			if GROUP[seg_names[si]] == g:
				ok.append(si)
		for vi in comp:
			nearest[vi] = _argmin(dists[vi], ok)
	# pieces that sit almost wholly on one bone stay stiff on it too
	for comp in pieces:
		if rigid_bone[comp[0]] >= 0:
			continue
		var count := {}
		for vi in comp:
			count[nearest[vi]] = int(count.get(nearest[vi], 0)) + 1
		var top := -1
		var top_n := 0
		for k in count:
			if count[k] > top_n:
				top = k
				top_n = count[k]
		if top >= 0 and top_n >= RIGID_SHARE * comp.size():
			for vi in comp:
				rigid_bone[vi] = top
	# each bone's neighbours in the skeleton (only those may share a vertex with it)
	var seg_nb: Array = []
	for si in seg_names.size():
		var nb := PackedInt32Array()
		for b in BONES:
			if b[0] == seg_names[si] and seg_index.has(b[1]):
				nb.append(seg_index[b[1]])
			elif b[1] == seg_names[si] and seg_index.has(b[0]):
				nb.append(seg_index[b[0]])
		seg_nb.append(nb)
	# a stiff piece turns about the middle of its end that meets the piece above,
	# so the cuts stay closed (chest on hips, upper arm on shoulder, shin on thigh)
	_snap_joints(j, all_pts, rigid_bone, seg_names, h)
	# A long skirt or coat is one piece wrapped around both legs. Skinned to a leg
	# on each side it gets torn down the middle whenever the character walks, which
	# reads as the legs being sewn together; skinned to the hips alone it stops
	# moving. So it gets both: its middle stays with the hips (it can't tear) and
	# its sides follow the leg they hang over (it swings with the walk).
	var hips_bone: int = seg_index["Hips"]
	var hips_fit: Vector3 = to_fit * (j["Hips"] as Vector3)
	var skirt_l := PackedInt32Array()             # per vertex: leg bone on one side, -1 = not a skirt
	var skirt_r := PackedInt32Array()             # ... and the other side
	var skirt_s := PackedFloat32Array()           # how much of it follows the legs (rest: hips)
	var skirt_u := PackedFloat32Array()           # -1 = its right side, +1 = its left side
	skirt_l.resize(n_all)
	skirt_l.fill(-1)
	skirt_r.resize(n_all)
	skirt_s.resize(n_all)
	skirt_u.resize(n_all)
	# the coat is carried by the legs under it, never by the shoes: feet swing far
	# and would drag the hem into a sheet between them
	var left_leg := PackedInt32Array([seg_index["LeftUpLeg"], seg_index["LeftLeg"]])
	var right_leg := PackedInt32Array([seg_index["RightUpLeg"], seg_index["RightLeg"]])
	for comp in pieces:
		if comp.size() < 4 or comp.size() >= 0.5 * n_all:
			continue
		var mn := Vector3(INF, INF, INF)
		var mx := Vector3(-INF, -INF, -INF)
		for vi in comp:
			var p: Vector3 = to_fit * all_pts[vi]
			mn = mn.min(p)
			mx = mx.max(p)
		if mn.y > hips_fit.y - 0.2 * h or mx.y > hips_fit.y + 0.2 * h:
			continue                       # doesn't hang from the hips to below them
		if mx.x - mn.x < 0.12 * h:
			continue                       # too narrow to wrap both legs
		if mn.x > hips_fit.x - 0.05 * h or mx.x < hips_fit.x + 0.05 * h:
			continue                       # all on one side of the body
		var half := maxf((mx.x - mn.x) * 0.5, 0.0001)
		var drop := maxf(hips_fit.y - mn.y, 0.0001)
		for vi in comp:
			var p: Vector3 = to_fit * all_pts[vi]
			if p.y > hips_fit.y + 0.02 * h:
				continue                    # above the waist: normal weighting hands it to the spine
			# Each half of the coat rides the leg it covers, like a trouser leg; over the
			# narrow middle it blends into the other leg, so nothing is stitched to one.
			var u := clampf((p.x - hips_fit.x) / (half * 0.5), -1.0, 1.0)  # +1 its left side, -1 its right
			var down := clampf((hips_fit.y - p.y) / drop, 0.0, 1.0)       # full legs below the hips
			skirt_s[vi] = 0.95 * smoothstep(0.0, 0.3, down)
			skirt_u[vi] = u
			skirt_l[vi] = _argmin(dists[vi], left_leg)
			skirt_r[vi] = _argmin(dists[vi], right_leg)
	# Shoes are their own lumps of mesh, but they can share vertices with a coat's
	# hem, in which case they'd be skinned like the coat and stretch with it. A
	# small lump down at the feet only ever follows a foot bone, and rigidly.
	var low := INF
	for q in all_pts:
		low = minf(low, q.y)
	var foot_bones := PackedInt32Array([seg_index["LeftFoot"], seg_index["RightFoot"]])
	for isl in _islands(parts):
		if isl.size() < 4:
			continue
		var mn_i := Vector3(INF, INF, INF)
		var mx_i := Vector3(-INF, -INF, -INF)
		for vi in isl:
			mn_i = mn_i.min(all_pts[vi])
			mx_i = mx_i.max(all_pts[vi])
		var c := (mn_i + mx_i) * 0.5
		if c.y > low + 0.18 * h:
			continue                       # not down at the feet
		if (mx_i - mn_i).length() * 0.5 > RIGID_SPAN * h:
			continue                       # too big for a shoe: it bends with the leg
		var best := foot_bones[0]
		var best_d := INF
		for fb in foot_bones:
			var dd := _seg_dist(c, seg_a[fb], seg_b[fb])
			if dd < best_d:
				best_d = dd
				best = fb
		for vi in isl:
			nearest[vi] = best
			rigid_bone[vi] = best
			skirt_l[vi] = -1
			skirt_r[vi] = -1
	# skeleton (in the model's own space; every bone rest is just an offset)
	var root := Node3D.new()
	root.name = (source.get_file().get_basename() if source != "" else "Model").validate_node_name()
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	root.add_child(sk)
	sk.owner = root
	var index := {}
	for b in BONES:
		var i := sk.get_bone_count()
		sk.add_bone(b[0])
		index[b[0]] = i
		if b[1] != "":
			sk.set_bone_parent(i, index[b[1]])
	for b in BONES:
		var pos: Vector3 = j[b[0]]
		var par: Vector3 = j[b[1]] if b[1] != "" else Vector3.ZERO
		sk.set_bone_rest(index[b[0]], Transform3D(Basis(), pos - par))
	sk.reset_bone_poses()
	var skin := Skin.new()
	for b in BONES:
		skin.add_named_bind(b[0], Transform3D(Basis(), -(j[b[0]] as Vector3)))
	# build the skinned meshes, one MeshInstance3D per original surface group
	var offset := 0
	for p in parts:
		var arrays: Array = p.arrays
		var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(n * 4)
		weights.resize(n * 4)
		for k in n:
			var vi := offset + k
			var bw: Array
			if skirt_l[vi] >= 0:
				var s := clampf(skirt_s[vi], 0.0, 1.0)
				var u := clampf(skirt_u[vi], -1.0, 1.0)
				bw = [hips_bone, 1.0 - s,
						skirt_l[vi], s * (1.0 + u) * 0.5,
						skirt_r[vi], s * (1.0 - u) * 0.5, 0, 0.0]
			else:
				bw = _weights_for(dists[vi], nearest[vi], rigid_bone[vi], seg_nb[nearest[vi]])
			for w in 4:
				var bn: String = seg_names[bw[w * 2]]
				bones[k * 4 + w] = index[bn]
				weights[k * 4 + w] = bw[w * 2 + 1]
		offset += n
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat: Material = p.material
		mat = ModelFix.fix_material(mat, mesh, 0, source)
		if mat:
			mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = str(p.name).validate_node_name()
		mi.mesh = mesh
		mi.skin = skin
		sk.add_child(mi)
		mi.owner = root
		mi.skeleton = NodePath("..")
	root.set_meta("voidbound_autorig", true)
	return root


## Move the joints of stiff pieces to where the pieces meet: the joint above a
## stiff piece goes to the middle of the piece's end nearest its parent (when the
## parent bone has a stiff piece too). Bones in between with no piece of their
## own (Spine under a chest piece, Neck under a head piece) sit just past it.
static func _snap_joints(j: Dictionary, pts: PackedVector3Array, rigid_bone: PackedInt32Array, seg_names: Array, h: float) -> void:
	var by_bone := {}
	for vi in pts.size():
		if rigid_bone[vi] >= 0:
			var bn: String = seg_names[rigid_bone[vi]]
			if not by_bone.has(bn):
				by_bone[bn] = []
			(by_bone[bn] as Array).append(vi)
	var parent := {}
	for b in BONES:
		parent[b[0]] = b[1]
	for b in BONES:
		var name: String = b[0]
		if not by_bone.has(name) or not SEGS.has(name):
			continue
		var chain := [name]
		var up: String = parent[name]
		while up != "" and not by_bone.has(up):
			chain.push_front(up)
			up = parent[up]
		if up == "":
			continue                       # nothing stiff above it: leave the joint
		var end: Vector3 = j[SEGS[name][0]]
		var dir: Vector3 = end - (j[chain[0]] as Vector3)
		if dir.length() < 1e-6:
			continue
		dir = dir.normalized()
		var verts: Array = by_bone[name]
		var tmin := INF
		var tmax := -INF
		for vi in verts:
			var t := pts[vi].dot(dir)
			tmin = minf(tmin, t)
			tmax = maxf(tmax, t)
		var cut := tmin + 0.15 * (tmax - tmin)
		var sum := Vector3.ZERO
		var n := 0
		for vi in verts:
			if pts[vi].dot(dir) <= cut:
				sum += pts[vi]
				n += 1
		if n == 0:
			continue
		var contact := sum / n
		if contact.distance_to(j[chain[0]]) > 0.15 * h:
			continue                       # too far from where it was guessed: keep the guess
		for k in chain.size():
			j[chain[k]] = contact + dir * (0.03 * h * k)


## [bone index, weight] x4, flattened; the weights add up to 1. A vertex follows
## its bone and, near a joint, a little of the bones next to it in the skeleton.
static func _weights_for(d: PackedFloat32Array, primary: int, rigid: int, nbs: PackedInt32Array) -> Array:
	if rigid >= 0:
		return [rigid, 1.0, 0, 0.0, 0, 0.0, 0, 0.0]
	var cand := [[primary, 1.0]]
	for si in nbs:
		var w := exp(-SOFTNESS * maxf(0.0, d[si] - d[primary]))
		if w >= 0.05:
			cand.append([si, w])
	cand.sort_custom(func(x, y): return x[1] > y[1])
	cand = cand.slice(0, 4)
	var total := 0.0
	for c in cand:
		total += c[1]
	var out := []
	for i in 4:
		if i < cand.size():
			out.append(cand[i][0])
			out.append(cand[i][1] / total)
		else:
			out.append(0)
			out.append(0.0)
	return out


static func _argmin(d: PackedFloat32Array, among: PackedInt32Array) -> int:
	var best := among[0]
	for si in among:
		if d[si] < d[best]:
			best = si
	return best


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l := ab.length_squared()
	var t := 0.0 if l < 1e-12 else clampf((p - a).dot(ab) / l, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Every surface of every MeshInstance3D, with its vertices (normals, tangents)
## moved into the root's space: [{"arrays", "material", "name"}].
static func _collect(n: Node, xf: Transform3D, out: Array, is_root: bool) -> void:
	var here := xf
	if n is Node3D and not is_root:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh and (n as MeshInstance3D).visible:
		var mi := n as MeshInstance3D
		var nb := here.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var src: Array = mi.mesh.surface_get_arrays(s)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
					Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
				arrays[k] = src[k]
			var v := PackedVector3Array(src[Mesh.ARRAY_VERTEX])
			for i in v.size():
				v[i] = here * v[i]
			arrays[Mesh.ARRAY_VERTEX] = v
			if src[Mesh.ARRAY_NORMAL] is PackedVector3Array and not (src[Mesh.ARRAY_NORMAL] as PackedVector3Array).is_empty():
				var nn := PackedVector3Array(src[Mesh.ARRAY_NORMAL])
				for i in nn.size():
					nn[i] = (nb * nn[i]).normalized()
				arrays[Mesh.ARRAY_NORMAL] = nn
			if src[Mesh.ARRAY_TANGENT] is PackedFloat32Array and not (src[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
				var tt := PackedFloat32Array(src[Mesh.ARRAY_TANGENT])
				for i in range(0, tt.size(), 4):
					var t := (here.basis * Vector3(tt[i], tt[i + 1], tt[i + 2])).normalized()
					tt[i] = t.x
					tt[i + 1] = t.y
					tt[i + 2] = t.z
				arrays[Mesh.ARRAY_TANGENT] = tt
			# a mirrored transform turns the triangles inside out: flip them back
			if here.basis.determinant() < 0.0:
				_flip_winding(arrays)
			out.append({"arrays": arrays, "material": mi.get_active_material(s),
					"name": "%s_%d" % [mi.name, s] if mi.mesh.get_surface_count() > 1 else str(mi.name)})
	for c in n.get_children():
		_collect(c, here, out, false)


## Every mesh vertex of the model, in the space the node sits in (its own
## transform applied), for working out which way a model is turned.
static func vertices(raw: Node3D) -> PackedVector3Array:
	var parts: Array = []
	_collect(raw, Transform3D.IDENTITY, parts, false)
	var out := PackedVector3Array()
	for p in parts:
		out.append_array(p.arrays[Mesh.ARRAY_VERTEX])
	return out


static func _flip_winding(arrays: Array) -> void:
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
		var ii := PackedInt32Array(idx)
		for i in range(0, ii.size() - 2, 3):
			var t := ii[i + 1]
			ii[i + 1] = ii[i + 2]
			ii[i + 2] = t
		arrays[Mesh.ARRAY_INDEX] = ii
		return
	# no index: make one in the flipped order
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var ii := PackedInt32Array()
	for i in range(0, n - 2, 3):
		ii.append_array([i, i + 2, i + 1])
	arrays[Mesh.ARRAY_INDEX] = ii


## The mesh's separate lumps as built - one per triangle island, no welding: a shoe,
## a hand, the coat. Vertices that two parts merely share by position stay apart
## here, which is what tells a boot glued to a coat's hem from the coat itself.
static func _islands(parts: Array) -> Array:
	var parent := PackedInt32Array()
	var total := 0
	for p in parts:
		total += (p.arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	parent.resize(total)
	for i in total:
		parent[i] = i
	var offset := 0
	for p in parts:
		var arrays: Array = p.arrays
		var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var idx = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
			var ii := idx as PackedInt32Array
			for t in range(0, ii.size() - 2, 3):
				_union(parent, offset + ii[t], offset + ii[t + 1])
				_union(parent, offset + ii[t], offset + ii[t + 2])
		else:
			for t in range(0, n - 2, 3):
				_union(parent, offset + t, offset + t + 1)
				_union(parent, offset + t, offset + t + 2)
		offset += n
	var groups := {}
	for i in total:
		var r := _find(parent, i)
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(i)
	return groups.values()


## The mesh's separate pieces: vertex index lists (welded by position, joined by triangles).
static func _pieces(parts: Array, all_pts: PackedVector3Array, h: float) -> Array:
	var parent := PackedInt32Array()
	parent.resize(all_pts.size())
	for i in all_pts.size():
		parent[i] = i
	var eps := maxf(h * 0.002, 1e-6)
	var offset := 0
	for p in parts:
		var arrays: Array = p.arrays
		var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		# Vertices at the same spot are one piece, but never across two surfaces: a
		# model's separate parts (a shoe standing at the coat's hem, a hand on a
		# sleeve) must stay separate pieces, or they get skinned like their neighbour.
		var seen := {}
		for k in n:
			var key := Vector3i((all_pts[offset + k] / eps).round())
			if seen.has(key):
				_union(parent, offset + k, offset + int(seen[key]))
			else:
				seen[key] = k
		var idx = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
			for t in range(0, idx.size() - 2, 3):
				_union(parent, offset + idx[t], offset + idx[t + 1])
				_union(parent, offset + idx[t], offset + idx[t + 2])
		else:
			for t in range(0, n - 2, 3):
				_union(parent, offset + t, offset + t + 1)
				_union(parent, offset + t, offset + t + 2)
		offset += n
	var groups := {}
	for i in all_pts.size():
		var r := _find(parent, i)
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(i)
	return groups.values()


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


# ---------------------------------------------------------------- joints
## Joint positions (in the frame the points are given in: up +Y, facing +Z), plus
## "_height". {} when the shape doesn't look like a standing figure.
static func joints(pts: PackedVector3Array) -> Dictionary:
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var h := hi.y - lo.y
	if h <= 0.0:
		return {}
	var yf := func(f: float) -> float: return lo.y + f * h
	# the middle: the head's centre
	var cx := _mean_x(pts, func(p): return p.y > yf.call(0.9), (lo.x + hi.x) * 0.5)
	var zc := func(f: float) -> float:
		var s := 0.0
		var n := 0
		for p in pts:
			if absf(p.y - yf.call(f)) < 0.03 * h and absf(p.x - cx) < 0.12 * h:
				s += p.z
				n += 1
		return s / n if n > 0 else (lo.z + hi.z) * 0.5
	var j := {"_height": h}
	for b in [["Hips", 0.52], ["Spine", 0.62], ["Chest", 0.72], ["Neck", 0.83], ["Head", 0.87]]:
		j[b[0]] = Vector3(cx, yf.call(b[1]), zc.call(b[1]))
	j["HeadTop"] = Vector3(cx, hi.y, zc.call(0.9))
	for side in [["Left", 1.0], ["Right", -1.0]]:
		var s: float = side[1]
		var nm: String = side[0]
		# --- arm
		var widest := 0.0
		var widest_p := Vector3.ZERO
		for p in pts:
			if p.y > yf.call(0.3) and p.y < yf.call(0.95):
				var d := s * (p.x - cx)
				if d > widest:
					widest = d
					widest_p = p
		var tip: Vector3
		var shoulder: Vector3
		if widest > 0.33 * h:
			# arms out (T / A pose): the hand is the far end
			tip = widest_p
			shoulder = Vector3(cx + s * minf(0.11 * h, widest * 0.3), yf.call(0.8), zc.call(0.8))
		else:
			# arms down: the hand is the lowest thing out at the side
			var tip_d := 0.0
			for p in pts:
				if p.y > yf.call(0.25) and p.y < yf.call(0.66):
					tip_d = maxf(tip_d, s * (p.x - cx))
			if tip_d <= 0.0:
				return {}
			tip = Vector3(cx + s * tip_d, yf.call(0.45), zc.call(0.45))
			var lowest := INF
			for p in pts:
				if p.y > yf.call(0.25) and p.y < yf.call(0.66) and s * (p.x - cx) >= 0.75 * tip_d and p.y < lowest:
					lowest = p.y
					tip = p
			var col := 0.0
			var nc := 0
			for p in pts:
				var d := s * (p.x - cx)
				if p.y > yf.call(0.55) and p.y < yf.call(0.72) and d >= 0.75 * tip_d:
					col += d
					nc += 1
			col = col / nc if nc > 0 else tip_d * 0.85
			shoulder = Vector3(cx + s * col, yf.call(0.8), zc.call(0.8))
		var to_sh := shoulder - tip
		var wrist := tip + (to_sh.normalized() * 0.09 * h if to_sh.length() > 0.0001 else Vector3.UP * 0.09 * h)
		var elbow := (shoulder + wrist) * 0.5 - Vector3(0, 0, 0.02 * h)     # bends backwards
		j[nm + "Arm"] = shoulder
		j[nm + "ForeArm"] = elbow
		j[nm + "Hand"] = wrist
		j[nm + "HandEnd"] = tip
		# --- leg
		var knee_x := cx + s * 0.08 * h
		var knee_z: float = zc.call(0.3)
		var sx := 0.0
		var sz := 0.0
		var n := 0
		for p in pts:
			if p.y > yf.call(0.2) and p.y < yf.call(0.35) and s * (p.x - cx) > 0.01 * h:
				sx += p.x
				sz += p.z
				n += 1
		if n > 0:
			knee_x = sx / n
			knee_z = sz / n
		var toe := Vector3(knee_x, lo.y, knee_z + 0.1 * h)
		var best_z := -INF
		for p in pts:
			if p.y < yf.call(0.07) and s * (p.x - cx) > 0.0 and p.z > best_z:
				best_z = p.z
				toe = p
		var ax := 0.0
		var az := 0.0
		n = 0
		for p in pts:
			if p.y > yf.call(0.06) and p.y < yf.call(0.12) and s * (p.x - cx) > 0.0:
				ax += p.x
				az += p.z
				n += 1
		var ankle := Vector3(ax / n, yf.call(0.055), az / n) if n > 0 else Vector3(knee_x, yf.call(0.055), knee_z)
		j[nm + "UpLeg"] = Vector3(knee_x, yf.call(0.5), zc.call(0.5))
		j[nm + "Leg"] = Vector3(knee_x, yf.call(0.28), knee_z + 0.01 * h)     # bends forwards
		j[nm + "Foot"] = ankle
		j[nm + "Toe"] = Vector3(toe.x, yf.call(0.01), toe.z)
	return j


static func _mean_x(pts: PackedVector3Array, keep: Callable, fallback: float) -> float:
	var s := 0.0
	var n := 0
	for p in pts:
		if keep.call(p):
			s += p.x
			n += 1
	return s / n if n > 0 else fallback

@tool
class_name AnimClip
extends Resource
## A retargetable animation clip for CharacterRig, made in the editor's Workshop
## (ANIMATIONS tab) or baked from a model's own animations. Saved as a .tres in a
## chapter's anims/ folder and referenced from CharacterData.animations.
##
## A clip is a list of full-body keyframes. Each key stores, per humanoid
## "role" (hips, spine, l_arm ...), a rotation relative to the role's parent,
## expressed in the actor's space (+Y up, facing -Z, character's left = -X),
## plus a root offset that moves the whole model. Because the rotations are
## relative to the model's rest pose and not tied to bone names, one clip
## plays on every humanoid model and on the mannequin.
## Clips retarget best between models that share a rest pose (T-pose vs A-pose).

const BODY_ROLES := ["hips", "spine", "chest", "head",
		"l_arm", "l_fore", "l_hand", "r_arm", "r_fore", "r_hand",
		"l_leg", "l_knee", "l_foot", "r_leg", "r_knee", "r_foot"]
## Fingers: thumb, index, middle, ring, pinky; 1 = knuckle, 3 = tip joint.
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]
const FINGER_ROLES := [
	"l_thumb1", "l_thumb2", "l_thumb3", "l_index1", "l_index2", "l_index3",
	"l_middle1", "l_middle2", "l_middle3", "l_ring1", "l_ring2", "l_ring3",
	"l_pinky1", "l_pinky2", "l_pinky3", "r_thumb1", "r_thumb2", "r_thumb3",
	"r_index1", "r_index2", "r_index3", "r_middle1", "r_middle2", "r_middle3",
	"r_ring1", "r_ring2", "r_ring3", "r_pinky1", "r_pinky2", "r_pinky3",
]
## Parents always come before their children (apply_pose relies on it).
const ROLES := [
	"hips", "spine", "chest", "head", "l_arm", "l_fore",
	"l_hand", "r_arm", "r_fore", "r_hand", "l_leg", "l_knee",
	"l_foot", "r_leg", "r_knee", "r_foot", "l_thumb1", "l_thumb2",
	"l_thumb3", "l_index1", "l_index2", "l_index3", "l_middle1", "l_middle2",
	"l_middle3", "l_ring1", "l_ring2", "l_ring3", "l_pinky1", "l_pinky2",
	"l_pinky3", "r_thumb1", "r_thumb2", "r_thumb3", "r_index1", "r_index2",
	"r_index3", "r_middle1", "r_middle2", "r_middle3", "r_ring1", "r_ring2",
	"r_ring3", "r_pinky1", "r_pinky2", "r_pinky3",
]
const PARENT := {
	"hips": "", "spine": "hips", "chest": "spine", "head": "chest",
	"l_arm": "chest", "l_fore": "l_arm", "l_hand": "l_fore",
	"r_arm": "chest", "r_fore": "r_arm", "r_hand": "r_fore",
	"l_leg": "hips", "l_knee": "l_leg", "l_foot": "l_knee",
	"r_leg": "hips", "r_knee": "r_leg", "r_foot": "r_knee",
	"l_thumb1": "l_hand", "l_thumb2": "l_thumb1", "l_thumb3": "l_thumb2",
	"l_index1": "l_hand", "l_index2": "l_index1", "l_index3": "l_index2",
	"l_middle1": "l_hand", "l_middle2": "l_middle1", "l_middle3": "l_middle2",
	"l_ring1": "l_hand", "l_ring2": "l_ring1", "l_ring3": "l_ring2",
	"l_pinky1": "l_hand", "l_pinky2": "l_pinky1", "l_pinky3": "l_pinky2",
	"r_thumb1": "r_hand", "r_thumb2": "r_thumb1", "r_thumb3": "r_thumb2",
	"r_index1": "r_hand", "r_index2": "r_index1", "r_index3": "r_index2",
	"r_middle1": "r_hand", "r_middle2": "r_middle1", "r_middle3": "r_middle2",
	"r_ring1": "r_hand", "r_ring2": "r_ring1", "r_ring3": "r_ring2",
	"r_pinky1": "r_hand", "r_pinky2": "r_pinky1", "r_pinky3": "r_pinky2",
}
const MIRROR := {
	"l_arm": "r_arm", "l_fore": "r_fore", "l_hand": "r_hand",
	"r_arm": "l_arm", "r_fore": "l_fore", "r_hand": "l_hand",
	"l_leg": "r_leg", "l_knee": "r_knee", "l_foot": "r_foot",
	"r_leg": "l_leg", "r_knee": "l_knee", "r_foot": "l_foot",
	"l_thumb1": "r_thumb1", "l_thumb2": "r_thumb2", "l_thumb3": "r_thumb3",
	"l_index1": "r_index1", "l_index2": "r_index2", "l_index3": "r_index3",
	"l_middle1": "r_middle1", "l_middle2": "r_middle2", "l_middle3": "r_middle3",
	"l_ring1": "r_ring1", "l_ring2": "r_ring2", "l_ring3": "r_ring3",
	"l_pinky1": "r_pinky1", "l_pinky2": "r_pinky2", "l_pinky3": "r_pinky3",
	"r_thumb1": "l_thumb1", "r_thumb2": "l_thumb2", "r_thumb3": "l_thumb3",
	"r_index1": "l_index1", "r_index2": "l_index2", "r_index3": "l_index3",
	"r_middle1": "l_middle1", "r_middle2": "l_middle2", "r_middle3": "l_middle3",
	"r_ring1": "l_ring1", "r_ring2": "l_ring2", "r_ring3": "l_ring3",
	"r_pinky1": "l_pinky1", "r_pinky2": "l_pinky2", "r_pinky3": "l_pinky3",
}
## Ready-made hand shapes (degrees of curl for joints 1, 2, 3; thumb separately).
const HAND_SHAPES := {
	"relaxed": {"curl": [14.0, 20.0, 14.0], "thumb": [12.0, 10.0, 6.0]},
	"open": {"curl": [0.0, 0.0, 0.0], "thumb": [0.0, 0.0, 0.0]},
	"fist": {"curl": [85.0, 100.0, 70.0], "thumb": [38.0, 40.0, 30.0]},
	"grip": {"curl": [50.0, 60.0, 45.0], "thumb": [30.0, 30.0, 20.0]},
	"point": {"curl": [85.0, 100.0, 70.0], "thumb": [38.0, 40.0, 30.0], "straight": ["index"]},
	"claw": {"curl": [-10.0, 60.0, 60.0], "thumb": [10.0, 30.0, 30.0]},
}


## Rig states a clip can be assigned to (CharacterData.animations keys).
const STATES := ["idle", "move", "run", "crouch", "crouch_move", "work", "downed",
		"carried", "hooked", "carry", "swing", "stunned"]
const STATE_HELP := {
	"idle": "standing still",
	"move": "walking (survivors) / moving (killers)",
	"run": "sprinting; falls back to move",
	"crouch": "crouched, also healing / reviving",
	"crouch_move": "crouch-walking; falls back to crouch",
	"work": "repairing, opening gates, kicking gens",
	"downed": "on the ground, crawling",
	"carried": "over the killer's shoulder",
	"hooked": "hanging on a hook",
	"carry": "killer carrying someone",
	"swing": "killer attack (one-shot, plays over the rest)",
	"stunned": "stunned / blinded",
}

@export var id := ""
@export var display_name := ""
@export var length := 1.0
@export var loop := true
## Movement speed (m/s) the clip was made for. Walk/run clips play faster or
## slower to match the real speed. 0 = always play at normal speed.
@export var speed_ref := 0.0

## Sorted by time: [{ "t": float, "root": Vector3, "rot": {role: Quaternion}, "i": interpolation }]
@export_storage var keys: Array = []


static func slug(text: String) -> String:
	var out := ""
	for ch in text.to_lower().strip_edges():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif out != "" and not out.ends_with("_"):
			out += "_"
	return out.trim_suffix("_")


static func empty_pose() -> Dictionary:
	return {"_root": Vector3.ZERO}


# ---------------------------------------------------------------- sampling
## How the pose gets from one key to the next (stored per key, "i"):
##   smooth  curves through the keys (no sudden changes of speed)  - default
##   linear  straight from key to key at a constant speed
##   ease    slows into and out of every key
##   step    holds the pose, then jumps to the next key
const INTERPS := ["smooth", "linear", "ease", "step"]


## Pose at time t: {role: Quaternion, "_root": Vector3}. Missing roles = rest.
func sample(t: float) -> Dictionary:
	var n := keys.size()
	if n == 0:
		return empty_pose()
	if n == 1:
		return _key_pose(keys[0])
	if loop and length > 0.0:
		t = fposmod(t, length)
	else:
		t = clampf(t, 0.0, length)
	var first: Dictionary = keys[0]
	var last: Dictionary = keys[n - 1]
	var ia := -1
	var w := 0.0
	if t < first.t or t >= last.t:
		if not loop:
			return _key_pose(first if t < first.t else last)
		ia = n - 1
		var span: float = (length - last.t) + first.t
		var into: float = (t - last.t) if t >= last.t else (t + length - last.t)
		w = into / maxf(span, 0.0001)
	else:
		for i in n - 1:
			if t >= keys[i].t and t < keys[i + 1].t:
				ia = i
				w = (t - keys[i].t) / maxf(keys[i + 1].t - keys[i].t, 0.0001)
				break
		if ia < 0:
			return _key_pose(last)
	var ib := _wrap(ia + 1)
	var a: Dictionary = keys[ia]
	var b: Dictionary = keys[ib]
	match str(a.get("i", "smooth")):
		"step":
			return _key_pose(a)
		"linear":
			return blend(_key_pose(a), _key_pose(b), w)
		"ease":
			return blend(_key_pose(a), _key_pose(b), smoothstep(0.0, 1.0, w))
	return _cubic(_key_pose(keys[_wrap(ia - 1)]), _key_pose(a), _key_pose(b), _key_pose(keys[_wrap(ib + 1)]), w)


## Next / previous key index, wrapping round for looping clips, clamped otherwise.
func _wrap(i: int) -> int:
	var n := keys.size()
	if loop:
		return posmod(i, n)
	return clampi(i, 0, n - 1)


static func _key_pose(k: Dictionary) -> Dictionary:
	var p: Dictionary = (k.rot as Dictionary).duplicate()
	p["_root"] = k.get("root", Vector3.ZERO)
	return p


## Blend two poses (w = 0 -> a, 1 -> b).
static func blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	w = clampf(w, 0.0, 1.0)
	var out := {}
	for role in ROLES:
		var qa: Quaternion = a.get(role, Quaternion.IDENTITY)
		var qb: Quaternion = b.get(role, Quaternion.IDENTITY)
		if qa.is_equal_approx(Quaternion.IDENTITY) and qb.is_equal_approx(Quaternion.IDENTITY):
			continue
		out[role] = qa.slerp(qb, w)
	out["_root"] = (a.get("_root", Vector3.ZERO) as Vector3).lerp(b.get("_root", Vector3.ZERO), w)
	return out


## Smooth curve from a to b that also looks at the keys before (pre) and after (post).
static func _cubic(pre: Dictionary, a: Dictionary, b: Dictionary, post: Dictionary, w: float) -> Dictionary:
	w = clampf(w, 0.0, 1.0)
	var out := {}
	for role in ROLES:
		var qa: Quaternion = a.get(role, Quaternion.IDENTITY)
		var qb: Quaternion = b.get(role, Quaternion.IDENTITY)
		var qp: Quaternion = pre.get(role, Quaternion.IDENTITY)
		var qn: Quaternion = post.get(role, Quaternion.IDENTITY)
		if qa.is_equal_approx(Quaternion.IDENTITY) and qb.is_equal_approx(Quaternion.IDENTITY) and qp.is_equal_approx(Quaternion.IDENTITY) and qn.is_equal_approx(Quaternion.IDENTITY):
			continue
		out[role] = qa.spherical_cubic_interpolate(qb, qp, qn, w).normalized()
	var ra: Vector3 = a.get("_root", Vector3.ZERO)
	out["_root"] = ra.cubic_interpolate(b.get("_root", Vector3.ZERO), pre.get("_root", Vector3.ZERO), post.get("_root", Vector3.ZERO), w)
	return out


## Swap left and right (mirror across the actor's YZ plane).
static func mirror_pose(p: Dictionary) -> Dictionary:
	var out := {}
	for role in ROLES:
		if not p.has(role):
			continue
		var q: Quaternion = p[role]
		out[MIRROR.get(role, role)] = Quaternion(q.x, -q.y, -q.z, q.w)
	var r: Vector3 = p.get("_root", Vector3.ZERO)
	out["_root"] = Vector3(-r.x, r.y, r.z)
	return out


## Finger rotations for one hand ("l" or "r") in one of HAND_SHAPES. curl_scale
## bends the whole hand more (1 = as listed). Fingers curl toward the palm.
static func hand_pose(shape: String, side: String, curl_scale := 1.0) -> Dictionary:
	var h: Dictionary = HAND_SHAPES.get(shape, HAND_SHAPES.relaxed)
	var sx := 1.0 if side == "l" else -1.0
	var out := {}
	for f in FINGERS:
		for seg in 3:
			var role := "%s_%s%d" % [side, f, seg + 1]
			var q: Quaternion
			if f == "thumb":
				var a := deg_to_rad(float(h.thumb[seg]) * curl_scale)
				q = Quaternion(Vector3.RIGHT, -a) * Quaternion(Vector3.BACK, sx * a * 0.35)
			else:
				var c := float(h.curl[seg])
				if (h.get("straight", []) as Array).has(f):
					c = 0.0
				q = Quaternion(Vector3.BACK, sx * deg_to_rad(c * curl_scale))
			if not q.is_equal_approx(Quaternion.IDENTITY):
				out[role] = q
	return out


## Largest joint difference between two poses, in degrees.
static func pose_difference(a: Dictionary, b: Dictionary) -> float:
	var worst := 0.0
	for role in ROLES:
		var qa: Quaternion = a.get(role, Quaternion.IDENTITY)
		var qb: Quaternion = b.get(role, Quaternion.IDENTITY)
		worst = maxf(worst, rad_to_deg(qa.angle_to(qb)))
	var ra: Vector3 = a.get("_root", Vector3.ZERO)
	worst = maxf(worst, ra.distance_to(b.get("_root", Vector3.ZERO)) * 100.0)    # 1 cm ~ 1 degree
	return worst


# ---------------------------------------------------------------- editing
func key_index_at(t: float, eps := 0.01) -> int:
	for i in keys.size():
		if absf(keys[i].t - t) <= eps:
			return i
	return -1


func pose_of_key(i: int) -> Dictionary:
	return _key_pose(keys[i]) if i >= 0 and i < keys.size() else empty_pose()


## Insert or replace the key at time t (a replaced key keeps its interpolation).
func set_key(t: float, pose: Dictionary, interp := "") -> int:
	t = clampf(t, 0.0, length)
	var rot := {}
	for role in ROLES:
		if pose.has(role):
			var q: Quaternion = pose[role]
			if not q.is_equal_approx(Quaternion.IDENTITY):
				rot[role] = q.normalized()
	var i := key_index_at(t)
	if interp == "":
		interp = str(keys[i].get("i", "smooth")) if i >= 0 else "smooth"
	var k := {"t": t, "root": pose.get("_root", Vector3.ZERO), "rot": rot, "i": interp}
	if i >= 0:
		keys[i] = k
		return i
	keys.append(k)
	_sort()
	return keys.find(k)


func remove_key(i: int) -> void:
	if i >= 0 and i < keys.size():
		keys.remove_at(i)


## Move key i to time t (replacing a key already there). Returns its new index.
func move_key(i: int, t: float) -> int:
	if i < 0 or i >= keys.size():
		return -1
	t = clampf(t, 0.0, length)
	var k: Dictionary = keys[i]
	var other := key_index_at(t, 0.0001)
	if other >= 0 and other != i:
		keys.remove_at(other)
	k.t = t
	_sort()
	return keys.find(k)


func set_interp(i: int, mode: String) -> void:
	if i >= 0 and i < keys.size():
		keys[i]["i"] = mode


func _sort() -> void:
	keys.sort_custom(func(x, y): return x.t < y.t)


## Scale every key time so the clip lasts `new_length` seconds.
func retime(new_length: float) -> void:
	new_length = maxf(new_length, 0.05)
	var k := new_length / maxf(length, 0.0001)
	for key in keys:
		key.t = key.t * k
	length = new_length


## Soften jitter: every key is pulled toward the average of its neighbours.
## strength 0..1. Only keys in `which` (indices), or all when empty.
func smooth_keys(strength := 0.5, which: Array = []) -> void:
	var n := keys.size()
	if n < 3:
		return
	var poses := []
	for i in n:
		poses.append(_key_pose(keys[i]))
	for i in n:
		if not which.is_empty() and not which.has(i):
			continue
		if not loop and (i == 0 or i == n - 1):
			continue
		var avg := blend(poses[_wrap(i - 1)], poses[_wrap(i + 1)], 0.5)
		var p := blend(poses[i], avg, strength)
		keys[i]["rot"] = _rot_of(p)
		keys[i]["root"] = p.get("_root", Vector3.ZERO)


## Drop keys the clip doesn't need (they can be rebuilt from their neighbours
## within `tolerance` degrees). Great after importing a 30-keys-a-second clip.
## Returns how many keys were removed.
func reduce_keys(tolerance := 2.0) -> int:
	var removed := 0
	var changed := true
	while changed:
		changed = false
		var i := 1
		while i < keys.size() - 1:
			var a: Dictionary = keys[i - 1]
			var b: Dictionary = keys[i + 1]
			var k: Dictionary = keys[i]
			var w: float = (k.t - a.t) / maxf(b.t - a.t, 0.0001)
			var guess := blend(_key_pose(a), _key_pose(b), w)
			if pose_difference(guess, _key_pose(k)) <= tolerance:
				keys.remove_at(i)
				removed += 1
				changed = true
			else:
				i += 1
	return removed


## Swap left and right for the whole clip.
func mirror_clip() -> void:
	for k in keys:
		var p := mirror_pose(_key_pose(k))
		k["rot"] = _rot_of(p)
		k["root"] = p.get("_root", Vector3.ZERO)


## Play the clip backwards.
func reverse_clip() -> void:
	for k in keys:
		k.t = clampf(length - k.t, 0.0, length)
	_sort()


## Make the last key match the first, so a loop doesn't pop.
func match_ends() -> void:
	if keys.size() < 2:
		return
	var f := _key_pose(keys[0])
	var last: Dictionary = keys[keys.size() - 1]
	last["rot"] = _rot_of(f)
	last["root"] = f.get("_root", Vector3.ZERO)


## Set every key's interpolation.
func set_all_interp(mode: String) -> void:
	for k in keys:
		k["i"] = mode


static func _rot_of(p: Dictionary) -> Dictionary:
	var rot := {}
	for role in ROLES:
		if p.has(role):
			var q: Quaternion = p[role]
			if not q.is_equal_approx(Quaternion.IDENTITY):
				rot[role] = q.normalized()
	return rot


func duplicate_clip() -> AnimClip:
	var c := AnimClip.new()
	c.from_dict(to_dict())
	return c


# ---------------------------------------------------------------- JSON
func to_dict() -> Dictionary:
	var ks := []
	for k in keys:
		var rot := {}
		for role in k.rot:
			var q: Quaternion = k.rot[role]
			rot[role] = [snappedf(q.x, 0.00001), snappedf(q.y, 0.00001), snappedf(q.z, 0.00001), snappedf(q.w, 0.00001)]
		var r: Vector3 = k.root
		ks.append({"t": snappedf(k.t, 0.0001), "root": [snappedf(r.x, 0.0001), snappedf(r.y, 0.0001), snappedf(r.z, 0.0001)], "rot": rot, "i": str(k.get("i", "smooth"))})
	return {"id": id, "name": display_name, "length": length, "loop": loop, "speed_ref": speed_ref, "keys": ks}


func from_dict(d: Dictionary) -> AnimClip:
	id = str(d.get("id", id))
	display_name = str(d.get("name", id))
	length = float(d.get("length", 1.0))
	loop = bool(d.get("loop", true))
	speed_ref = float(d.get("speed_ref", 0.0))
	keys.clear()
	for k in d.get("keys", []):
		var rot := {}
		var src: Dictionary = k.get("rot", {})
		for role in src:
			var a: Array = src[role]
			if a.size() == 4:
				rot[role] = Quaternion(float(a[0]), float(a[1]), float(a[2]), float(a[3])).normalized()
		var r: Array = k.get("root", [0, 0, 0])
		keys.append({"t": float(k.get("t", 0.0)), "root": Vector3(float(r[0]), float(r[1]), float(r[2])), "rot": rot, "i": str(k.get("i", "smooth"))})
	_sort()
	return self


static func load_json(path: String) -> AnimClip:
	if not FileAccess.file_exists(path):
		return null
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("[AnimClip] bad JSON in %s" % path)
		return null
	var c := AnimClip.new().from_dict(d)
	if c.id == "":
		c.id = path.get_file().get_basename()
	return c


func save_json(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t"))
	return OK

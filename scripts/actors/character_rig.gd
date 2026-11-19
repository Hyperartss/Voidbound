@tool
class_name CharacterRig
extends Node3D
## Shows a character model and animates it procedurally (the Unity project's
## animation clips came from packs that aren't in the repo). Works with any
## humanoid skeleton that uses the common bone names ("Left arm",
## "LeftUpLeg", "mixamorig:LeftArm", ...). Models face +Z; this node turns
## them to face -Z like every actor. With no model it builds a mannequin.
##
## Poses: "idle", "move" (uses `speed`), "crouch", "work", "downed", "carried",
## "hooked", "carry" (killer holding someone), "swing", "stunned".
##
## A character can replace any of those with an animation (CharacterData.animations):
## an AnimClip made in the editor's Workshop (animation editor), or "model:<name>" to
## play an animation that came inside the model file. States without one stay procedural.
## @tool so the Workshop can preview it inside the Godot editor.

var pose := "idle"
var speed := 0.0           # m/s, drives the walk cycle
var height := 1.8
var _phase := 0.0
var _swing_t := 0.0

var model: Node3D
var skel: Skeleton3D
var _b := {}               # role -> bone index
var _rest_dir := {}        # bone -> rest direction (skeleton space) to its child
var _rest_q := {}          # bone -> rest global rotation (skeleton space)
var _model_to_skel := Basis()
var _mannequin: Node3D
var _parts := {}
var _mats: Array = []
var _blend := {}           # smoothed angles

# --- clips (Workshop animations) ---
var anims: Dictionary = {}         # state -> AnimClip | "model:<name>"
## Editor: when set (a pose dictionary, see AnimClip), the rig shows exactly this pose.
var override_pose = null
var _mode := "proc"                # "proc", "clip", "model"
var _clip_state := ""
var _clip_t := 0.0
var _last_pose := {}
var _fade_from := {}
var _fade := 1.0
var _anim_player: AnimationPlayer
var _model_anim := ""
var _posed_parent := {}            # role -> nearest ancestor role that exists in the skeleton
var _baking := false
## Clips are made for a T-pose (arms straight out, legs down). Many models rest in
## an A-pose or similar, so each bone gets a fix: the turn (actor space) from the
## model's own rest to that T-pose. Poses are applied on top of it.
var _fix := {}
var _fix_ready := false
const FADE_TIME := 0.15

const NAMES := {
	"hips": ["hips", "pelvis", "mixamorig:hips"],
	"spine": ["spine", "spine1", "mixamorig:spine"],
	"chest": ["chest", "upper chest", "spine2", "mixamorig:spine2"],
	"head": ["head", "mixamorig:head"],
	"l_arm": ["left arm", "leftarm", "l_upperarm", "upperarm_l", "mixamorig:leftarm", "leftupperarm"],
	"l_fore": ["left elbow", "leftforearm", "l_forearm", "lowerarm_l", "mixamorig:leftforearm", "leftlowerarm"],
	"l_hand": ["left wrist", "lefthand", "l_hand", "hand_l", "mixamorig:lefthand"],
	"r_arm": ["right arm", "rightarm", "r_upperarm", "upperarm_r", "mixamorig:rightarm", "rightupperarm"],
	"r_fore": ["right elbow", "rightforearm", "r_forearm", "lowerarm_r", "mixamorig:rightforearm", "rightlowerarm"],
	"r_hand": ["right wrist", "righthand", "r_hand", "hand_r", "mixamorig:righthand"],
	"l_leg": ["left leg", "leftupleg", "l_thigh", "thigh_l", "mixamorig:leftupleg", "leftupperleg"],
	"l_knee": ["left knee", "leftleg", "l_calf", "calf_l", "mixamorig:leftleg", "leftlowerleg"],
	"l_foot": ["left ankle", "leftfoot", "l_foot", "foot_l", "mixamorig:leftfoot"],
	"r_leg": ["right leg", "rightupleg", "r_thigh", "thigh_r", "mixamorig:rightupleg", "rightupperleg"],
	"r_knee": ["right knee", "rightleg", "r_calf", "calf_r", "mixamorig:rightleg", "rightlowerleg"],
	"r_foot": ["right ankle", "rightfoot", "r_foot", "foot_r", "mixamorig:rightfoot"],
}


func setup(scene: PackedScene, h: float, color: Color, animations := {}) -> void:
	height = h
	anims = animations
	if scene:
		model = scene.instantiate()
		model.rotation.y = PI          # models face +Z, actors face -Z
		# lights / cameras that came inside the model file, missing textures ...
		ModelFix.clean(model)
		add_child(model)
		var sks := model.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			skel = sks[0]
			_map_bones()
		var aps := model.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			_anim_player = aps[0]
			_anim_player.stop()
	else:
		_build_mannequin(color)


## Animations stored inside the model (for "model:<name>").
func model_animations() -> PackedStringArray:
	var out := PackedStringArray()
	if _anim_player:
		for a in _anim_player.get_animation_list():
			if a != "RESET":
				out.append(a)
	return out


## Roles this rig can actually pose (skeleton bones found, or the mannequin's parts).
func posable_roles() -> Array:
	if skel:
		return AnimClip.ROLES.filter(func(r): return _b.has(r))
	return AnimClip.ROLES.duplicate()


func _map_bones() -> void:
	var lower := {}
	for i in skel.get_bone_count():
		lower[skel.get_bone_name(i).to_lower()] = i
	for role in NAMES:
		for n in NAMES[role]:
			if lower.has(n):
				_b[role] = lower[n]
				break
	# directions from each bone to the next one in its limb, in skeleton space
	var chains := [["l_arm", "l_fore"], ["l_fore", "l_hand"], ["r_arm", "r_fore"], ["r_fore", "r_hand"],
			["l_leg", "l_knee"], ["l_knee", "l_foot"], ["r_leg", "r_knee"], ["r_knee", "r_foot"],
			["spine", "chest"], ["chest", "head"]]
	for c in chains:
		if _b.has(c[0]) and _b.has(c[1]):
			var a: Transform3D = skel.get_bone_global_rest(_b[c[0]])
			var b: Transform3D = skel.get_bone_global_rest(_b[c[1]])
			var d := b.origin - a.origin
			if d.length() > 0.0001:
				_rest_dir[c[0]] = d.normalized()
	_map_fingers()
	for role in _b:
		_rest_q[role] = skel.get_bone_global_rest(_b[role]).basis.get_rotation_quaternion()
	# which role is each role's nearest posed ancestor in this skeleton
	var role_of := {}
	for role in _b:
		role_of[_b[role]] = role
	for role in _b:
		var i: int = skel.get_bone_parent(_b[role])
		_posed_parent[role] = ""
		while i >= 0:
			if role_of.has(i):
				_posed_parent[role] = role_of[i]
				break
			i = skel.get_bone_parent(i)


## Finger bones, whatever the naming (Mixamo "LeftHandIndex1", Unity "Left Index
## Proximal", Rigify "f_index.01.L", UE "index_01_l", VRChat "IndexFinger1_L" ...):
## the bones under each hand whose name says the side and the finger, taken in
## order from the knuckle out (the first three; tip / end bones are skipped).
const FINGER_WORDS := {"thumb": ["thumb"], "index": ["index"], "middle": ["middle"], "ring": ["ring"], "pinky": ["pinky", "pinkie", "little", "small"]}


func _map_fingers() -> void:
	var found := {}
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).to_lower()
		if n.ends_with("end") or n.contains("tip") or n.contains("nub"):
			continue
		var side := _side_of(n)
		if side == "" or not _b.has(side + "_hand"):
			continue
		if not _is_under(i, _b[side + "_hand"]):
			continue
		for f in FINGER_WORDS:
			for w in FINGER_WORDS[f]:
				if n.contains(w):
					var key: String = side + "_" + f
					if not found.has(key):
						found[key] = []
					found[key].append(i)
					break
	for key in found:
		var bones: Array = found[key]
		bones.sort_custom(func(a, b): return _depth(a) < _depth(b))
		for j in mini(3, bones.size()):
			_b["%s%d" % [key, j + 1]] = bones[j]


static func _side_of(n: String) -> String:
	if n.contains("left"):
		return "l"
	if n.contains("right"):
		return "r"
	var t := n.replace("mixamorig:", "").replace("mixamorig_", "")
	for side in ["l", "r"]:
		for sep in ["_", ".", " ", "-"]:
			if t.ends_with(sep + side) or t.begins_with(side + sep) or t.contains(sep + side + sep):
				return side
	return ""


func _is_under(bone: int, ancestor: int) -> bool:
	var i := skel.get_bone_parent(bone)
	while i >= 0:
		if i == ancestor:
			return true
		i = skel.get_bone_parent(i)
	return false


func _depth(bone: int) -> int:
	var d := 0
	var i := skel.get_bone_parent(bone)
	while i >= 0:
		d += 1
		i = skel.get_bone_parent(i)
	return d


## Model-space (this node's space, actor facing -Z) direction -> skeleton space.
func _to_skel(v: Vector3) -> Vector3:
	var xf: Transform3D = global_transform.affine_inverse() * skel.global_transform
	return (xf.basis.inverse() * v).normalized()


# ---------------------------------------------------------------- animation
func _process(delta: float) -> void:
	if _baking:
		return
	_swing_t = maxf(0.0, _swing_t - delta)
	if override_pose is Dictionary:
		_set_mode("clip")
		apply_pose(override_pose)
		return
	if _play_animation(delta):
		return
	_set_mode("proc")
	_clip_state = ""
	var stride := clampf(speed / 4.0, 0.0, 1.6)
	if pose in ["move", "crouch", "carry", "downed"]:
		_phase += delta * (4.0 + speed * 1.9) * (0.6 if pose == "downed" else 1.0)
	else:
		_phase = lerpf(_phase, roundf(_phase / PI) * PI, clampf(delta * 6.0, 0, 1))
	var target := _target_angles(stride)
	for k in target:
		_blend[k] = lerpf(_blend.get(k, target[k]), target[k], clampf(delta * 12.0, 0.0, 1.0))
	if skel:
		_apply_skeleton()
	elif _mannequin:
		_apply_mannequin()


## Joint angles in degrees. Arms: "*_arm_down" (0 = T-pose, 90 = hanging),
## "*_arm_fwd" (swing forward), "*_elbow". Legs: "*_leg_fwd", "*_knee". "lean", "drop".
func _target_angles(stride: float) -> Dictionary:
	return procedural_angles(pose, _phase, stride, _swing_t)


## The built-in (procedural) animation as joint angles, for any pose / walk phase.
## work_t drives the repair hands (seconds; < 0 = the clock).
static func procedural_angles(p: String, phase: float, stride: float, swing_t := 0.0, work_t := -1.0) -> Dictionary:
	var s := sin(phase)
	var a := {"l_arm_down": 78.0, "r_arm_down": 78.0, "l_arm_fwd": 0.0, "r_arm_fwd": 0.0, "l_elbow": 12.0, "r_elbow": 12.0,
			"l_leg_fwd": 0.0, "r_leg_fwd": 0.0, "l_knee": 0.0, "r_knee": 0.0, "lean": 0.0, "drop": 0.0}
	match p:
		"move", "carry":
			var amp := 30.0 * stride
			a.l_leg_fwd = s * amp
			a.r_leg_fwd = -s * amp
			a.l_knee = maxf(0.0, -s) * 55.0 * stride + 5.0
			a.r_knee = maxf(0.0, s) * 55.0 * stride + 5.0
			a.l_arm_fwd = -s * amp * 0.8
			a.r_arm_fwd = s * amp * 0.8
			a.l_elbow = 25.0
			a.r_elbow = 25.0
			a.lean = 6.0 * stride
			a.drop = absf(sin(phase * 2.0)) * 0.03 * stride
			if p == "carry":
				a.l_arm_down = 20.0
				a.l_arm_fwd = 70.0
				a.l_elbow = 80.0
		"crouch":
			a.l_leg_fwd = 55.0 + s * 18.0 * stride
			a.r_leg_fwd = 55.0 - s * 18.0 * stride
			a.l_knee = 100.0
			a.r_knee = 100.0
			a.lean = 25.0
			a.drop = 0.35
			a.l_arm_fwd = 25.0
			a.r_arm_fwd = 25.0
			a.l_elbow = 40.0
			a.r_elbow = 40.0
		"work":
			a.l_leg_fwd = 60.0
			a.r_leg_fwd = 40.0
			a.l_knee = 100.0
			a.r_knee = 90.0
			a.lean = 30.0
			a.drop = 0.38
			var wt := work_t if work_t >= 0.0 else Time.get_ticks_msec() * 0.001
			a.l_arm_fwd = 60.0 + sin(phase * 9.0 + wt * 8.0) * 10.0
			a.r_arm_fwd = 60.0 + cos(wt * 9.0) * 10.0
			a.l_elbow = 50.0
			a.r_elbow = 50.0
		"hooked":
			a.l_arm_down = 10.0
			a.r_arm_down = 10.0
			a.l_arm_fwd = 70.0
			a.r_arm_fwd = 70.0
			a.l_elbow = 45.0
			a.r_elbow = 45.0
			a.l_knee = 25.0
			a.r_knee = 15.0
			a.lean = -8.0
		"downed", "carried":
			a.l_arm_fwd = 140.0 + s * 20.0
			a.r_arm_fwd = 140.0 - s * 20.0
			a.l_elbow = 40.0
			a.r_elbow = 40.0
			a.l_leg_fwd = -5.0 + s * 8.0
			a.r_leg_fwd = -5.0 - s * 8.0
			a.l_knee = 20.0
			a.r_knee = 20.0
		"stunned":
			a.l_arm_down = 40.0
			a.r_arm_down = 40.0
			a.l_arm_fwd = 80.0
			a.r_arm_fwd = 80.0
			a.l_elbow = 110.0
			a.r_elbow = 110.0
			a.lean = -10.0
	if swing_t > 0.0:
		var t := 1.0 - swing_t / 0.45
		a.r_arm_down = 60.0
		a.r_arm_fwd = lerpf(150.0, 10.0, clampf(t * 1.6, 0.0, 1.0))
		a.r_elbow = lerpf(70.0, 10.0, t)
		a.lean = 12.0
	return a


## Turn procedural joint angles into an AnimClip pose (for a T-pose rest:
## arms out along X, legs down), so the built-in motion can be edited as a clip.
static func angles_to_pose(a: Dictionary, h: float) -> Dictionary:
	var p := {}
	var lean := Quaternion(Vector3.RIGHT, deg_to_rad(-float(a.lean)))
	if not lean.is_equal_approx(Quaternion.IDENTITY):
		p["spine"] = lean
	for side: String in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var rest := Vector3(sx, 0, 0)
		var th := deg_to_rad(float(a[side + "_arm_down"]))
		var d := Vector3(sx * cos(th), -sin(th), 0.0).rotated(Vector3.RIGHT, deg_to_rad(float(a[side + "_arm_fwd"])))
		var qa := Quaternion(rest, d.normalized())
		p[side + "_arm"] = lean.inverse() * qa
		var fwd := Vector3.FORWARD - d * d.dot(Vector3.FORWARD)
		if fwd.length() < 0.2:
			fwd = Vector3.UP - d * d.dot(Vector3.UP)
		var e := deg_to_rad(float(a[side + "_elbow"]))
		var fd := (d * cos(e) + fwd.normalized() * sin(e)).normalized()
		p[side + "_fore"] = qa.inverse() * Quaternion(rest, fd)
		var ld := Vector3.DOWN.rotated(Vector3.RIGHT, deg_to_rad(float(a[side + "_leg_fwd"])))
		var ql := Quaternion(Vector3.DOWN, ld)
		p[side + "_leg"] = ql
		var kd := ld.rotated(Vector3.RIGHT, deg_to_rad(-float(a[side + "_knee"])))
		p[side + "_knee"] = ql.inverse() * Quaternion(Vector3.DOWN, kd)
	p["_root"] = Vector3(0, -float(a.drop) * h, 0)
	return p


func swing() -> void:
	_swing_t = 0.45


func _q_dir(role: String, target_model: Vector3) -> Quaternion:
	return Quaternion(_rest_dir[role], _to_skel(target_model))


func _apply_skeleton() -> void:
	var a := _blend
	# lean the upper body forward (spine tips toward -Z)
	var lean := Quaternion(_to_skel(Vector3.RIGHT), deg_to_rad(-a.lean))
	var upper := Quaternion.IDENTITY
	if _b.has("spine"):
		_set_total("spine", lean, Quaternion.IDENTITY)
		upper = lean
	if model:
		model.position.y = -a.drop * height
	for side: String in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0      # facing -Z: character's left is -X
		var arm := side + "_arm"
		var fore := side + "_fore"
		if _rest_dir.has(arm):
			var th := deg_to_rad(a[side + "_arm_down"])
			var d := Vector3(sx * cos(th), -sin(th), 0.0).rotated(Vector3.RIGHT, deg_to_rad(a[side + "_arm_fwd"]))
			var q := _q_dir(arm, d)
			_set_total(arm, q, upper)
			if _rest_dir.has(fore):
				var fwd := Vector3.FORWARD - d * d.dot(Vector3.FORWARD)
				if fwd.length() < 0.2:
					fwd = Vector3.UP - d * d.dot(Vector3.UP)
				var e := deg_to_rad(a[side + "_elbow"])
				var fd := d * cos(e) + fwd.normalized() * sin(e)
				_set_total(fore, _q_dir(fore, fd), q)
		var leg := side + "_leg"
		var knee := side + "_knee"
		if _rest_dir.has(leg):
			var ld := Vector3.DOWN.rotated(Vector3.RIGHT, deg_to_rad(a[leg + "_fwd"]))
			var ql := _q_dir(leg, ld)
			_set_total(leg, ql, Quaternion.IDENTITY)
			if _rest_dir.has(knee):
				var kd := ld.rotated(Vector3.RIGHT, deg_to_rad(-a[knee]))
				_set_total(knee, _q_dir(knee, kd), ql)


## Give bone `role` a total skeleton-space rotation `q`, given its parent chain already has `parent_total`.
func _set_total(role: String, q: Quaternion, parent_total: Quaternion) -> void:
	var idx: int = _b[role]
	var rel := parent_total.inverse() * q
	var g: Quaternion = _rest_q[role]
	var local_rest := skel.get_bone_rest(idx).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(idx, local_rest * (g.inverse() * rel * g))


# ---------------------------------------------------------------- clips
## Which animation slot the current pose uses.
func anim_state() -> String:
	match pose:
		"move":
			return "run" if speed > 3.0 and anims.has("run") else "move"
		"crouch":
			return "crouch_move" if speed > 0.3 and anims.has("crouch_move") else "crouch"
	return pose


## Plays the assigned animation for the current state. False = use procedural.
func _play_animation(delta: float) -> bool:
	if anims.is_empty():
		return false
	var state := anim_state()
	var a = anims.get(state)
	var swing_clip = anims.get("swing")
	if _swing_t > 0.0 and not (swing_clip is AnimClip) and not (swing_clip is String):
		return false              # no swing animation: let the procedural swing play
	if a is String and str(a).begins_with("model:") and _anim_player:
		var anim_name := str(a).substr(6)
		if _swing_t > 0.0 and swing_clip is String and str(swing_clip).begins_with("model:"):
			anim_name = str(swing_clip).substr(6)
		if not _anim_player.has_animation(anim_name):
			return false
		_set_mode("model")
		if _model_anim != anim_name:
			_model_anim = anim_name
			_anim_player.play(anim_name, FADE_TIME)
		var ref := 4.0 if state == "run" else 2.3
		_anim_player.speed_scale = clampf(speed / ref, 0.5, 2.0) if state in ["move", "run", "crouch_move", "carry"] and speed > 0.1 else 1.0
		return true
	if not (a is AnimClip):
		return false
	var clip: AnimClip = a
	_set_mode("clip")
	if state != _clip_state:
		_clip_state = state
		_clip_t = 0.0
		_fade_from = _last_pose.duplicate()
		_fade = 0.0 if not _fade_from.is_empty() else 1.0
	var rate := 1.0
	if clip.speed_ref > 0.0 and speed > 0.1:
		rate = clampf(speed / clip.speed_ref, 0.3, 2.5)
	_clip_t += delta * rate
	var p := clip.sample(_clip_t)
	if _swing_t > 0.0 and swing_clip is AnimClip:
		var sc: AnimClip = swing_clip
		var sp := sc.sample((1.0 - _swing_t / 0.45) * sc.length)
		for role in ["spine", "chest", "head", "l_arm", "l_fore", "l_hand", "r_arm", "r_fore", "r_hand"]:
			if sp.has(role):
				p[role] = sp[role]
			else:
				p.erase(role)
	if _fade < 1.0:
		_fade = minf(1.0, _fade + delta / FADE_TIME)
		p = AnimClip.blend(_fade_from, p, _fade)
	_last_pose = p
	apply_pose(p)
	return true


func _set_mode(m: String) -> void:
	if m == _mode:
		return
	if _mode == "model" and _anim_player:
		_anim_player.stop()
		_anim_player.speed_scale = 1.0
		_model_anim = ""
	if skel:
		skel.reset_bone_poses()
	if model:
		model.position = Vector3.ZERO
	if _mannequin:
		_reset_mannequin()
	if m != "clip":
		_last_pose = {}
	_mode = m


## Rotation that turns skeleton-space vectors into this node's (actor) space.
func _skel_q() -> Quaternion:
	return (global_transform.affine_inverse() * skel.global_transform).basis.get_rotation_quaternion()


## The direction a bone points (toward its child) in the clips' T-pose, actor space.
static func _canon_dir(role: String) -> Vector3:
	var sx := -1.0 if role.begins_with("l_") else 1.0
	if role in ["spine", "chest"]:
		return Vector3.UP
	if role.ends_with("_arm") or role.ends_with("_fore") or role.ends_with("_hand"):
		return Vector3(sx, 0, 0)
	if role.ends_with("_leg") or role.ends_with("_knee"):
		return Vector3.DOWN
	if role.contains("_thumb"):
		return Vector3(sx * 0.45, -0.15, -0.88).normalized()
	if AnimClip.FINGER_ROLES.has(role):
		return Vector3(sx, 0, 0)
	return Vector3.ZERO


## The role a bone points at (its child in the chain), or "".
static func _aim_role(role: String) -> String:
	match role:
		"spine":
			return "chest"
		"chest":
			return "head"
	var side := role.left(2)
	var rest := role.substr(2)
	match rest:
		"arm":
			return side + "fore"
		"fore":
			return side + "hand"
		"hand":
			return side + "middle1"
		"leg":
			return side + "knee"
		"knee":
			return side + "foot"
	if AnimClip.FINGER_ROLES.has(role):
		var n := int(role.right(1))
		if n < 3:
			return role.left(role.length() - 1) + str(n + 1)
	return ""


func _build_fix() -> void:
	_fix_ready = true
	_fix = {}
	if skel == null or not is_inside_tree():
		_fix_ready = false
		return
	var bq := _skel_q()
	for role in _b:
		var want := _canon_dir(role)
		var aim := _aim_role(role)
		if want == Vector3.ZERO or aim == "" or not _b.has(aim):
			continue
		var d: Vector3 = bq * (skel.get_bone_global_rest(_b[aim]).origin - skel.get_bone_global_rest(_b[role]).origin)
		if d.length() < 0.0001:
			continue
		var q := Quaternion(d.normalized(), want)
		# nearly there already (a T-pose model): keep the model's own rest, so
		# fingers keep their natural spread and the spine its curve
		if q.get_angle() > deg_to_rad(20.0):
			_fix[role] = q
	# tips (and hands without fingers) follow their parent's fix
	for role in AnimClip.ROLES:
		if _b.has(role) and not _fix.has(role) and (AnimClip.FINGER_ROLES.has(role) or role.ends_with("_hand")):
			var par: String = AnimClip.PARENT[role]
			if _fix.has(par) and _aim_role(role) != "" and not _b.has(_aim_role(role)):
				_fix[role] = _fix[par]
			elif _fix.has(par) and role.ends_with("3"):
				_fix[role] = _fix[par]


## Show a pose: {role: Quaternion (relative to the parent role, actor space), "_root": Vector3}.
func apply_pose(p: Dictionary) -> void:
	var tot := {}
	for role in AnimClip.ROLES:
		var par: String = AnimClip.PARENT[role]
		var ptot: Quaternion = tot[par] if par != "" else Quaternion.IDENTITY
		tot[role] = ptot * (p.get(role, Quaternion.IDENTITY) as Quaternion)
	var root_off: Vector3 = p.get("_root", Vector3.ZERO)
	if skel:
		if not _fix_ready:
			_build_fix()
		var bq := _skel_q()
		var bqi := bq.inverse()
		for role in AnimClip.ROLES:
			if not _b.has(role):
				continue
			var pr: String = _posed_parent.get(role, "")
			var parent_s: Quaternion = bqi * (tot[pr] as Quaternion) * (_fix.get(pr, Quaternion.IDENTITY) as Quaternion) * bq if pr != "" else Quaternion.IDENTITY
			_set_total(role, bqi * (tot[role] as Quaternion) * (_fix.get(role, Quaternion.IDENTITY) as Quaternion) * bq, parent_s)
		if model:
			model.position = root_off
	elif _mannequin:
		_mannequin.position = root_off
		for role in _joints:
			(_joints[role] as Node3D).quaternion = (p.get(role, Quaternion.IDENTITY) as Quaternion).normalized()


func _reset_mannequin() -> void:
	_mannequin.transform = Transform3D.IDENTITY
	for role in _joints:
		(_joints[role] as Node3D).quaternion = Quaternion.IDENTITY


## World position of a role's joint (editor gizmos).
func role_position(role: String) -> Vector3:
	if skel and _b.has(role):
		return skel.global_transform * skel.get_bone_global_pose(_b[role]).origin
	if _mannequin and _joints.has(role):
		return (_joints[role] as Node3D).global_position
	return global_position + Vector3.UP * height * 0.5


## Where a role's joint sits at rest (no animation), in the rig's own space.
## Used to line characters up (a carried survivor on the killer's shoulder).
## Vector3.INF when this rig has no such joint.
func rest_local(role: String) -> Vector3:
	if skel and _b.has(role) and is_inside_tree():
		var w: Vector3 = skel.global_transform * skel.get_bone_global_rest(_b[role]).origin
		return global_transform.affine_inverse() * w
	if _mannequin and _joints.has(role):
		var p := Vector3.ZERO
		var n: Node3D = _joints[role]
		while n != null and n != _mannequin:
			p += n.position
			n = n.get_parent() as Node3D
		return p
	return Vector3.INF


## Sample one of the model's own animations into a retargetable AnimClip.
## in_place drops the forward / sideways drift of the hips.
func bake_model_animation(anim_name: String, fps := 30.0, in_place := true) -> AnimClip:
	if _anim_player == null or skel == null or not _anim_player.has_animation(anim_name):
		return null
	var anim := _anim_player.get_animation(anim_name)
	var clip := AnimClip.new()
	clip.id = AnimClip.slug(anim_name)
	clip.display_name = anim_name
	clip.length = maxf(anim.length, 0.05)
	clip.loop = anim.loop_mode != Animation.LOOP_NONE
	_baking = true
	_set_mode("proc")
	if not _fix_ready:
		_build_fix()
	var bq := _skel_q()
	var bfull := (global_transform.affine_inverse() * skel.global_transform).basis
	var hips_rest := skel.get_bone_global_rest(_b.hips).origin if _b.has("hips") else Vector3.ZERO
	var frames := maxi(1, int(ceil(clip.length * fps)))
	_anim_player.play(anim_name)
	for i in frames + 1:
		var t := minf(float(i) / fps, clip.length)
		if clip.loop and i == frames:
			break             # the loop wraps to the first key
		_anim_player.seek(t, true)
		var g := _global_poses()
		var tot := {}
		for role in AnimClip.ROLES:
			if _b.has(role):
				var rot: Quaternion = (g[_b[role]] as Transform3D).basis.get_rotation_quaternion()
				tot[role] = bq * (rot * (_rest_q[role] as Quaternion).inverse()) * bq.inverse() * (_fix.get(role, Quaternion.IDENTITY) as Quaternion).inverse()
		var p := {}
		for role in AnimClip.ROLES:
			if not tot.has(role):
				continue
			var par: String = AnimClip.PARENT[role]
			while par != "" and not tot.has(par):
				par = AnimClip.PARENT[par]
			var ptot: Quaternion = tot[par] if par != "" else Quaternion.IDENTITY
			p[role] = (ptot.inverse() * (tot[role] as Quaternion)).normalized()
		if _b.has("hips"):
			var d: Vector3 = bfull * ((g[_b.hips] as Transform3D).origin - hips_rest)
			if in_place:
				d.x = 0.0
				d.z = 0.0
			p["_root"] = d
		clip.set_key(t, p, "linear")
	_anim_player.stop()
	skel.reset_bone_poses()
	_baking = false
	return clip


## Skeleton-space transform of every bone from the current local poses.
func _global_poses() -> Array:
	var out := []
	out.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		_gp(i, out)
	return out


func _gp(i: int, out: Array) -> Transform3D:
	if out[i] != null:
		return out[i]
	var local := skel.get_bone_pose(i)
	var par := skel.get_bone_parent(i)
	var g := local if par < 0 else _gp(par, out) * local
	out[i] = g
	return g


# ---------------------------------------------------------------- mannequin (no model)
## A jointed stand-in figure (every role, fingers too) built in a T-pose with no
## rest rotations, so a pose's per-role rotations drop straight onto its joints.
## Joint positions in metres for a 1.8 m figure, relative to the parent joint.
const MQ_JOINTS := {
	"hips": Vector3(0, 0.95, 0), "spine": Vector3(0, 0.1, 0), "chest": Vector3(0, 0.25, 0), "head": Vector3(0, 0.27, 0),
	"l_arm": Vector3(-0.17, 0.2, 0), "l_fore": Vector3(-0.28, 0, 0), "l_hand": Vector3(-0.25, 0, 0),
	"l_leg": Vector3(-0.1, -0.05, 0), "l_knee": Vector3(0, -0.45, 0), "l_foot": Vector3(0, -0.42, 0),
}
const MQ_FINGER_Z := {"thumb": -0.035, "index": -0.03, "middle": -0.01, "ring": 0.01, "pinky": 0.028}
const MQ_FINGER_LEN := {"thumb": [0.035, 0.03, 0.025], "index": [0.04, 0.025, 0.02], "middle": [0.045, 0.028, 0.02],
		"ring": [0.04, 0.026, 0.02], "pinky": [0.032, 0.02, 0.017]}
var _joints := {}           # role -> Node3D pivot (mannequin)


func _build_mannequin(color: Color) -> void:
	_mannequin = Node3D.new()
	add_child(_mannequin)
	var k := height / 1.8
	var body := _mat(color, 0.0, 0.6)
	var dark := _mat(color.darkened(0.45), 0.0, 0.7)
	_mats = [body, dark]
	_joint("hips", _mannequin, MQ_JOINTS.hips * k)
	_joint("spine", _joints.hips, MQ_JOINTS.spine * k)
	_joint("chest", _joints.spine, MQ_JOINTS.chest * k)
	_joint("head", _joints.chest, MQ_JOINTS.head * k)
	_box(_joints.hips, Vector3(0.3, 0.16, 0.18) * k, Vector3(0, -0.01, 0) * k, dark)
	_box(_joints.spine, Vector3(0.28, 0.22, 0.17) * k, Vector3(0, 0.11, 0) * k, body)
	_box(_joints.chest, Vector3(0.38, 0.3, 0.2) * k, Vector3(0, 0.13, 0) * k, body)
	_seg(_joints.chest, Vector3.UP, 0.1 * k, 0.05 * k, body)
	var head := SphereMesh.new()
	head.radius = 0.12 * k
	head.height = 0.26 * k
	_mesh(_joints.head, head, Vector3(0, 0.13, 0) * k, body)
	var visor := BoxMesh.new()
	visor.size = Vector3(0.17, 0.05, 0.05) * k
	_mesh(_joints.head, visor, Vector3(0, 0.15, -0.1) * k, _mat(Color(0.9, 0.95, 1.0), 1.5))
	for side: String in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var flip := Vector3(sx * -1.0, 1, 1)      # MQ_JOINTS is written for the left side
		var out := Vector3(sx, 0, 0)
		_joint(side + "_arm", _joints.chest, MQ_JOINTS.l_arm * flip * k)
		_joint(side + "_fore", _joints[side + "_arm"], MQ_JOINTS.l_fore * flip * k)
		_joint(side + "_hand", _joints[side + "_fore"], MQ_JOINTS.l_hand * flip * k)
		_seg(_joints[side + "_arm"], out, 0.28 * k, 0.055 * k, body)
		_seg(_joints[side + "_fore"], out, 0.25 * k, 0.045 * k, body)
		_box(_joints[side + "_hand"], Vector3(0.09, 0.025, 0.085) * k, Vector3(sx * 0.045, 0, 0) * k, dark)
		for f: String in AnimClip.FINGERS:
			var lens: Array = MQ_FINGER_LEN[f]
			var dir := out
			var base := Vector3(sx * 0.09, 0, float(MQ_FINGER_Z[f])) * k
			if f == "thumb":
				dir = Vector3(sx * 0.45, -0.15, -0.88).normalized()
				base = Vector3(sx * 0.02, -0.008, -0.04) * k
			var parent: Node3D = _joints[side + "_hand"]
			var pos := base
			for j in 3:
				var role := "%s_%s%d" % [side, f, j + 1]
				_joint(role, parent, pos)
				var ln: float = float(lens[j]) * k
				_seg(_joints[role], dir, ln, (0.009 if j < 2 else 0.008) * k * (1.25 if f == "thumb" else 1.0), dark)
				parent = _joints[role]
				pos = dir * ln
		_joint(side + "_leg", _joints.hips, MQ_JOINTS.l_leg * flip * k)
		_joint(side + "_knee", _joints[side + "_leg"], MQ_JOINTS.l_knee * k)
		_joint(side + "_foot", _joints[side + "_knee"], MQ_JOINTS.l_foot * k)
		_seg(_joints[side + "_leg"], Vector3.DOWN, 0.45 * k, 0.075 * k, dark)
		_seg(_joints[side + "_knee"], Vector3.DOWN, 0.42 * k, 0.06 * k, dark)
		_box(_joints[side + "_foot"], Vector3(0.1, 0.07, 0.24) * k, Vector3(0, -0.02, -0.06) * k, dark)


func _joint(role: String, parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = role
	n.position = pos
	parent.add_child(n)
	_joints[role] = n
	return n


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, pos, mat)


## A limb segment from the joint along dir.
func _seg(parent: Node3D, dir: Vector3, length: float, radius: float, mat: Material) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(length + radius * 2.0, radius * 2.0 + 0.001)
	c.radial_segments = 10
	c.rings = 2
	var mi := _mesh(parent, c, dir.normalized() * length * 0.5, mat)
	if dir.normalized().dot(Vector3.UP) > -0.99:     # straight down needs no turn (a capsule is symmetric)
		mi.quaternion = Quaternion(Vector3.UP, dir.normalized())
	return mi


func _apply_mannequin() -> void:
	var p := angles_to_pose(_blend, height)
	p.merge(AnimClip.hand_pose("relaxed", "l"), true)
	p.merge(AnimClip.hand_pose("relaxed", "r"), true)
	apply_pose(p)


## Same as Game.make_mat (the rig also runs inside the editor, where autoloads don't exist).
static func _mat(color: Color, emission := 0.0, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


func set_tint(c: Color, alpha := 1.0) -> void:
	for i in _mats.size():
		var m: StandardMaterial3D = _mats[i]
		var col := c if i == 0 else c.darkened(0.45)
		col.a = alpha
		m.albedo_color = col
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED


func set_layers(layers: int) -> void:
	for n in find_children("*", "VisualInstance3D", true, false):
		n.layers = layers

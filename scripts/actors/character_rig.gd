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


func setup(scene: PackedScene, h: float, color: Color) -> void:
	height = h
	if scene:
		model = scene.instantiate()
		model.rotation.y = PI          # models face +Z, actors face -Z
		add_child(model)
		var sks := model.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			skel = sks[0]
			_map_bones()
	else:
		_build_mannequin(color)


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
	for role in _b:
		_rest_q[role] = skel.get_bone_global_rest(_b[role]).basis.get_rotation_quaternion()


## Model-space (this node's space, actor facing -Z) direction -> skeleton space.
func _to_skel(v: Vector3) -> Vector3:
	var xf: Transform3D = global_transform.affine_inverse() * skel.global_transform
	return (xf.basis.inverse() * v).normalized()


# ---------------------------------------------------------------- animation
func _process(delta: float) -> void:
	_swing_t = maxf(0.0, _swing_t - delta)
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
	var s := sin(_phase)
	var a := {"l_arm_down": 78.0, "r_arm_down": 78.0, "l_arm_fwd": 0.0, "r_arm_fwd": 0.0, "l_elbow": 12.0, "r_elbow": 12.0,
			"l_leg_fwd": 0.0, "r_leg_fwd": 0.0, "l_knee": 0.0, "r_knee": 0.0, "lean": 0.0, "drop": 0.0}
	match pose:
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
			a.drop = absf(sin(_phase * 2.0)) * 0.03 * stride
			if pose == "carry":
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
			a.l_arm_fwd = 60.0 + sin(_phase * 9.0 + Time.get_ticks_msec() * 0.008) * 10.0
			a.r_arm_fwd = 60.0 + cos(Time.get_ticks_msec() * 0.009) * 10.0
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
	if _swing_t > 0.0:
		var t := 1.0 - _swing_t / 0.45
		a.r_arm_down = 60.0
		a.r_arm_fwd = lerpf(150.0, 10.0, clampf(t * 1.6, 0.0, 1.0))
		a.r_elbow = lerpf(70.0, 10.0, t)
		a.lean = 12.0
	return a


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


# ---------------------------------------------------------------- mannequin (no model)
func _build_mannequin(color: Color) -> void:
	_mannequin = Node3D.new()
	add_child(_mannequin)
	var k := height / 1.8
	var body := Game.make_mat(color, 0.0, 0.6)
	var dark := Game.make_mat(color.darkened(0.45), 0.0, 0.7)
	_mats = [body, dark]
	var torso := CapsuleMesh.new()
	torso.radius = 0.22 * k
	torso.height = 0.75 * k
	_part("torso", _mannequin, torso, Vector3(0, 1.15 * k, 0), body)
	var head := SphereMesh.new()
	head.radius = 0.15 * k
	head.height = 0.3 * k
	_part("head", _parts.torso, head, Vector3(0, 0.52 * k, 0), body)
	var visor := BoxMesh.new()
	visor.size = Vector3(0.2, 0.06, 0.05) * k
	_part("visor", _parts.head, visor, Vector3(0, 0.02 * k, -0.13 * k), Game.make_mat(Color(0.9, 0.95, 1.0), 1.5))
	for side: String in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var arm := CapsuleMesh.new()
		arm.radius = 0.07 * k
		arm.height = 0.7 * k
		var pivot := Node3D.new()
		pivot.position = Vector3(sx * 0.3 * k, 0.32 * k, 0)
		_parts.torso.add_child(pivot)
		_parts[side + "_arm"] = pivot
		_part(side + "_armm", pivot, arm, Vector3(0, -0.33 * k, 0), body)
		var leg := CapsuleMesh.new()
		leg.radius = 0.09 * k
		leg.height = 0.85 * k
		var hip := Node3D.new()
		hip.position = Vector3(sx * 0.12 * k, 0.82 * k, 0)
		_mannequin.add_child(hip)
		_parts[side + "_leg"] = hip
		_part(side + "_legm", hip, leg, Vector3(0, -0.41 * k, 0), dark)


func _part(n: String, parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	_parts[n] = mi
	return mi


func _apply_mannequin() -> void:
	var a := _blend
	_mannequin.position.y = -a.drop * height
	_parts.torso.rotation.x = deg_to_rad(-a.lean)
	for side: String in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		_parts[side + "_arm"].rotation = Vector3(deg_to_rad(a[side + "_arm_fwd"]), 0, sx * deg_to_rad(90.0 - a[side + "_arm_down"]) * 0.9)
		_parts[side + "_leg"].rotation = Vector3(deg_to_rad(a[side + "_leg_fwd"]), 0, 0)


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

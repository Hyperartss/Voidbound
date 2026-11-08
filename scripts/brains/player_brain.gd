class_name PlayerBrain
extends Node3D
## The local player's controls and camera.
##   Survivor: third-person over the shoulder (DBD style), WASD relative to the camera.
##   Killer:   first-person from KillerData.camera_position, mouse turns the body.
## On a client it also sends the intents + own position to the host every tick.

var me: Actor
var cam: Camera3D
var _pivot: Node3D
var _arm: SpringArm3D
var yaw := 0.0
var pitch := -0.15
var paused := false
var _attack_n := 0
var _ability_n := 0
var _struggle_n := 0
var _wiggle_n := 0
var _last_wiggle_key := ""
var _shake := 0.0
var _cam_off := Vector3.ZERO     # killer: eye position on the body


func _ready() -> void:
	yaw = me.rotation.y
	me.face_move = not (me is Killer)
	cam = Camera3D.new()
	cam.far = 400.0
	if me is Killer:
		cam.fov = me.kdata.field_of_view * 0.8
		_cam_off = Vector3(0, me.kdata.camera_position.y, -me.kdata.camera_position.z - 0.05)
		cam.top_level = true          # placed every frame (smooth), not just on physics steps
		me.add_child(cam)
		me.set_body_layers(2)
		cam.cull_mask = 0xFFFFF & ~2
	else:
		cam.fov = 75.0
		_pivot = Node3D.new()
		_pivot.top_level = true
		add_child(_pivot)
		_arm = SpringArm3D.new()
		_arm.spring_length = 3.0
		_arm.margin = 0.2
		_arm.collision_mask = Game.L_WORLD
		var sph := SphereShape3D.new()
		sph.radius = 0.2
		_arm.shape = sph
		_pivot.add_child(_arm)
		_arm.add_child(cam)
	cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * Game.mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * Game.mouse_sensitivity, -1.3, 1.1)
	if event.is_action_pressed("attack"):
		_attack_n += 1
		if me is Killer:
			me.predict_swing()
	if event.is_action_pressed("ability"):
		_ability_n += 1
	if event.is_action_pressed("struggle"):
		_struggle_n += 1
	for k in ["move_left", "move_right"]:
		if event.is_action_pressed(k) and k != _last_wiggle_key:
			_last_wiggle_key = k
			_wiggle_n += 1


func set_paused(p: bool) -> void:
	paused = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED


func think(_delta: float) -> void:
	var inp := Vector2.ZERO
	if not paused:
		inp = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_yaw := Basis(Vector3.UP, yaw)
	var dir := basis_yaw * Vector3(inp.x, 0, inp.y)
	me.move_dir = dir.limit_length(1.0)
	me.want_sprint = not paused and Input.is_action_pressed("sprint")
	me.want_crouch = not paused and Input.is_action_pressed("crouch")
	me.want_interact = not paused and Input.is_action_pressed("interact")
	me.want_item = not paused and Input.is_action_pressed("item")
	var look := (basis_yaw * Basis(Vector3.RIGHT, pitch)) * Vector3.FORWARD
	me.aim = look
	if me is Killer:
		me.rotation.y = yaw
		me.look_dir = Vector3.ZERO
	else:
		me.look_dir = Game.flat(look) if me.want_item else Vector3.ZERO
	# pressed actions (counted so none get lost on the way to the host)
	if me.is_host():
		me.want_attack = me.want_attack or _attack_n > 0
		me.want_ability = me.want_ability or _ability_n > 0
		me.want_struggle = me.want_struggle or _struggle_n > 0
		me.wiggle_presses += _wiggle_n
		_attack_n = 0
		_ability_n = 0
		_struggle_n = 0
		_wiggle_n = 0
	else:
		var flags := int(me.want_sprint) | (int(me.want_crouch) << 1) | (int(me.want_interact) << 2) | (int(me.want_item) << 3)
		Net.send_input([me.global_position, me.rotation.y, Vector2(me.move_dir.x, me.move_dir.z), look, flags,
				_attack_n, _ability_n, _struggle_n, _wiggle_n, me._seen_teleport])


func _process(delta: float) -> void:
	var at: Vector3 = me.smooth_xf().origin
	if _pivot:
		var target: Vector3 = at + Vector3.UP * (1.55 if me.free_moving() else 1.2)
		if me is Survivor and me.status == Survivor.Status.DOWNED:
			target = at + Vector3.UP * 0.9
		_pivot.global_position = _pivot.global_position.lerp(target, clampf(delta * 14.0, 0, 1))
		_pivot.rotation = Vector3(pitch, yaw, 0)
		_arm.position = Vector3(0.45, 0, 0)
	else:
		# mouse look every frame, from the smoothed body position
		var turn := Basis(Vector3.UP, yaw if me.free_moving() else me.rotation.y)
		cam.global_transform = Transform3D(turn * Basis(Vector3.RIGHT, pitch), at + turn * _cam_off)
		_shake = maxf(0.0, _shake - delta)
		cam.h_offset = randf_range(-1, 1) * _shake * 0.05
		cam.v_offset = randf_range(-1, 1) * _shake * 0.05
		if me.stun_time > 0.0:
			_shake = 0.4

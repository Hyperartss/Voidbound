class_name SpectatorCam
extends Node3D
## Camera for watchers and for survivors who are out: orbits a player.
## TAB / left click switch who you watch; the mouse orbits.

var cam: Camera3D
var target: Actor = null
var yaw := 0.0
var pitch := -0.35
var _idx := 0


func _ready() -> void:
	top_level = true
	cam = Camera3D.new()
	cam.far = 400.0
	cam.fov = 70.0
	add_child(cam)
	cam.position = Vector3(0, 0, 5.0)
	cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * Game.mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * Game.mouse_sensitivity, -1.2, 0.6)
	if event.is_action_pressed("scoreboard") or event.is_action_pressed("attack"):
		next()


func next() -> void:
	var m = Game.current_match
	if m == null or m.actors.is_empty():
		return
	for i in m.actors.size():
		_idx = (_idx + 1) % m.actors.size()
		var a: Actor = m.actors[_idx]
		if not (a is Survivor and a.is_out()):
			target = a
			return


func _process(delta: float) -> void:
	var m = Game.current_match
	if m == null:
		return
	if target == null or (target is Survivor and target.is_out()):
		next()
	if target == null:
		return
	var p := target.global_position + Vector3.UP * 1.6
	global_position = global_position.lerp(p, clampf(delta * 6.0, 0, 1))
	rotation = Vector3(pitch, yaw, 0)

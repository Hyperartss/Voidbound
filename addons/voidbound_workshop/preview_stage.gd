@tool
extends SubViewportContainer
## A little 3D turntable for the Workshop: its own world, a floor, lights and
## an orbit camera (right-drag to orbit, middle-drag to pan, wheel to zoom).
## show_character() puts a CharacterRig on it, exactly as a match would.

signal clicked(screen_pos: Vector2)

var viewport: SubViewport
var world: Node3D
var cam: Camera3D
var rig: CharacterRig
var prop: Node3D
var _person: MeshInstance3D
var yaw := 0.6
var pitch := -0.18
var dist := 4.0
var target := Vector3(0, 0.95, 0)
var auto_turn := false
var _drag := 0                 # 0 none, 1 orbit, 2 pan
var _press_pos := Vector2.ZERO


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(260, 260)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.handle_input_locally = false
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.52, 0.58)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 35, 0)
	key.light_energy = 1.2
	key.shadow_enabled = true
	world.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.5
	rim.light_color = Color(1.0, 0.75, 0.55)
	world.add_child(rim)
	var floor_mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.2
	disc.bottom_radius = 2.2
	disc.height = 0.04
	floor_mi.mesh = disc
	floor_mi.position.y = -0.02
	floor_mi.material_override = CharacterRig._mat(Color(0.12, 0.28, 0.16), 0.0, 0.95)   # card-table felt
	world.add_child(floor_mi)
	cam = Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	_update_cam()


func _process(delta: float) -> void:
	if auto_turn and _drag == 0:
		yaw += delta * 0.4
		_update_cam()


func _update_cam() -> void:
	pitch = clampf(pitch, -1.45, 1.2)
	dist = clampf(dist, 0.4, 80.0)
	var off := Vector3(0, 0, dist).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	var pos := target + off
	# not look_at(): this runs before the stage is in the tree
	cam.transform = Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)


## Mouse like Blender and Unity: middle-drag (or Alt+left, or right) orbits,
## Shift+middle pans, the wheel zooms; a plain left click emits `clicked`.
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			dist *= 0.9
			_update_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			dist *= 1.1
			_update_cam()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = 1 if mb.pressed else 0
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = (2 if mb.shift_pressed else 1) if mb.pressed else 0
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.alt_pressed:
				_drag = 1
			elif mb.pressed:
				_press_pos = mb.position
			else:
				if _drag == 0 and mb.position.distance_to(_press_pos) < 6.0:
					clicked.emit(mb.position)
				_drag = 0
		accept_event()
	elif ev is InputEventMouseMotion and _drag != 0:
		var mm := ev as InputEventMouseMotion
		if _drag == 1:
			yaw -= mm.relative.x * 0.008
			pitch -= mm.relative.y * 0.008
		else:
			var right := cam.global_basis.x
			var up := cam.global_basis.y
			target += (-right * mm.relative.x + up * mm.relative.y) * dist * 0.0015
		_update_cam()
		accept_event()


## Screen position (in this control) of a world point; null when behind the camera.
func to_screen(p: Vector3):
	if cam.is_position_behind(p):
		return null
	var v := cam.unproject_position(p)
	var k := size / Vector2(viewport.size)
	return v * k


func frame(height: float) -> void:
	target = Vector3(0, height * 0.52, 0)
	dist = maxf(2.2, height * 2.3)
	_update_cam()


## Show a character the way the match builds it.
func show_character(d: CharacterData, skin: SkinData = null) -> CharacterRig:
	clear()
	if d == null:
		return null
	var h := (d as KillerData).body_height if d is KillerData else 1.8
	var model: PackedScene = skin.model_scene if skin and skin.model_scene else d.model_scene
	var color: Color = skin.body_color if skin and skin.body_color != Color(0.6, 0.6, 0.65) else d.body_color
	return show_model(model, h, color, d.animations)


func show_model(model: PackedScene, h: float, color: Color, anims := {}) -> CharacterRig:
	clear()
	rig = CharacterRig.new()
	world.add_child(rig)
	rig.setup(model, h, color, anims)
	rig.rotation.y = PI          # face the camera
	frame(h)
	return rig


func clear() -> void:
	if rig:
		rig.queue_free()
		rig = null
	if prop:
		prop.queue_free()
		prop = null
	if _person:
		_person.queue_free()
		_person = null


## Show a plain model (a library prop) standing on the floor, framed.
func show_prop(ps: PackedScene, s := 1.0) -> Node3D:
	clear()
	if ps == null:
		return null
	prop = ps.instantiate() as Node3D
	if prop == null:
		return null
	world.add_child(prop)
	prop.scale = Vector3.ONE * s
	var box: AABB = preload("res://addons/voidbound_workshop/lib.gd").measure(prop, true)
	prop.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
	target = Vector3(0, box.size.y * 0.5, 0)
	dist = clampf(box.size.length() * 1.4, 1.2, 400.0)
	_update_cam()
	return prop


## Save what the camera sees as a PNG (map previews, card art from a pose ...).
func snapshot(path: String) -> Error:
	var img := viewport.get_texture().get_image()
	return img.save_png(path)


## A see-through 1.8 m person beside the prop, to judge its size by.
func show_person(on: bool) -> void:
	if _person:
		_person.queue_free()
		_person = null
	if not on or prop == null:
		return
	var box: AABB = preload("res://addons/voidbound_workshop/lib.gd").measure(prop, true)
	_person = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.25
	cap.height = 1.8
	_person.mesh = cap
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.4, 0.75, 1.0, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_person.material_override = m
	world.add_child(_person)
	var x := maxf(box.size.x * 0.5 + 0.5, 0.6)
	_person.position = Vector3(x, 0.9, 0)
	# frame both
	var h := maxf(box.size.y, 1.8)
	target = Vector3(x * 0.5, h * 0.5, 0)
	dist = clampf(Vector2(box.size.x + x * 2.0, h).length() * 1.3, 2.5, 400.0)
	_update_cam()

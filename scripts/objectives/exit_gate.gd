class_name ExitGate
extends Node3D
## An exit gate (ExitGate.cs): once powered, a survivor holds E at the switch
## for 20s and the door rises 4m. Walk through the open doorway to escape.
## The doorway faces local -Z (toward the map); the way out is behind it (+Z).

signal opened(g: ExitGate)

const DOOR_MODEL := "res://assets/objects/exit_door.glb"
const WIDTH := 3.0
const HEIGHT := 3.0

var index := 0
var powered := false
var open := false
var progress := 0.0        # 0..100
var _opening_this_tick := false
var opening := false
var _door: Node3D
var _door_body: StaticBody3D
var _switch_mat: StandardMaterial3D
var _light: OmniLight3D
var _exit_glow: MeshInstance3D
var aura: MeshInstance3D
var look: ObjectLook = null     # the model made in the Workshop's OBJECTS tab (null = built-in)
var _builtin := []              # the built-in look (frame blocks and door model)


func _ready() -> void:
	add_to_group("gates")
	var frame_mat := Game.make_mat(Color(0.16, 0.16, 0.18), 0.0, 0.5)
	var body := StaticBody3D.new()
	body.collision_layer = Game.L_WORLD
	add_child(body)
	# posts and lintel
	for x in [-WIDTH * 0.5 - 0.25, WIDTH * 0.5 + 0.25]:
		_block(body, Vector3(0.5, HEIGHT + 0.6, 0.6), Vector3(x, (HEIGHT + 0.6) * 0.5, 0), frame_mat)
	_block(body, Vector3(WIDTH + 1.0, 0.6, 0.6), Vector3(0, HEIGHT + 0.3, 0), frame_mat)
	# side walls so the exit is only through the doorway
	for x in [-WIDTH * 0.5 - 0.25, WIDTH * 0.5 + 0.25]:
		_block(body, Vector3(0.3, HEIGHT + 0.6, 3.0), Vector3(x, (HEIGHT + 0.6) * 0.5, 1.8), frame_mat)
	_block(body, Vector3(WIDTH + 0.8, 0.3, 3.0), Vector3(0, HEIGHT + 0.75, 1.8), frame_mat)
	# the door: the user's emergency exit door model, turned to fill the frame
	_door = Node3D.new()
	add_child(_door)
	var door_model: Node3D = load(DOOR_MODEL).instantiate()
	_builtin.append(door_model)
	door_model.rotation.y = PI * 0.5
	door_model.scale = Vector3(1.0, HEIGHT / 3.0, WIDTH / 2.94)
	_door.add_child(door_model)
	_door_body = StaticBody3D.new()
	_door_body.collision_layer = Game.L_WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, HEIGHT, 0.25)
	cs.shape = box
	cs.position.y = HEIGHT * 0.5
	_door_body.add_child(cs)
	_door.add_child(_door_body)
	# light at the end of the corridor
	_exit_glow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(WIDTH, HEIGHT)
	_exit_glow.mesh = q
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(1, 1, 1)
	_exit_glow.material_override = gm
	_exit_glow.position = Vector3(0, HEIGHT * 0.5, 3.25)
	_exit_glow.rotation.y = PI
	add_child(_exit_glow)
	# switch box on the right of the door
	_switch_mat = Game.make_mat(Color(0.6, 0.1, 0.1), 2.0)
	var sw := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.5, 0.2)
	sw.mesh = bm
	sw.material_override = _switch_mat
	sw.position = Vector3(WIDTH * 0.5 + 0.9, 1.2, -0.2)
	add_child(sw)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, HEIGHT + 0.9, -0.6)
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	add_child(_light)
	aura = MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(WIDTH + 1.2, HEIGHT + 1.0, 0.8)
	aura.mesh = am
	aura.position.y = (HEIGHT + 1.0) * 0.5
	aura.material_override = Game.aura_mat(Color(1.0, 0.95, 0.6))
	aura.visible = false
	add_child(aura)
	look = ObjectLook.attach(self, "exit_gate", _builtin)


func _block(body: StaticBody3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	_builtin.append(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	body.add_child(cs)


func switch_point() -> Vector3:
	return global_transform * Vector3(WIDTH * 0.5 + 0.9, 0, -0.7)


func approach_point() -> Vector3:
	return global_transform * Vector3(0, 0, -1.5)


func exit_point() -> Vector3:
	return global_transform * Vector3(0, 0, 2.2)


## Host: hold E at the switch.
func work(delta: float, _who) -> void:
	if not powered or open:
		return
	_opening_this_tick = true
	progress = minf(100.0, progress + 100.0 / Game.GATE_OPEN_TIME * delta)
	if progress >= 100.0:
		open = true
		opened.emit(self)


## Is `p` in the open doorway / corridor?
func contains_exit(p: Vector3) -> bool:
	if not open:
		return false
	var l := global_transform.affine_inverse() * p
	return absf(l.x) < WIDTH * 0.5 and l.z > 0.3 and l.z < 3.3 and absf(l.y) < 2.0


func _physics_process(_delta: float) -> void:
	var m = Game.current_match
	if m and m.is_host:
		opening = _opening_this_tick
		_opening_this_tick = false


func _process(delta: float) -> void:
	var target := Game.GATE_RAISE if open else 0.0
	_door.position.y = move_toward(_door.position.y, target, delta * 2.0)
	_door_body.collision_layer = 0 if _door.position.y > 2.0 else Game.L_WORLD
	var col := Color(0.15, 1.0, 0.3) if open else (Color(1.0, 0.85, 0.2) if powered else Color(0.6, 0.1, 0.1))
	_switch_mat.albedo_color = col
	_switch_mat.emission = col
	_light.light_color = col
	_light.light_energy = 2.5 if powered else 0.0
	_exit_glow.visible = open
	if look:
		look.set_amount("open", _door.position.y / Game.GATE_RAISE)
		look.set_on("powered", powered)


func snap_state() -> Array:
	return [snappedf(progress, 0.1), int(powered) | (int(open) << 1) | (int(opening) << 2)]


func apply_state(a: Array) -> void:
	progress = a[0]
	powered = a[1] & 1 != 0
	var was := open
	open = a[1] & 2 != 0
	opening = a[1] & 4 != 0
	if open and not was:
		opened.emit(self)

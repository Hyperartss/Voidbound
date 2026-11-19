class_name Hook
extends Node3D
## A hook (HookController.cs). The hooked survivor hangs from the hook arm;
## stage 1 lasts 60s, then the struggle stage fills to 100% at 4%/s.

const MODEL := "res://assets/objects/hook.glb"

var index := 0
var occupant = null        # Survivor (host)
var occupant_index := -1   # replicated
var aura: MeshInstance3D
var look: ObjectLook = null     # the model made in the Workshop's OBJECTS tab (null = built-in)


func _ready() -> void:
	add_to_group("hooks")
	var model: Node3D = load(MODEL).instantiate()
	add_child(model)
	look = ObjectLook.attach(self, "hook", [model])
	var body := StaticBody3D.new()
	body.collision_layer = Game.L_WORLD
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.25
	cyl.height = 3.4
	cs.shape = cyl
	cs.position.y = 1.7
	body.add_child(cs)
	add_child(body)
	aura = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35
	cm.bottom_radius = 0.35
	cm.height = 3.6
	aura.mesh = cm
	aura.position.y = 1.8
	aura.material_override = Game.aura_mat(Color(1.0, 0.25, 0.2))
	aura.visible = false
	add_child(aura)


func _process(_delta: float) -> void:
	if look:
		look.set_on("occupied", occupant != null or occupant_index >= 0)


func is_free() -> bool:
	return occupant == null and occupant_index < 0


## Where a hooked survivor's feet go (under the hook tip).
func hang_point() -> Vector3:
	return global_transform * Vector3(0, 0.35, 0.85)


## Where an unhooked survivor is dropped.
func ground_point() -> Vector3:
	var m = Game.current_match
	var p: Vector3 = global_transform * Vector3(0, 0, 1.8)
	return m.snap_to_nav(p, global_position) if m else p


func snap_state() -> int:
	return occupant.slot if occupant else -1


func apply_state(v: int) -> void:
	occupant_index = v

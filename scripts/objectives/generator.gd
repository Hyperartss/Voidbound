class_name Generator
extends Node3D
## A generator (GeneratorController.cs): 80s for one survivor, +15% per extra
## repairer, regresses 0.25%/s while nobody works on it, a killer kick takes
## 10% and blocks it for 15s. Progress is 0..100.
## It has four sides and one survivor per side, like DBD: a second survivor on
## an occupied side gets nothing, so up to four can work it at once.

signal repaired(g: Generator)

const MODEL := "res://assets/objects/generator.glb"
const SIDES := 4
## How long a side stays taken after its worker's last repair tick (host).
const SIDE_LEASE := 0.3
## How long a bot's walk-up claim on a side lasts without it asking again.
const SIDE_RESERVE_LEASE := 0.5

var index := 0
var progress := 0.0
var completed := false
var blocked := 0.0
var workers := 0           # survivors working on it this tick (host)
var side_holders := [-1, -1, -1, -1]   # actor slot on each side, -1 = free (replicated)
var _side_lease := [0.0, 0.0, 0.0, 0.0]
var side_reserved := [-1, -1, -1, -1]  # host: actor slot walking to that side
var _reserve_lease := [0.0, 0.0, 0.0, 0.0]
var _work_this_tick := 0
var _lamp: OmniLight3D
var _bulb: StandardMaterial3D
var _label: Label3D
var look: ObjectLook = null     # the model made in the Workshop's OBJECTS tab (null = built-in)


func _ready() -> void:
	add_to_group("generators")
	var model: Node3D = load(MODEL).instantiate()
	add_child(model)
	look = ObjectLook.attach(self, "generator", [model])
	var body := StaticBody3D.new()
	body.collision_layer = Game.L_WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.35, 1.2, 1.0)
	cs.shape = box
	cs.position.y = 0.6
	body.add_child(cs)
	add_child(body)
	_bulb = Game.make_mat(Color(0.25, 0.25, 0.25), 0.0)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	bulb.mesh = sm
	bulb.material_override = _bulb
	bulb.position = Vector3(0, 1.32, 0)
	add_child(bulb)
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, 1.6, 0)
	_lamp.light_color = Color(1.0, 0.85, 0.5)
	_lamp.omni_range = 7.0
	_lamp.light_energy = 0.0
	add_child(_lamp)
	_label = Game.label3d("", 34, Color(1, 0.9, 0.6))
	_label.position.y = 2.0
	_label.visible = false
	add_child(_label)


## Distance from `p` to the generator's sides (0 = touching).
func reach_dist(p: Vector3) -> float:
	var l := to_local(p)
	var dx := maxf(absf(l.x) - 0.7, 0.0)
	var dz := maxf(absf(l.z) - 0.55, 0.0)
	return Vector2(dx, dz).length()


## Which side of the generator `p` stands at: 0 = +X, 1 = -X, 2 = +Z, 3 = -Z.
func side_of(p: Vector3) -> int:
	var l := to_local(p)
	if absf(l.x) / 0.75 >= absf(l.z) / 0.6:
		return 0 if l.x >= 0.0 else 1
	return 2 if l.z >= 0.0 else 3


## The actor slot working `side` (-1 = nobody). Bots use it to pick a free side.
func side_taker(side: int) -> int:
	return side_holders[side] if side >= 0 and side < SIDES else -1


## The actor slot on its way to `side` (-1 = nobody). A bot stakes a side out
## while it walks over, so a group heading for one generator spreads out.
func side_reserver(side: int) -> int:
	return side_reserved[side] if side >= 0 and side < SIDES else -1


## Host: (re)claim `side` for `slot` while it walks there.
func reserve_side(side: int, slot: int) -> void:
	if side < 0 or side >= SIDES:
		return
	for i in SIDES:
		if i != side and side_reserved[i] == slot:
			side_reserved[i] = -1
	side_reserved[side] = slot
	_reserve_lease[side] = SIDE_RESERVE_LEASE


## Host: add repair time (seconds * multiplier). Returns the % gained.
## With `who`, a side already held by someone else gets nothing.
func work(amount_seconds: float, who: Survivor = null) -> float:
	if completed or blocked > 0.0:
		return 0.0
	if who != null:
		var side := side_of(who.global_position)
		var holder := side_taker(side)
		if holder >= 0 and holder != who.slot:
			return 0.0
		side_holders[side] = who.slot
		_side_lease[side] = SIDE_LEASE
	_work_this_tick += 1
	# Unity rule: the generator fills at (1 + 15% per extra repairer) in total,
	# shared between everyone working on it.
	var n := maxi(1, workers)
	var bonus := 1.0 + (n - 1) * Game.GEN_COOP_BONUS
	var gain := 100.0 / Game.GEN_REPAIR_TIME * bonus * amount_seconds / n
	progress = minf(100.0, progress + gain)
	if progress >= 100.0:
		completed = true
		side_holders = [-1, -1, -1, -1]
		side_reserved = [-1, -1, -1, -1]
		repaired.emit(self)
	return gain


func kick() -> void:
	progress = maxf(0.0, progress - Game.GEN_KICK)
	blocked = Game.GEN_KICK_BLOCK


func _physics_process(delta: float) -> void:
	var m = Game.current_match
	if m == null or not m.is_host:
		return
	workers = _work_this_tick if _work_this_tick > 0 else 0
	if _work_this_tick == 0 and not completed and progress > 0.0:
		progress = maxf(0.0, progress - Game.GEN_REGRESS * delta)
	_work_this_tick = 0
	blocked = maxf(0.0, blocked - delta)
	for i in SIDES:
		if side_holders[i] >= 0:
			_side_lease[i] -= delta
			if _side_lease[i] <= 0.0:
				side_holders[i] = -1
		if side_reserved[i] >= 0:
			_reserve_lease[i] -= delta
			if _reserve_lease[i] <= 0.0:
				side_reserved[i] = -1


func _process(_delta: float) -> void:
	if look:
		look.set_on("repairing", workers > 0 and not completed and blocked <= 0.0)
		look.set_on("done", completed)
		look.set_on("kicked", blocked > 0.0 and not completed)
	_lamp.light_energy = 2.5 if completed else 0.0
	_bulb.emission_enabled = completed or blocked > 0.0
	_bulb.albedo_color = Color(1.0, 0.85, 0.4) if completed else (Color(1, 0.15, 0.1) if blocked > 0.0 else Color(0.25, 0.25, 0.25))
	_bulb.emission = _bulb.albedo_color
	_bulb.emission_energy_multiplier = 4.0


## Survivors see a progress tag when close (set by the HUD each frame).
func show_tag(on: bool) -> void:
	_label.visible = on and not completed
	if on:
		_label.text = "%d%%" % int(progress) + ("  ✖" if blocked > 0.0 else "")


func snap_state() -> Array:
	return [snappedf(progress, 0.1), int(completed) | (int(blocked > 0.0) << 1), workers, side_holders.duplicate()]


func apply_state(a: Array) -> void:
	progress = a[0]
	var was := completed
	completed = a[1] & 1 != 0
	blocked = 1.0 if a[1] & 2 != 0 else 0.0
	workers = a[2]
	if a.size() > 3:
		for i in mini(SIDES, a[3].size()):
			side_holders[i] = int(a[3][i])
	if completed and not was:
		repaired.emit(self)

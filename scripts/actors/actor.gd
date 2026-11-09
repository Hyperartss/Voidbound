class_name Actor
extends CharacterBody3D
## Shared base for survivors and the killer.
##
## A "brain" (bot AI, the local player's input, or the network for a remote
## player) writes intents every physics tick (move_dir, want_* ...). On the
## host the actor turns intents into game rules. Each player moves their own
## character locally (no input lag); the host trusts that position while the
## character is free to move and takes over when the rules pin it (carried,
## hooked ...). Everyone else is drawn from the host's snapshots.

const GRAVITY := 22.0

var slot := -1                 # index in VoidMatch.actors
var peer := 0                  # player who controls this actor (0 = host bot)
var brain: Node = null
var is_local := false          # controlled by this machine's player
var display_name := ""
var player_name := ""          # "" for bots
var data: CharacterData

# --- intents ---
var move_dir := Vector3.ZERO
var look_dir := Vector3.ZERO   # flat facing wish
var aim := Vector3.FORWARD     # full 3D look (camera / bot aim)
var want_sprint := false
var want_crouch := false
var want_interact := false     # held
var want_item := false         # held
var want_attack := false       # pressed this tick
var want_ability := false      # pressed this tick
var want_struggle := false     # pressed this tick
var wiggle_presses := 0        # A/D alternations since last tick
var interact_hint: Node = null # bots name the exact target they mean
var face_move := true          # turn toward the walking direction (off for the first-person killer)

# --- shared state (replicated) ---
var stun_time := 0.0
var speed_mods := {}
var ext_mult := 1.0            # host-computed speed multiplier (perks, boosts ...)
var action_kind := ""
var action_progress := 0.0
var teleport_seq := 0

# --- vaulting (pallets, windows): the host moves the actor over in an arc ---
var vault_dur := 0.0           # 0 = not vaulting (host)
var vault_t := 0.0
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var _vault_flag := false       # clients: vaulting (replicated)
var _vault_col := Vector2i.ZERO
var _done_target: Node = null  # the last map object we finished an action on (until E is let go)

# --- networking ---
var _net_pos := Vector3.ZERO   # last position reported by the owning client (host side)
var _net_yaw := 0.0
var _net_have := false
var _snap_a := {}              # interpolation (clients)
var _snap_b := {}
var _snap_t := 0.0
var _seen_teleport := 0
var _prev_pos := Vector3.ZERO
var move_speed_seen := 0.0     # for the walk cycle

# --- visuals ---
var rig: CharacterRig
## The body's visible parts (model, aura, name). Physics moves the actor 60
## times a second; this follows smoothly in between so it doesn't judder.
var vis: Node3D
var _xf_prev := Transform3D()
var _xf_cur := Transform3D()
var body_height := 1.8
var body_radius := 0.35
var _step_vis := 0.0           # visual-only vertical offset that eases out after a step-up
var _obst_cache = null         # bots: last obstacle_ahead() result (rescanned every few ticks)
var aura: MeshInstance3D
var _aura_color := Color(0, 0, 0, 0)
var name_tag: Label3D

# --- path following (bots) ---
var path := PackedVector3Array()
var path_i := 0
var path_goal := Vector3.INF
var _repath_t := 0.0
var _path_age := 0.0
var _stuck_t := 0.0
var _unstick_t := 0.0
var _unstick_dir := Vector3.ZERO
var stuck_strikes := 0         # bots: times stuck lately (brains give up on that goal at 3)
## Path searches are the expensive part of bot AI. Cap how many run in one
## physics tick (all bots together) so they spread out instead of piling up
## into one long frame.
const PATHS_PER_TICK := 1
static var _path_tick := -1
static var _paths_left := 0
var _strike_t := 0.0

# --- perks ---
var perks: Array = []          # PerkEffect (host only)
var perk_data: Array = []      # PerkData (everyone, for the HUD)


func _init() -> void:
	wall_min_slide_angle = 0.0
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)


func m() -> VoidMatch:
	return Game.current_match


func is_host() -> bool:
	return m() != null and m().is_host


## True while the rules let this actor walk around (otherwise the host places it).
func free_moving() -> bool:
	return true


func can_move() -> bool:
	return stun_time <= 0.0


## Base speed before host multipliers. Must be computable from replicated state.
func base_speed() -> float:
	return 4.0


func current_speed() -> float:
	return base_speed() * ext_mult if can_move() else 0.0


func forward() -> Vector3:
	return -global_transform.basis.z


func aim_dir() -> Vector3:
	return aim.normalized() if aim.length() > 0.1 else forward()


# ---------------------------------------------------------------- tick
func _physics_process(delta: float) -> void:
	if m() == null or not m().running:
		return
	if brain and brain.has_method("think"):
		brain.think(delta)
	if is_host():
		stun_time = maxf(0.0, stun_time - delta)
		for k in speed_mods.keys():
			speed_mods[k].time -= delta
			if speed_mods[k].time <= 0.0:
				speed_mods.erase(k)
		host_update(delta)
		_strike_t += delta
		if _strike_t > 6.0:
			_strike_t = 0.0
			stuck_strikes = maxi(0, stuck_strikes - 1)
		if vault_dur > 0.0:
			_update_vault(delta)
		ext_mult = compute_ext_mult()
		if peer != 0 and not is_local:
			if free_moving():
				_follow_client(delta)
		elif free_moving():
			_move(delta)
	elif is_local:
		local_update(delta)
		if _snap_b.has("tp") and _snap_b.tp != _seen_teleport:
			_seen_teleport = _snap_b.tp
			global_position = _snap_b.pos
		if free_moving():
			_move(delta)
		else:
			_follow_snapshot(delta)
	else:
		_follow_snapshot(delta)
	var v := (global_position - _prev_pos) / maxf(delta, 0.0001)
	_prev_pos = global_position
	move_speed_seen = lerpf(move_speed_seen, Vector2(v.x, v.z).length(), clampf(delta * 10.0, 0, 1))
	update_visuals(delta)
	_xf_prev = _xf_cur
	_xf_cur = global_transform
	want_attack = false
	want_ability = false
	want_struggle = false
	wiggle_presses = 0


func _process(delta: float) -> void:
	if _step_vis != 0.0:
		_step_vis = lerpf(_step_vis, 0.0, clampf(delta * 18.0, 0.0, 1.0))
		if absf(_step_vis) < 0.002:
			_step_vis = 0.0
	if vis:
		vis.global_transform = smooth_xf()


## Where the body is drawn this frame (between the last two physics steps).
func smooth_xf() -> Transform3D:
	if m() == null or not m().running or not is_inside_tree():
		return global_transform
	if _xf_cur.origin != global_position:
		_xf_prev = global_transform          # moved outside physics (spawn, teleport)
		_xf_cur = global_transform
	if _xf_prev.origin.distance_to(_xf_cur.origin) > 2.5:
		return _xf_cur                        # a jump, not a walk: don't slide
	var xf := _xf_prev.interpolate_with(_xf_cur, Engine.get_physics_interpolation_fraction())
	xf.origin.y += _step_vis                  # a step-up is a 1-tick pop; ease the picture (and camera) up it
	return xf


# --- overridables ---
func host_update(_delta: float) -> void:
	pass


## Client side, for the local player's own character only.
func local_update(_delta: float) -> void:
	pass


func compute_ext_mult() -> float:
	var s := 1.0
	for k in speed_mods:
		s *= speed_mods[k].mult
	for p in perks:
		s *= p.speed_mult()
	return s


func update_visuals(_delta: float) -> void:
	pass


func add_speed_mod(id: String, mult: float, time: float) -> void:
	speed_mods[id] = {"mult": mult, "time": time}


## Host: move the actor by force (clients snap to it).
func teleport(pos: Vector3) -> void:
	global_position = pos
	_prev_pos = pos
	_step_vis = 0.0
	teleport_seq += 1
	_net_have = false


# ---------------------------------------------------------------- vaulting
func is_vaulting() -> bool:
	return vault_dur > 0.0 if is_host() else _vault_flag


## Host: climb over to `to` in `dur` seconds (can't be stopped).
func start_vault(to: Vector3, dur: float) -> void:
	vault_from = global_position
	vault_to = to
	vault_t = 0.0
	vault_dur = maxf(0.1, dur)
	_vault_col = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	var d := Game.flat(to - vault_from)
	if d.length() > 0.01:
		rotation.y = atan2(-d.x, -d.z)


func _update_vault(delta: float) -> void:
	vault_t += delta
	var p := clampf(vault_t / vault_dur, 0.0, 1.0)
	global_position = vault_from.lerp(vault_to, p) + Vector3.UP * sin(p * PI) * 0.5
	if p >= 1.0:
		vault_dur = 0.0
		collision_layer = _vault_col.x
		collision_mask = _vault_col.y
		teleport(vault_to)


## Bots: a pallet / window right in the way of where we're walking, or null.
func obstacle_ahead():
	var mt := m()
	if mt == null or move_dir.length() < 0.1:
		_obst_cache = null
		return null
	# Scanning every map object each tick for every bot is wasteful: do the full
	# scan every 4th tick (staggered per bot) and just re-check the last hit between.
	if (Engine.get_physics_frames() + maxi(slot, 0)) % 4 != 0:
		if _obst_cache != null and is_instance_valid(_obst_cache) and _obst_cache.blocks_path():
			return _obst_cache
		return null
	_obst_cache = null
	for o in mt.objects:
		if not o.blocks_path():
			continue
		var to := Game.flat(o.global_position - global_position)
		var d := to.length()
		if d > 1.9 or absf(o.global_position.y - global_position.y) > 1.5:
			continue
		if d < 0.4 or Game.flat(move_dir).normalized().dot(to / d) > 0.25:
			_obst_cache = o
			return o
	return null


# ---------------------------------------------------------------- movement
func _move(delta: float) -> void:
	var dir := Vector3(move_dir.x, 0.0, move_dir.z)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var spd := current_speed()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	var was_floor := is_on_floor()
	if was_floor:
		velocity.y = -1.0
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -40.0)
	if was_floor and spd > 0.1 and dir.length_squared() > 0.01:
		_step_up(Vector3(velocity.x, 0.0, velocity.z) * delta)
	move_and_slide()
	if global_position.y < -60.0 and m():
		teleport(m().spawn_fallback(self))
	var face := Vector3(look_dir.x, 0.0, look_dir.z)
	if face.length_squared() < 0.0001 and dir.length_squared() > 0.01 and spd > 0.0 and face_move:
		face = dir
	if face.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), clampf(delta * 12.0, 0.0, 1.0))
	if peer == 0 and dir.length_squared() > 0.01 and spd > 0.5:
		_check_stuck(delta, dir, spd)


## Climb stairs and curbs (up to STEP_HEIGHT) that the capsule can't slide over.
const STEP_HEIGHT := 0.5


## Before moving: if this tick's walk runs into a step, lift the body by the
## step's height (straight up only, no forward shove) so move_and_slide carries
## on over it at full speed. Runs every tick you walk into something, so stairs
## are climbed smoothly instead of stop - pop - stop.
func _step_up(motion: Vector3) -> void:
	var t := global_transform
	var col := KinematicCollision3D.new()
	if not test_move(t, motion, col):
		return                                       # nothing in the way
	if col.get_normal().y > 0.7:
		return                                       # a walkable slope: move_and_slide handles it
	var rise := Vector3.UP * STEP_HEIGHT
	var head := KinematicCollision3D.new()
	if test_move(t, rise, head):
		rise = head.get_travel()                     # low ceiling: only as high as fits
		if rise.y < 0.05:
			return
	var dirn := motion.normalized()
	if test_move(t.translated(rise), dirn * maxf(motion.length(), 0.08)):
		return                                       # a wall, not a step
	# Find the top of the step with a ray just past where we touched it. Lift by
	# that full height: lifting only part way leaves the capsule hanging on the
	# edge and floor snapping pulls it straight back down.
	var edge := col.get_position()
	var probe := Vector3(edge.x, t.origin.y + rise.y + 0.05, edge.z) + dirn * 0.08
	var ex: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(probe, probe + Vector3.DOWN * (rise.y + 0.1), collision_mask, ex)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return                                       # no floor up there (or too steep)
	var gain: float = (hit.position as Vector3).y - t.origin.y
	if gain < 0.02 or gain > rise.y:
		return
	global_position.y += gain + 0.01
	_step_vis = maxf(_step_vis - gain, -0.35)        # picture eases up instead of popping
	velocity.y = 0.0


func _check_stuck(delta: float, dir: Vector3, spd: float) -> void:
	var real := get_real_velocity()
	if Vector2(real.x, real.z).length() < spd * 0.25:
		_stuck_t += delta
		if _stuck_t > 0.4:
			_stuck_t = 0.0
			stuck_strikes += 1
			_strike_t = 0.0
			# back off toward where the path came from (that was open), a bit sideways
			var back := -dir
			if path_i >= 1 and path_i - 1 < path.size():
				var b := Game.flat(path[path_i - 1] - global_position)
				if b.length() > 0.2:
					back = b.normalized()
			var wall := get_wall_normal() if is_on_wall() else Vector3.ZERO
			var side := Vector3(-dir.z, 0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
			if wall != Vector3.ZERO:
				side = Game.flat(wall).normalized() * 0.7 + side * 0.3
			_unstick_dir = (back * 0.6 + side).normalized()
			_unstick_t = 0.3 + 0.15 * mini(stuck_strikes, 4)
			_repath_t = 0.0
			path = PackedVector3Array()
	else:
		_stuck_t = 0.0


## Host: a remote player's character goes where their client says.
func _follow_client(delta: float) -> void:
	if not _net_have:
		return
	if global_position.distance_to(_net_pos) > 5.0:
		global_position = _net_pos
	else:
		global_position = global_position.lerp(_net_pos, clampf(delta * 20.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(delta * 20.0, 0.0, 1.0))


## Client: interpolate between the last two snapshots.
func _follow_snapshot(delta: float) -> void:
	if _snap_b.is_empty():
		return
	_snap_t += delta
	var a: Dictionary = _snap_a if not _snap_a.is_empty() else _snap_b
	var span := maxf(0.02, _snap_b.time - a.time)
	var t := clampf(_snap_t / span, 0.0, 1.2)
	var p: Vector3 = a.pos.lerp(_snap_b.pos, t)
	if global_position.distance_to(p) > 6.0:
		global_position = p
	else:
		global_position = p
	rotation.y = lerp_angle(a.yaw, _snap_b.yaw, clampf(t, 0.0, 1.0))


func receive_client_state(pos: Vector3, yaw: float) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_have = true


func receive_snapshot_pose(pos: Vector3, yaw: float, tp: int, time: float) -> void:
	_snap_a = _snap_b
	_snap_b = {"pos": pos, "yaw": yaw, "tp": tp, "time": time}
	_snap_t = 0.0


## Walk along the navigation mesh toward goal. Returns true once within `arrive`.
func navigate_to(goal: Vector3, delta: float, arrive := 0.7) -> bool:
	var here := global_position
	if _unstick_t > 0.0:
		_unstick_t -= delta
		move_dir = _unstick_dir
		return false
	if Game.hdist(here, goal) <= arrive and absf(here.y - goal.y) < 2.0:
		move_dir = Vector3.ZERO
		return true
	_repath_t -= delta
	_path_age += delta
	# A moving goal (chasing someone) used to trigger a new search every time it
	# moved 1 m - several a second. Far goals can drift more before it matters.
	var goal_moved := path_goal.distance_to(goal) > maxf(1.0, Game.hdist(here, goal) * 0.25) and _path_age > 0.3
	if (path.is_empty() or _repath_t <= 0.0 or goal_moved) and _take_path_budget():
		path = _inset_corners(m().find_path(here, goal))
		path_i = mini(1, path.size() - 1)
		path_goal = goal
		_repath_t = 0.9 + randf() * 0.5
		_path_age = 0.0
	if path.size() < 2:
		move_dir = Game.flat(goal - here).normalized()
		return false
	while path_i < path.size() - 1 and Game.hdist(here, path[path_i]) < 0.5:
		path_i += 1
	var to := Game.flat(path[path_i] - here)
	move_dir = to.normalized() if to.length() > 0.05 else Vector3.ZERO
	return false


func _take_path_budget() -> bool:
	var f := Engine.get_physics_frames()
	if f != _path_tick:
		_path_tick = f
		_paths_left = PATHS_PER_TICK
	if _paths_left <= 0:
		return false        # someone else searched this tick: keep the old path, try next tick
	_paths_left -= 1
	return true


## Paths hug corners exactly, which drives a body into the wall there: push
## each corner out a little, away from what the path bends around (only where
## that's still walkable).
func _inset_corners(p: PackedVector3Array) -> PackedVector3Array:
	if p.size() < 3 or m() == null:
		return p
	for i in range(1, mini(p.size() - 1, 4)):
		var din := Game.flat(p[i] - p[i - 1])
		var dout := Game.flat(p[i + 1] - p[i])
		if din.length() < 0.05 or dout.length() < 0.05:
			continue
		var inside := dout.normalized() - din.normalized()
		if inside.length() < 0.15:
			continue          # nearly straight
		var q: Vector3 = p[i] - inside.normalized() * 0.45
		var on := m().snap_to_nav(q, Vector3.INF)
		if on != Vector3.INF and Game.hdist(on, q) < 0.15:
			p[i] = Vector3(q.x, p[i].y, q.z)
	return p


func path_length() -> float:
	if path.is_empty():
		return INF
	var total := 0.0
	var prev := global_position
	for i in range(path_i, path.size()):
		total += prev.distance_to(path[i])
		prev = path[i]
	return total


func stop() -> void:
	move_dir = Vector3.ZERO


# ---------------------------------------------------------------- perks (host)
func add_perk(p: PerkData) -> void:
	if p == null:
		return
	perk_data.append(p)
	if p.effect_script == null:
		return
	var e: PerkEffect = p.effect_script.new()
	e.setup(self, p)
	perks.append(e)


func tick_perks(delta: float) -> void:
	for p in perks:
		p.physics(delta)


func perk_product(method: String) -> float:
	var r := 1.0
	for p in perks:
		r *= p.call(method)
	return r


func perk_event(event: String, args := {}) -> void:
	for p in perks:
		p.on_event(event, args)


# ---------------------------------------------------------------- visuals
func build_body(color: Color, radius: float, height: float, model: PackedScene) -> void:
	body_height = height
	body_radius = radius
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	cs.shape = cap
	cs.position.y = height * 0.5
	add_child(cs)
	vis = Node3D.new()
	vis.name = "Visual"
	vis.top_level = true
	add_child(vis)
	_xf_prev = global_transform
	_xf_cur = global_transform
	vis.global_transform = global_transform
	rig = CharacterRig.new()
	vis.add_child(rig)
	rig.setup(model, height, color, data.animations if data else {})
	aura = MeshInstance3D.new()
	var am := CapsuleMesh.new()
	am.radius = radius * 1.4
	am.height = height * 1.08
	aura.mesh = am
	aura.position.y = height * 0.5
	aura.visible = false
	vis.add_child(aura)
	name_tag = Game.label3d("", 40, Color(1, 1, 1, 0.9), 10)
	name_tag.position.y = height + 0.35
	name_tag.visible = false
	vis.add_child(name_tag)


func show_aura(on: bool, color := Color.RED) -> void:
	if aura == null:
		return
	aura.visible = on
	if on and color != _aura_color:
		_aura_color = color
		aura.material_override = Game.aura_mat(color)


## Hide this body from a camera that has `layer` removed from its cull mask.
func set_body_layers(layers: int) -> void:
	if rig:
		rig.set_layers(layers)

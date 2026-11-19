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
var _step_vis := 0.0           # visual-only vertical offset that eases out after a step (up or down)
var _step_vis_v := 0.0         # its speed (a critically damped spring: no overshoot, no dip)
var _step_tick := 0.0          # step height taken this physics tick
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
var _stuck_from := Vector3.ZERO
var _unstick_t := 0.0
var _unstick_dir := Vector3.ZERO
var stuck_strikes := 0         # bots: times stuck lately (brains give up on that goal at 3)
var path_failed := false       # bots: the last path search found no way to the goal
var _clear_shape: CylinderShape3D = null   # bots: checks a path's bends leave room for the body
var _clear_q: PhysicsShapeQueryParameters3D = null
var fail_streak := 0           # bots: path searches in a row that found no way (to anywhere)
var _trail := PackedVector3Array()   # bots: where we've walked lately (to back out the way we came)
var _rejoin_t := 0.0           # bots: backing out along it (no path from here goes anywhere)
var _rejoin_left := 0          # ... this many trail points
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
	if _step_tick != 0.0:
		# the step is eased by _step_vis; don't ALSO draw it sliding between the
		# two ticks (that drew the body a step too low for a frame: the "bump")
		_xf_prev.origin.y += _step_tick
		_step_tick = 0.0
	want_attack = false
	want_ability = false
	want_struggle = false
	wiggle_presses = 0


func _process(delta: float) -> void:
	if _step_vis != 0.0 or _step_vis_v != 0.0:
		# critically damped spring back to 0 (tested: ~30x smoother than easing
		# each step separately, never moves down while climbing)
		var w := 28.0
		var d := minf(delta, 0.05)
		_step_vis_v += (-w * w * _step_vis - 2.0 * w * _step_vis_v) * d
		_step_vis += _step_vis_v * d
		if absf(_step_vis) < 0.001 and absf(_step_vis_v) < 0.01:
			_step_vis = 0.0
			_step_vis_v = 0.0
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
	xf.origin.y += _step_vis                  # steps are 1-tick pops; ease the picture (and camera) over them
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
	_step_vis_v = 0.0
	_step_tick = 0.0
	teleport_seq += 1
	_net_have = false
	_trail.clear()         # the way we came is gone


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
		# the path still leads back through what we just climbed over
		path = PackedVector3Array()
		_repath_t = 0.0
		_obst_cache = null


## Bots: the pallet / window our path is about to cross, or null. Only what the
## walk actually goes through counts: one beside the path (running along a wall
## with a window in it) used to set off a vault, then another one back.
func obstacle_ahead():
	var mt := m()
	if mt == null or move_dir.length() < 0.1:
		_obst_cache = null
		return null
	# Scanning every map object each tick for every bot is wasteful: do the full
	# scan every 4th tick (staggered per bot) and just re-check the last hit between.
	if (Engine.get_physics_frames() + maxi(slot, 0)) % 4 != 0:
		if _obst_cache != null and is_instance_valid(_obst_cache) and _obst_cache.blocks_path() and _crosses(_obst_cache, ahead_point(2.4)):
			return _obst_cache
		return null
	_obst_cache = null
	var b := ahead_point(2.4)
	for o in mt.objects:
		if not o.blocks_path():
			continue
		if Game.hdist(o.global_position, global_position) > 3.5 or absf(o.global_position.y - global_position.y) > 1.5:
			continue
		if _crosses(o, b):
			_obst_cache = o
			return o
	return null


## Does walking from here to `b` go through the gap of pallet / window `o`?
func _crosses(o, b: Vector3) -> bool:
	var la: Vector3 = o.local(global_position)
	var lb: Vector3 = o.local(b)
	if la.z * lb.z > 0.0 and absf(la.z) > 0.05:
		return false                       # both ends on the same side
	var t := la.z / (la.z - lb.z) if absf(la.z - lb.z) > 0.0001 else 0.0
	return absf(lerpf(la.x, lb.x, t)) <= o.pass_half_width() + 0.35


## A point `dist` metres further along the walk (the path if there is one).
func ahead_point(dist: float) -> Vector3:
	var here := global_position
	if path.size() >= 2 and path_i < path.size():
		var left := dist
		var prev := here
		for i in range(path_i, path.size()):
			var p := Vector3(path[i].x, here.y, path[i].z)
			var seg := prev.distance_to(p)
			if seg >= left:
				return prev + (p - prev) * (left / maxf(seg, 0.0001))
			left -= seg
			prev = p
		return prev
	return here + Game.flat(move_dir).normalized() * dist


## Bots: walk to where pallet / window `o` can be vaulted (or broken) from, on
## our side of it and in front of its gap.
func line_up_with(o) -> void:
	var l: Vector3 = o.local(global_position)
	var side := 1.0 if l.z >= 0.0 else -1.0
	var w: float = maxf(0.1, o.pass_half_width() - 0.35)
	var spot: Vector3 = o.global_transform * Vector3(clampf(l.x, -w, w), 0.0, side * 0.6)
	var to := Game.flat(spot - global_position)
	move_dir = to.normalized() if to.length() > 0.05 else Game.flat(o.global_position - global_position).normalized()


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
	var y0 := global_position.y
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if not (was_floor and motion.length_squared() > 1e-6 and _snap_up(motion)):
		move_and_slide()
	# A step (up or down) moves the body by the step's height in one tick; walking
	# a slope moves it far less. Ease the picture and camera across steps.
	var dy := global_position.y - y0
	if was_floor and absf(dy) > 0.08 and absf(dy) <= STEP_HEIGHT + 0.1 and dir.length_squared() > 0.01:
		_step_vis = clampf(_step_vis - dy, -0.6, 0.6)
		_step_tick += dy
	if global_position.y < -60.0 and m():
		teleport(m().spawn_fallback(self))
	var face := Vector3(look_dir.x, 0.0, look_dir.z)
	if face.length_squared() < 0.0001 and dir.length_squared() > 0.01 and spd > 0.0 and face_move:
		face = dir
	if face.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), clampf(delta * 12.0, 0.0, 1.0))
	if peer == 0 and dir.length_squared() > 0.01 and spd > 0.5:
		_check_stuck(delta, dir, spd)
		if _trail.is_empty() or Game.hdist(_trail[_trail.size() - 1], global_position) > 0.6:
			_trail.append(global_position)
			if _trail.size() > 40:
				_trail.remove_at(0)


## Stairs and curbs up to this tall are stepped onto (tested headless in Godot
## 4.7.2: 0.18 m and 0.3 m stairs up and down, curbs, slopes, walls and a 0.55 m
## ledge still block).
const STEP_HEIGHT := 0.45
## Tallest physics body (= the navmesh's agent height, MapTools.new_navmesh).
const COLLIDER_MAX_HEIGHT := 1.8


## Walking into a step: put the body on top of it this tick (moved forward by this
## tick's walk, lifted by exactly the step's height) instead of sliding.
func _snap_up(motion: Vector3) -> bool:
	var t := global_transform
	if not test_move(t, motion):
		return false                                 # nothing in the way: a normal move
	# Rise as far as the ceiling allows (up to a step). A fixed full-step test
	# failed under every doorway lower than body + step height, so a lip in a
	# doorway (RPD has them) stopped everyone, and tall killers most of all.
	var rise := STEP_HEIGHT
	var head := KinematicCollision3D.new()
	if test_move(t, Vector3.UP * STEP_HEIGHT, head):
		rise = head.get_travel().y - 0.005
		if rise < 0.01:
			return false                             # no headroom at all
	var up := Vector3.UP * rise
	var raised := t.translated(up)
	var side := KinematicCollision3D.new()
	if test_move(raised, motion, side):
		# blocked up there too. Pressed against a wall beside stairs? Slide the
		# walk along that wall and try again (else stairs along a wall can't be
		# climbed while touching it); still blocked: it's a wall.
		var wn := side.get_normal()
		var slid := motion.slide(Vector3(wn.x, 0.0, wn.z).normalized()) if absf(wn.y) < 0.7 else Vector3.ZERO
		if slid.length_squared() < motion.length_squared() * 0.04 or test_move(raised, slid):
			return false
		motion = slid
	var over := raised.translated(motion)
	var col := KinematicCollision3D.new()
	if not test_move(over, Vector3.DOWN * (rise + 0.02), col):
		return false
	var drop := col.get_travel()
	if Vector2(drop.x, drop.z).length() > 0.03:
		return false        # it pushed us sideways out of something (a prop's slanted hull): not a step
	var h := over.origin.y + drop.y - t.origin.y
	# even a lip of a few millimetres counts: the body's flat bottom catches on it
	# like a wall (RPD's front doorway has a 9.5 mm one)
	if h < 0.001 or h > rise or col.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return false
	global_position = over.origin + Vector3(0.0, drop.y, 0.0)
	velocity.y = 0.0
	apply_floor_snap()
	return true


func _check_stuck(delta: float, dir: Vector3, spd: float) -> void:
	# judged by how far we actually got, not this tick's speed: pressed on some
	# props' slanted hulls the body jitters back and forth fast without getting anywhere
	if _stuck_t == 0.0:
		_stuck_from = global_position
	_stuck_t += delta
	if _stuck_t < 0.4:
		return
	var got := Game.hdist(global_position, _stuck_from)
	_stuck_t = 0.0
	if got < spd * 0.4 * 0.25:
		if true:
			stuck_strikes += 1
			_strike_t = 0.0
			_report_wall(dir)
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


## Bots: stuck against the map's own walls where the navmesh says there is open
## floor (a painted walkable area under a low beam, a navmesh baked before the map
## changed)? Tell the match, which stops sending bots through there.
func _report_wall(dir: Vector3) -> void:
	if m() == null or m().map_root == null:
		return
	var probe := KinematicCollision3D.new()
	if not test_move(global_transform, Game.flat(dir).normalized() * 0.08, probe):
		return
	var c = probe.get_collider()
	if c == null or not (c is StaticBody3D) or not m().map_root.is_ancestor_of(c):
		return                     # an objective / object is in the way, not the map
	var n := probe.get_normal()
	var h := probe.get_position().y - global_position.y
	if absf(n.y) > 0.35 or h < 0.2 or h > COLLIDER_MAX_HEIGHT - 0.05:
		return                     # a step, a slope or a ceiling: not a wall
	m().report_blocked(global_position, n, global_position + Game.flat(dir).normalized() * (body_radius + 0.1))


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
	if _rejoin_t > 0.0:
		# wedged somewhere no path leads out of (between props, a corner the
		# navmesh doesn't reach): back out the way we came in, a bit at a time
		_rejoin_t -= delta
		while not _trail.is_empty() and Game.hdist(_trail[_trail.size() - 1], here) < 0.35:
			_trail.remove_at(_trail.size() - 1)
			_rejoin_left -= 1
		if not _trail.is_empty() and _rejoin_left > 0:
			move_dir = Game.flat(_trail[_trail.size() - 1] - here).normalized()
			return false
		_rejoin_t = 0.0
		fail_streak = 0
		_repath_t = 0.0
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
		# no way there, or the navmesh's way ends far from it (another floor,
		# a closed-off room): the brain should pick something else
		path_failed = path.size() < 2 or Game.hdist(path[path.size() - 1], goal) > maxf(arrive, 1.0) + 1.0
		if path_failed:
			fail_streak += 1
			if fail_streak >= 3 and not _trail.is_empty():
				_rejoin_t = 4.0
				_rejoin_left = 3
		else:
			fail_streak = 0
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


## Paths hug corners exactly, which drives a body into the wall there. Worse, the
## level editor's walkable squares reach to within a few cm of walls, props and
## door frames. So every bend of the path is pushed out until a body fits there
## (tested against the real collision, not the navmesh), and a bend that can't
## be cleared is left alone.
func _inset_corners(p: PackedVector3Array) -> PackedVector3Array:
	if p.size() < 3 or m() == null or not is_inside_tree():
		return p
	var space := get_world_3d().direct_space_state
	if _clear_shape == null:
		_clear_shape = CylinderShape3D.new()
		_clear_shape.radius = body_radius + 0.08
		_clear_shape.height = 1.1
		_clear_q = PhysicsShapeQueryParameters3D.new()
		_clear_q.shape = _clear_shape
		_clear_q.collision_mask = Game.L_WORLD
	for i in range(1, mini(p.size() - 1, 24)):
		var q := p[i]
		# the real floor there (the walkable squares sit a little above or below it)
		var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.9, q + Vector3.DOWN * 1.2, Game.L_WORLD)
		var hit := space.intersect_ray(ray)
		var floor_y: float = hit.position.y if not hit.is_empty() else q.y
		var moved := Vector3.ZERO
		for _k in 3:
			# from above a step's height to head height: walls, frames, props
			_clear_q.transform = Transform3D(Basis(), Vector3(q.x + moved.x, floor_y + 0.55 + 0.55, q.z + moved.z))
			var info := space.get_rest_info(_clear_q)
			if info.is_empty():
				break
			var n: Vector3 = Game.flat(info.normal)
			if n.length() < 0.3:
				break                       # a ceiling or a floor edge: nothing to push from
			n = n.normalized()
			var c: Vector3 = info.point
			var gap := Game.flat(Vector3(q.x + moved.x, 0, q.z + moved.z) - Vector3(c.x, 0, c.z)).dot(n)
			moved += n * (_clear_shape.radius - gap + 0.02)
			if moved.length() > 0.6:
				moved = Vector3.ZERO      # too tight to fix here: leave it
				break
		if moved != Vector3.ZERO:
			p[i] = Vector3(q.x + moved.x, q.y, q.z + moved.z)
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
	# A flat-bottomed cylinder, not a capsule: a capsule's round bottom rides up
	# step edges (the "fling") and hangs off them; a flat bottom sits on the step.
	# The physics body is never taller than the walkable area is baked for
	# (MapTools: 1.8 m). A 2.6 m killer used to wedge under every door the
	# navmesh said was fine; the model can still be as tall as it likes.
	var col_h := minf(height, COLLIDER_MAX_HEIGHT)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = col_h
	cs.shape = cyl
	cs.position.y = col_h * 0.5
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

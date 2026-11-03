class_name Killer
extends Actor
## The killer, built from a KillerData card (+ skin, perks).
## Basic kit for every killer: M1 attack, hold E to pick up a downed
## survivor, hang them on a hook, or kick a generator. A power script
## (optional) gets Q.

enum Atk { READY, WINDUP, SWING, RECOVER }

var kdata: KillerData
var skin: SkinData
var power: KillerPower

var atk := Atk.READY
var atk_t := 0.0
var _hit_this_swing := false
var carried = null      # Survivor
var frozen := false
var stun_reason := ""
var stats := {"swings": 0, "hits": 0, "downs": 0, "hooks": 0, "kicks": 0, "stuns": 0}
var _timed_target: Node = null
var _timed_kind := ""
var _timed_elapsed := 0.0
var _carry_flag := false    # clients: is carrying (replicated)
var _swing_seen := 0
var swing_count := 0

const ACTION_TIMES := {"pickup": Game.PICKUP_TIME, "hook": Game.HOOK_TIME, "kick": Game.KICK_TIME}


func setup(d: KillerData, sk: SkinData, perk_list: Array) -> void:
	data = d
	kdata = d
	skin = sk
	display_name = d.display_name
	for p in perk_list:
		add_perk(p)
	if d.power_script:
		power = d.power_script.new()
		power.setup(self, d)


func _ready() -> void:
	collision_layer = Game.L_KILLER
	collision_mask = Game.L_WORLD
	add_to_group("killer")
	var color: Color = kdata.body_color
	var model: PackedScene = skin.model_scene if skin and skin.model_scene else kdata.model_scene
	build_body(color, 0.42, kdata.body_height, model)
	_prev_pos = global_position


func is_carrying() -> bool:
	return carried != null if is_host() else _carry_flag


func can_move() -> bool:
	return stun_time <= 0.0 and not frozen


func terror_radius() -> float:
	return kdata.terror_radius


func base_speed() -> float:
	if action_kind != "":
		return 0.0
	var s := kdata.move_speed * (kdata.carry_speed_mult if is_carrying() else 1.0)
	match atk:
		Atk.SWING:
			s *= Game.ATTACK_LUNGE_MULT
		Atk.RECOVER:
			s *= Game.ATTACK_RECOVER_SPEED
	return s


func compute_ext_mult() -> float:
	var s := super.compute_ext_mult()
	if power:
		s *= power.speed_mult()
	return s


func carry_point() -> Vector3:
	return global_transform * Vector3(0.0, kdata.body_height * 0.72, 0.05)


func eye_point() -> Vector3:
	return global_position + Vector3.UP * kdata.camera_position.y


# ---------------------------------------------------------------- host rules
func host_update(delta: float) -> void:
	tick_perks(delta)
	if power:
		power.physics(delta)
	if frozen or stun_time > 0.0:
		atk = Atk.READY
		_reset_action()
		return
	_update_attack(delta)
	if power and atk == Atk.READY and want_ability:
		power.primary()
	_update_interaction(delta)


func _update_attack(delta: float) -> void:
	match atk:
		Atk.READY:
			if want_attack and carried == null and action_kind == "":
				stats.swings += 1
				swing_count += 1
				atk = Atk.WINDUP
				atk_t = Game.ATTACK_WINDUP
				_hit_this_swing = false
		Atk.WINDUP:
			atk_t -= delta
			if atk_t <= 0.0:
				atk = Atk.SWING
				atk_t = Game.ATTACK_SWING
		Atk.SWING:
			move_dir = forward()
			atk_t -= delta
			if _check_hit():
				atk = Atk.RECOVER
				atk_t = kdata.attack_cooldown
			elif atk_t <= 0.0:
				atk = Atk.RECOVER
				atk_t = Game.ATTACK_MISS_COOLDOWN
		Atk.RECOVER:
			atk_t -= delta
			if atk_t <= 0.0:
				atk = Atk.READY


func _check_hit() -> bool:
	var mt := m()
	var fwd := Game.flat(aim_dir()).normalized()
	if fwd.length() < 0.1:
		fwd = Game.flat(forward()).normalized()
	var cos_half := cos(deg_to_rad(kdata.attack_angle * 0.5))
	var best = null
	var best_d := INF
	for s in mt.survivors:
		if s.status != Survivor.Status.ALIVE:
			continue
		var to := Game.flat(s.global_position - global_position)
		var d := to.length()
		if d > kdata.attack_range + 0.3 or absf(s.global_position.y - global_position.y) > 2.0:
			continue
		if d > 0.7 and fwd.dot(to / d) < cos_half:
			continue
		if not mt.has_los(global_position + Vector3.UP * 1.4, s.global_position + Vector3.UP * 1.0):
			continue
		if d < best_d:
			best_d = d
			best = s
	return best != null and hit_survivor(best)


## Damage a survivor (basic attack or a power). Returns true if it landed.
func hit_survivor(s) -> bool:
	if not s.take_hit(self):
		return false
	stats.hits += 1
	if s.status == Survivor.Status.DOWNED:
		stats.downs += 1
		perk_event("downed", {"survivor": s})
	perk_event("hit", {"survivor": s})
	if power:
		power.on_hit(s)
	m().fx_burst(s.global_position + Vector3.UP, Color(0.9, 0.05, 0.1))
	return true


# ---------------------------------------------------------------- interactions
func find_action() -> Dictionary:
	var mt := m()
	if mt == null:
		return {}
	if is_carrying():
		var best = null
		var best_d := kdata.hook_range
		for h in mt.hooks:
			if not h.is_free():
				continue
			var d := Game.hdist(h.global_position, global_position)
			if d < best_d and absf(h.global_position.y - global_position.y) < 2.0:
				best_d = d
				best = h
		return {"kind": "hook", "target": best} if best else {}
	var cands := []
	for s in mt.survivors:
		if s.status == Survivor.Status.DOWNED:
			cands.append({"kind": "pickup", "target": s, "d": Game.hdist(s.global_position, global_position), "r": 2.0, "p": 0})
	for g in mt.generators:
		if not g.completed and g.progress > 0.0 and g.blocked <= 0.0:
			cands.append({"kind": "kick", "target": g, "d": Game.hdist(g.global_position, global_position), "r": 2.3, "p": 1})
	var best := {}
	var best_score := INF
	for c in cands:
		if c.d > c.r or absf(c.target.global_position.y - global_position.y) > 1.8:
			continue
		var sc: float = c.p * 100.0 + c.d - (1000.0 if c.target == interact_hint else 0.0)
		if sc < best_score:
			best_score = sc
			best = c
	return best


func _reset_action() -> void:
	action_kind = ""
	action_progress = 0.0
	_timed_target = null
	_timed_kind = ""
	_timed_elapsed = 0.0


func _update_interaction(delta: float) -> void:
	if not want_interact or atk != Atk.READY:
		_reset_action()
		return
	var act := find_action()
	if act.is_empty():
		_reset_action()
		return
	if act.target != _timed_target or act.kind != _timed_kind:
		_timed_target = act.target
		_timed_kind = act.kind
		_timed_elapsed = 0.0
	action_kind = act.kind
	look_dir = Game.flat(act.target.global_position - global_position)
	var mult := 1.0
	for p in perks:
		mult *= p.action_speed_mult(action_kind)
	_timed_elapsed += delta * mult
	action_progress = _timed_elapsed / ACTION_TIMES[action_kind]
	if action_progress < 1.0:
		return
	var t = act.target
	match action_kind:
		"pickup":
			carried = t
			t.pick_up(self)
		"hook":
			var s = carried
			carried = null
			stats.hooks += 1
			s.hang(t)
			perk_event("hooked", {"survivor": s})
		"kick":
			stats.kicks += 1
			t.kick()
			perk_event("kick", {"generator": t})
			m().feed("%s damaged a generator." % display_name)
	_reset_action()


func drop_carried(wiggled: bool) -> void:
	if carried == null:
		return
	var s = carried
	carried = null
	var spot: Vector3 = global_transform * Vector3(0.0, 0.0, -0.9)
	spot = m().snap_to_nav(spot, global_position)
	s.released_from_carry(spot)
	if wiggled:
		stun(Game.WIGGLE_STUN, "wiggle")
		m().feed("%s wiggled free!" % s.display_name)


func stun(t: float, reason: String) -> void:
	if power and not power.accept_stun(reason):
		return
	t *= perk_product("stun_mult")
	stun_time = maxf(stun_time, t)
	stun_reason = reason
	atk = Atk.READY
	stats.stuns += 1
	_reset_action()
	perk_event("stunned", {"reason": reason})
	if carried and reason != "wiggle":
		drop_carried(false)
		m().feed("%s dropped their prey!" % display_name)


# ---------------------------------------------------------------- replication
func snap_state() -> Array:
	return [global_position, rotation.y, atk, int(carried != null) | (int(stun_time > 0.0) << 1) | (int(frozen) << 2),
			action_kind, snappedf(action_progress, 0.01), snappedf(ext_mult, 0.01), teleport_seq, swing_count,
			snappedf(stun_time, 0.1)]


func apply_state(a: Array, time: float) -> void:
	receive_snapshot_pose(a[0], a[1], a[7], time)
	atk = a[2]
	var f: int = a[3]
	_carry_flag = f & 1 != 0
	frozen = f & 4 != 0
	action_kind = a[4]
	action_progress = a[5]
	ext_mult = a[6]
	stun_time = a[9]
	if a[8] != _swing_seen:
		_swing_seen = a[8]
		if not is_local and rig:
			rig.swing()


func local_update(_delta: float) -> void:
	if atk == Atk.SWING:
		move_dir = forward()


# ---------------------------------------------------------------- visuals
func update_visuals(_delta: float) -> void:
	if rig == null:
		return
	rig.speed = move_speed_seen
	if is_host() and swing_count != _swing_seen:
		_swing_seen = swing_count
		rig.swing()
	if stun_time > 0.0:
		rig.pose = "stunned"
	elif action_kind != "":
		rig.pose = "work" if action_kind == "kick" else "crouch"
	elif is_carrying():
		rig.pose = "carry"
	elif move_speed_seen > 0.3:
		rig.pose = "move"
	else:
		rig.pose = "idle"


## Local player feedback: start the swing animation right away.
func predict_swing() -> void:
	if rig and atk == Atk.READY and not is_carrying():
		rig.swing()

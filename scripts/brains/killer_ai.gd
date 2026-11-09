class_name KillerAI
extends Node
## Bot killer (host only): hook whoever it carries, pick up the downed,
## chase what it sees, otherwise patrol the generators it can hear.

var me: Killer
var state := "patrol"
var target: Survivor = null
var _last_seen := Vector3.INF
var _last_seen_t := -100.0
var _patrol: Vector3 = Vector3.INF
var _patrol_t := 0.0
var _swing_cd := 0.0
var _kick_gen = null
var _visited := {}
var _search_locker = null
var _pick_t := 0.0
var _pick_cache = null            # last _pick_target() result (raycasts are re-done ~8x a second, not every tick)


func m() -> VoidMatch:
	return Game.current_match


func think(delta: float) -> void:
	_decide(delta)
	# a dropped pallet in the way: smash it; a window: climb through
	if not me.want_interact:
		var ob = me.obstacle_ahead()
		if ob and not ob.killer_action(me).is_empty():
			me.interact_hint = ob
			me.want_interact = true


func _decide(delta: float) -> void:
	me.want_interact = false
	me.interact_hint = null
	me.look_dir = Vector3.ZERO
	_swing_cd -= delta
	if me.frozen or me.stun_time > 0.0:
		me.stop()
		return
	# carrying: go hook
	if me.carried:
		state = "hook"
		var h = _nearest_hook()
		if h == null:
			me.stop()
			return
		if me.navigate_to(h.global_position, delta, me.kdata.hook_range * 0.6):
			me.interact_hint = h
			me.want_interact = true
		return
	# pick up a downed survivor
	var downed = _nearest(m().survivors.filter(func(s): return s.status == Survivor.Status.DOWNED))
	var visible_s := _pick_cached(delta)
	if downed and (visible_s == null or Game.hdist(downed.global_position, me.global_position) < 14.0):
		state = "pickup"
		if me.navigate_to(downed.global_position, delta, 1.4):
			me.interact_hint = downed
			me.want_interact = true
		return
	# the hatch is open: shut it
	var hatch: Hatch = m().hatch
	if hatch and hatch.state == Hatch.OPEN and visible_s == null:
		state = "hatch"
		if me.navigate_to(hatch.global_position, delta, 1.0):
			me.interact_hint = hatch
			me.want_interact = true
		return
	# they ducked into a locker in front of us: open it
	if _search_locker:
		state = "search"
		if not _search_locker.occupied and _search_locker.occupant == null:
			_search_locker = null
		elif me.navigate_to(_search_locker.exit_point(), delta, 0.5):
			me.look_dir = Game.flat(_search_locker.global_position - me.global_position)
			me.interact_hint = _search_locker
			me.want_interact = true
			return
		else:
			return
	if target and target.is_hidden() and m().clock - _last_seen_t < 3.0:
		_search_locker = target.locker
		target = null
		return
	if visible_s:
		target = visible_s
		_last_seen = visible_s.global_position
		_last_seen_t = m().clock
	if target and (target.status != Survivor.Status.ALIVE or (target.is_hidden() and _search_locker == null) or m().clock - _last_seen_t > 7.0):
		target = null
	if target:
		_chase(delta)
		return
	_patrol_tick(delta)


func _chase(delta: float) -> void:
	state = "chase"
	var seen_now := m().clock - _last_seen_t < 0.3
	var goal := target.global_position if seen_now else _last_seen
	var d := Game.hdist(goal, me.global_position)
	if me.power:
		me.power.ai_use(self, target, d, seen_now)
	if seen_now and d < me.kdata.attack_range + 1.2:
		# close: steer straight at them and swing
		var to := Game.flat(target.global_position - me.global_position)
		me.move_dir = to.normalized()
		me.look_dir = to
		me.aim = (target.global_position + Vector3.UP - me.eye_point()).normalized()
		if d < me.kdata.attack_range * 0.95 and _swing_cd <= 0.0 and me.atk == Killer.Atk.READY \
				and Game.flat(me.forward()).normalized().dot(to.normalized()) > 0.8:
			me.want_attack = true
			_swing_cd = 0.5
	else:
		if me.navigate_to(goal, delta, 0.8) and not seen_now:
			target = null


func _pick_cached(delta: float) -> Survivor:
	_pick_t -= delta
	if _pick_t <= 0.0:
		_pick_t = 0.12
		_pick_cache = _pick_target()
	elif _pick_cache != null and (not is_instance_valid(_pick_cache) or _pick_cache.status != Survivor.Status.ALIVE or _pick_cache.is_hidden()):
		_pick_cache = null
	return _pick_cache


func _pick_target() -> Survivor:
	var best: Survivor = null
	var best_d := INF
	var eye := me.eye_point()
	for s in m().survivors:
		if s.status != Survivor.Status.ALIVE or s.is_hidden():
			continue
		var d := Game.hdist(s.global_position, me.global_position)
		var seen := false
		if d < Game.KILLER_SIGHT:
			var to := Game.flat(s.global_position - me.global_position).normalized()
			var fov_ok := d < 5.0 or Game.flat(me.forward()).normalized().dot(to) > 0.2
			var stealth := 0.55 if s.crouching else 1.0
			if fov_ok and d < Game.KILLER_SIGHT * stealth and m().has_los(eye, s.global_position + Vector3.UP * 1.0):
				seen = true
		if not seen and d < 6.0 and not s.crouching:
			seen = true      # heard them
		if seen and d < best_d:
			best_d = d
			best = s
	return best


func _patrol_tick(delta: float) -> void:
	state = "patrol"
	_patrol_t -= delta
	# kick a generator we are standing next to
	if _kick_gen and not _kick_gen.completed and _kick_gen.progress > 5.0 and _kick_gen.blocked <= 0.0:
		state = "kick"
		if me.navigate_to(_kick_gen.global_position, delta, 1.6):
			me.interact_hint = _kick_gen
			me.want_interact = true
			return
		return
	_kick_gen = null
	if me.stuck_strikes >= 3:
		me.stuck_strikes = 0
		_patrol_t = 0.0
	if _patrol == Vector3.INF or _patrol_t <= 0.0 or Game.hdist(me.global_position, _patrol) < 2.0:
		_patrol_t = 12.0
		_patrol = _choose_patrol()
	if Game.hdist(me.global_position, _patrol) < 3.0:
		for g in m().generators:
			if Game.hdist(g.global_position, me.global_position) < 4.0 and not g.completed and g.progress > 5.0 and g.blocked <= 0.0:
				_kick_gen = g
	me.navigate_to(_patrol, delta, 1.5)


func _choose_patrol() -> Vector3:
	# generators being worked on are loud
	var best = null
	var best_sc := -INF
	for g in m().generators:
		if g.completed:
			continue
		var d: float = g.global_position.distance_to(me.global_position)
		var sc: float = g.progress * 0.4 - d * 0.5 + randf() * 12.0 - maxf(0.0, 40.0 - (m().clock - _visited.get(g, -100.0)))
		if g.workers > 0 and d < 40.0:
			sc += 60.0
		if sc > best_sc:
			best_sc = sc
			best = g
	if m().gates_powered and randf() < 0.6:
		var gate = m().gates.pick_random()
		return m().snap_to_nav(gate.approach_point(), gate.global_position)
	if best:
		_visited[best] = m().clock
		return m().snap_to_nav(best.global_position + best.global_transform.basis.z * 1.5, best.global_position)
	return m().patrol_points.pick_random() if not m().patrol_points.is_empty() else me.global_position


func _nearest_hook():
	var best = null
	var best_d := INF
	for h in m().hooks:
		if not h.is_free():
			continue
		var d: float = h.global_position.distance_to(me.global_position)
		if d < best_d:
			best_d = d
			best = h
	return best


func _nearest(list: Array):
	var best = null
	var best_d := INF
	for n in list:
		var d: float = me.global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best

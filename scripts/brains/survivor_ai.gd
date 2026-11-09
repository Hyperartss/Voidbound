class_name SurvivorAI
extends Node
## Bot survivor (host only). Priorities each tick:
##   escape through an open gate > open a powered gate > flee a nearby killer >
##   unhook a teammate > pick up a downed teammate > heal > repair generators.

var me: Survivor
var state := "repair"
var threatened := false
var _goal := Vector3.INF
var _goal_t := 0.0
var _target: Node = null
var _flee_to := Vector3.INF
var _flee_t := 0.0
var _last_seen_killer := -100.0
var _struggle_t := 0.0
var _think_t := 0.0
var _gen_pick: Node = null
var _side_job: Node = null      # a chest or totem we're doing on the way
var _hide_t := 0.0
var _bad := {}                  # goals we kept getting stuck on -> clock time to try again
var _los_t := randf() * 0.2     # line of sight to the killer is re-checked a few times a second, not every tick
var _los_raw := false
var _side_scan_t := randf() * 0.5
var _spot_for: Node = null       # the generator / side job the cached spot below belongs to
var _spot := Vector3.ZERO


func m() -> VoidMatch:
	return Game.current_match


func think(delta: float) -> void:
	_decide(delta)
	# a dropped pallet or a window in the way: vault it
	if not me.want_interact and me.status == Survivor.Status.ALIVE and not me.is_hidden():
		var ob = me.obstacle_ahead()
		if ob and not ob.survivor_action(me).is_empty():
			me.interact_hint = ob
			me.want_interact = true


func _decide(delta: float) -> void:
	me.want_interact = false
	me.want_item = false
	me.want_sprint = false
	me.want_crouch = false
	me.interact_hint = null
	me.look_dir = Vector3.ZERO
	var k: Killer = m().killer
	match me.status:
		Survivor.Status.HOOKED:
			_struggle_t -= delta
			if me.hook_stage == 2 and _struggle_t <= 0.0:
				_struggle_t = randf_range(0.8, 1.6)
				me.want_struggle = true
			me.stop()
			return
		Survivor.Status.CARRIED, Survivor.Status.DEAD, Survivor.Status.ESCAPED:
			me.stop()
			return
		Survivor.Status.DOWNED:
			_crawl(delta, k)
			return
	if m().phase == VoidMatch.Phase.PREP:
		me.stop()
		return
	var kd := Game.hdist(k.global_position, me.global_position) if k else INF
	_los_t -= delta
	if k == null:
		_los_raw = false
	elif _los_t <= 0.0:
		_los_t = 0.15
		_los_raw = m().has_los(me.global_position + Vector3.UP * 1.5, k.global_position + Vector3.UP * 1.6)
	var sees := k != null and kd < 18.0 and _los_raw
	if sees or kd < 7.0:
		_last_seen_killer = m().clock
	threatened = (m().clock - _last_seen_killer) < 3.5 and kd < 22.0 and not k.is_carrying()
	# hiding in a locker: wait until the killer is well away
	if me.is_hidden():
		state = "hiding"
		me.stop()
		_hide_t += delta
		if (not sees and kd > 16.0 and _hide_t > 4.0) or _hide_t > 40.0:
			me.interact_hint = me.locker
			me.want_interact = true
		return
	_hide_t = 0.0
	# the hatch is open and we're the last one: go
	var h: Hatch = m().hatch
	if h and h.state == Hatch.OPEN:
		state = "hatch"
		me.want_sprint = true
		if me.navigate_to(h.global_position, delta, 0.7):
			me.interact_hint = h
			me.want_interact = true
		return
	if me.ability:
		me.ability.ai_use(self, kd, threatened)
	if me.item and me.item.ai_wants_use(self):
		me.want_item = true
		if k:
			me.look_dir = Game.flat(k.global_position - me.global_position)
			me.aim = (k.global_position + Vector3.UP * 2.0 - me.global_position - Vector3.UP * 1.5).normalized()
	# 1. open gate -> leave
	var open_gate = _nearest(m().gates.filter(func(g): return g.open))
	if open_gate:
		state = "escape"
		me.want_sprint = true
		me.navigate_to(open_gate.exit_point(), delta, 0.4)
		return
	if threatened:
		_flee(delta, k)
		return
	_flee_to = Vector3.INF
	# 2. powered gate
	var gate = _nearest(m().gates.filter(func(g): return g.powered))
	if gate:
		state = "gate"
		if me.navigate_to(gate.switch_point(), delta, 0.9):
			me.interact_hint = gate
			me.want_interact = true
		else:
			me.want_sprint = true
		return
	# 3. unhook
	var hooked = _nearest(m().survivors.filter(func(s): return s.status == Survivor.Status.HOOKED and s != me))
	if hooked and (k == null or Game.hdist(k.global_position, hooked.global_position) > 10.0) and _closest_helper(hooked):
		state = "unhook"
		if me.navigate_to(hooked.global_position, delta, 1.4):
			me.interact_hint = hooked
			me.want_interact = true
		else:
			me.want_sprint = true
		return
	# 4. downed teammate
	var downed = _nearest(m().survivors.filter(func(s): return s.status == Survivor.Status.DOWNED and s != me))
	if downed and Game.hdist(downed.global_position, me.global_position) < 25.0 and (k == null or Game.hdist(k.global_position, downed.global_position) > 12.0):
		state = "recover"
		if me.navigate_to(downed.global_position, delta, 1.1):
			me.interact_hint = downed
			me.want_interact = true
		return
	# 5. heal (an injured teammate close by, or use a medkit)
	if me.is_injured() and me.item and me.item.has_charges() and me.item_data.category == ItemData.Category.MEDKIT:
		state = "selfheal"
		me.want_item = true
		me.stop()
		return
	var hurt = _nearest(m().survivors.filter(func(s): return s != me and s.is_injured()))
	if hurt and Game.hdist(hurt.global_position, me.global_position) < 8.0:
		state = "heal"
		if me.navigate_to(hurt.global_position, delta, 1.2):
			me.interact_hint = hurt
			me.want_interact = true
		return
	# 6. repair
	_repair(delta, k, kd)


func _repair(delta: float, k: Killer, kd: float) -> void:
	# a chest (if we carry no chip) or a lit totem close by: do it first
	if _side_job == null or (_side_job is Chest and _side_job.opened) or (_side_job is Totem and _side_job.cleansed):
		_side_job = null
		_side_scan_t -= delta
		if _side_scan_t <= 0.0:                 # looking through every map object each tick is a waste
			_side_scan_t = 0.5
			for o in m().objects:
				var d := Game.hdist(o.global_position, me.global_position)
				if (o is Chest and not o.opened and me.item_data == null and d < 9.0) or (o is Totem and not o.cleansed and d < 7.0):
					_side_job = o
					break
	if _side_job and kd > 14.0:
		state = "chest" if _side_job is Chest else "totem"
		if _spot_for != _side_job:                # nav-mesh lookups are slow: once per target, not every tick
			_spot_for = _side_job
			var front: Vector3 = _side_job.global_transform * Vector3(0, 0, -0.85)
			_spot = m().snap_to_nav(front, front)
		if me.navigate_to(_spot, delta, 0.4):
			me.stop()
			me.interact_hint = _side_job
			me.want_interact = true
		return
	state = "repair"
	_think_t -= delta
	if _gen_pick == null or _gen_pick.completed or _gen_pick.blocked > 0.0 or _think_t <= 0.0:
		_think_t = 4.0
		var best = null
		var best_sc := INF
		for g in m().generators:
			if g.completed or g.blocked > 0.0 or m().clock < float(_bad.get(g, -1.0)):
				continue
			var d: float = me.global_position.distance_to(g.global_position)
			var sc: float = d - g.progress * 0.25
			if k and Game.hdist(k.global_position, g.global_position) < 12.0:
				sc += 40.0
			if g != _gen_pick:
				sc += 14.0 * g.workers
			if sc < best_sc:
				best_sc = sc
				best = g
		_gen_pick = best
	if _gen_pick == null:
		me.stop()
		return
	var g: Generator = _gen_pick
	if me.stuck_strikes >= 3:
		# can't get there from here: try another one for a while
		_bad[g] = m().clock + 20.0
		me.stuck_strikes = 0
		_gen_pick = null
		_think_t = 0.0
		return
	if _spot_for != g:                          # nav-mesh lookups are slow: once per generator, not every tick
		_spot_for = g
		var sides := [g.global_transform.basis.x * 1.3, -g.global_transform.basis.x * 1.3, g.global_transform.basis.z * 1.15, -g.global_transform.basis.z * 1.15]
		var side: Vector3 = sides[maxi(me.slot, 0) % 4]
		_spot = m().snap_to_nav(g.global_position + side, g.global_position + side)
	var spot := _spot
	if g.reach_dist(me.global_position) < 0.6 or me.navigate_to(spot, delta, 0.35):
		me.stop()
		me.interact_hint = g
		me.want_interact = true
		me.want_crouch = false
	else:
		me.want_sprint = Game.hdist(me.global_position, spot) > 12.0


func _flee(delta: float, k: Killer) -> void:
	state = "flee"
	me.want_sprint = true
	var kd := Game.hdist(k.global_position, me.global_position)
	# throw a pallet down between us
	if kd < 5.5:
		for o in m().objects:
			if o is Pallet and o.state == Pallet.UP and not o.survivor_action(me).is_empty():
				me.interact_hint = o
				me.want_interact = true
				return
	# out of sight with a locker close by: hide
	if kd > 9.0 and not _los_raw:
		var lk = _nearest(m().objects.filter(func(o): return o is Locker and not o.occupied and o.occupant == null))
		if lk and Game.hdist(lk.global_position, me.global_position) < 6.0:
			state = "hide"
			if me.navigate_to(lk.exit_point(), delta, 0.5):
				me.interact_hint = lk
				me.want_interact = true
			return
	_flee_t -= delta
	if me.stuck_strikes >= 2:
		me.stuck_strikes = 0
		_flee_t = 0.0
	if _flee_to == Vector3.INF or _flee_t <= 0.0 or Game.hdist(me.global_position, _flee_to) < 2.0:
		_flee_t = 3.0
		var best := Vector3.INF
		var best_sc := -INF
		var away := Game.flat(me.global_position - k.global_position).normalized()
		for p in m().patrol_points:
			var to := Game.flat(p - me.global_position)
			var d: float = to.length()
			if d < 6.0 or d > 45.0:
				continue
			var sc: float = Game.hdist(p, k.global_position) - d * 0.4 + away.dot(to / d) * 12.0 + randf() * 4.0
			if sc > best_sc:
				best_sc = sc
				best = p
		_flee_to = best if best != Vector3.INF else me.global_position + away * 10.0
	me.navigate_to(_flee_to, delta, 1.5)


func _crawl(delta: float, k: Killer) -> void:
	state = "downed"
	if k and Game.hdist(k.global_position, me.global_position) < 10.0:
		var away := Game.flat(me.global_position - k.global_position).normalized()
		me.navigate_to(m().snap_to_nav(me.global_position + away * 4.0, me.global_position), delta, 0.5)
	else:
		var buddy = _nearest(m().survivors.filter(func(s): return s != me and s.status == Survivor.Status.ALIVE))
		if buddy and Game.hdist(buddy.global_position, me.global_position) > 2.0:
			me.navigate_to(buddy.global_position, delta, 1.5)
		else:
			me.stop()


func _nearest(list: Array):
	var best = null
	var best_d := INF
	for n in list:
		var d: float = me.global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


## Only the two closest free survivors go for a rescue.
func _closest_helper(target) -> bool:
	var mine := me.global_position.distance_to(target.global_position)
	var closer := 0
	for s in m().survivors:
		if s == me or s == target or s.status != Survivor.Status.ALIVE:
			continue
		if s.global_position.distance_to(target.global_position) < mine:
			closer += 1
	return closer < 2

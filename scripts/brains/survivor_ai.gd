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
var _spot_for = null             # the generator / side job the cached spot below belongs to
var _spot := Vector3.ZERO        # where we walk to (on the navmesh)
var _spot_raw := Vector3.ZERO    # the exact place to stand (walked straight at for the last bit)
var _job = null                  # what _work_at() is busy with ...
var _job_t := 0.0                # ... how long we've been trying to reach it ...
var _job_limit := 0.0            # ... and how long we give it
var _side_lock := 0.0            # keep a side job a little while instead of flip-flopping


func m() -> VoidMatch:
	return Game.current_match


func think(delta: float) -> void:
	_decide(delta)
	# a dropped pallet or a window on the path: line up with its gap, then vault
	if not me.want_interact and me.status == Survivor.Status.ALIVE and not me.is_hidden() and not me.is_vaulting():
		var ob = me.obstacle_ahead()
		if ob:
			if ob.survivor_action(me).is_empty():
				me.line_up_with(ob)
			else:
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
		_work_at(h, delta)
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
	var gate = _nearest(m().gates.filter(func(g): return g.powered and m().clock >= float(_bad.get(g, -1.0))))
	if gate:
		state = "gate"
		if not _work_at(gate, delta):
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
	if _side_job != null and (not is_instance_valid(_side_job) or (_side_job is Chest and _side_job.opened) \
			or (_side_job is Totem and _side_job.cleansed) or m().clock < float(_bad.get(_side_job, -1.0))):
		_side_job = null
	_side_lock -= delta
	if _side_job == null:
		_side_scan_t -= delta
		if _side_scan_t <= 0.0:                 # looking through every map object each tick is a waste
			_side_scan_t = 0.5
			for o in m().objects:
				if m().clock < float(_bad.get(o, -1.0)):
					continue
				var d := Game.hdist(o.global_position, me.global_position)
				if (o is Chest and not o.opened and me.item_data == null and d < 9.0) or (o is Totem and not o.cleansed and d < 7.0):
					_side_job = o
					_side_lock = 3.0
					break
	# started ones are kept unless the killer comes really close (no flip-flopping
	# between the job and a generator as the killer wanders in and out of 14 m)
	if _side_job and (kd > 14.0 or (_side_lock > 0.0 and kd > 9.0) or (_job == _side_job and kd > 9.0)):
		state = "chest" if _side_job is Chest else "totem"
		_work_at(_side_job, delta)
		return
	state = "repair"
	_think_t -= delta
	if _gen_pick == null or _gen_pick.completed or _gen_pick.blocked > 0.0 or m().clock < float(_bad.get(_gen_pick, -1.0)) or _think_t <= 0.0:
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
			else:
				sc -= 6.0                       # stick with the one we're on
			if sc < best_sc:
				best_sc = sc
				best = g
		_gen_pick = best
	if _gen_pick == null:
		me.stop()
		return
	if not _work_at(_gen_pick, delta):
		me.want_sprint = Game.hdist(me.global_position, _spot) > 12.0


# ---------------------------------------------------------------- using things
## Is `o` in reach for holding E right now?
func _in_reach(o) -> bool:
	if o is MapObject:
		return not o.survivor_action(me).is_empty()
	if o is Generator:
		return o.reach_dist(me.global_position) < 0.75 and absf(o.global_position.y - me.global_position.y) < 1.5
	if o is ExitGate:
		return Game.hdist(o.switch_point(), me.global_position) < 1.6
	return false


## Where to stand for `o`, in its own frame (best first).
func _stand_points(o) -> Array:
	if o is MapObject:
		return o.approach_points()
	if o is Generator:
		# one survivor per side: keep our own side, else a free one, else any
		var sides := [Vector3(1.1, 0, 0), Vector3(-1.1, 0, 0), Vector3(0, 0, 0.95), Vector3(0, 0, -0.95)]
		var rank := []
		for s in 4:
			var holder: int = o.side_taker(s)
			var sc := 0.0
			if holder >= 0:
				sc = -1000.0 if holder == me.slot else 1000.0   # already ours / a teammate's
			elif o.side_reserver(s) == me.slot:
				sc = -500.0                     # ours on the way there
			elif o.side_reserver(s) >= 0:
				sc = 1000.0                     # a teammate is walking to it
			else:
				sc = Game.hdist(me.global_position, o.global_transform * sides[s])
			rank.append([sc, s])
		rank.sort_custom(func(a, b): return a[0] < b[0])
		var out := []
		for pair in rank:
			out.append(sides[pair[1]])
		return out
	if o is ExitGate:
		return [o.global_transform.affine_inverse() * o.switch_point()]
	return [Vector3.ZERO]


## Pick the place to stand: the first that is open floor (the navmesh reaches it),
## else whichever the navmesh gets closest to. Nav lookups are slow: once per target.
func _choose_spot(o) -> void:
	_spot_for = o
	var best_q := Vector3.INF
	var best_raw := Vector3.ZERO
	var best_sc := INF
	var i := 0
	for lp in _stand_points(o):
		var raw: Vector3 = o.global_transform * lp
		var q := m().snap_to_nav(raw, Vector3.INF)
		if q == Vector3.INF:
			i += 1
			continue
		var off := Game.hdist(q, raw)
		var sc := off * 6.0 + i * 0.4 + Game.hdist(q, me.global_position) * 0.05
		if off < 0.2 and i == 0:
			sc -= 10.0
		if sc < best_sc:
			best_sc = sc
			best_q = q
			best_raw = raw
		i += 1
	if best_q == Vector3.INF:
		best_raw = o.global_position
		best_q = o.global_position
	_spot = best_q
	_spot_raw = Vector3(best_raw.x, best_q.y, best_raw.z)


## Walk to `o` and hold E on it once in reach. True while using it. Gives up on
## a target it can't reach in reasonable time (or keeps getting stuck on) and
## leaves it alone for a while, so nobody runs into a wall forever.
func _work_at(o, delta: float) -> bool:
	if _job != o:
		_job = o
		_job_t = 0.0
		_job_limit = 8.0 + Game.hdist(o.global_position, me.global_position) / 1.5
		me.stuck_strikes = 0
	if _spot_for != o:
		_choose_spot(o)
	if o is Generator:
		var side: int = o.side_of(_spot_raw)
		o.reserve_side(side, me.slot)               # keep our side while we walk over
		var holder: int = o.side_taker(side)
		if holder >= 0 and holder != me.slot:
			_spot_for = null                        # a teammate got there first: go round
			_job = null
			me.stop()
			return false
	var here_ok := _in_reach(o)
	if o is Generator and here_ok:
		# in reach is not enough: we have to be on the side we picked out
		var have: int = o.side_of(me.global_position)
		if have != o.side_of(_spot_raw) and o.side_taker(have) != me.slot:
			here_ok = false
	if here_ok:
		_job_t = 0.0
		me.stop()
		me.look_dir = Game.flat(o.global_position - me.global_position)
		me.interact_hint = o
		me.want_interact = true
		return true
	_job_t += delta
	# (when nothing at all can be reached from here, we're the problem, not it)
	var unreachable := me.path_failed and me.path_goal == _spot and _job_t > 1.0 and me.fail_streak < 2
	if _job_t > _job_limit or me.stuck_strikes >= 3 or unreachable:
		me.path_failed = false
		_bad[o] = m().clock + 25.0
		_job = null
		_spot_for = null
		me.stuck_strikes = 0
		me.stop()
		return false
	# far: follow the navmesh; close: straight at the exact spot (the navmesh is
	# kept back from walls and objects, so its nearest point can be out of reach)
	if Game.hdist(me.global_position, _spot) > 1.3 or absf(me.global_position.y - _spot.y) > 0.4:
		me.navigate_to(_spot, delta, 0.3)
	else:
		var to := Game.flat(_spot_raw - me.global_position)
		if to.length() < 0.12:
			to = Game.flat(o.global_position - me.global_position)   # lean in
		me.move_dir = to.normalized()
	return false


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
		if lk and Game.hdist(lk.global_position, me.global_position) < 6.0 and m().clock >= float(_bad.get(lk, -1.0)):
			state = "hide"
			_work_at(lk, delta)
			return
	_flee_t -= delta
	if me.stuck_strikes >= 2 or (me.path_failed and me.path_goal == _flee_to):
		me.stuck_strikes = 0
		me.path_failed = false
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

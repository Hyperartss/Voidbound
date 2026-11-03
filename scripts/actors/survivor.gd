class_name Survivor
extends Actor
## A survivor, built from a SurvivorData card plus skin, perks and item.
##   HEALTHY -> hit -> INJURED -> hit -> DOWNED -> picked up -> CARRIED -> HOOKED
##   DEAD (sacrificed / bled out / the clock) and ESCAPED are final.

enum Status { ALIVE, DOWNED, CARRIED, HOOKED, DEAD, ESCAPED }

var sdata: SurvivorData
var skin: SkinData
var ability: SurvivorAbility
var item: ItemEffect
var item_data: ItemData

var status := Status.ALIVE
var health := 2
var max_health := 2
var crouching := false
var sprinting := false
var hook_count := 0
var hook_stage := 0            # 1 = first stage, 2 = struggle stage
var hook_timer := 0.0          # stage 1 seconds left
var sacrifice := 0.0           # stage 2 progress 0..100
var bleed_time := 0.0
var heal_progress := 0.0
var recover_progress := 0.0
var wiggle := 0.0
var carrier = null             # Killer
var hook = null                # Hook
var item_charges := 0.0
var using_item := false
var escape_t := 0.0
var _grunt_t := 0.0
var _timed_target: Node = null
var _timed_elapsed := 0.0
var _audio: AudioStreamPlayer3D

# per-match score, turned into bloodpoints at the end
var score := {"repair": 0.0, "rescues": 0, "heals": 0, "gates": 0, "escaped": false}


func setup(d: SurvivorData, sk: SkinData, perk_list: Array, it: ItemData) -> void:
	data = d
	sdata = d
	skin = sk
	display_name = d.display_name
	for p in perk_list:
		add_perk(p)
	if d.ability_script:
		ability = d.ability_script.new()
		ability.setup(self, d)
	if it:
		item_data = it
		item_charges = it.max_charges
		if it.effect_script:
			item = it.effect_script.new()
			item.setup(self, it)


func _ready() -> void:
	collision_layer = Game.L_SURVIVOR
	collision_mask = Game.L_WORLD
	add_to_group("survivors")
	var color: Color = skin.body_color if skin and skin.body_color != Color(0.6, 0.6, 0.65) else sdata.body_color
	var model: PackedScene = skin.model_scene if skin and skin.model_scene else sdata.model_scene
	build_body(color, 0.32, 1.8, model)
	_audio = AudioStreamPlayer3D.new()
	_audio.max_distance = 40.0
	_audio.unit_size = 6.0
	add_child(_audio)
	_prev_pos = global_position


# ---------------------------------------------------------------- queries
func is_out() -> bool:
	return status == Status.DEAD or status == Status.ESCAPED


func is_injured() -> bool:
	return status == Status.ALIVE and health < max_health


func free_moving() -> bool:
	return status == Status.ALIVE or status == Status.DOWNED


func can_move() -> bool:
	return stun_time <= 0.0 and (status == Status.ALIVE or status == Status.DOWNED)


func busy() -> bool:
	if action_kind != "" or using_item:
		return true
	# predict on the client: holding E next to something you can do stops you at once
	if is_local and not is_host() and want_interact and not find_action().is_empty():
		return true
	return false


func base_speed() -> float:
	match status:
		Status.ALIVE:
			if busy():
				return 0.0
			var s := sdata.walk_speed
			if crouching:
				s = sdata.crouch_speed
			elif sprinting:
				s = sdata.sprint_speed
			if health < max_health:
				s *= sdata.injured_speed_mult
			return s
		Status.DOWNED:
			return Game.CRAWL_SPEED
	return 0.0


func compute_ext_mult() -> float:
	var s := super.compute_ext_mult()
	if ability:
		s *= ability.speed_mult()
	return s


# ---------------------------------------------------------------- host rules
func host_update(delta: float) -> void:
	tick_perks(delta)
	if ability:
		ability.physics(delta)
	if item:
		item.physics(delta)
		item_charges = item.charges
	match status:
		Status.ALIVE:
			_update_alive(delta)
		Status.DOWNED:
			crouching = false
			sprinting = false
			bleed_time -= delta
			if bleed_time <= 0.0:
				die("bled out")
		Status.CARRIED:
			if carrier:
				global_position = carrier.carry_point()
				rotation.y = carrier.rotation.y
				wiggle += (delta / Game.WIGGLE_TIME) if peer == 0 else wiggle_presses * Game.WIGGLE_PER_PRESS
				if wiggle >= 1.0:
					carrier.drop_carried(true)
		Status.HOOKED:
			if hook:
				global_position = hook.hang_point()
				rotation.y = hook.global_rotation.y + PI
			if hook_stage == 1:
				hook_timer -= delta
				if hook_timer <= 0.0:
					hook_stage = 2
					sacrifice = 0.0
					m().feed("%s is struggling on the hook!" % display_name)
			else:
				sacrifice += Game.HOOK_SACRIFICE_RATE * delta
				if want_struggle and randf() * 100.0 < Game.HOOK_STRUGGLE_CHANCE:
					m().feed("%s pulled themselves off the hook!" % display_name)
					unhooked(self)
				elif sacrifice >= 100.0:
					die("was sacrificed")


func _update_alive(delta: float) -> void:
	using_item = false
	if stun_time > 0.0:
		_reset_action()
		return
	crouching = want_crouch
	sprinting = want_sprint and not crouching and move_dir.length() > 0.1
	if want_ability and ability and ability.is_ready():
		ability.use()
	if want_item and item and item.has_charges() and not want_interact:
		using_item = true
		item.use(delta)
	_update_interaction(delta)
	if health < max_health and m():
		_grunt_t -= delta
		if _grunt_t <= 0.0:
			_grunt_t = randf_range(2.5, 4.5)
			var vol := perk_product("grunt_volume")
			if vol > 0.01:
				m().play_sound(self, "hurt", linear_to_db(vol) - 8.0)
	# escaping through an open gate
	var g = m().gate_at(global_position)
	if g:
		escape_t += delta
		if escape_t >= Game.COLLAPSE_ESCAPE_TIME:
			escape()
	else:
		escape_t = 0.0


## Best hold-E action in reach: unhook > recover > heal > open gate > repair.
func find_action() -> Dictionary:
	var mt := m()
	if mt == null or status != Status.ALIVE:
		return {}
	var best := {}
	var best_score := INF
	for s in mt.survivors:
		if s == self:
			continue
		var d := Game.hdist(s.global_position, global_position)
		var kind := ""
		var prio := 0
		if s.status == Status.HOOKED and d < 2.2:
			kind = "unhook"
		elif s.status == Status.DOWNED and d < 1.8:
			kind = "recover"
			prio = 1
		elif s.is_injured() and d < 1.8:
			kind = "heal"
			prio = 2
		if kind != "":
			var sc := prio * 100.0 + d - (1000.0 if s == interact_hint else 0.0)
			if sc < best_score:
				best_score = sc
				best = {"kind": kind, "target": s}
	for g in mt.gates:
		if g.powered and not g.open and Game.hdist(g.switch_point(), global_position) < 1.8:
			var sc := 250.0 - (1000.0 if g == interact_hint else 0.0)
			if sc < best_score:
				best_score = sc
				best = {"kind": "gate", "target": g}
	for gen in mt.generators:
		if gen.completed or gen.blocked > 0.0:
			continue
		var d: float = gen.reach_dist(global_position)
		if d < 0.85 and absf(gen.global_position.y - global_position.y) < 1.5:
			var sc := 300.0 + d - (1000.0 if gen == interact_hint else 0.0)
			if sc < best_score:
				best_score = sc
				best = {"kind": "repair", "target": gen}
	return best


func _reset_action() -> void:
	action_kind = ""
	action_progress = 0.0
	_timed_target = null
	_timed_elapsed = 0.0


func repair_rate() -> float:
	return sdata.repair_speed_mult * perk_product("repair_mult")


func heal_rate() -> float:
	return sdata.heal_speed_mult * perk_product("heal_mult")


func _update_interaction(delta: float) -> void:
	if not want_interact or using_item:
		_reset_action()
		return
	var act := find_action()
	if act.is_empty():
		_reset_action()
		return
	var target: Node = act.target
	action_kind = act.kind
	look_dir = Game.flat(target.global_position - global_position)
	match action_kind:
		"unhook":
			if _timed_target != target:
				_timed_target = target
				_timed_elapsed = 0.0
			_timed_elapsed += delta * sdata.unhook_speed_mult
			action_progress = _timed_elapsed / Game.UNHOOK_TIME
			if action_progress >= 1.0:
				target.unhooked(self)
				score.rescues += 1
				perk_event("rescued_someone", {"target": target})
				_reset_action()
		"recover":
			target.recover_progress += delta / Game.RECOVER_TIME * heal_rate()
			action_progress = target.recover_progress
			if target.recover_progress >= 1.0:
				target.recovered(self)
				score.heals += 1
				_reset_action()
		"heal":
			var mult := heal_rate()
			if item and item.has_method("heal_other_mult"):
				mult *= item.heal_other_mult(delta)
			target.heal_progress += delta / Game.HEAL_TIME * mult
			action_progress = target.heal_progress
			if target.heal_progress >= 1.0:
				target.healed()
				score.heals += 1
				perk_event("healed_someone", {"target": target})
				_reset_action()
		"gate":
			target.work(delta, self)
			action_progress = target.progress / 100.0
			if target.open:
				score.gates += 1
				_reset_action()
		"repair":
			var mult := repair_rate()
			if item:
				mult *= item.on_repair(delta)
			var gained: float = target.work(delta * mult)
			score.repair += gained / 100.0
			action_progress = target.progress / 100.0


# ---------------------------------------------------------------- state changes (host)
func take_hit(k) -> bool:
	if status != Status.ALIVE:
		return false
	health -= 1
	heal_progress = 0.0
	_reset_action()
	escape_t = 0.0
	m().play_sound(self, "hurt", 0.0)
	if health <= 0:
		go_down()
	else:
		add_speed_mod("hit_boost", Game.HIT_BOOST, Game.HIT_BOOST_TIME)
		m().feed("%s is injured!" % display_name)
	perk_event("hit", {"killer": k})
	return true


func go_down() -> void:
	status = Status.DOWNED
	health = 0
	bleed_time = Game.BLEEDOUT_TIME
	recover_progress = 0.0
	sprinting = false
	crouching = false
	perk_event("downed")
	m().feed("%s is down!" % display_name)


func pick_up(k) -> void:
	status = Status.CARRIED
	carrier = k
	wiggle = 0.0
	recover_progress = 0.0
	_set_collision(false)
	perk_event("picked_up")
	m().feed("%s picked up %s." % [k.display_name, display_name])


func released_from_carry(pos: Vector3) -> void:
	carrier = null
	status = Status.ALIVE
	health = 1
	rotation = Vector3(0, rotation.y, 0)
	_set_collision(true)
	teleport(pos)
	add_speed_mod("escape_boost", 1.5, 1.5)


func hang(h) -> void:
	carrier = null
	hook_count += 1
	if hook_count >= 3:
		hook = null
		m().feed("%s was hooked for the third time." % display_name)
		die("was sacrificed")
		return
	status = Status.HOOKED
	hook = h
	h.occupant = self
	if hook_count == 1:
		hook_stage = 1
		hook_timer = Game.HOOK_STAGE1_TIME
	else:
		hook_stage = 2
	sacrifice = 0.0
	teleport(h.hang_point())
	perk_event("hooked")
	m().feed("%s was hooked! (%d/3)" % [display_name, hook_count])


func unhooked(by) -> void:
	if status != Status.HOOKED:
		return
	var h = hook
	h.occupant = null
	hook = null
	status = Status.ALIVE
	health = 1
	_set_collision(true)
	teleport(h.ground_point())
	add_speed_mod("rescue_boost", 1.5, 2.0)
	perk_event("unhooked", {"by": by})
	if by != self:
		m().feed("%s unhooked %s." % [by.display_name, display_name])


func recovered(by) -> void:
	status = Status.ALIVE
	health = 1
	recover_progress = 0.0
	m().feed("%s helped %s up." % [by.display_name, display_name])


func healed() -> void:
	if status == Status.ALIVE and health < max_health:
		health += 1
	heal_progress = 0.0


func die(reason: String) -> void:
	if is_out():
		return
	if hook:
		hook.occupant = null
		hook = null
	if carrier:
		carrier.carried = null
		carrier = null
	status = Status.DEAD
	_set_collision(false)
	_reset_action()
	m().play_sound(self, "die", 0.0)
	m().feed("%s %s." % [display_name, reason])
	m().on_survivor_out(self, false)


func escape() -> void:
	if status != Status.ALIVE:
		return
	status = Status.ESCAPED
	score.escaped = true
	_set_collision(false)
	_reset_action()
	perk_event("escaped")
	m().feed("%s escaped!" % display_name)
	m().on_survivor_out(self, true)


func _set_collision(on: bool) -> void:
	collision_layer = Game.L_SURVIVOR if on else 0
	collision_mask = Game.L_WORLD if on else 0


# ---------------------------------------------------------------- replication
func snap_state() -> Array:
	return [global_position, rotation.y, status, health, int(crouching) | (int(sprinting) << 1) | (int(using_item) << 2) | (int(stun_time > 0.0) << 3),
			action_kind, snappedf(action_progress, 0.01), snappedf(ext_mult, 0.01), teleport_seq,
			hook_stage, snappedf(hook_timer if hook_stage == 1 else sacrifice, 0.1), snappedf(wiggle, 0.01),
			snappedf(bleed_time, 0.1), snappedf(item_charges, 0.1), hook_count, snappedf(heal_progress, 0.01), snappedf(recover_progress, 0.01)]


func apply_state(a: Array, time: float) -> void:
	receive_snapshot_pose(a[0], a[1], a[8], time)
	var was := status
	status = a[2]
	health = a[3]
	var f: int = a[4]
	if not is_local:
		crouching = f & 1 != 0
		sprinting = f & 2 != 0
	using_item = f & 4 != 0
	stun_time = 0.1 if f & 8 != 0 else 0.0
	action_kind = a[5]
	action_progress = a[6]
	ext_mult = a[7]
	hook_stage = a[9]
	if hook_stage == 1:
		hook_timer = a[10]
	else:
		sacrifice = a[10]
	wiggle = a[11]
	bleed_time = a[12]
	item_charges = a[13]
	hook_count = a[14]
	heal_progress = a[15]
	recover_progress = a[16]
	if was != status:
		_set_collision(free_moving())
		if is_local and free_moving():
			global_position = a[0]


## Client: the local player's movement-related choices (sent to the host as intents).
func local_update(_delta: float) -> void:
	crouching = want_crouch and status == Status.ALIVE
	sprinting = want_sprint and not crouching and move_dir.length() > 0.1


# ---------------------------------------------------------------- visuals
func update_visuals(_delta: float) -> void:
	if rig == null:
		return
	visible = not is_out()
	if status == Status.CARRIED and not is_host() and m().killer:
		global_position = m().killer.carry_point()
		rotation.y = m().killer.rotation.y
	rig.speed = move_speed_seen
	var r := Vector3.ZERO
	var p := Vector3.ZERO
	match status:
		Status.DOWNED:
			rig.pose = "downed"
			r = Vector3(-PI * 0.5, 0, 0)
			p = Vector3(0, 0.25, 0.9)
		Status.CARRIED:
			rig.pose = "carried"
			r = Vector3(-PI * 0.5, PI * 0.5, 0)
			p = Vector3(0, 0.2, 0)
		Status.HOOKED:
			rig.pose = "hooked"
		_:
			if action_kind in ["repair", "gate"]:
				rig.pose = "work"
			elif action_kind != "" or using_item:
				rig.pose = "crouch" if action_kind in ["recover", "heal"] else "idle"
			elif stun_time > 0.0:
				rig.pose = "stunned"
			elif crouching:
				rig.pose = "crouch"
			elif move_speed_seen > 0.3:
				rig.pose = "move"
			else:
				rig.pose = "idle"
	rig.rotation = rig.rotation.lerp(r, 0.25)
	rig.position = rig.position.lerp(p, 0.25)
	if rig.skel == null:
		var c: Color = sdata.body_color
		if status == Status.DOWNED or is_injured():
			c = c.lerp(Color(0.6, 0.05, 0.05), 0.45)
		rig.set_tint(c)

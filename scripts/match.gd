class_name VoidMatch
extends Node3D
## One round. The host runs the rules; clients mirror the host's snapshots.
##   LOADING  everyone loads the map
##   PREP     (5s) the killer is frozen while survivors scatter
##   HUNT     the clock runs. Each repaired generator takes 20s off it.
##   ENDGAME  5 generators done (or 1:20 left): the exit gates get power.
##            Open one (20s at the switch) and walk out.
##   OVER     everyone is out, or the clock hit 0 and the Void took the rest.

enum Phase { LOADING, PREP, HUNT, ENDGAME, OVER }

signal finished(results: Dictionary)
signal exit_requested

var config := {}
var is_host := true
var running := false
var phase := Phase.LOADING
var time_left := Game.ROUND_TIME
var prep_left := Game.PREP_TIME
var clock := 0.0
var gens_done := 0
var gates_powered := false
var house_odds := 0.5

var map_data: MapData
var map_root: Node3D
var actors: Array = []          # slot -> Actor (0 = killer, 1..4 survivors)
var survivors: Array = []
var killer: Killer
var generators: Array = []
var hooks: Array = []
var gates: Array = []
var patrol_points: Array = []
var local_actor: Actor = null
var local_brain: PlayerBrain = null
var spectator: SpectatorCam = null
var hud: Hud
var results := {}

var _nav_map: RID
var _loaded_peers := {}
var _wait_t := 0.0
var _snap_t := 0.0
var _input_seen := {}           # peer -> [attack_n, ability_n, struggle_n, wiggle_n]
var _odds_t := 0.0
var _favored := "even"
var _sounds := {}


func configure(c: Dictionary) -> void:
	config = c
	is_host = Net.is_host()


func _ready() -> void:
	Game.current_match = self
	_build()


# ---------------------------------------------------------------- building
func _build() -> void:
	seed(int(config.get("seed", 0)))
	map_data = Catalog.map(config.map)
	map_root = map_data.scene.instantiate()
	add_child(map_root)
	MapTools.add_collision(map_root.get_node_or_null("Model") if map_root.has_node("Model") else map_root)
	var nav_region: NavigationRegion3D = map_root.find_children("*", "NavigationRegion3D", true, false).front() if not map_root.find_children("*", "NavigationRegion3D", true, false).is_empty() else null
	if nav_region == null or nav_region.navigation_mesh == null:
		nav_region = NavigationRegion3D.new()
		map_root.add_child(nav_region)
		nav_region.navigation_mesh = MapTools.bake(map_root)
	_nav_map = get_world_3d().navigation_map
	_spawn_objectives()
	_spawn_actors()
	hud = Hud.new()
	hud.match_ref = self
	add_child(hud)
	while NavigationServer3D.map_get_iteration_id(_nav_map) == 0:
		await get_tree().physics_frame
	for o in generators + hooks + gates:
		o.global_position = _ground(o.global_position)
	for p in _markers("spot_generator") + _markers("spot_hook") + _markers("spot_gate"):
		patrol_points.append(snap_to_nav(p.global_position, p.global_position))
	running = true
	if is_host:
		_wait_t = 20.0
		feed("The Watchers take their seats. %d survivors against %s." % [survivors.size(), killer.display_name])
	else:
		Net.send_loaded()


func _markers(group: String) -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group(group):
		if map_root.is_ancestor_of(n):
			out.append(n)
	return out


func _spawn_objectives() -> void:
	var gspots := _markers("spot_generator")
	# same random pick on every machine (shared seed)
	var order := range(gspots.size())
	order.shuffle()
	for i in mini(Game.GENS_ON_MAP, gspots.size()):
		var mk: Node3D = gspots[order[i]]
		var g := Generator.new()
		g.index = generators.size()
		add_child(g)
		g.global_transform = Transform3D(Basis(Vector3.UP, mk.global_rotation.y), mk.global_position)
		g.repaired.connect(_on_gen_repaired)
		generators.append(g)
	for mk in _markers("spot_hook"):
		var h := Hook.new()
		h.index = hooks.size()
		add_child(h)
		h.global_transform = Transform3D(Basis(Vector3.UP, mk.global_rotation.y), mk.global_position)
		hooks.append(h)
	for mk in _markers("spot_gate"):
		var gt := ExitGate.new()
		gt.index = gates.size()
		add_child(gt)
		gt.global_transform = Transform3D(Basis(Vector3.UP, mk.global_rotation.y), mk.global_position)
		gt.opened.connect(_on_gate_opened)
		gates.append(gt)


func _spawn_actors() -> void:
	var slots: Array = config.slots
	var my := Net.my_id()
	var sspawns := _markers("spot_survivor")
	var kspawns := _markers("spot_killer")
	for i in slots.size():
		var sl: Dictionary = slots[i]
		var perks := []
		for pid in sl.get("perks", []):
			var p = Catalog.get_res("perk", pid)
			if p:
				perks.append(p)
		var a: Actor
		var spawn: Node3D
		if i == 0:
			var k := Killer.new()
			k.setup(Catalog.character(sl.character), Catalog.get_res("skin", sl.get("skin", "")), perks)
			k.name = "Killer"
			killer = k
			a = k
			spawn = kspawns[0] if not kspawns.is_empty() else sspawns[0]
		else:
			var s := Survivor.new()
			s.setup(Catalog.character(sl.character), Catalog.get_res("skin", sl.get("skin", "")), perks, Catalog.get_res("item", sl.get("item", "")))
			s.name = "Survivor%d" % i
			survivors.append(s)
			a = s
			spawn = sspawns[(i - 1) % sspawns.size()]
		a.slot = i
		a.peer = int(sl.get("peer", 0))
		a.player_name = str(sl.get("name", ""))
		a.position = spawn.global_position + Vector3.UP * 0.1
		a.rotation.y = spawn.global_rotation.y
		add_child(a)
		actors.append(a)
		if a.peer != 0 and a.peer == my:
			a.is_local = true
			local_actor = a
			local_brain = PlayerBrain.new()
			local_brain.me = a
			a.brain = local_brain
			a.add_child(local_brain)
		elif is_host and a.peer == 0:
			_give_bot_brain(a)
	_label_duplicates()
	if local_actor == null:
		spectator = SpectatorCam.new()
		add_child(spectator)


func _give_bot_brain(a: Actor) -> void:
	var b: Node
	if a is Killer:
		b = KillerAI.new()
	else:
		b = SurvivorAI.new()
	b.me = a
	a.brain = b
	a.add_child(b)


func _label_duplicates() -> void:
	var seen := {}
	for s in survivors:
		var n: int = seen.get(s.data.id, 0) + 1
		seen[s.data.id] = n
		if n > 1:
			s.display_name = "%s %s" % [s.data.display_name, ["", "", "II", "III", "IV"][mini(n, 4)]]


# ---------------------------------------------------------------- host: round loop
func on_client_loaded(peer: int) -> void:
	_loaded_peers[peer] = true


func _all_loaded() -> bool:
	for a in actors:
		if a.peer != 0 and a.peer != Net.my_id() and not _loaded_peers.has(a.peer) and Net.players.has(a.peer):
			return false
	return true


func _physics_process(delta: float) -> void:
	if not running or phase == Phase.OVER:
		return
	if not is_host:
		return
	if phase == Phase.LOADING:
		_wait_t -= delta
		killer.frozen = true
		if _all_loaded() or _wait_t <= 0.0:
			phase = Phase.PREP
		_send_snapshot(delta)
		return
	clock += delta
	if phase == Phase.PREP:
		prep_left -= delta
		killer.frozen = true
		if prep_left <= 0.0:
			phase = Phase.HUNT
			killer.frozen = false
			feed("%s awakens. The hunt begins." % killer.display_name)
		_send_snapshot(delta)
		return
	time_left -= delta
	_update_odds(delta)
	if OS.has_feature("debug") and "--autotest" in OS.get_cmdline_user_args() and int(clock * 60) % (60 * 20) == 0:
		_debug_dump()
	if not gates_powered and (gens_done >= Game.GENS_REQUIRED or time_left <= Game.GATES_FORCED_AT):
		_power_gates()
	if time_left <= 0.0:
		time_left = 0.0
		_collapse()
	elif survivors.all(func(s): return s.is_out()):
		_finish()
	_send_snapshot(delta)


func _on_gen_repaired(g: Generator) -> void:
	if not is_host:
		return
	gens_done += 1
	if phase == Phase.HUNT:
		time_left = maxf(Game.GATES_FORCED_AT, time_left - Game.GEN_TIME_BONUS)
	var left := maxi(0, Game.GENS_REQUIRED - gens_done)
	feed("A generator roars to life. %s" % ("%d to go." % left if left > 0 else "The exit gates have power!"))
	for a in actors:
		a.perk_event("gen_done")
	play_sound_at(g.global_position, "gen", 0.0)


func _power_gates() -> void:
	gates_powered = true
	phase = Phase.ENDGAME
	for g in gates:
		g.powered = true
	feed("THE EXIT GATES ARE POWERED.")
	flash("THE EXIT GATES ARE POWERED", Color(1.0, 0.9, 0.4))


func _on_gate_opened(_g: ExitGate) -> void:
	if is_host:
		feed("An exit gate is open!")
		flash("AN EXIT GATE IS OPEN", Color(0.4, 1.0, 0.5))


func _collapse() -> void:
	for s in survivors:
		if not s.is_out():
			s.die("was consumed by the Void")
	_finish()


func on_survivor_out(_s, _escaped: bool) -> void:
	pass


## A player left mid-match: a bot takes over their character.
func on_peer_left(peer: int) -> void:
	for a in actors:
		if a.peer == peer:
			a.peer = 0
			a.is_local = false
			_give_bot_brain(a)


func _update_odds(delta: float) -> void:
	_odds_t -= delta
	if _odds_t > 0.0:
		return
	_odds_t = 1.0
	var score := 0.0
	for s in survivors:
		match s.status:
			Survivor.Status.DEAD:
				score += 1.4
			Survivor.Status.ESCAPED:
				score -= 1.4
			Survivor.Status.HOOKED:
				score += 0.5 + (0.35 if s.hook_count >= 2 else 0.0)
			Survivor.Status.CARRIED:
				score += 0.45
			Survivor.Status.DOWNED:
				score += 0.35
			Survivor.Status.ALIVE:
				if s.health < s.max_health:
					score += 0.12
	score -= gens_done * 0.22
	if gates_powered:
		score -= 0.4
	house_odds = 1.0 / (1.0 + exp(-score * 1.3))
	var fav := "killer" if house_odds > 0.6 else ("survivors" if house_odds < 0.4 else "even")
	if fav != _favored:
		_favored = fav
		match fav:
			"killer":
				feed("%s move their chips onto %s." % [Game.N_WATCHERS, killer.display_name])
			"survivors":
				feed("%s start backing the survivors." % Game.N_WATCHERS)
			_:
				feed("%s call it even money." % Game.N_WATCHERS)


func _finish() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	var dead := 0
	var escaped := 0
	var lines := []
	for s in survivors:
		if s.status == Survivor.Status.ESCAPED:
			escaped += 1
		else:
			dead += 1
		lines.append({"slot": s.slot, "name": s.display_name, "player": s.player_name,
				"outcome": "ESCAPED" if s.status == Survivor.Status.ESCAPED else "SACRIFICED"})
	var winner := "draw"
	var verdict := "A HOLLOW DRAW"
	if dead >= 3:
		winner = "killer"
		verdict = "THE VOID FEASTS"
	elif dead <= 1:
		winner = "survivors"
		verdict = "THE SURVIVORS ESCAPE"
	var common := {"verdict": verdict, "winner": winner, "dead": dead, "escaped": escaped, "gens": gens_done,
			"time": clock, "survivors": lines, "killer": killer.display_name, "killer_player": killer.player_name}
	# personal bloodpoints for every player
	var per_peer := {}
	for a in actors:
		if a.peer != 0:
			per_peer[a.peer] = _bp_lines(a, common)
	for id in Net.players:
		if not per_peer.has(id):
			per_peer[id] = [["Watched the table", 500]]
	for id in per_peer:
		var r := common.duplicate()
		r.bp_lines = per_peer[id]
		var bet: Array = config.get("bets", {}).get(id, [])
		r.bet_line = ""
		if not bet.is_empty() and bet[1] > 0:
			var won: bool = (bet[0] == "killer" and winner == "killer") or (bet[0] == "survivors" and winner == "survivors")
			var side := "the killer" if bet[0] == "killer" else "the survivors"
			if winner == "draw":
				r.bet_line = "Your bet on %s: DRAW — chips returned" % side
			elif won:
				r.bet_line = "Your bet on %s: PAID OUT" % side
				r.bp_lines.append(["Bet won", bet[1]])
			else:
				r.bet_line = "Your bet on %s: LOST" % side
				r.bp_lines.append(["Bet lost", -bet[1]])
		r.bp_lines = r.bp_lines.filter(func(l): return l[1] != 0)
		var total := 0
		for l in r.bp_lines:
			total += l[1]
		r.bp_total = total
		if id == Net.my_id():
			_show_results(r)
		else:
			Net.send_event("results", [r], id)
	_send_snapshot(1.0)
	print("[Voidbound] MATCH OVER: %s  escaped=%d sacrificed=%d generators=%d time=%.0fs killer=%s" % [verdict, escaped, dead, gens_done, clock, killer.stats])


func _debug_dump() -> void:
	for a in actors:
		var st: String = a.brain.state if a.brain and "state" in a.brain else "-"
		var extra := ""
		if a.brain is SurvivorAI and a.brain._gen_pick:
			extra = "gen d=%.1f path=%d" % [a.global_position.distance_to(a.brain._gen_pick.global_position), a.path.size()]
		print("   [dbg] %s %s pos=%s act=%s %s" % [a.display_name, st, a.global_position.snapped(Vector3.ONE * 0.1), a.action_kind, extra])
	print("   [dbg] gens ", generators.map(func(g): return int(g.progress)))


func _bp_lines(a: Actor, _common: Dictionary) -> Array:
	var out := []
	if a is Survivor:
		var sc: Dictionary = a.score
		out.append(["Survived the deal", Game.BP_BASE])
		out.append(["Repairs", int(sc.repair * Game.BP_PER_REPAIR)])
		out.append(["Rescues", sc.rescues * Game.BP_RESCUE])
		out.append(["Heals", sc.heals * Game.BP_HEAL])
		out.append(["Gates", sc.gates * Game.BP_GATE])
		if sc.escaped:
			out.append(["Escaped", Game.BP_ESCAPE])
	else:
		var st: Dictionary = killer.stats
		var dead := survivors.filter(func(s): return s.status == Survivor.Status.DEAD).size()
		out.append(["Dealt in", Game.BP_BASE])
		out.append(["Hits", st.hits * Game.BP_HIT])
		out.append(["Hooks", st.hooks * Game.BP_HOOK])
		out.append(["Sacrifices", dead * Game.BP_KILL])
	return out


func _show_results(r: Dictionary) -> void:
	results = r
	phase = Phase.OVER
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if hud:
		hud.show_results(r)
	finished.emit(r)


# ---------------------------------------------------------------- networking
func _send_snapshot(delta: float) -> void:
	_snap_t -= delta
	if _snap_t > 0.0 or not Net.online:
		return
	_snap_t = 0.05
	var acts := []
	for a in actors:
		acts.append(a.snap_state())
	Net.send_snapshot([clock, phase, snappedf(time_left, 0.1), gens_done, int(gates_powered), snappedf(house_odds, 0.01), acts,
			generators.map(func(g): return g.snap_state()), hooks.map(func(h): return h.snap_state()),
			gates.map(func(g): return g.snap_state())])


func on_snapshot(p: Array) -> void:
	if not running or is_host:
		return
	clock = p[0]
	if phase != Phase.OVER:
		phase = p[1]
	time_left = p[2]
	gens_done = p[3]
	gates_powered = p[4] != 0
	house_odds = p[5]
	var acts: Array = p[6]
	for i in mini(acts.size(), actors.size()):
		actors[i].apply_state(acts[i], clock)
	for i in mini(p[7].size(), generators.size()):
		generators[i].apply_state(p[7][i])
	for i in mini(p[8].size(), hooks.size()):
		hooks[i].apply_state(p[8][i])
	for i in mini(p[9].size(), gates.size()):
		gates[i].apply_state(p[9][i])


func on_client_input(peer: int, pkt: Array) -> void:
	for a in actors:
		if a.peer != peer:
			continue
		# ignore positions sent before the client saw our last forced move
		if pkt.size() < 10 or int(pkt[9]) >= a.teleport_seq:
			a.receive_client_state(pkt[0], pkt[1])
		var mv: Vector2 = pkt[2]
		a.move_dir = Vector3(mv.x, 0, mv.y)
		a.aim = pkt[3]
		var f: int = pkt[4]
		a.want_sprint = f & 1 != 0
		a.want_crouch = f & 2 != 0
		a.want_interact = f & 4 != 0
		a.want_item = f & 8 != 0
		var seen: Array = _input_seen.get(peer, [0, 0, 0, 0])
		if pkt[5] > seen[0]:
			a.want_attack = true
		if pkt[6] > seen[1]:
			a.want_ability = true
		if pkt[7] > seen[2]:
			a.want_struggle = true
		a.wiggle_presses += maxi(0, pkt[8] - seen[3])
		_input_seen[peer] = [pkt[5], pkt[6], pkt[7], pkt[8]]
		return


func on_event(kind: String, a: Array) -> void:
	match kind:
		"feed":
			feed(a[0])
		"flash":
			flash(a[0], a[1])
		"snd":
			if a[0] >= 0 and a[0] < actors.size():
				_play_local(actors[a[0]].global_position, a[1], a[2], actors[a[0]])
		"snd_at":
			_play_local(a[0], a[1], a[2], null)
		"burst":
			_burst_local(a[0], a[1])
		"results":
			_show_results(a[0])


# ---------------------------------------------------------------- feedback
func feed(text: String) -> void:
	print("[Voidbound %5.1fs] %s" % [clock, text])
	if hud:
		hud.add_feed(text)
	if is_host:
		Net.send_event("feed", [text])


func flash(text: String, color: Color) -> void:
	if hud:
		hud.flash(text, color)
	if is_host:
		Net.send_event("flash", [text, color])


func play_sound(a: Actor, kind: String, db: float) -> void:
	_play_local(a.global_position, kind, db, a)
	if is_host:
		Net.send_event("snd", [a.slot, kind, db])


func play_sound_at(pos: Vector3, kind: String, db: float) -> void:
	_play_local(pos, kind, db, null)
	if is_host:
		Net.send_event("snd_at", [pos, kind, db])


func _play_local(pos: Vector3, kind: String, db: float, a) -> void:
	var stream: AudioStream = null
	if a is Survivor:
		stream = a.sdata.hurt_sound if kind == "hurt" else (a.sdata.sacrifice_sound if kind == "die" else null)
	if stream == null:
		stream = Sfx.get_stream(kind)
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.max_distance = 45.0
	p.unit_size = 8.0
	add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


func fx_burst(pos: Vector3, color: Color) -> void:
	_burst_local(pos, color)
	if is_host:
		Net.send_event("burst", [pos, color])


func _burst_local(pos: Vector3, color: Color) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = 24
	p.lifetime = 0.6
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 80.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -9, 0)
	pm.scale_min = 0.6
	pm.color = color
	p.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	sm.material = mat
	p.draw_pass_1 = sm
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- queries
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_nav_map, from, to, true)


func snap_to_nav(p: Vector3, fallback: Vector3) -> Vector3:
	var q := NavigationServer3D.map_get_closest_point(_nav_map, p)
	if q == Vector3.ZERO and p.distance_to(Vector3.ZERO) > 1.0:
		return fallback
	if absf(q.y - p.y) > 2.5 or Game.hdist(q, p) > 3.0:
		return fallback
	return q


## The floor under `p` (raycast against the map), or `p` if nothing is there.
func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * 4.0, Game.L_WORLD)
	q.exclude = []
	for o in generators + hooks + gates:
		for b in o.find_children("*", "StaticBody3D", true, false):
			q.exclude.append(b.get_rid())
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return r.position if not r.is_empty() else p


func has_los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, Game.L_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The open gate whose doorway contains `p`, or null.
func gate_at(p: Vector3):
	for g in gates:
		if g.contains_exit(p):
			return g
	return null


func spawn_fallback(a: Actor) -> Vector3:
	var sp := _markers("spot_killer" if a is Killer else "spot_survivor")
	return sp[0].global_position + Vector3.UP * 0.2 if not sp.is_empty() else Vector3(0, 2, 0)


func request_exit() -> void:
	exit_requested.emit()


func _exit_tree() -> void:
	if Game.current_match == self:
		Game.current_match = null

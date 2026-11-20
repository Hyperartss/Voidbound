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
var objects: Array = []         # MapObject: pallets, windows, lockers, chests, totems, the hatch
var hatch: Hatch = null
var patrol_points: Array = []
var local_actor: Actor = null
var local_brain: PlayerBrain = null
var spectator: SpectatorCam = null
var hud: Hud
var results := {}

var _nav_map: RID
var _nav_region: NavigationRegion3D
var _nav_edit: NavigationMesh = null   # our own copy once bots have taught us where it's wrong
var _nav_grid := {}                    # 1 m cell -> polygon indices (indexed on the worker thread)
var _nav_cells: Array = []             # polygon -> its grid cells, so a repair renumbers without re-reading
var _nav_task: NavRepair = null        # a repair running off the main thread
var _blocked := {}                     # where a bot was stuck on a wall -> times it happened near there
var _loaded_peers := {}
var _wait_t := 0.0
var _snap_t := 0.0
var _input_seen := {}           # peer -> [attack_n, ability_n, struggle_n, wiggle_n]
var _odds_t := 0.0
var _favored := "even"
var _sounds := {}
var _sfx_players: Array = []           # pooled one-shot 3D audio voices
var _sfx_next := 0
var _burst_meshes := {}                # spark colour -> its one mesh/material
var _flash_scene: PackedScene = null
var _flash_mat: StandardMaterial3D = null
const SFX_VOICES := 12

# ---------------------------------------------------------------- flashbang
const FLASH_MODEL := "res://chapters/re2/models/RE2-Flash/source/Flashbang.fbx"
const FLASH_FLIGHT := 0.55      # seconds in the air
const FLASH_FUSE := 1.5         # seconds on the floor before it bangs
const FLASH_THROW := 5.5        # metres thrown, flat
const FLASH_REACH := 20.0       # metres where the bang stops blinding
const FLASH_STUN := 1.0         # longest the killer is rooted by a direct hit
const FLASH_SLOW := 0.62        # killer's speed multiplier once the stun ends
const FLASH_SLOW_TIME := 3.0    # ... for how long
const FLASH_BLIND := 3.0        # seconds a bot killer can't spot anyone


func configure(c: Dictionary) -> void:
	config = c
	is_host = Net.is_host()


func _ready() -> void:
	Game.current_match = self
	_build()


func _process(_delta: float) -> void:
	_poll_nav_repair()


# ---------------------------------------------------------------- building
func _build() -> void:
	seed(int(config.get("seed", 0)))
	map_data = Catalog.map(config.map)
	map_root = map_data.scene.instantiate()
	add_child(map_root)
	MapTools.add_collision(map_root.get_node_or_null("Model") if map_root.has_node("Model") else map_root)
	_enhance_lighting()
	var nav_region: NavigationRegion3D = map_root.find_children("*", "NavigationRegion3D", true, false).front() if not map_root.find_children("*", "NavigationRegion3D", true, false).is_empty() else null
	if nav_region == null or nav_region.navigation_mesh == null:
		nav_region = NavigationRegion3D.new()
		map_root.add_child(nav_region)
		nav_region.navigation_mesh = MapTools.bake(map_root)
	_nav_region = nav_region
	_nav_map = get_world_3d().navigation_map
	if nav_region.navigation_mesh:
		# the map's grid has to match the navmesh's (maps baked before and after
		# the finer 0.15 m grid both work)
		NavigationServer3D.map_set_cell_size(_nav_map, nav_region.navigation_mesh.cell_size)
		NavigationServer3D.map_set_cell_height(_nav_map, nav_region.navigation_mesh.cell_height)
	_spawn_objectives()
	_spawn_actors()
	hud = Hud.new()
	hud.match_ref = self
	add_child(hud)
	while NavigationServer3D.map_get_iteration_id(_nav_map) == 0:
		await get_tree().physics_frame
	for o in generators + hooks + gates + objects:
		o.global_position = _ground(o.global_position)
	for o in generators + hooks + gates:
		patrol_points.append(snap_to_nav(o.global_position, o.global_position))
	_flash_scene = load(FLASH_MODEL)     # warm it while the map is still loading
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
	# the same random picks on every machine (shared seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.get("seed", 0)) * 7919 + 17
	for xf in _generator_places(rng):
		var g := Generator.new()
		g.index = generators.size()
		add_child(g)
		g.global_transform = xf
		g.repaired.connect(_on_gen_repaired)
		generators.append(g)
	for mk in _markers("spot_hook"):
		var h := Hook.new()
		h.index = hooks.size()
		add_child(h)
		# the hook's arm (and whoever hangs from it) goes the way the spot's arrow points
		h.global_transform = Transform3D(Basis(Vector3.UP, mk.global_rotation.y + PI), mk.global_position)
		hooks.append(h)
	for mk in _markers("spot_gate"):
		var gt := ExitGate.new()
		gt.index = gates.size()
		add_child(gt)
		gt.global_transform = _flat_xf(mk)
		gt.opened.connect(_on_gate_opened)
		gates.append(gt)
	# DBD map pieces
	for mk in _markers("spot_pallet"):
		_add_object(Pallet.new(), mk)
	for mk in _markers("spot_window"):
		_add_object(VaultWindow.new(), mk)
	for mk in _markers("spot_locker"):
		_add_object(Locker.new(), mk)
	for mk in _pick(_markers("spot_chest"), Game.CHESTS_ON_MAP, rng):
		_add_object(Chest.new(), mk)
	for mk in _pick(_markers("spot_totem"), Game.TOTEMS_ON_MAP, rng):
		_add_object(Totem.new(), mk)
	for mk in _pick(_markers("spot_hatch"), 1, rng):
		hatch = _add_object(Hatch.new(), mk) as Hatch


func _flat_xf(mk: Node3D) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, mk.global_rotation.y), mk.global_position)


func _add_object(o: MapObject, mk: Node3D) -> MapObject:
	o.index = objects.size()
	add_child(o)
	o.global_transform = _flat_xf(mk)
	objects.append(o)
	return o


## `n` of `list`, picked at random.
func _pick(list: Array, n: int, rng: RandomNumberGenerator) -> Array:
	var l := list.duplicate()
	for i in range(l.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = l[i]
		l[i] = l[j]
		l[j] = t
	return l.slice(0, mini(n, l.size()))


## Where this match's generators go. The map says how (its "vb_gens" setting):
##   "spots"   7 picked at random from the generator spots placed in the level
##             editor (the default when the map has any)
##   "random"  anywhere on the walkable area, spread out (default with no spots)
##   "mixed"   the spots first, the rest at random
func _generator_places(rng: RandomNumberGenerator) -> Array:
	var spots := _markers("spot_generator")
	var mode := str(map_root.get_meta("vb_gens", "spots" if not spots.is_empty() else "random"))
	if mode == "spots" and spots.size() < Game.GENS_REQUIRED:
		mode = "mixed"
	var out := []
	if mode != "random":
		for mk in _pick(spots, Game.GENS_ON_MAP, rng):
			out.append(_flat_xf(mk))
		if mode == "spots" and out.size() >= Game.GENS_REQUIRED:
			return out
	var need := Game.GENS_ON_MAP - out.size()
	if need > 0:
		out.append_array(_random_gen_places(need, out, rng))
	return out


## Random spots on the walkable area: spread apart, away from spawns and other
## objects, with room around them. Deterministic (same picks on every machine).
func _random_gen_places(n: int, taken: Array, rng: RandomNumberGenerator) -> Array:
	var tris := _nav_triangles(true)
	if tris.is_empty():
		return []
	var total := 0.0
	for t in tris:
		total += t[3]
	var avoid := []
	for mk in _markers("spot_survivor") + _markers("spot_killer"):
		avoid.append([mk.global_position, 8.0])
	for mk in _markers("spot_hook") + _markers("spot_gate") + _markers("spot_pallet") + _markers("spot_window") \
			+ _markers("spot_locker") + _markers("spot_chest") + _markers("spot_totem") + _markers("spot_hatch"):
		avoid.append([mk.global_position, 3.5 if mk.is_in_group("spot_gate") else 2.5])
	var chosen: Array = []
	for xf in taken:
		chosen.append((xf as Transform3D).origin)
	var out := []
	var space := get_world_3d().direct_space_state
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 1.0, 2.0)       # the generator plus room to stand at it
	var spacing := Game.GEN_SPACING
	var tries := 0
	while out.size() < n and tries < 1500:
		tries += 1
		if tries % 300 == 0:
			spacing *= 0.7                     # small map: let them sit closer
		# a point on a random triangle, bigger triangles more often
		var r := rng.randf() * total
		var tri: Array = tris[tris.size() - 1]
		for t in tris:
			r -= t[3]
			if r <= 0.0:
				tri = t
				break
		var u := rng.randf()
		var v := rng.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var p: Vector3 = tri[0] + (tri[1] - tri[0]) * u + (tri[2] - tri[0]) * v
		var yaw := rng.randf() * TAU
		var ok := true
		for c in chosen:
			if (c as Vector3).distance_to(p) < spacing:
				ok = false
				break
		if ok:
			for a in avoid:
				if (a[0] as Vector3).distance_to(p) < float(a[1]):
					ok = false
					break
		if ok:
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * 0.75)
			q.collision_mask = Game.L_WORLD
			if not space.intersect_shape(q, 1).is_empty():
				ok = false
		if ok:
			chosen.append(p)
			out.append(Transform3D(Basis(Vector3.UP, yaw), p))
	return out


## The walkable area as triangles: [a, b, c, area] in world space. reachable_only:
## just the part connected to the survivors' spawn (no rooftops or sealed rooms).
func _nav_triangles(reachable_only := false) -> Array:
	var regs := map_root.find_children("*", "NavigationRegion3D", true, false)
	var out := []
	var anchor := Vector3.INF
	var sp := _markers("spot_survivor")
	if not sp.is_empty():
		anchor = (sp[0] as Node3D).global_position
	for reg in regs:
		var nm: NavigationMesh = reg.navigation_mesh
		if nm == null:
			continue
		var xf: Transform3D = reg.global_transform
		var verts := nm.get_vertices()
		var keep := {}
		if reachable_only and anchor != Vector3.INF:
			keep = _connected_polys(nm, xf, anchor)
		for i in nm.get_polygon_count():
			if not keep.is_empty() and not keep.has(i):
				continue
			var poly := nm.get_polygon(i)
			for j in range(1, poly.size() - 1):
				var a: Vector3 = xf * verts[poly[0]]
				var b: Vector3 = xf * verts[poly[j]]
				var c: Vector3 = xf * verts[poly[j + 1]]
				var area := (b - a).cross(c - a).length() * 0.5
				if area > 0.01:
					out.append([a, b, c, area])
	return out


## The polygons you can walk to from the one nearest `anchor` (they connect
## through shared corners). {index: true}
func _connected_polys(nm: NavigationMesh, xf: Transform3D, anchor: Vector3) -> Dictionary:
	var verts := nm.get_vertices()
	var by_vert := {}
	var start := -1
	var best := INF
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var c := Vector3.ZERO
		for vi in poly:
			if not by_vert.has(vi):
				by_vert[vi] = []
			(by_vert[vi] as Array).append(i)
			c += verts[vi]
		c = xf * (c / maxf(1.0, poly.size()))
		var d := c.distance_squared_to(anchor)
		if d < best:
			best = d
			start = i
	var seen := {}
	if start < 0:
		return seen
	var todo := [start]
	seen[start] = true
	while not todo.is_empty():
		var i: int = todo.pop_back()
		for vi in nm.get_polygon(i):
			for j in by_vert[vi]:
				if not seen.has(j):
					seen[j] = true
					todo.append(j)
	# a tiny island means the spawn sits off the mesh: don't filter at all
	return seen if seen.size() > nm.get_polygon_count() / 10 else {}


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
	_check_hatch()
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


## The hatch opens once only one survivor is left in the match.
func _check_hatch() -> void:
	if hatch == null or hatch.state != Hatch.HIDDEN:
		return
	var left := survivors.filter(func(s): return not s.is_out())
	if left.size() == 1 and survivors.size() > 1:
		hatch.reveal()
		feed("Somewhere, the hatch creaks open...")
		flash("THE HATCH IS OPEN", Color(0.6, 0.8, 1.0))


func on_hatch_closed() -> void:
	feed("%s slammed the hatch shut." % killer.display_name)
	if not gates_powered:
		_power_gates()


## Host: a chest hands out a random chip (same on every machine via an event).
func give_random_item(s) -> void:
	var pool: Array = Catalog.items.filter(func(it): return it != null)
	if pool.is_empty():
		return
	var it: ItemData = pool.pick_random()
	s.equip_item(it)
	feed("%s found a %s." % [s.display_name, it.display_name])
	Net.send_event("item", [s.slot, it.id])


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
	var verdict := "PUSH — NOBODY TAKES THE POT"
	if dead >= 3:
		winner = "killer"
		verdict = "THE HOUSE WINS"
	elif dead <= 1:
		winner = "survivors"
		verdict = "THE SURVIVORS CASH OUT"
	var common := {"verdict": verdict, "winner": winner, "dead": dead, "escaped": escaped, "gens": gens_done,
			"time": clock, "survivors": lines, "killer": killer.display_name, "killer_player": killer.player_name}
	# personal bloodpoints for every player
	var per_peer := {}
	for a in actors:
		if a.peer != 0:
			per_peer[a.peer] = _bp_lines(a, common)
	for id in Net.players:
		if not per_peer.has(id):
			per_peer[id] = [["Watched from the rail", 500]]
	for id in per_peer:
		var r := common.duplicate()
		r.bp_lines = per_peer[id]
		var bet: Array = config.get("bets", {}).get(id, [])
		r.bet_line = ""
		if not bet.is_empty() and bet[1] > 0:
			var won: bool = (bet[0] == "killer" and winner == "killer") or (bet[0] == "survivors" and winner == "survivors")
			var side := "the killer" if bet[0] == "killer" else "the survivors"
			if winner == "draw":
				r.bet_line = "Your bet on %s: PUSH — money back" % side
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
		out.append(["Chests", sc.get("chests", 0) * Game.BP_CHEST])
		out.append(["Totems", sc.get("totems", 0) * Game.BP_TOTEM])
		out.append(["Pallet stuns", sc.get("pallet_stuns", 0) * Game.BP_PALLET_STUN])
		if sc.escaped:
			out.append(["Escaped", Game.BP_ESCAPE])
	else:
		var st: Dictionary = killer.stats
		var dead := survivors.filter(func(s): return s.status == Survivor.Status.DEAD).size()
		out.append(["Dealt in", Game.BP_BASE])
		out.append(["Hits", st.hits * Game.BP_HIT])
		out.append(["Hooks", st.hooks * Game.BP_HOOK])
		out.append(["Pallets broken", st.get("breaks", 0) * Game.BP_BREAK])
		out.append(["Debts collected", dead * Game.BP_KILL])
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
			gates.map(func(g): return g.snap_state()), objects.map(func(o): return o.snap_state())])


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
	if p.size() > 10:
		for i in mini(p[10].size(), objects.size()):
			objects[i].apply_state(p[10][i])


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
		"item":
			if a[0] >= 0 and a[0] < actors.size() and actors[a[0]] is Survivor:
				actors[a[0]].equip_item(Catalog.get_res("item", a[1]))
		"flash_throw":
			_flash_throw_local(a[0], a[1])
		"flash_at":
			_flash_at_local(a[0])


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
	var p := _sfx_player()
	p.stream = stream
	p.volume_db = db
	p.global_position = pos
	p.play()


## A reused one-shot 3D voice. Making a player per sound built a new audio
## server voice (and hitched) every time something was hurt or a pallet fell.
func _sfx_player() -> AudioStreamPlayer3D:
	if _sfx_players.is_empty():
		for i in SFX_VOICES:
			var np := AudioStreamPlayer3D.new()
			np.max_distance = 45.0
			np.unit_size = 8.0
			np.bus = &"Master"
			add_child(np)
			_sfx_players.append(np)
	var p: AudioStreamPlayer3D = _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	p.stop()
	return p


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
	p.draw_pass_1 = _burst_mesh(color)
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


## Host: a survivor throws one on the floor ahead of them. Every machine draws
## the same arc from the event; the host bangs it after the fuse, and every
## machine then decides for its own camera how hard the light hits.
func throw_flashbang(s: Survivor) -> void:
	if not running:
		return
	var dir: Vector3 = s.aim
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = s.look_dir
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = -s.global_transform.basis.z
	dir = dir.normalized()
	var start := s.global_position + Vector3.UP * 1.35 + dir * 0.45
	var land := _ground(start + dir * FLASH_THROW)
	if not has_los(start, land + Vector3.UP * 0.3):
		land = _ground(start + dir * 1.6)     # a wall right in front: drop it there
	land += Vector3.UP * 0.1          # sit the model's base on the floor, not half-buried
	_flash_throw_local(start, land)
	if is_host:
		Net.send_event("flash_throw", [start, land])
		get_tree().create_timer(FLASH_FLIGHT + FLASH_FUSE).timeout.connect(_detonate_flash.bind(land))


func _flash_throw_local(start: Vector3, land: Vector3) -> void:
	var dev := _flash_device()
	add_child(dev)
	dev.global_position = start
	dev.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
	var tw := create_tween()
	tw.tween_method(_flash_arc.bind(dev, start, land), 0.0, 1.0, FLASH_FLIGHT)
	tw.parallel().tween_property(dev, "rotation", dev.rotation + Vector3(7.0, 3.0, 0.0), FLASH_FLIGHT)
	get_tree().create_timer(FLASH_FLIGHT + FLASH_FUSE + 0.1).timeout.connect(func():
		if is_instance_valid(dev):
			dev.queue_free())


func _flash_arc(t: float, dev: Node3D, start: Vector3, land: Vector3) -> void:
	if is_instance_valid(dev):
		dev.global_position = start.lerp(land, t) + Vector3.UP * sin(t * PI) * 0.3


## The model is a metre-per-unit source; shrink it to something a hand holds.
func _flash_device() -> Node3D:
	if _flash_scene == null:
		_flash_scene = load(FLASH_MODEL)
	var holder := Node3D.new()
	if _flash_scene == null:
		return holder
	var model: Node3D = _flash_scene.instantiate()
	holder.add_child(model)
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b: AABB = m.transform * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if box.size.length_squared() > 0.0:
		var k := 0.2 / maxf(maxf(box.size.x, box.size.y), maxf(box.size.z, 0.001))
		model.scale = Vector3.ONE * k
		model.position = -box.get_center() * k
	return holder


func _detonate_flash(pos: Vector3) -> void:
	if not running:
		return
	_flash_at_local(pos)
	if is_host:
		play_sound_at(pos, "bang", 6.0)
		Net.send_event("flash_at", [pos])
		_flash_killer(pos)


## The bang itself: a hard white light in the world, and a white-out for the
## local camera when the flash is close or in front of it (a wall stops both).
func _flash_at_local(pos: Vector3) -> void:
	_flash_light(pos)
	if local_actor is Survivor and local_actor.is_out():
		return                                            # watchers stay unblinded
	var cam := _view_camera()
	if cam == null:
		return
	var eye := cam.global_position
	var d := eye.distance_to(pos)
	if d > FLASH_REACH or not has_los(eye, pos):
		return
	var to := (pos - eye) / maxf(d, 0.001)
	var facing := clampf(((-cam.global_basis.z).dot(to) + 0.1) / 0.6, 0.0, 1.0)
	var near := clampf(1.0 - (d - 1.5) / (FLASH_REACH - 1.5), 0.0, 1.0)
	var power := near * lerpf(0.5, 1.0, facing)
	if power > 0.02 and hud:
		hud.blind(power)


## Host: a killer caught by the bang is rooted for a moment, then slowed, and
## (bots) can't spot anyone while their eyes recover. Close beats facing them.
## The white-out over the killer's own screen comes from _flash_at_local().
func _flash_killer(pos: Vector3) -> void:
	if killer == null or killer.frozen:
		return
	var eye := killer.eye_point()
	var d := eye.distance_to(pos)
	if d > FLASH_REACH or not has_los(eye, pos):
		return
	var near := clampf(1.0 - (d - 1.5) / (FLASH_REACH - 1.5), 0.0, 1.0)
	var facing := 1.0
	var to := Game.flat(pos - eye)
	var look := Game.flat(killer.forward())
	if to.length_squared() > 0.01 and look.length_squared() > 0.01:
		facing = clampf((look.normalized().dot(to.normalized()) + 0.1) / 0.6, 0.0, 1.0)
	var power := near * lerpf(0.5, 1.0, facing)
	if power <= 0.02:
		return
	killer.flash(lerpf(0.45, FLASH_STUN, power), lerpf(0.85, FLASH_SLOW, power),
			FLASH_SLOW_TIME * lerpf(0.7, 1.0, power), FLASH_BLIND * lerpf(0.5, 1.0, power))
	feed("%s is blinded by the flashbang!" % killer.display_name)


func _flash_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.98, 0.94)
	light.light_energy = 30.0
	light.omni_range = 18.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	add_child(light)
	light.global_position = pos + Vector3.UP * 0.35
	var blob := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	blob.mesh = sm
	blob.material_override = _flash_material()
	add_child(blob)
	blob.global_position = light.global_position
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.55).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(blob, "scale", Vector3.ONE * 4.0, 0.55).set_ease(Tween.EASE_OUT)
	tw.tween_callback(light.queue_free)
	tw.tween_callback(blob.queue_free)


func _flash_material() -> StandardMaterial3D:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.albedo_color = Color(1, 1, 1)
	return _flash_mat


func _view_camera() -> Camera3D:
	if local_brain and local_brain.cam:
		return local_brain.cam
	if spectator and spectator.cam:
		return spectator.cam
	return get_viewport().get_camera_3d()


## Sparks share one mesh per colour: a fresh StandardMaterial3D each burst made
## the renderer compile the same shader again and dropped a frame.
func _burst_mesh(color: Color) -> Mesh:
	var m: Mesh = _burst_meshes.get(color)
	if m != null:
		return m
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	_burst_meshes[color] = sm
	return sm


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


## Screen-space lighting the maps don't set up themselves: contact shadow,
## reflections, bloom, filmic contrast and actual sun shadows. Applied to the
## map's own WorldEnvironment when it has one, so a map can still opt out by
## giving itself an environment with these already on.
func _enhance_lighting() -> void:
	var we: WorldEnvironment = null
	for n in map_root.find_children("*", "WorldEnvironment", true, false):
		we = n
		break
	if we == null:
		we = WorldEnvironment.new()
		we.name = "Lighting"
		map_root.add_child(we)
	var e: Environment = we.environment
	if e == null:
		e = Environment.new()
		we.environment = e
	e.ssao_enabled = true
	e.ssao_radius = 1.4
	e.ssao_intensity = 1.5
	e.ssao_power = 1.5
	e.ssao_detail = 0.5
	e.ssr_enabled = true
	e.ssr_max_steps = 40
	e.ssr_fade_in = 0.2
	e.ssr_fade_out = 2.0
	e.ssr_depth_tolerance = 0.5
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_bloom = 0.06
	e.glow_hdr_threshold = 0.9
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	if e.tonemap_mode == Environment.TONE_MAPPER_LINEAR:
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.tonemap_exposure = 1.12
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.04
	e.adjustment_saturation = 1.05
	for n in map_root.find_children("*", "DirectionalLight3D", true, false):
		var sun: DirectionalLight3D = n
		sun.shadow_enabled = true
		sun.shadow_blur = 1.2
		sun.light_angular_distance = 0.4
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 70.0
		sun.directional_shadow_blend_splits = true


## Host: a bot was stuck against the map's wall (`normal`), standing at `feet`
## with its front at `ahead`. Twice at the same place: the navmesh has
## walkable floor where a body can't go (a wall, a beam too low to pass under),
## so take that bit out of it and the bots' paths go around. A navmesh never
## reaches into a wall, so polygons there are wrong. Only this match's copy of
## the navmesh changes; the map file is left alone.
##
## The map navmeshes are huge (tens of thousands of tiny polygons: indexing one
## costs ~90 ms), so the whole job runs on a worker thread and the region is
## handed the new mesh once it is done. Nothing of it touches a frame.
func report_blocked(feet: Vector3, normal: Vector3, ahead: Vector3) -> void:
	if not is_host or _nav_region == null or _nav_region.navigation_mesh == null:
		return
	# the same place = within a metre of an earlier report (backing off between
	# tries moves the body around a bit)
	var hits := 1
	for b in _blocked:
		if absf(b.y - feet.y) < 1.0 and Game.hdist(b, feet) < 1.0:
			_blocked[b] += 1
			hits = maxi(hits, _blocked[b])
	if hits == 1:
		_blocked[feet] = 1
	if hits % 2 != 0 or hits > 10:
		return
	if _nav_task != null:
		return                    # one repair at a time
	# just inside the wall, and where the body was trying to put its front
	# (a little around each: a body pressed on a wall sits right on the edge of a piece)
	var samples := []
	for c in [ahead, ahead - Game.flat(normal).normalized() * 0.2]:
		for o in [Vector3.ZERO, Vector3(0.12, 0, 0), Vector3(-0.12, 0, 0), Vector3(0, 0, 0.12), Vector3(0, 0, -0.12)]:
			samples.append(c + o)
	var task := NavRepair.new()
	task.src = _nav_edit if _nav_edit != null else _nav_region.navigation_mesh
	task.grid = _nav_grid
	task.poly_cells = _nav_cells
	task.samples = samples
	task.feet_y = feet.y
	_nav_task = task
	task.run_find()


## Polled from _process: the worker phase that just finished, applied on the
## main thread (the physics test and handing the region its mesh must be here).
func _poll_nav_repair() -> void:
	if _nav_task == null or _nav_task.running():
		return
	_nav_task.join()
	if _nav_task.stage == NavRepair.FIND:
		# a body can't stand in the middle of these (a doorway's squares pass
		# this: the wall a bot rubbed on is at their edge). A handful of queries.
		var keep := []
		for i in _nav_task.cands:
			if not _body_fits(_nav_task.cands[i]):
				keep.append(i)
		if keep.is_empty():
			_nav_task = null
			return
		_nav_task.cut = keep
		_nav_task.run_apply()
		return
	_nav_edit = _nav_task.mesh
	_nav_grid = _nav_task.grid
	_nav_cells = _nav_task.poly_cells
	var taken: int = _nav_task.cut.size()
	_nav_task = null
	_nav_region.navigation_mesh = _nav_edit
	_nav_region.navigation_mesh.emit_changed()
	if OS.is_debug_build():
		print("[Voidbound] took %d navmesh piece(s) out where a bot was stuck (commit this to the map's walkable area)" % taken)


func _body_fits(feet: Vector3) -> bool:
	var sh := CylinderShape3D.new()
	sh.radius = 0.26
	sh.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = Game.L_WORLD
	q.transform = Transform3D(Basis(), feet + Vector3.UP * (0.5 + 0.65))
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		if map_root.is_ancestor_of(hit.collider):
			return false
	return true


## One navmesh repair, off the main thread: index the mesh, find the polygons
## under the stuck spots, then rebuild it without them. Two phases so the
## physics test (`_body_fits`) can run between them on the main thread.
class NavRepair extends RefCounted:
	const FIND := 0
	const APPLY := 1

	var stage := FIND
	var src: NavigationMesh
	var mesh: NavigationMesh
	var grid := {}
	var poly_cells: Array = []
	var samples: Array = []
	var feet_y := 0.0
	var cands := {}
	var cut: Array = []
	var _thread: Thread

	func running() -> bool:
		return _thread != null and _thread.is_alive()

	func join() -> void:
		if _thread != null:
			_thread.wait_to_finish()
			_thread = null

	func run_find() -> void:
		stage = FIND
		_thread = Thread.new()
		_thread.start(_work_find)

	func run_apply() -> void:
		stage = APPLY
		_thread = Thread.new()
		_thread.start(_work_apply)

	func _work_find() -> void:
		mesh = src.duplicate()
		if grid.is_empty() or poly_cells.size() != mesh.get_polygon_count():
			_index()
		var verts := mesh.get_vertices()
		for at in samples:
			var cell := Vector2i(floori(at.x), floori(at.z))
			for i in grid.get(cell, []):
				if cands.has(i):
					continue
				var poly := mesh.get_polygon(i)
				var pts := PackedVector2Array()
				var ys := 0.0
				for vi in poly:
					pts.append(Vector2(verts[vi].x, verts[vi].z))
					ys += verts[vi].y
				ys /= maxf(1.0, poly.size())
				if absf(ys - feet_y) > 1.0 or not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), pts):
					continue
				var area := 0.0
				var mid := Vector2.ZERO
				for j in pts.size():
					area += pts[j].cross(pts[(j + 1) % pts.size()])
					mid += pts[j]
				if absf(area) * 0.5 > 6.0:
					continue          # a big piece: taking it out could cut off a whole room
				mid /= pts.size()
				cands[i] = Vector3(mid.x, feet_y, mid.y)

	## 1 m cell -> the polygons that touch it, plus each polygon's own cells so
	## the grid can be renumbered after an edit without reading the mesh again.
	func _index() -> void:
		var g := {}
		var cells := []
		var verts := mesh.get_vertices()
		for i in mesh.get_polygon_count():
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for vi in mesh.get_polygon(i):
				var v := verts[vi]
				lo.x = minf(lo.x, v.x)
				lo.y = minf(lo.y, v.z)
				hi.x = maxf(hi.x, v.x)
				hi.y = maxf(hi.y, v.z)
			var own := []
			for x in range(floori(lo.x), floori(hi.x) + 1):
				for z in range(floori(lo.y), floori(hi.y) + 1):
					var c := Vector2i(x, z)
					var arr = g.get(c)
					if arr == null:
						arr = []
						g[c] = arr
					arr.append(i)
					own.append(c)
			cells.append(own)
		grid = g
		poly_cells = cells

	func _work_apply() -> void:
		var cut_set := {}
		for i in cut:
			cut_set[i] = true
		var polys := []
		var cells := []
		for i in mesh.get_polygon_count():
			if cut_set.has(i):
				continue
			polys.append(mesh.get_polygon(i))
			cells.append(poly_cells[i])
		mesh.clear_polygons()
		for pl in polys:
			mesh.add_polygon(pl)
		var g := {}
		for ni in cells.size():
			for c in cells[ni]:
				var arr = g.get(c)
				if arr == null:
					arr = []
					g[c] = arr
				arr.append(ni)
		grid = g
		poly_cells = cells


## The floor under `p` (raycast against the map), or `p` if nothing is there.
func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * 4.0, Game.L_WORLD)
	q.exclude = []
	for o in generators + hooks + gates + objects:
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
	if _nav_task != null:
		_nav_task.join()          # never leave a worker running behind a freed match
		_nav_task = null
	if Game.current_match == self:
		Game.current_match = null

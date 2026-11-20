extends Node
## Entry point: the casino lobby <-> matches.
## Command-line test hooks (after `--`):
##   --autotest               one all-bot match headless, prints the result, quits
##   --smoke=survivor|killer  play solo in that seat for 20s, quit
##   --killer=<id>            force which killer the bots use
##   --map=<id>               force the map
##   --nettest-host           host online, start when a client is ready, quit after 40s
##   --nettest-client=<ip>    join, ready up, let a bot drive your survivor, quit after 35s
##   --shots=DIR              screenshot tour of the lobby and a match
##   --test-map=<id>          practice match on that map (the Workshop's TEST buttons use this)
##   --as=<character id>      ...playing this character (picks the side for you)
##   --seat=0|1               ...as the killer (0) or a survivor (1)

var lobby: CasinoLobby
var current: VoidMatch = null
var _autotest := false
var _smoke := ""
var _smoke_t := 0.0
var _map := ""
var _nettest := ""
var _nettest_ip := ""
var _shots := ""
var _shot_step := 0
var _shot_t := 0.0
var _t := 0.0
var _message := ""
var _test := false
var _test_map := ""
var _test_as := ""
var _test_seat := 1


func _ready() -> void:
	Sfx.prewarm()
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			_autotest = true
		elif a.begins_with("--smoke="):
			_smoke = a.get_slice("=", 1)
		elif a.begins_with("--killer="):
			Game.force_killer = a.get_slice("=", 1)
		elif a.begins_with("--map="):
			_map = a.get_slice("=", 1)
		elif a == "--nettest-host":
			_nettest = "host"
		elif a.begins_with("--nettest-client="):
			_nettest = "client"
			_nettest_ip = a.get_slice("=", 1)
		elif a.begins_with("--shots="):
			_shots = a.get_slice("=", 1)
		elif a == "--shots-match":
			_shot_step = 6
			_shot_t = 7.05
		elif a.begins_with("--test-map="):
			_test = true
			_test_map = a.get_slice("=", 1)
		elif a.begins_with("--as="):
			_test = true
			_test_as = a.get_slice("=", 1)
		elif a.begins_with("--seat="):
			_test = true
			_test_seat = int(a.get_slice("=", 1))
	Net.match_requested.connect(_start_match)
	Net.left_session.connect(_on_left_session)
	if _autotest or _smoke != "" or _shots != "" or _nettest != "":
		Profile.set_process(false)
	if _autotest:
		Net.host(false)
		Net.request_seat(-1)
		Net.start_match(_map)
	elif _smoke != "":
		Net.host(false)
		Net.request_seat(0 if _smoke == "killer" else 1)
		Net.start_match(_map)
	elif _nettest == "host":
		Game.player_name = "Host"
		Net.host(true)
		Net.request_seat(0)
	elif _nettest == "client":
		Game.player_name = "Client"
		Net.join(_nettest_ip)
	elif _test:
		_start_test()
	elif _shots == "":
		_open_lobby()


## Editor TEST buttons: straight into a practice match (bots in the other seats).
func _start_test() -> void:
	if _test_as != "":
		var ch := Catalog.character(_test_as)
		if ch:
			# only for this run, the saved profile isn't touched
			var lo := Profile.loadout(ch.role)
			lo.character = ch.id
			var sk := Catalog.default_skin(ch.id)
			lo.skin = sk.id if sk else ""
			_test_seat = 0 if ch.is_killer() else 1
		else:
			push_warning("[Voidbound] --as: no character '%s'" % _test_as)
	Net.host(false)
	Net.request_seat(_test_seat)
	Net.start_match(_test_map)
	if current == null:
		_open_lobby()


func _open_lobby() -> void:
	if lobby:
		return
	lobby = CasinoLobby.new()
	lobby.name = "Casino"
	add_child(lobby)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _message != "":
		Net.status = _message
		Net.status_changed.emit(_message)
		_message = ""


func _start_match(config: Dictionary) -> void:
	if lobby:
		lobby.queue_free()
		lobby = null
	if current:
		current.queue_free()
	current = VoidMatch.new()
	current.name = "Match"
	current.configure(config)
	current.exit_requested.connect(_on_exit_requested)
	current.finished.connect(_on_finished)
	add_child(current)


func _on_finished(r: Dictionary) -> void:
	if not (_autotest or _smoke != "" or _shots != "" or _nettest != "" or _test):
		Profile.stats.matches += 1
		var me: Actor = current.local_actor
		if me is Survivor and me.status == Survivor.Status.ESCAPED:
			Profile.stats.escapes += 1
		if me is Killer:
			Profile.stats.kills += r.dead
		Profile.add_currency(r.bp_total)
	if _autotest:
		await get_tree().create_timer(0.5).timeout
		get_tree().quit(0)


func _on_exit_requested() -> void:
	var over := current != null and current.phase == VoidMatch.Phase.OVER
	_close_match()
	if over:
		Net.end_match()
	else:
		Net.leave()       # leaving mid-match leaves the table too
	_open_lobby.call_deferred()


func _close_match() -> void:
	get_tree().paused = false
	if current:
		current.queue_free()
		current = null
	Game.current_match = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_left_session(reason: String) -> void:
	if _nettest != "":
		print("[Voidbound] session ended: ", reason)
		return
	_message = reason
	if current:
		_close_match()
		_open_lobby.call_deferred()
	elif lobby:
		Net.status_changed.emit(reason)


func _process(delta: float) -> void:
	_t += delta
	if _smoke != "":
		_smoke_t += delta
		if _smoke_t > 20.0:
			print("[Voidbound] smoke test '%s' OK  phase=%s  t=%.0f" % [_smoke, current.phase if current else -1, current.time_left if current else 0])
			get_tree().quit(0)
	if _autotest and current and current.clock > 1000.0:
		print("[Voidbound] AUTOTEST TIMEOUT")
		get_tree().quit(2)
	if _nettest != "":
		_nettest_tick()
	if _shots != "":
		_run_shots(delta)


func _nettest_tick() -> void:
	if _nettest == "host":
		if not Net.in_match and Net.players.size() >= 2 and Net.everyone_ready():
			print("[nettest host] starting with players: ", Net.players.keys())
			Net.start_match(_map)
		if _t > 40.0:
			_report("host")
			get_tree().quit(0)
	else:
		if int(_t) != int(_t - get_process_delta_time()):
			print("[nettest client] t=%d status=%s players=%d" % [int(_t), multiplayer.multiplayer_peer.get_connection_status() if multiplayer.multiplayer_peer else -1, Net.players.size()])
		if Net.in_session() and not Net.in_match and not Net.me().get("ready", false) and Net.me().has("seat"):
			Net.set_ready(true)
		if current and current.local_actor and current.local_actor.brain is PlayerBrain:
			# let a bot brain drive our survivor so we exercise the input path
			var ai := SurvivorAI.new()
			ai.me = current.local_actor
			current.local_actor.add_child(ai)
			current.local_actor.brain = AutoPilot.new(ai, current.local_actor)
		if _t > 35.0:
			_report("client")
			get_tree().quit(0)


func _report(who: String) -> void:
	if current == null:
		print("[nettest %s] no match running" % who)
		return
	var lines := []
	for a in current.actors:
		var st: String = (Survivor.Status.keys()[a.status] if a is Survivor else "killer")
		lines.append("%s(peer %d)@(%.1f,%.1f,%.1f) %s %s" % [a.display_name, a.peer, a.global_position.x, a.global_position.y, a.global_position.z, st, a.action_kind])
	print("[nettest %s] phase=%d clock=%.1f gens=%d %s" % [who, current.phase, current.clock, current.gens_done,
			current.generators.map(func(g): return int(g.progress))])
	for l in lines:
		print("   ", l)


## Test helper: a bot brain whose intents go to the host like a player's would.
class AutoPilot extends Node:
	var ai
	var me: Actor
	var _n := 0

	func _init(a, m: Actor) -> void:
		ai = a
		me = m

	func think(delta: float) -> void:
		ai.think(delta)
		var flags := int(me.want_sprint) | (int(me.want_crouch) << 1) | (int(me.want_interact) << 2) | (int(me.want_item) << 3)
		_n += 1
		Net.send_input([me.global_position, me.rotation.y, Vector2(me.move_dir.x, me.move_dir.z), me.aim, flags, 0, 0, _n / 60, 0, me._seen_teleport])


# ---------------------------------------------------------------- screenshots
func _run_shots(delta: float) -> void:
	_shot_t += delta
	var steps := [
		[0.5, func(): _open_lobby()],
		[3.0, func(): _save_shot("lobby_play")],
		[3.1, func(): lobby.go(CasinoLobby.Station.LOADOUT)],
		[5.0, func(): _save_shot("lobby_loadout")],
		[5.1, func(): lobby.go(CasinoLobby.Station.BAR)],
		[7.0, func(): _save_shot("lobby_bar")],
		[7.1, func(): Net.host(false); if lobby: lobby.go(CasinoLobby.Station.PLAY)],
		[9.0, func(): _save_shot("lobby_table")],
		[9.1, func(): Net.request_seat(1); Net.start_match(_map)],
		[20.0, func(): _save_shot("match_survivor")],
		[20.1, func(): _close_match(); Net.end_match(); Net.request_seat(0); Net.start_match(_map)],
		[31.0, func(): _save_shot("match_killer")],
		[31.1, func(): get_tree().quit(0)],
	]
	while _shot_step < steps.size() and _shot_t >= steps[_shot_step][0]:
		steps[_shot_step][1].call()
		_shot_step += 1


func _save_shot(tag: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_shots, tag]
	img.save_png(path)
	print("[Voidbound] saved ", path)

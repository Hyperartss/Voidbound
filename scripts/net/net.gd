extends Node
## Autoload "Net": online host / join (ENet), the table roster, and the
## message pipes the match uses. The host is the server and runs every rule;
## clients send their input and draw the snapshots the host sends back.
## Playing solo uses the same code with no network peer.
##
## Seats: 0 = killer, 1..4 = survivors, -1 = watching. Empty seats are bots.

signal roster_changed
signal status_changed(text: String)
signal match_requested(config: Dictionary)
signal left_session(reason: String)
## The host turned the table's map roulette: every lobby spins to this map.
signal roulette_spun(map_id: String)

const PORT := 7777
const SEATS := 5
const MAX_CLIENTS := 9

## peer_id -> {name, seat, ready, loadouts:{killer:{...}, survivor:{...}}, bet, wager}
var players := {}
var online := false
var in_match := false
var status := ""


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connect_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)


# ---------------------------------------------------------------- session
func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func me() -> Dictionary:
	return players.get(my_id(), {})


func in_session() -> bool:
	return not players.is_empty()


## Start a table others can join. Also used for solo play (online=false).
func host(open_to_network := true, port := PORT) -> Error:
	leave()
	if open_to_network:
		var p := ENetMultiplayerPeer.new()
		var err := p.create_server(port, MAX_CLIENTS)
		if err != OK:
			_set_status("Could not open port %d (error %d)." % [port, err])
			return err
		multiplayer.multiplayer_peer = p
		online = true
		_set_status("Hosting on port %d. Friends join with your IP." % port)
	else:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		online = false
		_set_status("Solo table.")
	players = {1: _my_info()}
	players[1].seat = _free_seat(true)
	roster_changed.emit()
	return OK


func join(address: String, port := PORT) -> Error:
	leave()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address, port)
	if err != OK:
		_set_status("Could not reach %s (error %d)." % [address, err])
		return err
	multiplayer.multiplayer_peer = p
	online = true
	_set_status("Connecting to %s:%d ..." % [address, port])
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	online = false
	in_match = false
	roster_changed.emit()


func _my_info() -> Dictionary:
	return {
		"name": Game.player_name, "seat": -1, "ready": false,
		"loadouts": {"killer": Profile.loadouts.killer.duplicate(true), "survivor": Profile.loadouts.survivor.duplicate(true)},
		"bet": "", "wager": 0, "chips": {},
	}


func _set_status(t: String) -> void:
	status = t
	status_changed.emit(t)
	print("[Net] ", t)


# ---------------------------------------------------------------- connection events
func _on_connected() -> void:
	_set_status("Connected. Taking a seat ...")
	_register.rpc_id(1, _my_info())


func _on_connect_failed() -> void:
	leave()
	_set_status("Connection failed.")
	left_session.emit("Could not connect to the host.")


func _on_server_gone() -> void:
	var was := in_match
	leave()
	_set_status("The host closed the table.")
	left_session.emit("The host left%s." % (" mid-match" if was else ""))


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	var who: String = players.get(id, {}).get("name", "Someone")
	players.erase(id)
	_broadcast_roster()
	if Game.current_match:
		Game.current_match.on_peer_left(id)
	send_event("feed", ["%s left the table." % who])


# ---------------------------------------------------------------- roster (client -> host)
@rpc("any_peer", "reliable")
func _register(info: Dictionary) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	info.seat = -1 if in_match else _free_seat(false)
	info.ready = false
	info.bet = ""
	info.wager = 0
	info.chips = {}
	info.name = str(info.get("name", "Player")).substr(0, 20)
	players[id] = info
	_broadcast_roster()
	send_event("feed", ["%s sat down at the table." % info.name])


func request_seat(seat: int) -> void:
	if is_host():
		_do_seat(1, seat)
	else:
		_rpc_seat.rpc_id(1, seat)


@rpc("any_peer", "reliable")
func _rpc_seat(seat: int) -> void:
	if is_host():
		_do_seat(multiplayer.get_remote_sender_id(), seat)


func _do_seat(id: int, seat: int) -> void:
	if not players.has(id) or in_match:
		return
	if seat >= 0 and seat < SEATS and seat_owner(seat) == 0:
		players[id].seat = seat
		players[id].ready = false
	elif seat == -1:
		players[id].seat = -1
	_broadcast_roster()


func set_ready(r: bool) -> void:
	_update_me({"ready": r})


func set_bet(side: String, wager: int) -> void:
	_update_me({"bet": side, "wager": wager})


## The lobby map vote: this player's chips, map id -> how many.
func set_chips(chips: Dictionary) -> void:
	_update_me({"chips": chips})


## Everyone's chips summed per map: the roulette's wedge widths.
func chips_on() -> Dictionary:
	var out := {}
	for id in players:
		var chips: Dictionary = players[id].get("chips", {})
		for map_id in chips:
			out[map_id] = int(out.get(map_id, 0)) + int(chips[map_id])
	return out


func push_loadouts() -> void:
	_update_me({"loadouts": {"killer": Profile.loadouts.killer.duplicate(true), "survivor": Profile.loadouts.survivor.duplicate(true)}})


func _update_me(fields: Dictionary) -> void:
	if not in_session():
		return
	if is_host():
		_apply_update(1, fields)
	else:
		_rpc_update.rpc_id(1, fields)


@rpc("any_peer", "reliable")
func _rpc_update(fields: Dictionary) -> void:
	if is_host():
		_apply_update(multiplayer.get_remote_sender_id(), fields)


func _apply_update(id: int, fields: Dictionary) -> void:
	if not players.has(id):
		return
	for k in ["ready", "bet", "wager", "loadouts", "chips"]:
		if fields.has(k):
			players[id][k] = fields[k]
	_broadcast_roster()


func _broadcast_roster() -> void:
	roster_changed.emit()
	if online:
		_sync_roster.rpc(players)


@rpc("authority", "reliable")
func _sync_roster(p: Dictionary) -> void:
	players = p
	if me().get("seat", -1) != -1 or players.has(my_id()):
		_set_status("At the table: %d player%s." % [players.size(), "" if players.size() == 1 else "s"])
	roster_changed.emit()


func seat_owner(seat: int) -> int:
	for id in players:
		if players[id].seat == seat:
			return id
	return 0


func _free_seat(prefer_killer: bool) -> int:
	if prefer_killer and seat_owner(0) == 0:
		return 0
	for s in range(1, SEATS):
		if seat_owner(s) == 0:
			return s
	return 0 if seat_owner(0) == 0 else -1


func everyone_ready() -> bool:
	for id in players:
		if id != 1 and players[id].seat != -1 and not players[id].ready:
			return false
	return true


# ---------------------------------------------------------------- starting a match
## Host only. Fills empty seats with bots and tells every peer to load.
func start_match(map_id := "") -> void:
	if not is_host():
		return
	var maps: Array = Catalog.maps()
	if maps.is_empty():
		_set_status("No maps installed.")
		return
	var md: MapData = Catalog.map(map_id) if map_id != "" else null
	if md == null:
		md = maps.pick_random()
	var slots := []
	for seat in SEATS:
		var role := CharacterData.Role.KILLER if seat == 0 else CharacterData.Role.SURVIVOR
		var key := "killer" if seat == 0 else "survivor"
		var pid := seat_owner(seat)
		var lo := {}
		if pid != 0:
			lo = _sanitize(players[pid].loadouts.get(key, {}), role)
		if lo.is_empty() or lo.character == "":
			lo = bot_loadout(role, slots.map(func(s): return s.character))
			pid = 0 if pid == 0 else pid
		lo.peer = pid
		lo.name = players[pid].name if pid != 0 else ""
		slots.append(lo)
	var bets := {}
	for id in players:
		if players[id].bet != "":
			bets[id] = [players[id].bet, int(players[id].wager)]
	var config := {"map": md.id, "seed": randi(), "slots": slots, "bets": bets}
	in_match = true
	if online:
		_begin.rpc(config)
	else:
		_begin(config)


## Host only: turn the map roulette. Every table spins to the same map, then
## the host starts the match on it.
func spin_roulette(map_id: String) -> void:
	if not is_host():
		return
	if online:
		_rpc_roulette.rpc(map_id)
	else:
		roulette_spun.emit(map_id)


@rpc("authority", "reliable", "call_local")
func _rpc_roulette(map_id: String) -> void:
	roulette_spun.emit(map_id)


@rpc("authority", "reliable", "call_local")
func _begin(config: Dictionary) -> void:
	in_match = true
	match_requested.emit(config)


## Keep only ids that exist in this install and fit the role.
func _sanitize(lo: Dictionary, role: int) -> Dictionary:
	var ch = Catalog.character(str(lo.get("character", "")))
	if ch == null or ch.role != role:
		return {}
	var sk = Catalog.get_res("skin", str(lo.get("skin", "")))
	var it = Catalog.get_res("item", str(lo.get("item", "")))
	var perks := []
	for p in lo.get("perks", []):
		var pr = Catalog.get_res("perk", str(p))
		if pr and pr.can_equip(role):
			perks.append(pr.id)
	return {"character": ch.id, "skin": sk.id if sk and sk.character_id == ch.id else "",
			"item": it.id if it and role == CharacterData.Role.SURVIVOR else "", "perks": perks}


## A random legal loadout for a bot (ids only).
static func bot_loadout(role: int, avoid := []) -> Dictionary:
	var chars: Array = Catalog.characters(role)
	if role == CharacterData.Role.KILLER and Game.force_killer != "" and Catalog.character(Game.force_killer):
		chars = [Catalog.character(Game.force_killer)]
	var pool := chars.filter(func(c): return not avoid.has(c.id))
	if pool.is_empty():
		pool = chars
	var ch = pool.pick_random()
	var perks: Array = Catalog.perks_for(role).map(func(p): return p.id)
	perks.shuffle()
	var item := ""
	if role == CharacterData.Role.SURVIVOR and not Catalog.items.is_empty() and randf() < 0.75:
		item = Catalog.items.pick_random().id
	var sk := Catalog.default_skin(ch.id)
	return {"character": ch.id, "skin": sk.id if sk else "", "item": item, "perks": perks.slice(0, mini(4, perks.size()))}


## Host: the match is over, everyone goes back to the table.
func end_match() -> void:
	in_match = false
	for id in players:
		players[id].ready = false
		players[id].bet = ""
		players[id].wager = 0
	if is_host():
		_broadcast_roster()


# ---------------------------------------------------------------- match traffic
## Client -> host, every physics tick.
func send_input(pkt: Array) -> void:
	if online and not is_host():
		_c_input.rpc_id(1, pkt)


@rpc("any_peer", "unreliable_ordered")
func _c_input(pkt: Array) -> void:
	if is_host() and Game.current_match:
		Game.current_match.on_client_input(multiplayer.get_remote_sender_id(), pkt)


## Client -> host: finished loading the map.
func send_loaded() -> void:
	if online and not is_host():
		_c_loaded.rpc_id(1)


@rpc("any_peer", "reliable")
func _c_loaded() -> void:
	if is_host() and Game.current_match:
		Game.current_match.on_client_loaded(multiplayer.get_remote_sender_id())


## Host -> clients, ~20 times a second.
func send_snapshot(pkt: Array) -> void:
	if online and is_host():
		_s_snap.rpc(pkt)


@rpc("authority", "unreliable_ordered")
func _s_snap(pkt: Array) -> void:
	if Game.current_match:
		Game.current_match.on_snapshot(pkt)


## Host -> clients (reliable): feed lines, sounds, results ...
func send_event(kind: String, args: Array, to_peer := 0) -> void:
	if not (online and is_host()):
		return
	if to_peer == 0:
		_s_event.rpc(kind, args)
	elif to_peer != 1:
		_s_event.rpc_id(to_peer, kind, args)


@rpc("authority", "reliable")
func _s_event(kind: String, args: Array) -> void:
	if Game.current_match:
		Game.current_match.on_event(kind, args)
	elif kind == "feed":
		_set_status(str(args[0]))

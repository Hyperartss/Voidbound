class_name CasinoLobby
extends Node3D
## The menu: the user's Casino model with the three camera stations from the
## Unity Lobby scene.
##   PLAY    (CamPos3) host / join / solo, the table seats, Watchers' bets, start
##   LOADOUT (CamPos2) cards and tokens: character, skin, item, 4 perks
##   BAR     (CamPos1) the store: buy characters, perks, items, skins
## Unknown Watchers stand around the card tables.

const CASINO := "res://assets/maps/casino.gltf"
const C_TEXT := Color(0.95, 0.92, 0.85)
const C_DIM := Color(0.7, 0.64, 0.58)
const C_GOLD := Color(1.0, 0.8, 0.35)
const C_RED := Color(0.85, 0.2, 0.22)
## Chips each player gets for the map roulette. Chips are the vote, not money.
const CHIPS_PER_PLAYER := 5

enum Station { PLAY, LOADOUT, ROULETTE, BAR }
## The room's roulette wheel sits on the lounge table near the middle of the floor
## (room space 3.5, 3.7, -1.4): this station looks down on it while it spins,
## from well above the table so the whole disc and the ball stay in frame.
const ROULETTE_CAM := Vector3(3.2, 6.0, 1.9)
const ROULETTE_LOOK := Vector3(3.49, 3.72, -1.45)

var station := Station.PLAY
var cam: Camera3D
var _cam_from: Transform3D
var _cam_to: Transform3D
var _cam_t := 1.0
var _stations := {
	Station.PLAY: Transform3D(Basis(), Vector3(0, 6.65, 48.83)),
	Station.LOADOUT: Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-28.39)), Vector3(0, 6.65, -10.41)),
	Station.ROULETTE: Transform3D(Basis.looking_at(ROULETTE_LOOK - ROULETTE_CAM, Vector3.UP), ROULETTE_CAM),
	Station.BAR: Transform3D(Basis(Vector3.UP, deg_to_rad(-90)), Vector3(8.3, 5.78, 0.06)),
}
var _ui: Control
var _panels := {}
var _tabs := {}
var _currency: Label
var _role := CharacterData.Role.SURVIVOR
var _store_tab := "characters"
## The chapter (deck) the bar and the loadout show; null = every chapter.
var _chapter: ChapterData = null
var _detail: Label
var _status: Label
var _map_choice := ""
var _bet_side := ""
var _bet_amount := 0
var _banner: Label
var _ip_edit: LineEdit
var _name_edit: LineEdit
var _watchers: Array = []
var _wheel: LobbyWheel
var _pending_map := ""


func _ready() -> void:
	_build_world()
	_build_ui()
	Profile.changed.connect(_refresh)
	Net.roster_changed.connect(_refresh)
	Net.status_changed.connect(func(t): if _status: _status.text = t)
	Net.roulette_spun.connect(_on_roulette)
	go(Station.PLAY, true)
	_refresh()


# ---------------------------------------------------------------- 3D room
func _build_world() -> void:
	var casino: Node3D = load(CASINO).instantiate()
	# SketchUp Z-up inches, scaled like the Unity scene (0.1, -90° X)
	casino.transform = Transform3D(Basis(Vector3(-0.1, 0, 0), Vector3(0, 0, 0.1), Vector3(0, 0.1, 0)), Vector3(-72.028, 27.253, 0))
	add_child(casino)
	_fix_casino_materials(casino)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.02, 0.04)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.46, 0.46)
	e.ambient_light_energy = 1.15
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.tonemap_exposure = 1.3
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.08
	# contact shadow in the corners, reflections in the polished floor, bloom on
	# the lamps: the room reads as a lit place instead of a flat one
	e.ssao_enabled = true
	e.ssao_radius = 1.8
	e.ssao_intensity = 1.4
	e.ssao_power = 1.3
	e.ssao_detail = 0.6
	e.ssr_enabled = true
	e.ssr_max_steps = 48
	e.ssr_fade_in = 0.15
	e.ssr_fade_out = 2.0
	e.ssr_depth_tolerance = 0.4
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.glow_hdr_threshold = 0.85
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	e.fog_enabled = true
	e.fog_light_color = Color(0.12, 0.06, 0.08)
	e.fog_density = 0.008
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 0.5
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 0.5
	add_child(sun)
	# warm lamps over the card tables, the bar and the slots. Downward cones
	# rather than bare point lights: one shadow map each instead of six, and the
	# pools of light they throw are what makes the room read as lit.
	for p in [Vector3(-15.6, 7, -31), Vector3(0, 7, -31), Vector3(15.6, 7, -31), Vector3(-15.6, 7, -16.7),
			Vector3(0, 7, -16.7), Vector3(15.6, 7, -16.7), Vector3(18, 7, 0), Vector3(-10, 7, 20), Vector3(10, 7, 20), Vector3(0, 8, 40)]:
		var l := SpotLight3D.new()
		l.position = p
		l.rotation_degrees = Vector3(-90, 0, 0)
		l.spot_range = 22.0
		l.spot_angle = 62.0
		l.spot_angle_attenuation = 1.2
		l.light_energy = 4.6
		l.light_color = Color(1.0, 0.8, 0.55)
		l.light_specular = 0.6
		l.shadow_enabled = true
		l.shadow_blur = 1.2
		l.shadow_bias = 0.05
		l.distance_fade_enabled = true
		l.distance_fade_begin = 42.0
		l.distance_fade_length = 12.0
		add_child(l)
	# the Watchers: hooded figures around the card tables
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for t: Vector3 in [Vector3(-15.6, 0, -31), Vector3(0, 0, -31), Vector3(15.6, 0, -31), Vector3(-15.6, 0, -16.7), Vector3(0, 0, -16.7), Vector3(15.6, 0, -16.7)]:
		var side := -1.0
		for i in rng.randi_range(2, 4):
			var ang := rng.randf_range(-1.1, 1.1)
			var pos := t + Vector3(sin(ang) * 3.0, 0, cos(ang) * 3.0 * side)
			var w := _watcher(rng)
			w.position = pos
			w.rotation.y = atan2(pos.x - t.x, pos.z - t.z)
			add_child(w)
			_watchers.append(w)
	# the room's own roulette wheel, lifted out of the room mesh so it can turn
	_wheel = LobbyWheel.new()
	add_child(_wheel)
	_wheel.build(casino)
	_wheel.landed.connect(_on_wheel_landed)
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 300.0
	add_child(cam)
	cam.make_current()


## The SketchUp export has three see-through textures: lamp glows (__auto_1),
## the baked floor shadows (__auto_34) and an invisible helper (material_1).
func _fix_casino_materials(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null:
				continue
			match m.resource_name:
				"__auto_1":
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
				"__auto_34":
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					m.render_priority = 1
				"material_1":
					mi.set_surface_override_material(i, _invisible())


func _invisible() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _watcher(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var robe := Game.make_mat(Color(0.06, 0.05, 0.07).lerp(Color(0.2, 0.05, 0.08), rng.randf() * 0.5), 0.0, 0.9)
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.42
	cyl.height = 1.6
	body.mesh = cyl
	body.material_override = robe
	body.position.y = 0.8
	n.add_child(body)
	var hood := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.42
	hood.mesh = sm
	hood.material_override = robe
	hood.position.y = 1.78
	n.add_child(hood)
	var eyes := Game.make_mat(Color(1.0, 0.75, 0.3), 5.0)
	for x in [-0.06, 0.06]:
		var e := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.05, 0.02, 0.02)
		e.mesh = b
		e.material_override = eyes
		e.position = Vector3(x, 1.8, -0.18)
		n.add_child(e)
	n.scale = Vector3.ONE * rng.randf_range(0.95, 1.12)
	return n


func go(s: Station, instant := false) -> void:
	station = s
	_cam_from = cam.global_transform if not instant else _stations[s]
	_cam_to = _stations[s]
	_cam_t = 1.0 if instant else 0.0
	cam.global_transform = _cam_from
	for k in _panels:
		_panels[k].visible = k == s
	for k in _tabs:
		_tabs[k].button_pressed = k == s
	_refresh()


func _process(delta: float) -> void:
	if _cam_t < 1.0:
		_cam_t = minf(1.0, _cam_t + delta * 0.9)
		var t := ease(_cam_t, -2.2)
		cam.global_transform = _cam_from.interpolate_with(_cam_to, t)
	var tm := Time.get_ticks_msec() * 0.001
	for i in _watchers.size():
		_watchers[i].get_child(1).position.x = sin(tm * 0.7 + i) * 0.02


# ---------------------------------------------------------------- UI skeleton
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	# top bar
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 64
	bar.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.02, 0.04, 0.85)))
	_ui.add_child(bar)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	bar.add_child(hb)
	var title := CardUI.label("VOIDBOUND", 30, C_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	title.custom_minimum_size.x = 230
	hb.add_child(title)
	# ROULETTE is not a tab: the wheel only pulls the camera around when it spins.
	for s in [[Station.PLAY, "PLAY"], [Station.LOADOUT, "LOADOUT"], [Station.BAR, "THE BAR (STORE)"]]:
		var b := Button.new()
		b.text = s[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(170, 46)
		b.add_theme_font_size_override("font_size", 18)
		var st: int = s[0]
		b.pressed.connect(func(): go(st))
		hb.add_child(b)
		_tabs[st] = b
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	_currency = CardUI.label("", 20, C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_currency.custom_minimum_size.x = 320
	hb.add_child(_currency)
	var quit := Button.new()
	quit.text = "QUIT"
	quit.focus_mode = Control.FOCUS_NONE
	quit.pressed.connect(func(): get_tree().quit())
	hb.add_child(quit)
	for s in [Station.PLAY, Station.LOADOUT, Station.BAR]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.03, 0.05, 0.8)))
		_ui.add_child(p)
		_panels[s] = p
	_panels[Station.PLAY].set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panels[Station.PLAY].offset_top = 80
	_panels[Station.PLAY].offset_left = 20
	_panels[Station.PLAY].offset_right = 760
	_panels[Station.PLAY].offset_bottom = -20
	for s in [Station.LOADOUT, Station.BAR]:
		_panels[s].set_anchors_preset(Control.PRESET_LEFT_WIDE)
		_panels[s].offset_top = 80
		_panels[s].offset_left = 20
		_panels[s].offset_right = 900
		_panels[s].offset_bottom = -20
	_status = CardUI.label(Net.status, 15, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	# the line across the screen while the wheel turns
	_banner = CardUI.label("", 24, C_GOLD)
	_banner.anchor_left = 0.0
	_banner.anchor_right = 1.0
	_banner.anchor_top = 1.0
	_banner.anchor_bottom = 1.0
	_banner.offset_top = -116
	_banner.offset_bottom = -72
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_ui.add_child(_banner)


func _panel_style(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.border_color = Color(0.55, 0.4, 0.2, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _clear(p: Control, scroll := false) -> VBoxContainer:
	for c in p.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if scroll:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_child(sc)
		sc.add_child(v)
	else:
		p.add_child(v)
	return v


func _btn(text: String, cb: Callable, size := Vector2(0, 42), disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = disabled
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(cb)
	return b


func _h(text: String, size := 22) -> Label:
	return CardUI.label(text, size, C_GOLD, HORIZONTAL_ALIGNMENT_LEFT)


func _refresh() -> void:
	if _currency == null:
		return
	_currency.text = "%s   ·   %s" % [CardUI.money(Profile.bloodpoints), CardUI.gold(Profile.shards)]
	match station:
		Station.PLAY:
			_build_play()
		Station.LOADOUT:
			_build_loadout()
		Station.BAR:
			_build_store()


# ---------------------------------------------------------------- PLAY
func _build_play() -> void:
	var v := _clear(_panels[Station.PLAY], true)
	if _status.get_parent():
		_status.get_parent().remove_child(_status)
	if not Net.in_session():
		v.add_child(_h("THE TABLE"))
		v.add_child(CardUI.label("Host a table for your friends, or join theirs. Empty seats are filled by bots.", 15, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
		var nr := HBoxContainer.new()
		nr.add_child(CardUI.label("Your name ", 16, C_TEXT, HORIZONTAL_ALIGNMENT_LEFT))
		_name_edit = LineEdit.new()
		_name_edit.text = Game.player_name
		_name_edit.custom_minimum_size.x = 260
		_name_edit.text_changed.connect(func(t):
			Game.player_name = t.strip_edges().substr(0, 20) if t.strip_edges() != "" else "Player"
			Profile.player_name = Game.player_name
			Profile.save())
		nr.add_child(_name_edit)
		v.add_child(nr)
		v.add_child(_btn("HOST GAME  (port %d)" % Net.PORT, func(): Net.host(true)))
		var jr := HBoxContainer.new()
		_ip_edit = LineEdit.new()
		_ip_edit.placeholder_text = "host IP, e.g. 192.168.1.20"
		_ip_edit.text = Profile.last_ip
		_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jr.add_child(_ip_edit)
		jr.add_child(_btn("JOIN GAME", func():
			Profile.last_ip = _ip_edit.text.strip_edges()
			Profile.save()
			Net.join(_ip_edit.text.strip_edges()), Vector2(160, 42)))
		v.add_child(jr)
		v.add_child(_btn("PRACTICE ALONE (vs bots)", func(): Net.host(false)))
		v.add_child(_status)
		var tips := CardUI.label("Online play uses UDP port %d. The host may need to forward it (or use a LAN / VPN like Tailscale or ZeroTier)." % Net.PORT, 13, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tips.clip_text = false
		v.add_child(tips)
		return
	# --- seated at a table ---
	var head := "YOUR TABLE" if Net.is_host() else "AT THE TABLE"
	v.add_child(_h(head))
	if Net.is_host() and Net.online:
		var ips := Array(IP.get_local_addresses()).filter(func(a): return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"))
		var l := CardUI.label("Friends join with: %s  (port %d)" % [", ".join(ips.slice(0, 3)) if not ips.is_empty() else "your IP", Net.PORT], 15, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		v.add_child(l)
	var seats := HBoxContainer.new()
	seats.add_theme_constant_override("separation", 8)
	v.add_child(seats)
	for seat in Net.SEATS:
		seats.add_child(_seat_card(seat))
	var me := Net.me()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	row.add_child(_btn("WATCH ONLY" if me.get("seat", -1) != -1 else "(watching)", func(): Net.request_seat(-1), Vector2(150, 40)))
	if not Net.is_host():
		var rb := _btn("READY ✔" if me.get("ready", false) else "READY", func(): Net.set_ready(not Net.me().get("ready", false)), Vector2(150, 40))
		row.add_child(rb)
	row.add_child(_btn("LEAVE TABLE", func(): Net.leave(), Vector2(150, 40)))
	# the map roulette: chips on a number, the wheel picks the map
	v.add_child(_roulette_board())
	# the Watchers' line
	v.add_child(_h("THE WATCHERS' BOOK", 18))
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 6)
	for side in [["", "No bet"], ["killer", "Bet: Killer"], ["survivors", "Bet: Survivors"]]:
		var b := _btn(side[1], func(): _bet_side = side[0]; _push_bet(), Vector2(130, 36))
		b.toggle_mode = true
		b.button_pressed = _bet_side == side[0]
		br.add_child(b)
	v.add_child(br)
	var wr := HBoxContainer.new()
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = mini(Profile.bloodpoints, 20000)
	sl.step = 500
	sl.value = mini(_bet_amount, int(sl.max_value))
	sl.custom_minimum_size.x = 300
	var wl := CardUI.label("Wager: %s" % CardUI.money(int(sl.value)), 15, C_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	sl.value_changed.connect(func(x): _bet_amount = int(x); wl.text = "Wager: %s" % CardUI.money(int(x)))
	sl.drag_ended.connect(func(_c): _push_bet())
	wr.add_child(sl)
	wr.add_child(wl)
	v.add_child(wr)
	v.add_child(CardUI.label("Win: double your money · Lose: the house takes it · Push: money back. (2 survivors busted = push)", 13, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	if Net.is_host():
		var ready := Net.everyone_ready()
		v.add_child(_btn("SPIN THE WHEEL" if ready else "SPIN (waiting for READY)", func(): _spin(), Vector2(0, 52), not ready))
	else:
		v.add_child(CardUI.label("The host spins the wheel once everyone is ready.", 14, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(_status)


func _push_bet() -> void:
	Net.set_bet(_bet_side, _bet_amount if _bet_side != "" else 0)


# ---------------------------------------------------------------- map roulette
## The betting layout beside the wheel: one numbered line per map, the chips on
## it, and the buttons that put this player's chips down or take them back.
func _roulette_board() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(_h("THE MAP ROULETTE", 18))
	v.add_child(CardUI.label("Chips are the vote: %d each, put them on a number and the roulette on the floor picks from what is on the table." % CHIPS_PER_PLAYER, 13, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	var maps: Array = Catalog.maps()
	var tallies := Net.chips_on()
	var grid := VBoxContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 3)
	v.add_child(grid)
	var mine := _my_chips()
	var spent := _chips_spent()
	for i in maps.size():
		var md: MapData = maps[i]
		var on: int = int(tallies.get(md.id, 0))
		var own: int = int(mine.get(md.id, 0))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var num := CardUI.label(str(i + 1), 15, C_GOLD if on > 0 else C_DIM)
		num.custom_minimum_size.x = 20
		line.add_child(num)
		var nm := CardUI.label(md.display_name, 14, C_TEXT if on > 0 else C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		line.add_child(nm)
		# labels that clip have no minimum width, so every fixed column sets one
		var tally := CardUI.label("\u25cf %d" % on, 14, C_GOLD if on > 0 else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		tally.custom_minimum_size.x = 46
		line.add_child(tally)
		var own_lbl := CardUI.label("(%d)" % own, 12, Color(0.55, 0.85, 0.6), HORIZONTAL_ALIGNMENT_RIGHT)
		own_lbl.custom_minimum_size.x = 30
		line.add_child(own_lbl)
		var id := md.id
		line.add_child(_btn("+ CHIP", func(): _place_chip(id), Vector2(70, 26), spent >= CHIPS_PER_PLAYER))
		line.add_child(_btn("\u2212", func(): _take_chip(id), Vector2(26, 26), own == 0))
		grid.add_child(line)
	if maps.is_empty():
		grid.add_child(CardUI.label("No maps installed.", 14, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	var left := CHIPS_PER_PLAYER - spent
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	var yours := CardUI.label("Your chips: %d / %d" % [left, CHIPS_PER_PLAYER], 13, C_GOLD if left > 0 else C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	yours.custom_minimum_size.x = 190
	foot.add_child(yours)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	foot.add_child(_btn("LOOK AT THE WHEEL", func(): go(Station.ROULETTE), Vector2(160, 26)))
	grid.add_child(foot)
	return v


func _my_chips() -> Dictionary:
	return Net.me().get("chips", {})


func _chips_spent() -> int:
	var n := 0
	var mine := _my_chips()
	for map_id in mine:
		n += int(mine[map_id])
	return n


func _place_chip(map_id: String, count := 1) -> void:
	if not Net.in_session():
		return
	var room := CHIPS_PER_PLAYER - _chips_spent()
	if room <= 0:
		return
	var chips := _my_chips().duplicate()
	chips[map_id] = int(chips.get(map_id, 0)) + mini(count, room)
	Net.set_chips(chips)


func _take_chip(map_id: String) -> void:
	var chips := _my_chips().duplicate()
	var n := int(chips.get(map_id, 0)) - 1
	if n <= 0:
		chips.erase(map_id)
	else:
		chips[map_id] = n
	Net.set_chips(chips)


## Host only: pick the winner from the chips on the table and turn the wheel.
func _spin() -> void:
	if not Net.is_host() or _wheel == null or not _wheel.found or _wheel.is_turning():
		return
	var maps: Array = Catalog.maps()
	if maps.is_empty():
		return
	var tallies := Net.chips_on()
	var total := 0
	for md in maps:
		total += int(tallies.get(md.id, 0))
	var pick: MapData = maps[randi() % maps.size()]
	if total > 0:
		var roll := randi() % total
		for md in maps:
			roll -= int(tallies.get(md.id, 0))
			if roll < 0:
				pick = md
				break
	_map_choice = pick.id
	go(Station.ROULETTE)
	Net.spin_roulette(pick.id)


func _show_banner(text: String, hide_after := 0.0) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.visible = text != ""
	if hide_after > 0.0:
		var t := get_tree().create_timer(hide_after)
		t.timeout.connect(func() -> void:
			if is_instance_valid(_banner) and _banner.text == text:
				_banner.visible = false)


func _on_wheel_landed() -> void:
	var md: MapData = Catalog.map(_pending_map)
	var num: int = Catalog.maps().find(md) + 1 if md else 0
	_show_banner("%d  ·  %s" % [num, md.display_name if md else _pending_map], 5.0)
	if Net.is_host():
		await get_tree().create_timer(0.55).timeout
		if is_inside_tree() and Net.in_session() and not Net.in_match:
			Net.start_match(_pending_map)


## Every table hears the host's spin: turn the wheel, then the host starts.
func _on_roulette(map_id: String) -> void:
	_map_choice = map_id
	_pending_map = map_id
	go(Station.ROULETTE)
	if _wheel == null or not is_instance_valid(_wheel) or not _wheel.found:
		if Net.is_host():
			Net.start_match(map_id)
		return
	_show_banner("CHIPS DOWN  ·  THE WHEEL IS TURNING")
	_wheel.spin()


func _seat_card(seat: int) -> Control:
	var pid := Net.seat_owner(seat)
	var role := CharacterData.Role.KILLER if seat == 0 else CharacterData.Role.SURVIVOR
	var box := VBoxContainer.new()
	box.add_child(CardUI.label("KILLER" if seat == 0 else "SURVIVOR %d" % seat, 12, C_RED if seat == 0 else Color(0.5, 0.7, 1.0)))
	var card: Button
	if pid != 0:
		var info: Dictionary = Net.players[pid]
		var lo: Dictionary = info.loadouts.get("killer" if seat == 0 else "survivor", {})
		var ch = Catalog.character(str(lo.get("character", "")))
		card = CardUI.character_card(ch, Catalog.get_res("skin", str(lo.get("skin", ""))), Vector2(128, 180)) if ch else CardUI.card_back(Vector2(128, 180), Color(0.3, 0.1, 0.1), "?")
		box.add_child(card)
		var tag := str(info.name) + ("  (host)" if pid == 1 else "") + ("  ✔" if info.ready or pid == 1 else "")
		box.add_child(CardUI.label(tag, 13, C_GOLD if pid == Net.my_id() else C_TEXT))
	else:
		card = CardUI.card_back(Vector2(128, 180), Color(0.25, 0.08, 0.12), "BOT\n(click to sit)")
		card.pressed.connect(func(): Net.request_seat(seat))
		box.add_child(card)
		box.add_child(CardUI.label("open seat", 13, C_DIM))
	return box


# ---------------------------------------------------------------- LOADOUT
func _build_loadout() -> void:
	var v := _clear(_panels[Station.LOADOUT])
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	for r in [[CharacterData.Role.SURVIVOR, "SURVIVOR"], [CharacterData.Role.KILLER, "KILLER"]]:
		var b := _btn(r[1], func(): _role = r[0]; _refresh(), Vector2(160, 40))
		b.toggle_mode = true
		b.button_pressed = _role == r[0]
		top.add_child(b)
	top.add_child(CardUI.label("   Click to equip. Up to 4 tonics.", 15, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(_chapter_bar(func(r): return Profile.owns(r), _loadout_cards()))
	var lo := Profile.loadout(_role)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	sc.add_child(body)
	body.add_child(_h("CHARACTER", 18))
	var row := HFlowContainer.new()
	body.add_child(row)
	var chars := _only_chapter(Catalog.characters(_role))
	if chars.is_empty():
		row.add_child(CardUI.label("No %s in this chapter." % ("killers" if _role == CharacterData.Role.KILLER else "survivors"), 15, C_DIM))
	for ch in chars:
		var owned := Profile.owns(ch)
		var c := CardUI.character_card(ch, Catalog.get_res("skin", lo.skin) if lo.character == ch.id else null, Vector2(150, 212), lo.character == ch.id)
		c.disabled = not owned
		c.tooltip_text = "%s\n%s%s" % [ch.display_name, ch.description, "" if owned else "\n(buy it at the bar)"]
		c.pressed.connect(func(): Profile.equip_character(_role, ch.id); Net.push_loadouts())
		c.mouse_entered.connect(func(): _show_detail(ch))
		row.add_child(c)
	var chd = Catalog.character(lo.character)
	if chd:
		var skins := Catalog.skins_for(chd.id)
		if skins.size() > 1:
			body.add_child(_h("SUITE", 18))
			var sr := HFlowContainer.new()
			body.add_child(sr)
			for s in skins:
				var c := CardUI.skin_card(s, Vector2(110, 150), lo.skin == s.id)
				c.disabled = not Profile.owns(s)
				c.pressed.connect(func(): Profile.equip_skin(_role, s.id); Net.push_loadouts())
				sr.add_child(c)
	if _role == CharacterData.Role.SURVIVOR:
		body.add_child(_h("CHIP", 18))
		var ir := HFlowContainer.new()
		body.add_child(ir)
		var none := CardUI.card_back(Vector2(96, 116), Color(0.2, 0.1, 0.1), "NONE")
		none.pressed.connect(func(): Profile.equip_item(_role, ""); Net.push_loadouts())
		ir.add_child(none)
		for it in _only_chapter(Catalog.items):
			var t := CardUI.item_token(it, Vector2(110, 130), lo.item == it.id)
			t.disabled = not Profile.owns(it)
			t.tooltip_text = "%s\n%s\nCharges: %d" % [it.display_name, it.description, int(it.max_charges)]
			t.pressed.connect(func(): Profile.equip_item(_role, it.id if lo.item != it.id else ""); Net.push_loadouts())
			t.mouse_entered.connect(func(): _show_detail(it))
			ir.add_child(t)
	var on: Array = lo.perks.filter(func(p): return p != "")
	var tonics := _only_chapter(Catalog.perks_for(_role))
	var hidden_on: int = on.filter(func(id): return not tonics.any(func(t): return t.id == id)).size()
	body.add_child(_h("TONICS  (%d / 4)%s" % [on.size(), "" if hidden_on == 0 else "   · %d from other chapters" % hidden_on], 18))
	var pr := HFlowContainer.new()
	body.add_child(pr)
	for p in tonics:
		var c := CardUI.perk_card(p, Vector2(112, 152), lo.perks.has(p.id))
		c.disabled = not Profile.owns(p)
		c.tooltip_text = "%s\n%s" % [p.display_name, p.description]
		c.pressed.connect(func(): Profile.toggle_perk(_role, p.id); Net.push_loadouts())
		c.mouse_entered.connect(func(): _show_detail(p))
		pr.add_child(c)
	_detail = CardUI.label("", 15, C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.clip_text = false
	_detail.custom_minimum_size.y = 60
	v.add_child(_detail)
	if chd:
		_show_detail(chd)


func _show_detail(r: Resource) -> void:
	if _detail == null:
		return
	var txt := "%s — %s" % [r.display_name, r.description]
	if r is KillerData:
		txt += "\nSpeed %.1f m/s · Terror radius %dm · Attack range %.1fm · Power: %s" % [r.move_speed, int(r.terror_radius), r.attack_range, r.power_name]
	elif r is SurvivorData:
		txt += "\nWalk %.1f · Sprint %.1f · Crouch %.1f m/s · Injured ×%.2f" % [r.walk_speed, r.sprint_speed, r.crouch_speed, r.injured_speed_mult]
	_detail.text = txt


# ---------------------------------------------------------------- BAR / STORE
func _build_store() -> void:
	var v := _clear(_panels[Station.BAR])
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	for t in [["characters", "CHARACTERS"], ["perks", "TONICS"], ["items", "CHIPS"], ["skins", "SUITES"]]:
		var b := _btn(t[1], func(): _store_tab = t[0]; _refresh(), Vector2(150, 40))
		b.toggle_mode = true
		b.button_pressed = _store_tab == t[0]
		top.add_child(b)
	top.add_child(CardUI.label("   The bartender deals characters, pours tonics and racks up chips. Cash only.", 15, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	var all_list: Array = _store_list()
	v.add_child(_chapter_bar(func(r): return Profile.owns(r), all_list))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	sc.add_child(body)
	var list := _only_chapter(all_list)
	if list.is_empty():
		body.add_child(CardUI.label("Nothing here yet.", 16, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	# every chapter: one shelf each, under its deck box; one chapter: just its shelf
	var groups: Array = []
	if _chapter == null:
		for ch in Catalog.chapters:
			var part := list.filter(func(r): return Catalog.chapter_of(r) == ch)
			if not part.is_empty():
				groups.append([ch, part])
	else:
		groups.append([null, list])
	for g in groups:
		if g[0] != null:
			body.add_child(_chapter_header(g[0], g[1]))
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 14)
		flow.add_theme_constant_override("v_separation", 14)
		body.add_child(flow)
		for r in g[1]:
			flow.add_child(_store_entry(r))


func _store_list() -> Array:
	match _store_tab:
		"characters":
			return Catalog.killers + Catalog.survivors
		"perks":
			return Catalog.perks
		"items":
			return Catalog.items
		"skins":
			return Catalog.skins
	return []


func _store_entry(r: Resource) -> Control:
	var box := VBoxContainer.new()
	var card: Button
	if r is CharacterData:
		card = CardUI.character_card(r, null, Vector2(150, 212))
	elif r is PerkData:
		card = CardUI.perk_card(r, Vector2(120, 164))
	elif r is ItemData:
		card = CardUI.item_token(r, Vector2(120, 140))
	else:
		card = CardUI.skin_card(r, Vector2(120, 164))
	card.tooltip_text = "%s\n%s" % [r.display_name, r.description]
	box.add_child(card)
	if Profile.owns(r):
		box.add_child(CardUI.label("OWNED", 14, Color(0.5, 0.9, 0.5)))
	else:
		box.add_child(CardUI.price_label(r.bloodpoint_cost, r.shard_cost))
		box.add_child(_btn("BUY", func(): Profile.buy(r), Vector2(0, 32), not Profile.can_afford(r)))
	return box


# ---------------------------------------------------------------- chapters (decks)
## Only the cards of the picked chapter (all of them when none is picked).
func _only_chapter(list: Array) -> Array:
	if _chapter == null:
		return list
	return list.filter(func(r): return Catalog.chapter_of(r) == _chapter)


## Every card the loadout can show for the current side.
func _loadout_cards() -> Array:
	var out: Array = Catalog.characters(_role) + Catalog.perks_for(_role)
	if _role == CharacterData.Role.SURVIVOR:
		out += Catalog.items
	return out


## A row of deck boxes: ALL, then one per chapter with how many of its cards
## (of `cards`) you own. Click one to see only that chapter.
func _chapter_bar(owned: Callable, cards: Array) -> Control:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 86
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	sc.add_child(row)
	if _chapter != null and not Catalog.chapters.has(_chapter):
		_chapter = null
	row.add_child(_deck_button(null, cards, owned))
	for ch in Catalog.chapters:
		var mine := cards.filter(func(r): return Catalog.chapter_of(r) == ch)
		row.add_child(_deck_button(ch, mine, owned))
	return sc


func _deck_button(ch: ChapterData, cards: Array, owned: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = _chapter == ch
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 76)
	b.tooltip_text = (ch.display_name + ("\n" + ch.subtitle if ch.subtitle != "" else "") + ("\n" + ch.description if ch.description != "" else "")) if ch else "Every chapter"
	b.pressed.connect(func():
		_chapter = ch
		_refresh())
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 6
	h.offset_right = -6
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	if ch:
		var icon := CardUI.deck_icon(ch, Vector2(48, 60))
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(icon)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var name_l := CardUI.label(ch.display_name if ch else "ALL CHAPTERS", 14, C_GOLD if _chapter == ch else C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_l)
	var have := cards.filter(owned).size()
	var count_l := CardUI.label("%d / %d owned" % [have, cards.size()], 12, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	count_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(count_l)
	return b


## The deck box and name above a chapter's shelf in the bar.
func _chapter_header(ch: ChapterData, cards: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(CardUI.deck_icon(ch, Vector2(32, 40)))
	h.add_child(_h(ch.display_name.to_upper(), 18))
	var have := cards.filter(func(r): return Profile.owns(r)).size()
	h.add_child(CardUI.label("%d / %d owned" % [have, cards.size()], 14, C_DIM, HORIZONTAL_ALIGNMENT_LEFT))
	return h

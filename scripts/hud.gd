class_name Hud
extends CanvasLayer
## In-match UI: the clock, generators, survivor roster (DBD style), event feed,
## hold-E prompts and progress, perks + item, terror heartbeat, hook / carry
## prompts, the pause menu and the results screen.

var match_ref: VoidMatch
var _clock: Label
var _objective: Label
var _odds: Label
var _roster: VBoxContainer
var _feed: VBoxContainer
var _prompt: Label
var _progress: ProgressBar
var _status: Label
var _flash: Label
var _flash_t := 0.0
var _vignette: TextureRect
var _hurt: ColorRect
var _blind: ColorRect
var _blind_t := 0.0
var _blind_dur := 1.0
var _blind_peak := 0.0
var _crosshair: Label
var _perks: HBoxContainer
var _item: Label
var _pause: Control
var _results: Control
var _beat: AudioStreamPlayer
var _beat_t := 0.0
var _last_health := -1
var _roster_rows := []

const C_TEXT := Color(0.94, 0.9, 0.98)
const C_DIM := Color(0.66, 0.6, 0.74)
const C_GOOD := Color(0.45, 1.0, 0.6)
const C_DANGER := Color(1.0, 0.3, 0.35)
const C_GOLD := Color(1.0, 0.82, 0.35)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# terror vignette + hurt flash
	_vignette = TextureRect.new()
	var grad := Gradient.new()
	grad.set_offset(0, 0.5)
	grad.set_color(0, Color(0.7, 0.0, 0.08, 0.0))
	grad.set_offset(1, 1.0)
	grad.set_color(1, Color(0.7, 0.0, 0.08, 0.85))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 1.0)
	_vignette.texture = gt
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	root.add_child(_vignette)
	_hurt = ColorRect.new()
	_hurt.color = Color(0.8, 0, 0, 0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)

	# top-left: clock + objective
	var tl := VBoxContainer.new()
	tl.position = Vector2(28, 20)
	root.add_child(tl)
	_clock = _lbl("7:00", 44, C_TEXT)
	tl.add_child(_clock)
	_objective = _lbl("", 20, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	tl.add_child(_objective)
	_odds = _lbl("", 16, C_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	tl.add_child(_odds)

	# left: survivor roster
	_roster = VBoxContainer.new()
	_roster.position = Vector2(28, 210)
	_roster.add_theme_constant_override("separation", 8)
	root.add_child(_roster)

	# right: feed
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-520, 24)
	_feed.size = Vector2(500, 300)
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(_feed)

	# centre
	_flash = _lbl("", 40, C_GOLD)
	_flash.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_flash.position = Vector2(-500, 120)
	_flash.size = Vector2(1000, 60)
	root.add_child(_flash)
	_crosshair = _lbl("+", 26, Color(1, 1, 1, 0.6))
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-20, -20)
	_crosshair.size = Vector2(40, 40)
	_crosshair.visible = false
	root.add_child(_crosshair)

	# bottom centre: prompt + progress
	var bc := VBoxContainer.new()
	bc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bc.position = Vector2(-300, -190)
	bc.size = Vector2(600, 120)
	bc.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bc)
	_status = _lbl("", 22, C_DANGER)
	bc.add_child(_status)
	_prompt = _lbl("", 24, C_TEXT)
	bc.add_child(_prompt)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size = Vector2(600, 16)
	_progress.show_percentage = false
	_progress.max_value = 1.0
	_progress.visible = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.85, 0.5)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	_progress.add_theme_stylebox_override("fill", fill)
	_progress.add_theme_stylebox_override("background", bg)
	bc.add_child(_progress)

	# bottom right: perks + item
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.position = Vector2(-470, -150)
	br.size = Vector2(450, 130)
	br.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(br)
	_perks = HBoxContainer.new()
	_perks.alignment = BoxContainer.ALIGNMENT_END
	_perks.add_theme_constant_override("separation", 6)
	br.add_child(_perks)
	_item = _lbl("", 18, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	br.add_child(_item)

	# a flashbang's white-out, over the HUD but under the pause/results screens
	_blind = ColorRect.new()
	_blind.color = Color(1, 1, 1, 0)
	_blind.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_blind)

	_beat = AudioStreamPlayer.new()
	_beat.stream = Sfx.get_stream("heartbeat")
	add_child(_beat)
	_build_pause(root)
	_build_perks()


func _lbl(text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_perks() -> void:
	var me: Actor = match_ref.local_actor
	if me == null:
		return
	for p in me.perk_data:
		var box := VBoxContainer.new()
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(64, 64)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = p.icon
		icon.tooltip_text = p.display_name
		box.add_child(icon)
		if p.icon == null:
			box.add_child(_lbl(p.display_name, 13, C_TEXT))
		_perks.add_child(box)


# ---------------------------------------------------------------- per frame
func _process(delta: float) -> void:
	_tick_blind(delta)
	var m := match_ref
	if m == null or not m.running:
		return
	_flash_t -= delta
	_flash.modulate.a = clampf(_flash_t, 0.0, 1.0)
	_hurt.color.a = maxf(0.0, _hurt.color.a - delta * 0.8)
	var prep := m.phase == VoidMatch.Phase.PREP or m.phase == VoidMatch.Phase.LOADING
	_clock.text = Game.format_time(m.time_left) if not prep else ("WAITING FOR PLAYERS" if m.phase == VoidMatch.Phase.LOADING else "%d" % int(ceil(m.prep_left)))
	_clock.add_theme_color_override("font_color", C_DANGER if m.time_left < Game.GATES_FORCED_AT else C_TEXT)
	var left := maxi(0, Game.GENS_REQUIRED - m.gens_done)
	if m.gates_powered:
		var open := m.gates.any(func(g): return g.open)
		_objective.text = "EXIT GATE OPEN — GET OUT" if open else "Exit gates powered — open one (hold E at the switch)"
	else:
		_objective.text = "Generators: %d / %d" % [m.gens_done, Game.GENS_REQUIRED] + ("" if left == 0 else "   (gates power at %s)" % Game.format_time(Game.GATES_FORCED_AT))
	_odds.text = "Watchers: %d%% on %s" % [int(round(maxf(m.house_odds, 1.0 - m.house_odds) * 100)), m.killer.display_name if m.house_odds >= 0.5 else "the survivors"]
	_update_roster()
	_update_local(delta)


func _update_roster() -> void:
	var m := match_ref
	if _roster_rows.size() != m.survivors.size():
		for c in _roster.get_children():
			c.queue_free()
		_roster_rows.clear()
		for s in m.survivors:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var pic := TextureRect.new()
			pic.custom_minimum_size = Vector2(46, 46)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			pic.texture = s.sdata.portrait if s.sdata.portrait else s.sdata.card_art
			row.add_child(pic)
			var col := VBoxContainer.new()
			var n := _lbl(s.display_name + ("  (%s)" % s.player_name if s.player_name != "" else ""), 17, C_TEXT, HORIZONTAL_ALIGNMENT_LEFT)
			var st := _lbl("", 15, C_DIM, HORIZONTAL_ALIGNMENT_LEFT)
			col.add_child(n)
			col.add_child(st)
			row.add_child(col)
			_roster.add_child(row)
			_roster_rows.append([pic, st])
	for i in m.survivors.size():
		var s: Survivor = m.survivors[i]
		var st: Label = _roster_rows[i][1]
		var pic: TextureRect = _roster_rows[i][0]
		var txt := "Healthy"
		var col := C_GOOD
		match s.status:
			Survivor.Status.ALIVE:
				if s.is_injured():
					txt = "Injured"
					col = C_GOLD
				if s.action_kind == "repair":
					txt += " · repairing"
			Survivor.Status.DOWNED:
				txt = "Downed"
				col = C_DANGER
			Survivor.Status.CARRIED:
				txt = "Carried"
				col = C_DANGER
			Survivor.Status.HOOKED:
				txt = "Hooked %d/3 — %s" % [s.hook_count, ("%ds" % int(s.hook_timer)) if s.hook_stage == 1 else "struggling %d%%" % int(s.sacrifice)]
				col = C_DANGER
			Survivor.Status.DEAD:
				txt = "Sacrificed"
				col = Color(0.5, 0.45, 0.5)
			Survivor.Status.ESCAPED:
				txt = "Escaped"
				col = C_GOOD
		st.text = txt
		st.add_theme_color_override("font_color", col)
		pic.modulate = Color(0.35, 0.35, 0.35) if s.is_out() else Color.WHITE


func _update_local(delta: float) -> void:
	var m := match_ref
	var me: Actor = m.local_actor
	_prompt.text = ""
	_status.text = ""
	_progress.visible = false
	_crosshair.visible = me is Killer
	if me == null:
		_prompt.text = "Watching" + ("  —  TAB: next player" if m.spectator else "")
		_vignette.modulate.a = 0.0
		return
	if me.action_kind != "":
		_progress.visible = true
		_progress.value = me.action_progress
		_prompt.text = _action_name(me.action_kind)
	if me is Survivor:
		_update_survivor(me, delta)
	else:
		_update_killer(me)


func _action_name(kind: String) -> String:
	return {"repair": "Repairing", "heal": "Healing", "recover": "Helping up", "unhook": "Unhooking", "gate": "Opening the gate",
			"selfheal": "Healing yourself", "pickup": "Picking up", "hook": "Hooking", "kick": "Damaging",
			"drop": "Dropping the pallet", "break": "Breaking the pallet", "hide": "Hiding", "leave": "Getting out",
			"search": "Searching", "cleanse": "Cleansing", "jump": "Jumping in", "close": "Closing the hatch"}.get(kind, kind.capitalize())


const PROMPTS := {"repair": "Repair", "heal": "Heal", "recover": "Help up", "unhook": "Unhook", "gate": "Open the gate",
		"pickup": "Pick up", "hook": "Hook", "kick": "Damage generator", "drop": "Drop the pallet", "vault": "Vault",
		"break": "Break the pallet", "hide": "Hide in the locker", "leave": "Get out", "search": "Search",
		"cleanse": "Cleanse the totem", "jump": "Jump into the hatch", "close": "Close the hatch"}


static func _prompt_for(kind: String) -> String:
	return ("Press E — %s" if kind in ["vault", "drop"] else "Hold E — %s") % PROMPTS.get(kind, kind.capitalize())


func _update_survivor(me: Survivor, delta: float) -> void:
	var m := match_ref
	if _last_health >= 0 and me.health < _last_health:
		_hurt.color.a = 0.45
	_last_health = me.health
	# terror radius: heartbeat + vignette
	var k: Killer = m.killer
	var tr := 0.0
	if k and me.status != Survivor.Status.DEAD and me.status != Survivor.Status.ESCAPED:
		var d := Game.hdist(k.global_position, me.global_position)
		tr = clampf(1.0 - d / k.terror_radius(), 0.0, 1.0)
	_vignette.modulate.a = lerpf(_vignette.modulate.a, tr * 0.75, clampf(delta * 4.0, 0, 1))
	if tr > 0.0:
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = lerpf(1.1, 0.42, tr)
			_beat.volume_db = lerpf(-22.0, 0.0, tr)
			_beat.play()
	# generators near you show their progress
	for g in m.generators:
		g.show_tag(Game.hdist(g.global_position, me.global_position) < 6.0 and me.status == Survivor.Status.ALIVE)
	for g in m.gates:
		g.aura.visible = g.powered and not g.open
	match me.status:
		Survivor.Status.ALIVE:
			if me.action_kind == "":
				var act := me.find_action()
				if not act.is_empty():
					_prompt.text = _prompt_for(act.kind)
			if me.is_hidden():
				_status.text = "HIDING IN A LOCKER"
			elif me.is_injured():
				_status.text = "INJURED"
		Survivor.Status.DOWNED:
			_status.text = "DOWNED — crawl. Bleeding out in %s" % Game.format_time(me.bleed_time)
		Survivor.Status.CARRIED:
			_status.text = "CARRIED — alternate A / D to wiggle free"
			_progress.visible = true
			_progress.value = me.wiggle
		Survivor.Status.HOOKED:
			if me.hook_stage == 1:
				_status.text = "HOOKED — %ds until the struggle stage" % int(me.hook_timer)
			else:
				_status.text = "STRUGGLE — tap SPACE (4%% chance to pull free)"
				_progress.visible = true
				_progress.value = me.sacrifice / 100.0
		Survivor.Status.DEAD:
			_status.text = "SACRIFICED — watching"
		Survivor.Status.ESCAPED:
			_status.text = "ESCAPED — watching"
	if me.item_data:
		_item.text = "%s  %d  (hold F / right mouse)" % [me.item_data.display_name, int(ceil(me.item_charges))]
	# teammates in trouble glow
	for s in m.survivors:
		var on: bool = s != me and s.status in [Survivor.Status.DOWNED, Survivor.Status.HOOKED, Survivor.Status.CARRIED]
		s.show_aura(on, Color(1.0, 0.8, 0.2) if s.status == Survivor.Status.DOWNED else Color(1, 0.25, 0.25))
	for h in m.hooks:
		h.aura.visible = false


func _update_killer(me: Killer) -> void:
	var m := match_ref
	_vignette.modulate.a = 0.0
	for g in m.generators:
		g.show_tag(false)
	for g in m.gates:
		g.aura.visible = g.powered and not g.open
	for h in m.hooks:
		h.aura.visible = me.is_carrying() and h.is_free()
	for s in m.survivors:
		s.show_aura(s.status == Survivor.Status.HOOKED, Color(1, 0.25, 0.25))
	if me.frozen:
		_status.text = "The survivors are scattering..."
	elif me.stun_time > 0.0:
		_status.text = "STUNNED"
	elif me.action_kind == "":
		var act := me.find_action()
		if not act.is_empty():
			_prompt.text = _prompt_for(act.kind)
		elif me.is_carrying():
			_prompt.text = "Carry them to a hook (shown in red)"
	_item.text = "%s — Power: %s" % [me.display_name, me.kdata.power_name]
	if me.atk == Killer.Atk.RECOVER:
		_crosshair.modulate = Color(1, 0.3, 0.3)
	else:
		_crosshair.modulate = Color.WHITE


# ---------------------------------------------------------------- feed / flash
func add_feed(text: String) -> void:
	if _feed == null:
		return
	var l := _lbl(text, 17, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	_feed.add_child(l)
	while _feed.get_child_count() > 7:
		_feed.get_child(0).free()
	get_tree().create_timer(9.0).timeout.connect(func():
		if is_instance_valid(l):
			l.queue_free())


func flash(text: String, col: Color) -> void:
	_flash.text = text
	_flash.add_theme_color_override("font_color", col)
	_flash_t = 3.0


## 0..1: how much of the flash reached this camera. Holds white, then fades.
func blind(power: float) -> void:
	if _blind == null:
		return
	var peak := lerpf(0.55, 1.0, pow(clampf(power, 0.0, 1.0), 0.7))
	var dur := lerpf(0.9, 3.4, clampf(power, 0.0, 1.0))
	# a second bang while still white never dims the first
	if _blind_t <= 0.0:
		_blind_peak = peak
	else:
		_blind_peak = maxf(_blind_peak, peak)
	_blind_dur = maxf(_blind_dur, dur) if _blind_t > 0.0 else dur
	_blind_t = _blind_dur
	_blind.color.a = _blind_peak


func _tick_blind(delta: float) -> void:
	if _blind == null or _blind_t <= 0.0:
		return
	_blind_t = maxf(0.0, _blind_t - delta)
	var k := _blind_t / maxf(_blind_dur, 0.001)
	var a := _blind_peak * (1.0 if k > 0.8 else pow(k / 0.8, 1.5))
	_blind.color.a = a
	if _blind_t <= 0.0:
		_blind_peak = 0.0
		_blind.color.a = 0.0


# ---------------------------------------------------------------- pause
func _build_pause(root: Control) -> void:
	_pause = ColorRect.new()
	_pause.color = Color(0, 0, 0, 0.6)
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false
	root.add_child(_pause)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-160, -100)
	v.size = Vector2(320, 200)
	v.add_theme_constant_override("separation", 12)
	_pause.add_child(v)
	v.add_child(_lbl("PAUSED", 40, C_TEXT))
	var info := _lbl("The match keeps running — this is an online table.", 15, C_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(func(): toggle_pause())
	v.add_child(resume)
	var leave := Button.new()
	leave.text = "Leave match"
	leave.pressed.connect(func(): match_ref.request_exit())
	v.add_child(leave)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (_results == null):
		toggle_pause()


func toggle_pause() -> void:
	_pause.visible = not _pause.visible
	if match_ref.local_brain:
		match_ref.local_brain.set_paused(_pause.visible)
	elif match_ref.spectator:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _pause.visible else Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------- results
func show_results(r: Dictionary) -> void:
	if _results:
		_results.queue_free()
	_pause.visible = false
	var root := ColorRect.new()
	root.color = Color(0.03, 0.01, 0.04, 0.88)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_results = root
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-380, -330)
	v.size = Vector2(760, 660)
	v.add_theme_constant_override("separation", 8)
	root.add_child(v)
	v.add_child(_lbl(r.verdict, 46, C_GOLD))
	v.add_child(_lbl("Killer: %s%s   ·   Generators: %d   ·   %s" % [r.killer, ("  (%s)" % r.killer_player) if r.killer_player != "" else "", r.gens, Game.format_time(r.time)], 18, C_DIM))
	v.add_child(HSeparator.new())
	for s in r.survivors:
		var who: String = s.name + (("  (%s)" % s.player) if s.player != "" else "")
		var out: String = {"ESCAPED": "CASHED OUT", "SACRIFICED": "BUSTED"}.get(s.outcome, s.outcome)
		v.add_child(_lbl("%s — %s" % [who, out], 22, C_GOOD if s.outcome == "ESCAPED" else C_DANGER))
	v.add_child(HSeparator.new())
	for l in r.bp_lines:
		v.add_child(_lbl("%s   %s" % [l[0], CardUI.money_signed(int(l[1]))], 18, C_TEXT))
	v.add_child(_lbl("Winnings: %s" % CardUI.money_signed(int(r.bp_total)), 26, C_GOLD))
	if r.get("bet_line", "") != "":
		v.add_child(_lbl(r.bet_line, 18, C_GOLD))
	var b := Button.new()
	b.text = "Back to the casino"
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(func(): match_ref.request_exit())
	v.add_child(b)

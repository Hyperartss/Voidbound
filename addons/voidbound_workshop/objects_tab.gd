@tool
extends HSplitContainer
## Workshop OBJECTS tab: the look of every gameplay object - generators, hooks,
## exit gates, pallets, windows, lockers, chests, totems and the hatch.
##   * swap in your own model (a file, or a prop from the LIBRARY), and place,
##     turn and size it over the game's own solid shapes (orange), so it still
##     plays the same
##   * animate it for each thing that happens to it (a pallet falling, a locker
##     door, a generator running ...): key parts of the model on a timeline, the
##     way the ANIMATIONS tab does for characters - or use an animation that's
##     already in the model (made in Blender, say)
## Saved as res://library/objects/<kind>.tres; with no file the built-in look is used.
## Shortcuts (mouse over the tab): I key the part, Alt+I delete the key, Space play,
## ←/→ step, ↑/↓ next / previous key, Tab next part, Ctrl+S save, Ctrl+Z / Ctrl+Shift+Z undo / redo.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const PropLib := preload("res://addons/voidbound_workshop/prop_library.gd")
const PreviewStage := preload("res://addons/voidbound_workshop/preview_stage.gd")

const MODELS_DIR := "res://library/objects/models"
const FPS := 30.0
const ORDER := ["generator", "hook", "exit_gate", "pallet", "window", "locker", "chest", "totem", "hatch"]
## Places the game uses on some objects (shown as small green balls): [label, position].
const MARKERS := {
	"hook": [["a hooked survivor's feet", Vector3(0, 0.35, 0.85)]],
	"exit_gate": [["the switch", Vector3(2.4, 1.2, -0.2)], ["the way out", Vector3(0, 0.1, 2.2)]],
	"locker": [["a hiding survivor", Vector3(0, 0.05, 0.02)]],
	"pallet": [["the hinge it falls from", Vector3(1.25, 0.05, 0)]],
}
const SHORTCUTS := "I key the part · Alt+I delete key · Space play · ←/→ step · ↑/↓ next / previous key · Tab next part · click a part in the view to pick it · Ctrl+S save · Ctrl+Z undo"

var ws     # workshop_screen.gd

var _kind := ""
var _st: ObjectStyle = null          # the style being edited (a copy; SAVE writes it)
var _dirty := false
var _slot := ""
var _part := ""                      # node path of the part being posed ("." = the whole model)
var _t := 0.0
var _playing := false
var _autokey := true
var _undo: Array = []
var _redo: Array = []
var _undo_tag := ""
var _undo_at := 0

# ui
var _list: ItemList
var _stage: PreviewStage
var _root: Node3D                    # the object's frame in the preview
var _look: ObjectLook
var _solids: Node3D
var _markers: Node3D
var _hl: MeshInstance3D              # box around the picked part
var _form: VBoxContainer
var _anim_box: VBoxContainer
var _time: HSlider
var _time_lbl: Label
var _play_btn: Button
var _keys_lbl: Label
var _model_lbl: Label
var _show_solids := true
var _pose_spins := []                # 9 SpinBoxes: position, rotation, scale of the part
var _syncing := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := WsUI.panel()
	left.custom_minimum_size.x = WsUI.s(210)
	add_child(left)
	var lv := WsUI.vbox(4)
	left.add_child(WsUI.scroll(lv))
	lv.add_child(WsUI.header("OBJECTS"))
	lv.add_child(WsUI.label("The gameplay pieces. Pick one to give it your own model and animations.", 12, WsUI.C_DIM))
	_list = ItemList.new()
	_list.custom_minimum_size = WsUI.v2(Vector2(190, 320))
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i): _open(str(_list.get_item_metadata(i))))
	lv.add_child(_list)
	lv.add_child(WsUI.label("✎ = has your model.\nOnly the look changes: where players bump into it (orange), where they stand to use it and how long things take stay the game's.", 11, WsUI.C_DIM))
	var rest := HSplitContainer.new()
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(rest)
	# middle: the view and the timeline
	var mid := WsUI.vbox(4)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.5
	rest.add_child(mid)
	_stage = PreviewStage.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clicked.connect(_on_stage_clicked)
	mid.add_child(_stage)
	_root = Node3D.new()
	_stage.world.add_child(_root)
	_solids = Node3D.new()
	_root.add_child(_solids)
	_markers = Node3D.new()
	_root.add_child(_markers)
	_hl = MeshInstance3D.new()
	_hl.mesh = BoxMesh.new()
	_hl.material_override = _flat_mat(Color(1.0, 0.85, 0.3, 0.22))
	_hl.visible = false
	_stage.world.add_child(_hl)
	var bar := WsUI.hbox(4)
	mid.add_child(bar)
	_play_btn = WsUI.button("▶", _toggle_play, 44, "Play / pause (Space)")
	bar.add_child(_play_btn)
	_time = HSlider.new()
	_time.min_value = 0.0
	_time.max_value = 1.0
	_time.step = 1.0 / FPS
	_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time.value_changed.connect(func(v): if not _syncing: seek(v))
	bar.add_child(_time)
	_time_lbl = WsUI.label("0.00 s", 13, WsUI.C_DIM)
	_time_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_time_lbl.custom_minimum_size.x = WsUI.s(70)
	bar.add_child(_time_lbl)
	_keys_lbl = WsUI.label("", 12, WsUI.C_DIM)
	mid.add_child(_keys_lbl)
	mid.add_child(WsUI.label(SHORTCUTS, 11, WsUI.C_DIM))
	# right: everything about it
	var right := WsUI.panel()
	right.custom_minimum_size.x = WsUI.s(330)
	rest.add_child(right)
	_form = WsUI.vbox(5)
	right.add_child(WsUI.scroll(_form))
	_fill_list()
	_open(ORDER[0])


func on_shown() -> void:
	_fill_list()


func _fill_list() -> void:
	if _list == null:
		return
	_list.clear()
	for k in ORDER:
		var custom := ResourceLoader.exists(ObjectStyle.path_for(k))
		var i := _list.add_item(("✎ " if custom else "   ") + str(ObjectStyle.KINDS[k].name))
		_list.set_item_metadata(i, k)
		if k == _kind:
			_list.select(i)


func _status(text: String, bad := false) -> void:
	if ws:
		ws.status(text, bad)


# ---------------------------------------------------------------- opening / saving
func _open(k: String) -> void:
	if _dirty and _st and k != _kind:
		_save()                     # nothing gets lost by clicking around
	_kind = k
	var saved := ObjectStyle.for_kind(k) if ResourceLoader.exists(ObjectStyle.path_for(k)) else null
	if saved:
		_st = saved.duplicate(true) as ObjectStyle
	else:
		_st = ObjectStyle.new()
		_st.kind = k
	_st.kind = k
	_dirty = false
	_undo.clear()
	_redo.clear()
	var slots: Array = ObjectStyle.KINDS[k].anims
	_slot = slots[0][0] if not slots.is_empty() else ""
	_part = "."
	_t = 0.0
	_playing = false
	_rebuild_view()
	_build_form()
	_fill_list()


func _save() -> void:
	if _st == null:
		return
	if _st.model == null and _st.anims.is_empty():
		_status("Nothing to save: pick a model first (or use \"Built-in look\" to go back to the game's own).")
		return
	var path := ObjectStyle.path_for(_kind)
	var err := Lib.save(_st, path)
	ObjectStyle.forget_cache()
	if err != OK:
		_status("Could not save %s (error %d)." % [path, err], true)
		return
	_dirty = false
	_status("Saved the %s's look (%s). Every match uses it from now on." % [ObjectStyle.KINDS[_kind].name.to_lower(), path])
	_fill_list()
	_build_form()


func _revert() -> void:
	_dirty = false
	_open(_kind)
	_status("Back to the saved version.")


func _ask_builtin() -> void:
	var path := ObjectStyle.path_for(_kind)
	if not ResourceLoader.exists(path) and _st.model == null:
		_status("It already uses the built-in look.")
		return
	WsUI.confirm(self, "Go back to the game's built-in look for the %s?\nYour model and its animations for it are moved to the system trash." % ObjectStyle.KINDS[_kind].name.to_lower(), _use_builtin)


func _use_builtin() -> void:
	var path := ObjectStyle.path_for(_kind)
	if FileAccess.file_exists(path):
		Lib.trash(path)
		EditorInterface.get_resource_filesystem().scan()
	ObjectStyle.forget_cache()
	_dirty = false
	_open(_kind)
	_status("The %s uses the built-in look again." % ObjectStyle.KINDS[_kind].name.to_lower())


# ---------------------------------------------------------------- the view
func _rebuild_view() -> void:
	if _look:
		_look.queue_free()
		_look = null
	WsUI.clear(_solids)
	WsUI.clear(_markers)
	_hl.visible = false
	# the game's own solid shapes
	for sd in ObjectStyle.SOLIDS.get(_kind, []):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sd[0]
		mi.mesh = bm
		mi.position = sd[1]
		mi.material_override = _flat_mat(Color(1.0, 0.45, 0.1, 0.28))
		_solids.add_child(mi)
	_solids.visible = _show_solids
	# which way it faces (-Z, like the marker's arrow in the level editor)
	var arrow := MeshInstance3D.new()
	var am := PrismMesh.new()
	am.size = Vector3(0.35, 0.5, 0.04)
	arrow.mesh = am
	arrow.rotation_degrees = Vector3(-90, 0, 0)
	arrow.position = Vector3(0, 0.02, -1.1)
	arrow.material_override = _flat_mat(Color(0.35, 0.6, 1.0, 0.8))
	_markers.add_child(arrow)
	for mk in MARKERS.get(_kind, []):
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.07
		sm.height = 0.14
		s.mesh = sm
		s.position = mk[1]
		s.material_override = _flat_mat(Color(0.3, 1.0, 0.4, 0.9))
		_markers.add_child(s)
		var lb := Label3D.new()
		lb.text = mk[0]
		lb.font_size = 28
		lb.pixel_size = 0.004
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.position = mk[1] + Vector3.UP * 0.16
		lb.modulate = Color(0.6, 1.0, 0.65)
		_markers.add_child(lb)
	# the model
	_look = ObjectLook.new()
	_root.add_child(_look)
	_look.use(_st)
	if _st.model == null:
		_builtin_preview()
	_frame()
	_show_now()


## No model yet: show the built-in look where it's a model file (generator,
## hook, exit door), else just the shapes.
func _builtin_preview() -> void:
	var src := ""
	match _kind:
		"generator":
			src = Generator.MODEL
		"hook":
			src = Hook.MODEL
	if src != "" and ResourceLoader.exists(src):
		var n := (load(src) as PackedScene).instantiate() as Node3D
		_look.add_child(n)
		_ghost(n)


func _ghost(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).transparency = 0.55


func _frame() -> void:
	var box := AABB(Vector3(-0.7, 0, -0.7), Vector3(1.4, 1.4, 1.4))
	for sd in ObjectStyle.SOLIDS.get(_kind, []):
		box = box.merge(AABB(sd[1] - sd[0] * 0.5, sd[0]))
	if _look and _look.model:
		box = box.merge(Lib.measure(_look.model, true))
	_stage.target = box.get_center()
	_stage.dist = clampf(box.size.length() * 1.5, 2.0, 60.0)
	_stage.yaw = 0.6
	_stage.pitch = -0.3
	_stage._update_cam()


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _on_stage_clicked(pos: Vector2) -> void:
	if _look == null or _look.model == null:
		return
	var vp_pos := pos * Vector2(_stage.viewport.size) / _stage.size
	var from := _stage.cam.project_ray_origin(vp_pos)
	var dir := _stage.cam.project_ray_normal(vp_pos)
	var best: Node3D = null
	var best_d := INF
	for mi in _look.model.find_children("*", "MeshInstance3D", true, false):
		if not (mi as MeshInstance3D).is_visible_in_tree():
			continue
		var ab: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		var hit = ab.intersects_ray(from, dir)
		if hit != null:
			var d: float = from.distance_to(hit)
			# smaller parts win when the click is inside several boxes
			d += ab.size.length() * 0.05
			if d < best_d:
				best_d = d
				best = mi
	if best == null:
		return
	# pick the part the mesh hangs from when it is the only thing in it (Blender
	# exports a node per object with its mesh inside)
	var n: Node3D = best
	if n.get_parent() != _look.model and n.get_parent() is Node3D and n.get_parent().get_child_count() == 1:
		n = n.get_parent()
	_pick_part(str(_look.model.get_path_to(n)))


func _pick_part(path: String) -> void:
	_part = path
	_update_hl()
	_sync_pose()
	_build_form()


func _update_hl() -> void:
	var n := _look.part(_part) if _look else null
	if n == null or _part == ".":
		_hl.visible = false
		return
	var box: AABB = Lib.measure(n, true)
	if box.size.length() < 0.001:
		_hl.visible = false
		return
	_hl.visible = true
	(_hl.mesh as BoxMesh).size = box.size + Vector3.ONE * 0.04
	_hl.global_position = box.get_center()


# ---------------------------------------------------------------- the form
func _build_form() -> void:
	WsUI.clear(_form)
	_pose_spins.clear()
	var info: Dictionary = ObjectStyle.KINDS[_kind]
	_form.add_child(WsUI.header(str(info.name).to_upper()))
	_form.add_child(WsUI.label(str(info.about), 12, WsUI.C_DIM))
	# --- model
	_form.add_child(WsUI.label("MODEL", 14, WsUI.C_GOLD))
	_model_lbl = WsUI.label(_st.model.resource_path if _st.model else "Built-in look", 12, WsUI.C_TEXT if _st.model else WsUI.C_DIM)
	_form.add_child(_model_lbl)
	var mb := HFlowContainer.new()
	mb.add_theme_constant_override("h_separation", int(WsUI.s(4)))
	mb.add_theme_constant_override("v_separation", int(WsUI.s(4)))
	_form.add_child(mb)
	mb.add_child(WsUI.button("Model file…", _pick_model_file, 0, "A .glb / .gltf / .fbx / .blend / .obj / .dae from anywhere: it's copied into the project (res://library/objects/models)"))
	mb.add_child(WsUI.button("From library…", _pick_from_library, 0, "Use a model from your LIBRARY tab"))
	mb.add_child(WsUI.button("Built-in look", _ask_builtin, 0, "Go back to the game's own look for this object"))
	_form.add_child(WsUI.check("Hide the built-in look", _st.hide_builtin, func(on): _change("hide", func(): _st.hide_builtin = on)))
	_form.add_child(WsUI.check("Show the solid shapes (orange)", _show_solids, func(on):
		_show_solids = on
		_solids.visible = on))
	if _st.model:
		# --- placing it
		_form.add_child(WsUI.label("PLACE IT", 14, WsUI.C_GOLD))
		_form.add_child(WsUI.label("Line it up with the orange shapes. It faces the blue arrow.", 11, WsUI.C_DIM))
		_form.add_child(_vec_row("Position", _st.model_offset, 0.01, func(v): _change("off", func(): _st.model_offset = v)))
		_form.add_child(_vec_row("Turn (°)", _st.model_rotation, 1.0, func(v): _change("rot", func(): _st.model_rotation = v)))
		var us := WsUI.spin(_st.model_scale.x, 0.001, 1000.0, 0.01, func(v): _change("scl", func(): _st.model_scale = Vector3.ONE * v))
		_form.add_child(WsUI.row("Size", us))
		_form.add_child(_vec_row("Size x / y / z", _st.model_scale, 0.01, func(v): _change("scl3", func(): _st.model_scale = v)))
		var fit := WsUI.hbox(4)
		fit.add_child(WsUI.button("Fit to the shapes", _fit_to_solids, 0, "Size and place it to fill the orange shapes"))
		fit.add_child(WsUI.button("Stand on the floor", _to_floor, 0, "Move it up or down so its bottom is on the floor"))
		_form.add_child(fit)
	# --- animations
	var slots: Array = info.anims
	_form.add_child(WsUI.label("ANIMATIONS", 14, WsUI.C_GOLD))
	if slots.is_empty():
		_form.add_child(WsUI.label("This one doesn't move in the game, so it has nothing to animate.", 12, WsUI.C_DIM))
	elif _st.model == null:
		_form.add_child(WsUI.label("Give it a model first, then animate its parts here.", 12, WsUI.C_DIM))
	else:
		var opts := []
		for s in slots:
			var has: bool = not _st.anim(s[0]).is_empty()
			opts.append([("● " if has else "○ ") + str(s[0]).capitalize() + "  (" + str(s[1]) + ")", s[0]])
		_form.add_child(WsUI.row("Animation", WsUI.options(opts, _slot, func(v):
			_slot = str(v)
			_t = 0.0
			_playing = false
			_build_form()
			_show_now())))
		for s in slots:
			if s[0] == _slot:
				var sort_help := {"amount": "The game drives it: 0 s on the timeline is the start, the end is fully done.",
					"loop": "Plays over and over", "hold": "Plays once to the end and stays there"}
				_form.add_child(WsUI.label("Plays: %s. %s" % [s[2], sort_help.get(s[1], "")], 11, WsUI.C_DIM))
		_anim_box = WsUI.vbox(4)
		_form.add_child(_anim_box)
		_build_anim_box()
	# --- save
	_form.add_child(HSeparator.new())
	var sv := WsUI.hbox(4)
	var save := WsUI.button("SAVE" + (" *" if _dirty else ""), _save, 0, "Ctrl+S")
	sv.add_child(save)
	sv.add_child(WsUI.button("Revert", _revert, 0, "Throw away the changes since the last save"))
	sv.add_child(WsUI.button("Test it", _test, 0, "Play a match on the first map with bots, to see it in the game"))
	_form.add_child(sv)
	_update_time_ui()


func _vec_row(text: String, v: Vector3, step: float, cb: Callable) -> HBoxContainer:
	var h := WsUI.hbox(2)
	var l := WsUI.label(text, 13, WsUI.C_DIM)
	l.custom_minimum_size.x = WsUI.s(90)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(l)
	var spins := []
	for i in 3:
		var sb := WsUI.spin(v[i], -100000.0, 100000.0, step, func(_x): pass)
		sb.custom_minimum_size.x = WsUI.s(70)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.select_all_on_focus = true
		spins.append(sb)
		h.add_child(sb)
	for i in 3:
		(spins[i] as SpinBox).value_changed.connect(func(_x):
			cb.call(Vector3(spins[0].value, spins[1].value, spins[2].value)))
	h.set_meta("spins", spins)
	return h


func _build_anim_box() -> void:
	WsUI.clear(_anim_box)
	_pose_spins.clear()
	var a := _st.anim(_slot)
	var clips := _look.model_clips() if _look else PackedStringArray()
	# where it comes from
	var src_opts := [["Keys made here", ""]]
	for c in clips:
		src_opts.append(["The model's own: " + c, c])
	if clips.is_empty():
		_anim_box.add_child(WsUI.label("(The model has no animations of its own; key its parts below.)", 11, WsUI.C_DIM))
	else:
		_anim_box.add_child(WsUI.row("Source", WsUI.options(src_opts, str(a.get("clip", "")), func(v):
			_change("clip", func():
				var d := _slot_data()
				d.clip = str(v)
				if str(v) != "" and _look._player and _look._player.has_animation(str(v)):
					d.length = _look._player.get_animation(str(v)).length)
			_build_anim_box())))
	var length := float(a.get("length", 1.0))
	_anim_box.add_child(WsUI.row("Length (s)", WsUI.spin(length, 0.05, 60.0, 0.05, func(v):
		_change("len", func():
			var d := _slot_data()
			var old := float(d.get("length", 1.0))
			d.length = v
			# keep the keys where they were in the animation, not in seconds
			for tr in d.tracks:
				for k in tr.keys:
					k[0] = float(k[0]) / old * v)
		_update_time_ui())))
	if str(a.get("clip", "")) != "":
		_anim_box.add_child(WsUI.label("Uses the model's animation as it is. Pick \"Keys made here\" to animate it here instead.", 11, WsUI.C_DIM))
		return
	# the part
	var parts := _part_paths()
	var popts := []
	for p in parts:
		var tracked := _track_of(p) >= 0
		popts.append([("◆ " if tracked else "   ") + (p if p != "." else "(the whole model)"), p])
	var prow := WsUI.options(popts, _part, func(v): _pick_part(str(v)))
	_anim_box.add_child(WsUI.row("Part", prow))
	_anim_box.add_child(WsUI.label("Click a part in the view, or pick it here. ◆ = has keys in this animation.", 11, WsUI.C_DIM))
	var n := _look.part(_part)
	var pv := n.position if n else Vector3.ZERO
	var rv := n.rotation_degrees if n else Vector3.ZERO
	var sv := n.scale if n else Vector3.ONE
	var r1 := _vec_row("Position", pv, 0.01, func(v): _pose_edit("pos", v))
	var r2 := _vec_row("Turn (°)", rv, 0.5, func(v): _pose_edit("rot", v))
	var r3 := _vec_row("Size", sv, 0.01, func(v): _pose_edit("scl", v))
	_anim_box.add_child(r1)
	_anim_box.add_child(r2)
	_anim_box.add_child(r3)
	_pose_spins = r1.get_meta("spins") + r2.get_meta("spins") + r3.get_meta("spins")
	_anim_box.add_child(WsUI.check("Auto-key (changing the part keys it at the playhead)", _autokey, func(on): _autokey = on))
	var kb := HFlowContainer.new()
	kb.add_theme_constant_override("h_separation", int(WsUI.s(4)))
	kb.add_theme_constant_override("v_separation", int(WsUI.s(4)))
	_anim_box.add_child(kb)
	kb.add_child(WsUI.button("◆ Key (I)", key_now, 0, "Key the part's pose at the playhead"))
	kb.add_child(WsUI.button("✕ Key (Alt+I)", delete_key_now, 0, "Delete the part's key at the playhead"))
	kb.add_child(WsUI.button("◀ Key", func(): _jump_key(-1), 0, "Previous key (↓)"))
	kb.add_child(WsUI.button("Key ▶", func(): _jump_key(1), 0, "Next key (↑)"))
	kb.add_child(WsUI.button("Reset part", _reset_part, 0, "Put the part back how it was modelled (at the playhead)"))
	kb.add_child(WsUI.button("Remove part's keys", _remove_track, 0, "Stop animating this part in this animation"))
	var tools := HFlowContainer.new()
	tools.add_theme_constant_override("h_separation", int(WsUI.s(4)))
	_anim_box.add_child(tools)
	tools.add_child(WsUI.button("Match the ends", _match_ends, 0, "Make the last key the same as the first, so a loop doesn't jump"))
	tools.add_child(WsUI.button("Reverse", _reverse, 0, "Play the whole animation backwards"))
	tools.add_child(WsUI.button("Clear animation", _clear_slot, 0, "Delete every key in this animation"))


func _part_paths() -> Array:
	var out := ["."]
	if _look == null or _look.model == null:
		return out
	for n in _look.model.find_children("*", "Node3D", true, false):
		if n is Skeleton3D or n.get_parent() is Skeleton3D:
			continue
		out.append(str(_look.model.get_path_to(n)))
	return out


# ---------------------------------------------------------------- model picking
func _pick_model_file() -> void:
	WsUI.pick_file(self, "model", _model_file_chosen, "Choose a model for the %s" % ObjectStyle.KINDS[_kind].name.to_lower())


func _model_file_chosen(path: String) -> void:
	var res := Lib.bring_in(path, MODELS_DIR.path_join(_kind))
	if res == "":
		_status("Could not copy %s into the project." % path.get_file(), true)
		return
	_status("Importing %s…" % res.get_file())
	var ok: bool = await Lib.wait_for_import(PackedStringArray([res]))
	if not ok:
		_status("Godot hasn't finished importing %s yet; pick it again in a moment." % res.get_file(), true)
		return
	_set_model(Lib.model_scene(res))


func _pick_from_library() -> void:
	var props := PropLib.all()
	if props.is_empty():
		_status("The LIBRARY is empty. Add models there first (or use Model file…).", true)
		return
	var names := PackedStringArray()
	for p in props:
		names.append("%s  ·  %s" % [p.res.display_name, p.res.category])
	WsUI.choose(self, "Use a library model", names, func(picked: PackedStringArray):
		var i := names.find(picked[0])
		if i >= 0:
			var pd: PropData = props[i].res
			_set_model(pd.scene, pd.scale))


func _set_model(ps: PackedScene, s := 1.0) -> void:
	if ps == null:
		_status("That model couldn't be loaded.", true)
		return
	_change("model", func():
		var first := _st.model == null
		_st.model = ps
		_st.model_scale = Vector3.ONE * s
		if first:
			_st.model_offset = Vector3.ZERO
			_st.model_rotation = Vector3.ZERO)
	_rebuild_view()
	if _st.model_offset == Vector3.ZERO:
		_to_floor()
	_build_form()
	_status("Using %s. Line it up with the orange shapes, then SAVE." % ps.resource_path.get_file())


func _fit_to_solids() -> void:
	var solids: Array = ObjectStyle.SOLIDS.get(_kind, [])
	if solids.is_empty() or _look.model == null:
		_status("This one has no solid shapes to fit to; size it by eye.")
		return
	var want := AABB(solids[0][1] - solids[0][0] * 0.5, solids[0][0])
	for sd in solids:
		want = want.merge(AABB(sd[1] - sd[0] * 0.5, sd[0]))
	_look.model.transform = Transform3D(Basis.from_euler(_st.model_rotation * (PI / 180.0)), Vector3.ZERO)
	var have: AABB = Lib.measure(_look.model, true)
	if have.size.length() < 0.0001:
		return
	var k := minf(want.size.x / maxf(have.size.x, 0.001), minf(want.size.y / maxf(have.size.y, 0.001), want.size.z / maxf(have.size.z, 0.001)))
	if _kind == "hook" or _kind == "exit_gate":
		k = want.size.y / maxf(have.size.y, 0.001)
	_change("fit", func():
		_st.model_scale = Vector3.ONE * k
		_st.model_offset = want.get_center() - have.get_center() * k
		_st.model_offset.y = want.position.y - have.position.y * k)
	_look.model.transform = _st.model_transform()
	_build_form()
	_frame()


func _to_floor() -> void:
	if _look == null or _look.model == null:
		return
	_look.model.transform = _st.model_transform()
	var box: AABB = Lib.measure(_look.model, true)
	var off := _st.model_offset
	off.y -= box.position.y
	_change("floor", func(): _st.model_offset = off)
	_look.model.transform = _st.model_transform()
	_build_form()


# ---------------------------------------------------------------- editing
## Make a change (one undo step per kind of change in a row, so dragging a
## number is one step), then refresh the picture.
func _change(tag: String, cb: Callable) -> void:
	var now := Time.get_ticks_msec()
	if tag != _undo_tag or now - _undo_at > 900:
		_undo.append(_snapshot())
		if _undo.size() > 100:
			_undo.pop_front()
		_redo.clear()
	_undo_tag = tag
	_undo_at = now
	cb.call()
	_dirty = true
	if _look and _look.model:
		_look.model.transform = _st.model_transform()
	_show_now()
	_mark_save()


func _mark_save() -> void:
	for b in _form.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("SAVE"):
			(b as Button).text = "SAVE" + (" *" if _dirty else "")


func _snapshot() -> Dictionary:
	return {"model": _st.model, "off": _st.model_offset, "rot": _st.model_rotation, "scl": _st.model_scale,
		"hide": _st.hide_builtin, "anims": _st.anims.duplicate(true)}


func _restore(s: Dictionary) -> void:
	var model_changed: bool = s.model != _st.model
	_st.model = s.model
	_st.model_offset = s.off
	_st.model_rotation = s.rot
	_st.model_scale = s.scl
	_st.hide_builtin = s.hide
	_st.anims = s.anims.duplicate(true)
	_dirty = true
	if model_changed:
		_rebuild_view()
	elif _look and _look.model:
		_look.model.transform = _st.model_transform()
	_build_form()
	_show_now()


func undo() -> void:
	if _undo.is_empty():
		_status("Nothing to undo.")
		return
	_redo.append(_snapshot())
	_restore(_undo.pop_back())
	_undo_tag = ""
	_status("Undone.")


func redo() -> void:
	if _redo.is_empty():
		_status("Nothing to redo.")
		return
	_undo.append(_snapshot())
	_restore(_redo.pop_back())
	_undo_tag = ""
	_status("Redone.")


func _slot_data() -> Dictionary:
	if not _st.anims.has(_slot):
		_st.anims[_slot] = {"clip": "", "length": 1.0, "tracks": []}
	var d: Dictionary = _st.anims[_slot]
	if not d.has("tracks"):
		d.tracks = []
	if not d.has("length"):
		d.length = 1.0
	return d


func _track_of(path: String) -> int:
	var tracks: Array = _st.anim(_slot).get("tracks", [])
	for i in tracks.size():
		if str(tracks[i].node) == path:
			return i
	return -1


func _pose_edit(what: String, v: Vector3) -> void:
	if _syncing:
		return
	var n := _look.part(_part)
	if n == null:
		return
	match what:
		"pos":
			n.position = v
		"rot":
			n.rotation_degrees = v
		"scl":
			n.scale = v
	_update_hl()
	if _autokey:
		_set_key(_snapped_t(), "pose")


func key_now() -> void:
	if _look == null or _look.part(_part) == null or _slot == "":
		return
	_set_key(_snapped_t(), "key")
	_status("Keyed %s at %.2f s." % [_part if _part != "." else "the model", _snapped_t()])


func _set_key(at: float, tag: String) -> void:
	var n := _look.part(_part)
	var pose := [at, n.position, n.rotation_degrees, n.scale]
	_change(tag, func():
		var d := _slot_data()
		d.clip = ""
		var ti := _track_of(_part)
		if ti < 0:
			# a part's first key: also key how it was modelled at the start, so
			# it moves from there instead of jumping
			var rest: Transform3D = _look._rest.get(n, n.transform)
			var first := [[0.0, rest.origin, rest.basis.get_euler() * (180.0 / PI), rest.basis.get_scale()]]
			if _part == ".":
				first = [[0.0, _st.model_offset, _st.model_rotation, _st.model_scale]]
			d.tracks.append({"node": _part, "keys": first if at > 0.0001 else []})
			ti = d.tracks.size() - 1
		var keys: Array = d.tracks[ti].keys
		for i in keys.size():
			if absf(float(keys[i][0]) - at) < 0.5 / FPS:
				keys[i] = pose
				return
		keys.append(pose)
		keys.sort_custom(func(a, b): return float(a[0]) < float(b[0])))
	_update_keys_lbl()


func delete_key_now() -> void:
	var ti := _track_of(_part)
	if ti < 0:
		return
	var at := _snapped_t()
	var keys: Array = _st.anim(_slot).tracks[ti].keys
	for i in keys.size():
		if absf(float(keys[i][0]) - at) < 0.5 / FPS:
			_change("delkey", func():
				_slot_data().tracks[ti].keys.remove_at(i)
				if _slot_data().tracks[ti].keys.is_empty():
					_slot_data().tracks.remove_at(ti))
			_status("Deleted the key at %.2f s." % at)
			_build_form()
			return
	_status("No key of this part at %.2f s." % at)


func _reset_part() -> void:
	var n := _look.part(_part)
	if n == null:
		return
	if _part == ".":
		n.transform = _st.model_transform()
	else:
		n.transform = _look._rest.get(n, n.transform)
	_sync_pose()
	if _autokey and _track_of(_part) >= 0:
		_set_key(_snapped_t(), "reset")


func _remove_track() -> void:
	var ti := _track_of(_part)
	if ti < 0:
		_status("This part has no keys in this animation.")
		return
	_change("deltrack", func(): _slot_data().tracks.remove_at(ti))
	_reset_part()
	_build_form()


func _match_ends() -> void:
	var d := _st.anim(_slot)
	if d.is_empty():
		return
	_change("ends", func():
		var len := float(d.get("length", 1.0))
		for tr in _slot_data().tracks:
			var keys: Array = tr.keys
			if keys.is_empty():
				continue
			var last := [len, keys[0][1], keys[0][2], keys[0][3]]
			if absf(float(keys[keys.size() - 1][0]) - len) < 0.5 / FPS:
				keys[keys.size() - 1] = last
			else:
				keys.append(last))
	_status("The end matches the start now.")


func _reverse() -> void:
	var d := _st.anim(_slot)
	if d.is_empty():
		return
	_change("reverse", func():
		var len := float(_slot_data().get("length", 1.0))
		for tr in _slot_data().tracks:
			for k in tr.keys:
				k[0] = len - float(k[0])
			(tr.keys as Array).sort_custom(func(a, b): return float(a[0]) < float(b[0])))


func _clear_slot() -> void:
	WsUI.confirm(self, "Delete every key in \"%s\"?" % _slot.capitalize(), func():
		_change("clear", func(): _st.anims.erase(_slot))
		_look.reset_pose()
		_build_form())


func _test() -> void:
	if _dirty:
		_save()
	var maps := Lib.all_maps()
	if maps.is_empty():
		_status("There's no map to test on.", true)
		return
	Lib.play_test("-- --test-map=%s --seat=1" % str(maps[0].res.id))


# ---------------------------------------------------------------- time
func _snapped_t() -> float:
	return roundf(_t * FPS) / FPS


func seek(v: float) -> void:
	_t = clampf(v, 0.0, _st.length_of(_slot) if _slot != "" else 1.0)
	_show_now()
	_update_time_ui()


func _show_now() -> void:
	if _look == null or _look.model == null:
		return
	_look.reset_pose()
	if _slot != "" and not _st.anim(_slot).is_empty():
		_look.show_pose(_slot, _t)
	_sync_pose()
	_update_hl()


func _sync_pose() -> void:
	if _pose_spins.size() != 9 or _look == null:
		return
	var n := _look.part(_part)
	if n == null:
		return
	_syncing = true
	var vals := [n.position, n.rotation_degrees, n.scale]
	for i in 9:
		(_pose_spins[i] as SpinBox).set_value_no_signal(vals[i / 3][i % 3])
	_syncing = false


func _update_time_ui() -> void:
	if _time == null:
		return
	_syncing = true
	_time.max_value = _st.length_of(_slot) if _st and _slot != "" else 1.0
	_time.value = _t
	_syncing = false
	_time_lbl.text = "%.2f / %.2f s" % [_t, _time.max_value]
	_play_btn.text = "❚❚" if _playing else "▶"
	_update_keys_lbl()


func _update_keys_lbl() -> void:
	if _keys_lbl == null:
		return
	var ti := _track_of(_part)
	if _slot == "" or ti < 0:
		_keys_lbl.text = "No keys for this part yet: pose it and press I."
		return
	var times := []
	for k in _st.anim(_slot).tracks[ti].keys:
		var mark := "◆" if absf(float(k[0]) - _t) < 0.5 / FPS else "◇"
		times.append("%s %.2f" % [mark, float(k[0])])
	_keys_lbl.text = "Keys of %s:  %s" % [_part if _part != "." else "the whole model", "   ".join(times)]


func _toggle_play() -> void:
	_playing = not _playing and _slot != ""
	_update_time_ui()


func _process(delta: float) -> void:
	if not _playing or not is_visible_in_tree():
		return
	var len := _st.length_of(_slot)
	_t += delta
	if _t > len:
		_t = fmod(_t, len)
	_show_now()
	_update_time_ui()


func _jump_key(dir: int) -> void:
	var ti := _track_of(_part)
	var times := []
	if ti >= 0:
		for k in _st.anim(_slot).tracks[ti].keys:
			times.append(float(k[0]))
	else:
		for tr in _st.anim(_slot).get("tracks", []):
			for k in tr.keys:
				times.append(float(k[0]))
	times.sort()
	var at := _snapped_t()
	if dir > 0:
		for x in times:
			if x > at + 0.001:
				seek(x)
				return
	else:
		times.reverse()
		for x in times:
			if x < at - 0.001:
				seek(x)
				return


func _next_part(dir: int) -> void:
	var parts := _part_paths()
	var i := parts.find(_part)
	_pick_part(parts[wrapi(i + dir, 0, parts.size())])


# ---------------------------------------------------------------- keys
func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or not (ev is InputEventKey) or not ev.is_pressed():
		return
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit or fo is SpinBox:
		return
	var k := ev as InputEventKey
	var done := true
	if k.ctrl_pressed or k.meta_pressed:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_S:
				_save()
			_:
				done = false
	else:
		match k.keycode:
			KEY_I, KEY_K:
				if k.alt_pressed:
					delete_key_now()
				else:
					key_now()
			KEY_SPACE:
				_toggle_play()
			KEY_LEFT:
				seek(_snapped_t() - 1.0 / FPS)
			KEY_RIGHT:
				seek(_snapped_t() + 1.0 / FPS)
			KEY_UP:
				_jump_key(1)
			KEY_DOWN:
				_jump_key(-1)
			KEY_TAB:
				_next_part(-1 if k.shift_pressed else 1)
			KEY_F, KEY_HOME:
				_frame()
			_:
				done = false
	if done:
		get_viewport().set_input_as_handled()

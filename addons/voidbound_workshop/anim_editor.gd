@tool
extends VBoxContainer
## Workshop ANIMATIONS tab. Works like the animation views in Blender and Unity:
##   * a big 3D view of the character with its joints (click one to select it)
##   * R rotates the joint with the mouse (X / Y / Z to lock an axis), G moves the
##     body, I inserts a key, Space plays, arrows step frames / jump between keys
##   * a dope-sheet timeline: drag the playhead, drag keys to move them, right-click
##     a key for its menu; keys are coloured by how they blend into the next one
##   * smooth / linear / ease / step blending per key, and clean-up tools (smooth,
##     reduce keys, mirror, reverse, match loop ends) for hand-made and imported clips
##   * import animations from model files, choose which clip plays in each game state
## Shortcuts work while the mouse is over this tab (the "Shortcuts" button lists them).
## Clips are AnimClip .tres files in a chapter's anims/ folder.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const Defaults := preload("res://addons/voidbound_workshop/default_anims.gd")
const PreviewStage := preload("res://addons/voidbound_workshop/preview_stage.gd")

const FPS := 30.0
## What each game state looks like on the rig when testing it here.
const TEST := {
	"idle": ["idle", 0.0], "move": ["move", 2.3], "run": ["move", 4.5], "crouch": ["crouch", 0.0],
	"crouch_move": ["crouch", 1.1], "work": ["work", 0.0], "downed": ["downed", 0.5],
	"carried": ["carried", 0.0], "hooked": ["hooked", 0.0], "carry": ["carry", 3.0],
	"swing": ["idle", 0.0], "stunned": ["stunned", 0.0],
}
const INTERP_NAMES := [["Smooth", "smooth"], ["Linear", "linear"], ["Ease in/out", "ease"], ["Step (hold)", "step"]]
const INTERP_COLORS := {"smooth": Color(1.0, 0.8, 0.35), "linear": Color(0.5, 0.8, 1.0), "ease": Color(0.6, 1.0, 0.6), "step": Color(1.0, 0.5, 0.4)}
const AXIS_COLORS := [Color(1.0, 0.35, 0.35), Color(0.45, 1.0, 0.45), Color(0.4, 0.6, 1.0)]
const SHORTCUTS := [
	["Space", "Play / pause"],
	["I  or  K", "Insert a key (the whole pose) at the playhead"],
	["Alt+I", "Delete the key at the playhead"],
	["X  or  Delete", "Delete the selected key"],
	["← / →", "Previous / next frame"],
	["Shift+← / Shift+→", "Jump to the start / end"],
	["↑ / ↓", "Next / previous key"],
	["R  (or E)", "Rotate the selected joint with the mouse.  X / Y / Z lock an axis, click or Enter to confirm, right-click or Esc to cancel"],
	["G  (or W)", "Move the whole body (hips) with the mouse, same controls"],
	["Alt+R / Alt+G", "Clear the joint's rotation / clear the body offset"],
	["Tab / Shift+Tab", "Select the next / previous joint"],
	["M", "Mirror the pose (left ↔ right)"],
	["H  /  Shift+H", "Next / previous hand shape (relaxed, open, fist, grip, point, claw) on the selected joint's hand (both hands for body joints)"],
	["J", "Show / hide the finger joints"],
	["Ctrl+C / Ctrl+V", "Copy / paste the pose"],
	["Ctrl+Shift+V", "Paste the pose mirrored"],
	["Ctrl+Z / Ctrl+Shift+Z", "Undo / redo"],
	["Ctrl+S", "Save the clip"],
	["F  or  Home", "Frame the character"],
	["1 / 3 / 7", "Front / side / top view"],
	["Middle mouse, Alt+left or right mouse", "Orbit the view   ·   Shift+middle: pan   ·   wheel: zoom"],
	["Timeline", "Click / drag to scrub · drag a key to move it · right-click for the key menu · wheel steps frames"],
]

var ws     # workshop_screen.gd

# who
var _char: CharacterData = null
var _char_id := ""
var _model_path := ""
var rig: CharacterRig

# clip being edited (an editable copy; SAVE writes it back)
var clip: AnimClip = null
var _clip_path := ""
var _clip_dirty := false
var pose := {"_root": Vector3.ZERO}
var t := 0.0
var playing := false
var play_speed := 1.0
var autokey := true
var stretch_keys := true
var in_place := true
var selected_role := "r_arm"
var sel_key := -1
var _clipboard = null

# R / G with the mouse
var _modal := ""
var _modal_axis := ""
var _modal_start_pose := {}
var _modal_start_mouse := Vector2.ZERO

# undo / redo
var _undo: Array = []
var _redo: Array = []
var _last_edit := ""
var _last_edit_t := 0

# use in game
var _assign := {}
var _test_state := ""
var _swing_t := 0.0

# UI
var _stage: PreviewStage
var _overlay: JointOverlay
var _char_opt: OptionButton
var _clip_opt: OptionButton
var _info: Label
var _save_btn: Button
var _name_edit: LineEdit
var _joint_title: Label
var _role_opt: OptionButton
var _rot: Array = []            # [HSlider, SpinBox] x3
var _root_spins: Array = []
var _interp_opt: OptionButton
var _len_spin: SpinBox
var _frames_label: Label
var _loop_check: CheckBox
var _speed_spin: SpinBox
var _smooth_amt := 0.5
var _reduce_tol := 2.0
var _assign_box: VBoxContainer
var _test_opt: OptionButton
var _play_btn: Button
var _rec_btn: Button
var _frame_label: Label
var _sheet: DopeSheet
var _modal_label: Label
var _syncing := false
# hands
var show_fingers := true
var _hand_side := "both"          # both / l / r / auto
var _hand_shape := "relaxed"
var _hand_curl := 1.0
var _curl_slider: HSlider
var _shape_label: Label
var _finger_check: CheckBox


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", int(WsUI.s(6)))
	_build_toolbar()
	var vs := VSplitContainer.new()
	vs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(vs)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vs.add_child(body)
	_build_view(body)
	_build_inspector(body)
	_build_timeline(vs)
	_fill_characters()
	_refresh_clips()
	_update_clip_ui()
	_compact(self)


func on_shown() -> void:
	_fill_characters()
	if Defaults.missing() and FileAccess.file_exists(Defaults.DIR.get_base_dir().path_join("chapter.tres")):
		var n := Defaults.make_all(false)
		if n > 0:
			EditorInterface.get_resource_filesystem().scan()
			_status("Made %d default clips in %s (built from the game's own motion). Open one from the Clip list to edit it." % [n, Defaults.DIR])
	_refresh_clips()


func on_chapter_changed() -> void:
	_refresh_clips()


func _status(text: String, bad := false) -> void:
	if ws:
		ws.status(text, bad)


# ================================================================= layout
func _build_toolbar() -> void:
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", int(WsUI.s(6)))
	bar.add_theme_constant_override("v_separation", int(WsUI.s(6)))
	add_child(bar)
	bar.add_child(WsUI.label("Animate", 14, WsUI.C_DIM))
	_char_opt = OptionButton.new()
	_char_opt.focus_mode = Control.FOCUS_NONE
	_char_opt.custom_minimum_size.x = WsUI.s(170)
	_char_opt.clip_text = true
	_char_opt.item_selected.connect(_on_char_selected)
	bar.add_child(_char_opt)
	bar.add_child(WsUI.button("Model…", _pick_model_file, 0, "Animate a model that isn't a character yet"))
	bar.add_child(VSeparator.new())
	bar.add_child(WsUI.label("Clip", 14, WsUI.C_DIM))
	_clip_opt = OptionButton.new()
	_clip_opt.focus_mode = Control.FOCUS_NONE
	_clip_opt.custom_minimum_size.x = WsUI.s(190)
	_clip_opt.clip_text = true
	_clip_opt.item_selected.connect(_on_clip_picked)
	bar.add_child(_clip_opt)
	bar.add_child(WsUI.button("＋ New", _new_clip))
	bar.add_child(WsUI.button("Copy", _duplicate_clip))
	bar.add_child(WsUI.button("Delete", _delete_clip))
	var imp := MenuButton.new()
	imp.text = "Import ▾"
	imp.flat = false
	imp.focus_mode = Control.FOCUS_NONE
	imp.add_theme_font_size_override("font_size", WsUI.fs(15))
	imp.get_popup().add_item("From this model's own animations…", 0)
	imp.get_popup().add_item("From another model file…", 1)
	imp.get_popup().id_pressed.connect(_on_import)
	bar.add_child(imp)
	_save_btn = WsUI.button("SAVE", _save_clip, 0, "Save the clip (Ctrl+S)")
	bar.add_child(_save_btn)
	bar.add_child(WsUI.button("Keys ?", _show_shortcuts, 0, "Every shortcut"))
	_slim_row(bar)
	_info = WsUI.label("", 12, WsUI.C_DIM)
	_info.autowrap_mode = TextServer.AUTOWRAP_OFF
	_info.clip_text = true
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_info)


func _build_view(parent: Control) -> void:
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_stretch_ratio = 2.4
	holder.custom_minimum_size = WsUI.v2(Vector2(300, 240))
	holder.clip_contents = true
	parent.add_child(holder)
	_stage = PreviewStage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.clicked.connect(_on_stage_clicked)
	holder.add_child(_stage)
	_overlay = JointOverlay.new()
	_overlay.ed = self
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_overlay)
	var hint := WsUI.label("Click a joint · R rotate · G move body · I key · Space play · \"Shortcuts\" for the rest", 12, WsUI.C_TEXT)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.position = WsUI.v2(Vector2(10, 8))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", int(WsUI.s(4)))
	holder.add_child(hint)
	_modal_label = WsUI.label("", 16, WsUI.C_GOLD)
	_modal_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_modal_label.position = WsUI.v2(Vector2(10, 34))
	_modal_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_modal_label.add_theme_constant_override("outline_size", int(WsUI.s(5)))
	holder.add_child(_modal_label)


func _section(box: VBoxContainer, title: String) -> void:
	if box.get_child_count() > 0:
		box.add_child(HSeparator.new())
	box.add_child(WsUI.label(title, 14, WsUI.C_GOLD))


func _build_inspector(parent: Control) -> void:
	var right := WsUI.panel()
	right.custom_minimum_size.x = WsUI.s(220)
	parent.add_child(right)
	var rv := WsUI.vbox(5)
	right.add_child(WsUI.scroll(rv))
	# ---- joint
	_joint_title = WsUI.header("JOINT")
	rv.add_child(_joint_title)
	_role_opt = OptionButton.new()
	_role_opt.focus_mode = Control.FOCUS_NONE
	_role_opt.item_selected.connect(_on_role_picked)
	rv.add_child(WsUI.row("Joint", _role_opt, 70))
	for axis in 3:
		var h := WsUI.hbox(4)
		var l := WsUI.label(["X", "Y", "Z"][axis], 15, AXIS_COLORS[axis])
		l.custom_minimum_size.x = WsUI.s(18)
		l.tooltip_text = ["Bend forward / back", "Twist / turn", "Sideways"][axis]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(l)
		var sl := WsUI.slider(0, -180, 180, 0.5, _on_rot.bind(axis))
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size.x = WsUI.s(80)
		h.add_child(sl)
		var sp := WsUI.spin(0, -180, 180, 0.5, _on_rot.bind(axis))
		sp.custom_minimum_size.x = WsUI.s(86)
		sp.suffix = "°"
		h.add_child(sp)
		rv.add_child(h)
		_rot.append([sl, sp])
	var jb := HFlowContainer.new()
	jb.add_child(WsUI.button("Rotate", _modal_begin.bind("rotate"), 0, "Rotate the joint with the mouse (R)"))
	jb.add_child(WsUI.button("Clear", _reset_joint, 0, "Clear this joint (Alt+R)"))
	rv.add_child(jb)
	# ---- body
	_section(rv, "BODY OFFSET  (hips, metres)")
	var oh := WsUI.hbox(3)
	for axis in 3:
		var l2 := WsUI.label(["X", "Y", "Z"][axis], 14, AXIS_COLORS[axis])
		oh.add_child(l2)
		var sp2 := WsUI.spin(0, -3, 3, 0.01, _on_root.bind(axis))
		sp2.custom_minimum_size.x = WsUI.s(72)
		oh.add_child(sp2)
		_root_spins.append(sp2)
	rv.add_child(oh)
	var bb := HFlowContainer.new()
	bb.add_child(WsUI.button("Move", _modal_begin.bind("grab"), 0, "Move the body with the mouse (G)"))
	bb.add_child(WsUI.button("Clear", _reset_root, 0, "Clear the body offset (Alt+G)"))
	rv.add_child(bb)
	# ---- pose
	_section(rv, "POSE")
	var pg := GridContainer.new()
	pg.columns = 2
	rv.add_child(pg)
	pg.add_child(WsUI.expand(WsUI.button("Copy", _copy_pose, 0, "Copy the pose (Ctrl+C)")))
	pg.add_child(WsUI.expand(WsUI.button("Paste", _paste_pose.bind(false), 0, "Paste the pose (Ctrl+V)")))
	pg.add_child(WsUI.expand(WsUI.button("Paste ⇄", _paste_pose.bind(true), 0, "Paste mirrored (Ctrl+Shift+V)")))
	pg.add_child(WsUI.expand(WsUI.button("Mirror", _mirror_pose, 0, "Mirror left ↔ right (M)")))
	pg.add_child(WsUI.expand(WsUI.button("Rest", _reset_pose, 0, "Back to the rest pose")))
	# ---- hands
	_section(rv, "HANDS  (fingers)")
	rv.add_child(WsUI.row("Hand", WsUI.options([["Both hands", "both"], ["Left", "l"], ["Right", "r"], ["The selected joint's", "auto"]], _hand_side, _set_hand_side), 70))
	var hg := GridContainer.new()
	hg.columns = 3
	rv.add_child(hg)
	for shape in AnimClip.HAND_SHAPES:
		hg.add_child(WsUI.expand(WsUI.button(str(shape).capitalize(), _apply_hand.bind(str(shape)), 0, "Set the fingers to a %s hand (H cycles)" % shape)))
	var ch := WsUI.hbox(4)
	ch.add_child(WsUI.label("Curl", 13, WsUI.C_DIM))
	_curl_slider = WsUI.slider(_hand_curl, 0.0, 1.6, 0.05, _set_hand_curl)
	_curl_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_curl_slider.tooltip_text = "Bend the whole hand more or less (applies the last shape again, scaled)"
	ch.add_child(_curl_slider)
	rv.add_child(ch)
	_shape_label = WsUI.label("", 12, WsUI.C_DIM)
	rv.add_child(_shape_label)
	var fb := HFlowContainer.new()
	_finger_check = WsUI.check("Finger joints", show_fingers, _set_show_fingers)
	fb.add_child(_finger_check)
	fb.add_child(WsUI.button("Straighten", _clear_fingers, 0, "Straighten every finger on the chosen hand(s)"))
	rv.add_child(fb)
	rv.add_child(WsUI.label("Single finger joints are in the Joint list too (\"l index1\" = left index, knuckle). Shapes are keyed like any other change.", 11, WsUI.C_DIM))
	# ---- key
	_section(rv, "KEY")
	_interp_opt = WsUI.options(INTERP_NAMES, "smooth", _set_key_interp)
	_interp_opt.tooltip_text = "How this key blends into the next one.\nSmooth: curves through the keys.  Linear: straight, constant speed.\nEase in/out: slows into and out of the key.  Step: holds, then jumps."
	rv.add_child(WsUI.row("Blend to next", _interp_opt, 110))
	rv.add_child(WsUI.button("Set on all keys", _interp_all, 0, "Use this blend for every key"))
	# ---- clip
	_section(rv, "CLIP")
	_name_edit = WsUI.line("", _on_name, "clip name")
	rv.add_child(WsUI.row("Name", _name_edit, 110))
	_len_spin = WsUI.spin(1.0, 0.05, 120.0, 1.0 / FPS, _on_length)
	_len_spin.suffix = "s"
	rv.add_child(WsUI.row("Length", _len_spin, 110))
	_frames_label = WsUI.label("", 12, WsUI.C_DIM)
	rv.add_child(_frames_label)
	rv.add_child(WsUI.check("Stretch keys with length", stretch_keys, _set_stretch))
	_loop_check = WsUI.check("Loops", true, _on_loop)
	rv.add_child(_loop_check)
	_speed_spin = WsUI.spin(0.0, 0.0, 15.0, 0.1, _on_speed_ref)
	_speed_spin.suffix = "m/s"
	_speed_spin.tooltip_text = "For walk / run clips: the speed the clip was made for. In game it plays faster or slower to match. 0 = always normal speed."
	rv.add_child(WsUI.row("Made for speed", _speed_spin, 110))
	# ---- clean-up tools
	_section(rv, "CLEAN UP")
	var sh := WsUI.hbox(4)
	sh.add_child(WsUI.button("Smooth", _smooth_keys, 0, "Pull every key toward its neighbours (less jitter)"))
	var ss := WsUI.slider(_smooth_amt, 0.05, 1.0, 0.05, _set_smooth_amt)
	ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.tooltip_text = "How strongly"
	sh.add_child(ss)
	rv.add_child(sh)
	var rh := WsUI.hbox(4)
	rh.add_child(WsUI.button("Reduce", _reduce_keys, 0, "Remove keys the clip doesn't need (great after importing)"))
	var rs := WsUI.spin(_reduce_tol, 0.1, 30.0, 0.5, _set_reduce_tol)
	rs.suffix = "°"
	rs.tooltip_text = "How far a removed key may drift"
	rh.add_child(rs)
	rv.add_child(rh)
	var tg := GridContainer.new()
	tg.columns = 2
	rv.add_child(tg)
	tg.add_child(WsUI.expand(WsUI.button("Match ends", _match_ends, 0, "Make the last key the same as the first, so a loop doesn't pop")))
	tg.add_child(WsUI.expand(WsUI.button("Mirror clip", _mirror_clip)))
	tg.add_child(WsUI.expand(WsUI.button("Reverse", _reverse_clip)))
	tg.add_child(WsUI.expand(WsUI.check("In place", in_place, _set_in_place)))
	# ---- use in game
	_section(rv, "USE IN GAME")
	rv.add_child(WsUI.label("Which animation plays in each state for this character. Empty = the built-in procedural one.", 12, WsUI.C_DIM))
	_assign_box = WsUI.vbox(3)
	rv.add_child(_assign_box)
	var dg := HFlowContainer.new()
	dg.add_child(WsUI.button("Use defaults", _use_defaults, 0, "Every state with nothing chosen gets chapters/base/anims/default_<state>"))
	dg.add_child(WsUI.button("Rebuild defaults…", _ask_rebuild_defaults, 0, "Make the default clips again from the built-in motion (overwrites your edits to them)"))
	rv.add_child(dg)
	rv.add_child(WsUI.button("APPLY", _apply_assign, 0, "Save these choices into the character"))
	var th := WsUI.hbox(4)
	th.add_child(WsUI.label("Preview state", 13, WsUI.C_DIM))
	_test_opt = OptionButton.new()
	_test_opt.focus_mode = Control.FOCUS_NONE
	_test_opt.add_item("— editing —")
	_test_opt.set_item_metadata(0, "")
	for st in AnimClip.STATES:
		_test_opt.add_item(st)
		_test_opt.set_item_metadata(_test_opt.item_count - 1, st)
	_test_opt.item_selected.connect(_on_test_picked)
	th.add_child(WsUI.expand(_test_opt))
	rv.add_child(th)


func _build_timeline(parent: Control) -> void:
	var p := WsUI.panel()
	p.custom_minimum_size.y = WsUI.s(96)
	parent.add_child(p)
	var v := WsUI.vbox(3)
	p.add_child(v)
	var tb := HFlowContainer.new()
	tb.add_theme_constant_override("h_separation", int(WsUI.s(4)))
	v.add_child(tb)
	tb.add_child(WsUI.button("|◀", _go_start, 0, "Start (Shift+←)"))
	tb.add_child(WsUI.button("◀◆", _prev_key, 0, "Previous key (↓)"))
	_play_btn = WsUI.button("▶ Play", _toggle_play, 70, "Space")
	tb.add_child(_play_btn)
	tb.add_child(WsUI.button("◆▶", _next_key, 0, "Next key (↑)"))
	tb.add_child(WsUI.button("▶|", _go_end, 0, "End (Shift+→)"))
	tb.add_child(VSeparator.new())
	_rec_btn = Button.new()
	_rec_btn.toggle_mode = true
	_rec_btn.button_pressed = autokey
	_rec_btn.focus_mode = Control.FOCUS_NONE
	_rec_btn.custom_minimum_size = WsUI.v2(Vector2(0, 24))
	_rec_btn.add_theme_font_size_override("font_size", WsUI.fs(15))
	_rec_btn.tooltip_text = "Auto-key: every change you make is keyed at the playhead (like Blender's record button)"
	_rec_btn.toggled.connect(_set_autokey)
	tb.add_child(_rec_btn)
	tb.add_child(WsUI.button("◆ Key", _key_now, 0, "Key the pose at the playhead (I)"))
	tb.add_child(WsUI.button("✕ Key", _delete_key_at_playhead, 0, "Delete the key at the playhead (Alt+I)"))
	tb.add_child(VSeparator.new())
	_frame_label = WsUI.label("", 14, WsUI.C_TEXT)
	_frame_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_frame_label.custom_minimum_size.x = WsUI.s(150)
	tb.add_child(_frame_label)
	tb.add_child(WsUI.label("Speed", 13, WsUI.C_DIM))
	tb.add_child(WsUI.options([["0.25×", 0.25], ["0.5×", 0.5], ["1×", 1.0], ["2×", 2.0]], 1.0, _set_play_speed))
	_slim_row(tb)
	_sheet = DopeSheet.new()
	_sheet.ed = self
	_sheet.custom_minimum_size.y = WsUI.s(56)
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_sheet)
	_update_rec_btn()


# ================================================================= who
func _fill_characters() -> void:
	var keep := _char_id
	_char_opt.clear()
	_char_opt.add_item("Mannequin (no model)")
	_char_opt.set_item_metadata(0, "")
	for c in Lib.all_characters():
		_char_opt.add_item("%s  ·  %s" % [c.display_name, "killer" if c.is_killer() else "survivor"])
		_char_opt.set_item_metadata(_char_opt.item_count - 1, c.id)
		if c.id == keep:
			_char_opt.select(_char_opt.item_count - 1)
	if rig == null:
		var first := str(_char_opt.get_item_metadata(mini(1, _char_opt.item_count - 1)))
		select_character(first)


func select_character(id: String) -> void:
	for i in _char_opt.item_count:
		if str(_char_opt.get_item_metadata(i)) == id:
			_char_opt.select(i)
	_char_id = id
	_model_path = ""
	_char = _find_char(id)
	if _char:
		rig = _stage.show_character(_char)
	else:
		rig = _stage.show_model(null, 1.8, Color(0.6, 0.6, 0.65))
	_after_rig()


func _find_char(id: String) -> CharacterData:
	if id == "":
		return null
	for c in Lib.all_characters():
		if c.id == id:
			return c
	return null


func _on_char_selected(i: int) -> void:
	select_character(str(_char_opt.get_item_metadata(i)))


func _pick_model_file() -> void:
	WsUI.pick_file(self, "model", _open_model_file, "Open a model to animate")


func _open_model_file(path: String) -> void:
	var res := Lib.bring_in(path, _clip_chapter().path_join("models"))
	if res == "":
		_status("Could not copy %s into the project." % path.get_file(), true)
		return
	_status("Importing %s…" % res.get_file())
	var imported: bool = await Lib.wait_for_import(PackedStringArray([res]))
	if not imported:
		_status("%s is still importing; try again in a moment." % res.get_file(), true)
		return
	var src := Lib.model_scene(res)
	if src == null:
		_status("%s isn't a model." % res.get_file(), true)
		return
	_char = null
	_char_id = ""
	_model_path = res
	rig = _stage.show_model(Lib.fit_model(src, {"height": 1.8, "fit": true}), 1.8, Color(0.6, 0.6, 0.65))
	_after_rig()


func _after_rig() -> void:
	_stage.auto_turn = false
	rig.anims = {}
	rig.override_pose = pose
	var roles := rig.posable_roles()
	_role_opt.clear()
	for r in roles:
		_role_opt.add_item(r.replace("_", " "))
		_role_opt.set_item_metadata(_role_opt.item_count - 1, r)
	if not roles.has(selected_role) and not roles.is_empty():
		selected_role = roles[0]
	_select_role(selected_role)
	var who := _char.display_name if _char else (_model_path.get_file() if _model_path != "" else "the mannequin")
	var n_anims := rig.model_animations().size()
	if rig.skel:
		var n_fingers := roles.filter(func(r): return AnimClip.FINGER_ROLES.has(r)).size()
		_info.text = "%s: %d of %d body joints, %d of %d finger joints found%s." % [who, roles.size() - n_fingers, AnimClip.BODY_ROLES.size(), n_fingers, AnimClip.FINGER_ROLES.size(),
				(", %d animations inside the model (Import ▾)" % n_anims) if n_anims > 0 else ""]
	elif rig.model:
		_info.text = "%s has no skeleton, so it can't be animated." % who
	else:
		_info.text = "The mannequin (every joint, fingers too). Clips made on it play the same on real models."
	_load_assign()
	_set_test("")
	_test_opt.select(0)


# ================================================================= clips
## New clips go in the anims/ folder of the character's chapter.
func _anim_dir() -> String:
	return _clip_chapter().path_join("anims")


func _clip_chapter() -> String:
	var path := _char.resource_path if _char else ""
	for c in Lib.chapters():
		if path.begins_with(c[0] + "/"):
			return c[0]
	var fallback: String = ws.chapter_dir if ws else "res://chapters"
	return fallback


func _refresh_clips() -> void:
	if _clip_opt == null:
		return
	_clip_opt.clear()
	_clip_opt.add_item("— no clip: pick one or ＋ New —")
	_clip_opt.set_item_metadata(0, "")
	for e in Lib.all_clips():
		_clip_opt.add_item(e.label)
		_clip_opt.set_item_metadata(_clip_opt.item_count - 1, e.path)
		_clip_opt.set_item_tooltip(_clip_opt.item_count - 1, e.path)
		if e.path == _clip_path:
			_clip_opt.select(_clip_opt.item_count - 1)


func _on_clip_picked(i: int) -> void:
	var path := str(_clip_opt.get_item_metadata(i))
	if path == _clip_path or path == "":
		_refresh_clips()
		return
	if _clip_dirty:
		WsUI.confirm(self, "Discard the unsaved changes to \"%s\"?" % clip.display_name, _open_clip.bind(path))
		_refresh_clips()
	else:
		_open_clip(path)


func _open_clip(path: String) -> void:
	var src = load(path)
	if not (src is AnimClip):
		_status("Could not read clip %s" % path, true)
		return
	clip = (src as AnimClip).duplicate_clip()
	_clip_path = path
	_clip_dirty = false
	_undo.clear()
	_redo.clear()
	sel_key = -1
	_set_test("")
	_test_opt.select(0)
	seek(0.0)
	_update_clip_ui()
	_refresh_clips()


func _new_clip() -> void:
	WsUI.ask_text(self, "Name of the new clip", "idle", _make_clip)


func _make_clip(clip_name: String) -> void:
	var c := AnimClip.new()
	c.id = _unique_clip_id(AnimClip.slug(clip_name))
	c.display_name = clip_name
	c.length = 1.0
	c.loop = true
	c.set_key(0.0, pose)
	var path := _anim_dir().path_join(c.id + ".tres")
	if Lib.save(c, path) != OK:
		_status("Could not save %s" % path, true)
		return
	_open_clip(path)
	_status("New clip \"%s\". Pose the joints (R to rotate); with auto-key on every change is keyed at the playhead." % clip_name)


func _duplicate_clip() -> void:
	if clip == null:
		return
	WsUI.ask_text(self, "Name of the copy", clip.display_name + " copy", _do_duplicate)


func _do_duplicate(clip_name: String) -> void:
	var c := clip.duplicate_clip()
	c.id = _unique_clip_id(AnimClip.slug(clip_name))
	c.display_name = clip_name
	var path := _anim_dir().path_join(c.id + ".tres")
	if Lib.save(c, path) == OK:
		_open_clip(path)


func _delete_clip() -> void:
	if clip == null:
		return
	var users := Lib.users_of(_clip_path)
	var names := []
	for u in users:
		names.append(u.get_file())
	var extra := "" if names.is_empty() else "\nStill used by: %s (those states go back to procedural)." % ", ".join(names)
	WsUI.confirm(self, "Move the clip \"%s\" to the trash?%s" % [clip.display_name, extra], _do_delete_clip)


func _do_delete_clip() -> void:
	if Lib.trash(_clip_path) != OK:
		_status("Could not move %s to the trash." % _clip_path, true)
		return
	EditorInterface.get_resource_filesystem().scan()
	clip = null
	_clip_path = ""
	_clip_dirty = false
	_status("Clip moved to the trash.")
	_update_clip_ui()
	_refresh_clips()


func _unique_clip_id(base: String) -> String:
	if base == "":
		base = "clip"
	var id := base
	var n := 2
	while FileAccess.file_exists(_anim_dir().path_join(id + ".tres")):
		id = "%s_%d" % [base, n]
		n += 1
	return id


func _save_clip() -> void:
	if clip == null:
		_status("Make or pick a clip first (＋ New in the bar).", true)
		return
	if not _write_clip():
		_status("Could not save the clip.", true)
		return
	_update_clip_ui()
	_refresh_clips()
	_status("Saved %s (%d keys, %d frames). Characters using it get the new version." % [_clip_path, clip.keys.size(), _frames()])


## Copy the edited clip into the real resource (the one characters point at) and save it.
func _write_clip() -> bool:
	if clip == null or _clip_path == "":
		return false
	var real = load(_clip_path)
	if not (real is AnimClip):
		real = AnimClip.new()
	(real as AnimClip).from_dict(clip.to_dict())
	if Lib.save(real, _clip_path) != OK:
		return false
	_clip_dirty = false
	return true


func _update_clip_ui() -> void:
	if _len_spin == null:
		return
	_syncing = true
	var has := clip != null
	_len_spin.editable = has
	_speed_spin.editable = has
	_name_edit.editable = has
	_loop_check.disabled = not has
	if has:
		_len_spin.set_value_no_signal(clip.length)
		_speed_spin.set_value_no_signal(clip.speed_ref)
		_loop_check.set_pressed_no_signal(clip.loop)
		_name_edit.text = clip.display_name
		_frames_label.text = "%d frames at %d fps · %d keys" % [_frames(), int(FPS), clip.keys.size()]
	else:
		_name_edit.text = ""
		_frames_label.text = "No clip open."
	_save_btn.text = "SAVE CLIP ●" if _clip_dirty else "SAVE CLIP"
	_syncing = false
	_sync_time()
	_sync_key_ui()


func _mark() -> void:
	_clip_dirty = true
	if _save_btn:
		_save_btn.text = "SAVE CLIP ●"
	if clip and _frames_label:
		_frames_label.text = "%d frames at %d fps · %d keys" % [_frames(), int(FPS), clip.keys.size()]
	if _sheet:
		_sheet.queue_redraw()


func _frames() -> int:
	return int(round((clip.length if clip else 1.0) * FPS))


func _on_length(v: float) -> void:
	if _syncing or clip == null:
		return
	_snap("length")
	if stretch_keys:
		clip.retime(v)
	else:
		clip.length = maxf(v, 0.05)
	seek(minf(t, clip.length))
	_mark()


func _on_loop(on: bool) -> void:
	if _syncing or clip == null:
		return
	_snap()
	clip.loop = on
	_mark()


func _on_speed_ref(v: float) -> void:
	if _syncing or clip == null:
		return
	clip.speed_ref = v
	_mark()


func _on_name(text: String) -> void:
	if _syncing or clip == null:
		return
	clip.display_name = text
	_mark()


func _set_stretch(on: bool) -> void:
	stretch_keys = on


func _set_in_place(on: bool) -> void:
	in_place = on


func _set_play_speed(v) -> void:
	play_speed = float(v)


func _set_autokey(on: bool) -> void:
	autokey = on
	_update_rec_btn()


func _update_rec_btn() -> void:
	if _rec_btn == null:
		return
	_rec_btn.text = "●  Auto-key ON" if autokey else "○  Auto-key off"
	_rec_btn.add_theme_color_override("font_color", WsUI.C_RED if autokey else WsUI.C_DIM)
	_rec_btn.add_theme_color_override("font_pressed_color", Color(1, 0.35, 0.35))


# ================================================================= import
func _on_import(id: int) -> void:
	if id == 0:
		_import_from_rig()
	else:
		_import_from_file()


func _import_from_rig() -> void:
	if rig == null or rig.model_animations().is_empty():
		_status("This model has no animations inside it. Try \"From another model file\".", true)
		return
	WsUI.choose(self, "Animations to import (ctrl-click for several)", rig.model_animations(), _bake_from.bind(rig), true)


func _import_from_file() -> void:
	WsUI.pick_file(self, "model", _import_file_chosen, "A model file with animations (.glb .gltf .fbx .blend .dae)")


func _import_file_chosen(path: String) -> void:
	var res := Lib.bring_in(path, _anim_dir().path_join("sources"))
	if res == "":
		_status("Could not copy %s into the project." % path.get_file(), true)
		return
	_status("Importing %s…" % res.get_file())
	var imported: bool = await Lib.wait_for_import(PackedStringArray([res]))
	if not imported:
		_status("%s is still importing; try again in a moment." % res.get_file(), true)
		return
	var ps := Lib.model_scene(res)
	if ps == null:
		_status("Could not read %s" % res.get_file(), true)
		return
	var tmp := CharacterRig.new()
	tmp.visible = false
	_stage.world.add_child(tmp)
	tmp.setup(ps, 1.8, Color.GRAY)
	var names := tmp.model_animations()
	if names.is_empty() or tmp.skel == null:
		_status("%s has no animations (or no skeleton)." % path.get_file(), true)
		tmp.queue_free()
		return
	WsUI.choose(self, "Animations in %s" % path.get_file(), names, _bake_and_free.bind(tmp), true)


func _bake_and_free(names: PackedStringArray, src: CharacterRig) -> void:
	_bake_from(names, src)
	src.queue_free()


func _bake_from(names: PackedStringArray, src: CharacterRig) -> void:
	var made := []
	for n in names:
		var c := src.bake_model_animation(n, FPS, in_place)
		if c == null:
			continue
		c.id = _unique_clip_id(c.id)
		var path := _anim_dir().path_join(c.id + ".tres")
		if Lib.save(c, path) == OK:
			made.append(path)
	if made.is_empty():
		_status("Nothing imported.", true)
		return
	_status("Imported %d clip(s) into %s. Tip: CLEAN UP › Reduce keys makes them easier to edit." % [made.size(), _anim_dir()])
	_refresh_clips()
	_open_clip(made[0])
	_fill_assign_ui()


# ================================================================= joints & pose
func _on_role_picked(i: int) -> void:
	_select_role(str(_role_opt.get_item_metadata(i)))


func _select_role(r: String) -> void:
	selected_role = r
	for i in _role_opt.item_count:
		if str(_role_opt.get_item_metadata(i)) == r:
			_role_opt.select(i)
	if _joint_title:
		_joint_title.text = "JOINT: " + r.replace("_", " ").to_upper()
	_sync_sliders()


func _cycle_joint(dir: int) -> void:
	if rig == null:
		return
	var roles := visible_roles()
	if roles.is_empty():
		return
	var i := roles.find(selected_role)
	_select_role(roles[posmod(i + dir, roles.size())])


func _on_stage_clicked(pos: Vector2) -> void:
	if rig == null or _modal != "":
		return
	var best := ""
	var bd := WsUI.s(28)
	for r in visible_roles():
		var sp = _stage.to_screen(rig.role_position(r))
		if sp == null:
			continue
		var d: float = (sp as Vector2).distance_to(pos)
		if AnimClip.FINGER_ROLES.has(r):
			d *= 1.6          # a finger only wins when you click right on it
		if d < bd:
			bd = d
			best = r
	if best != "":
		_select_role(best)


func _on_rot(v: float, axis: int) -> void:
	if _syncing:
		return
	_snap("rot:%s:%d" % [selected_role, axis])
	var e := _euler(selected_role)
	e[axis] = v
	pose[selected_role] = Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
	_after_pose_change()


func _on_root(v: float, axis: int) -> void:
	if _syncing:
		return
	_snap("root:%d" % axis)
	var r: Vector3 = pose.get("_root", Vector3.ZERO)
	r[axis] = v
	pose["_root"] = r
	_after_pose_change()


func _euler(role: String) -> Vector3:
	var q: Quaternion = pose.get(role, Quaternion.IDENTITY)
	var e := q.get_euler()
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


## A pose edit happened: show it, and key it when auto-key is on.
func _after_pose_change() -> void:
	if _test_state != "":
		_set_test("")
		_test_opt.select(0)
	if autokey and clip:
		sel_key = clip.set_key(_snapped_t(), pose)
		_mark()
	_apply_pose()
	_sync_sliders()
	_sync_time()
	_sync_key_ui()


func _apply_pose() -> void:
	if rig and _test_state == "":
		rig.override_pose = pose
	if _overlay:
		_overlay.queue_redraw()


func _sync_sliders() -> void:
	if _rot.is_empty():
		return
	_syncing = true
	var e := _euler(selected_role)
	for axis in 3:
		(_rot[axis][0] as HSlider).set_value_no_signal(e[axis])
		(_rot[axis][1] as SpinBox).set_value_no_signal(snappedf(e[axis], 0.5))
	var r: Vector3 = pose.get("_root", Vector3.ZERO)
	for axis in 3:
		(_root_spins[axis] as SpinBox).set_value_no_signal(r[axis])
	_syncing = false


func _reset_joint() -> void:
	_snap()
	pose.erase(selected_role)
	_after_pose_change()


func _reset_root() -> void:
	_snap()
	pose["_root"] = Vector3.ZERO
	_after_pose_change()


func _reset_pose() -> void:
	_snap()
	pose = {"_root": Vector3.ZERO}
	_after_pose_change()


func _copy_pose() -> void:
	_clipboard = pose.duplicate()
	_status("Pose copied.")


func _paste_pose(mirrored: bool) -> void:
	if not (_clipboard is Dictionary):
		_status("Copy a pose first (Ctrl+C).", true)
		return
	_snap()
	if mirrored:
		pose = AnimClip.mirror_pose(_clipboard)
	else:
		pose = (_clipboard as Dictionary).duplicate()
	_after_pose_change()


func _mirror_pose() -> void:
	_snap()
	pose = AnimClip.mirror_pose(pose)
	_after_pose_change()


## A joint's total rotation in actor space (its parents' rotations included).
func _total(p: Dictionary, role: String) -> Quaternion:
	if role == "":
		return Quaternion.IDENTITY
	return _total(p, AnimClip.PARENT[role]) * (p.get(role, Quaternion.IDENTITY) as Quaternion)


# ================================================================= R / G with the mouse
func _modal_begin(kind: String) -> void:
	if rig == null or (rig.skel == null and rig.model != null):
		return
	if kind == "rotate" and not rig.posable_roles().has(selected_role):
		_status("Click a joint first.", true)
		return
	playing = false
	_snap()
	_modal = kind
	_modal_axis = ""
	_modal_start_pose = pose.duplicate()
	_modal_start_mouse = _stage.get_local_mouse_position()
	_modal_update()


func _modal_input(ev: InputEvent) -> bool:
	if ev is InputEventMouseMotion:
		_modal_update()
		return true
	if ev is InputEventMouseButton and ev.is_pressed():
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_modal_end(true)
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_modal_end(false)
			return true
		return false
	if ev is InputEventKey and ev.is_pressed() and not ev.is_echo():
		match (ev as InputEventKey).keycode:
			KEY_X:
				_modal_axis = "" if _modal_axis == "x" else "x"
			KEY_Y:
				_modal_axis = "" if _modal_axis == "y" else "y"
			KEY_Z:
				_modal_axis = "" if _modal_axis == "z" else "z"
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_modal_end(true)
				return true
			KEY_ESCAPE:
				_modal_end(false)
				return true
		_modal_update()
		return true
	return false


func _modal_update() -> void:
	var m := _stage.get_local_mouse_position()
	var p := _modal_start_pose.duplicate()
	var cam := _stage.cam
	var to_actor := rig.global_basis.inverse()
	var axis_name: String = {"": "view", "x": "X", "y": "Y", "z": "Z"}[_modal_axis]
	if _modal == "rotate":
		var piv = _stage.to_screen(rig.role_position(selected_role))
		var pivot: Vector2 = piv if piv != null else _stage.size * 0.5
		var ang := (m - pivot).angle() - (_modal_start_mouse - pivot).angle()
		var axis := Vector3.BACK
		var angle := 0.0
		if _modal_axis == "":
			axis = (to_actor * cam.global_basis.z).normalized()
			angle = -ang
		else:
			axis = {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}[_modal_axis]
			var facing := (rig.global_basis * axis).dot(cam.global_basis.z)
			angle = -ang * (1.0 if facing >= 0.0 else -1.0)
			if absf(facing) < 0.15:
				angle = (m.x - _modal_start_mouse.x) * 0.01
		var q_old: Quaternion = p.get(selected_role, Quaternion.IDENTITY)
		var parent_tot := _total(p, AnimClip.PARENT[selected_role])
		var spin := Quaternion(axis, angle)
		p[selected_role] = (parent_tot.inverse() * spin * parent_tot * q_old).normalized()
		_modal_label.text = "Rotate %s  %+.1f°   axis: %s   ·  X / Y / Z lock  ·  click / Enter: OK  ·  right-click / Esc: cancel" % [selected_role.replace("_", " "), rad_to_deg(angle), axis_name]
	else:
		var d := m - _modal_start_mouse
		var dist := cam.global_position.distance_to(rig.global_position + Vector3.UP)
		var k := dist * 0.0016 / WsUI.s(1.0)
		var world := (cam.global_basis.x * d.x - cam.global_basis.y * d.y) * k
		var dv := to_actor * world
		match _modal_axis:
			"x":
				dv = Vector3(dv.x, 0, 0)
			"y":
				dv = Vector3(0, -d.y * k, 0)
			"z":
				dv = Vector3(0, 0, dv.z)
		var start: Vector3 = _modal_start_pose.get("_root", Vector3.ZERO)
		p["_root"] = start + dv
		_modal_label.text = "Move body  %.2f, %.2f, %.2f m   axis: %s   ·  X / Y / Z lock  ·  click / Enter: OK  ·  right-click / Esc: cancel" % [dv.x, dv.y, dv.z, axis_name]
	pose = p
	_apply_pose()
	_sync_sliders()


func _modal_end(confirm: bool) -> void:
	if not confirm:
		pose = _modal_start_pose
		if not _undo.is_empty():
			_undo.pop_back()
		_apply_pose()
		_sync_sliders()
	_modal = ""
	_modal_label.text = ""
	if confirm:
		_after_pose_change()


# ================================================================= time & keys
func _snapped_t() -> float:
	return clampf(snappedf(t, 1.0 / FPS), 0.0, clip.length if clip else 1.0)


func seek(v: float) -> void:
	var length := clip.length if clip else 1.0
	t = clampf(snappedf(v, 1.0 / FPS), 0.0, length)
	if clip and not clip.keys.is_empty():
		pose = clip.sample(t)
		_apply_pose()
	_sync_time()
	_sync_sliders()
	_sync_key_ui()


func scrub_to(v: float) -> void:
	playing = false
	sel_key = -1
	seek(v)


func step_frame(n: int) -> void:
	playing = false
	seek(_snapped_t() + n / FPS)


func _go_start() -> void:
	playing = false
	seek(0.0)


func _go_end() -> void:
	playing = false
	seek(clip.length if clip else 0.0)


func _sync_time() -> void:
	if _frame_label == null:
		return
	var f := int(round(t * FPS))
	var on_key := clip != null and clip.key_index_at(t, 0.5 / FPS) >= 0
	_frame_label.text = "Frame %d / %d   %.2f s%s" % [f, _frames(), t, "   ◆" if on_key else ""]
	_play_btn.text = "❚❚  Pause" if playing else "▶  Play"
	_sheet.queue_redraw()


func _sync_key_ui() -> void:
	if _interp_opt == null:
		return
	var i := _key_for_interp()
	_interp_opt.disabled = i < 0
	if i >= 0:
		var mode := str(clip.keys[i].get("i", "smooth"))
		for j in INTERP_NAMES.size():
			if INTERP_NAMES[j][1] == mode:
				_interp_opt.select(j)


## The selected key, or the key under the playhead.
func _key_for_interp() -> int:
	if clip == null:
		return -1
	if sel_key >= 0 and sel_key < clip.keys.size():
		return sel_key
	return clip.key_index_at(t, 0.5 / FPS)


func _toggle_play() -> void:
	if _modal != "":
		return
	playing = not playing and clip != null and not clip.keys.is_empty()
	_sync_time()


func _key_now() -> void:
	if clip == null:
		_status("Make or pick a clip first (＋ New in the bar).", true)
		return
	_snap()
	sel_key = clip.set_key(_snapped_t(), pose)
	_mark()
	_sync_time()
	_sync_key_ui()


func _delete_key_at_playhead() -> void:
	if clip == null:
		return
	var i := clip.key_index_at(t, 0.5 / FPS)
	if i < 0:
		_status("There's no key under the playhead.")
		return
	_snap()
	clip.remove_key(i)
	sel_key = -1
	_mark()
	seek(t)


func _delete_sel_key() -> void:
	if clip == null:
		return
	var i := sel_key if sel_key >= 0 else clip.key_index_at(t, 0.5 / FPS)
	if i < 0 or i >= clip.keys.size():
		return
	_snap()
	clip.remove_key(i)
	sel_key = -1
	_mark()
	seek(t)


func _prev_key() -> void:
	if clip == null:
		return
	var best := -1
	for i in clip.keys.size():
		if clip.keys[i].t < t - 0.001:
			best = i
	if best >= 0:
		select_key(best)


func _next_key() -> void:
	if clip == null:
		return
	for i in clip.keys.size():
		if clip.keys[i].t > t + 0.001:
			select_key(i)
			return


func select_key(i: int) -> void:
	if clip == null or i < 0 or i >= clip.keys.size():
		return
	playing = false
	seek(clip.keys[i].t)
	sel_key = i
	_sync_key_ui()
	_sheet.queue_redraw()


func key_move_begin() -> void:
	_snap()


func move_key_to(i: int, new_t: float) -> int:
	if clip == null:
		return i
	var j := clip.move_key(i, snappedf(new_t, 1.0 / FPS))
	sel_key = j
	if j >= 0:
		t = clip.keys[j].t
	_mark()
	_sync_time()
	return j


func insert_key_at(at: float) -> void:
	if clip == null:
		return
	seek(at)
	_key_now()


func paste_key_at(at: float) -> void:
	if clip == null or not (_clipboard is Dictionary):
		_status("Copy a pose first (Ctrl+C).", true)
		return
	_snap()
	seek(at)
	pose = (_clipboard as Dictionary).duplicate()
	sel_key = clip.set_key(_snapped_t(), pose)
	_mark()
	_apply_pose()
	_sync_sliders()


func copy_key(i: int) -> void:
	if clip and i >= 0:
		_clipboard = clip.pose_of_key(i)
		_status("Key pose copied.")


func set_key_interp_at(i: int, mode: String) -> void:
	if clip == null or i < 0:
		return
	_snap()
	clip.set_interp(i, mode)
	_mark()
	_sync_key_ui()


func _set_key_interp(v) -> void:
	var i := _key_for_interp()
	if i < 0:
		return
	set_key_interp_at(i, str(v))


func _interp_all() -> void:
	if clip == null:
		return
	_snap()
	clip.set_all_interp(str(_interp_opt.get_item_metadata(_interp_opt.selected)))
	_mark()


# ---- clean-up tools
func _set_smooth_amt(v: float) -> void:
	_smooth_amt = v


func _set_reduce_tol(v: float) -> void:
	_reduce_tol = v


func _smooth_keys() -> void:
	if clip == null or clip.keys.size() < 3:
		_status("Smoothing needs at least 3 keys.", true)
		return
	_snap()
	clip.smooth_keys(_smooth_amt)
	_mark()
	seek(t)
	_status("Smoothed %d keys." % clip.keys.size())


func _reduce_keys() -> void:
	if clip == null:
		return
	_snap()
	var before := clip.keys.size()
	var n := clip.reduce_keys(_reduce_tol)
	sel_key = -1
	_mark()
	seek(t)
	_status("Removed %d of %d keys (kept %d)." % [n, before, clip.keys.size()])


func _match_ends() -> void:
	if clip == null:
		return
	_snap()
	clip.match_ends()
	_mark()
	seek(t)
	_status("The last key now matches the first.")


func _mirror_clip() -> void:
	if clip == null:
		return
	_snap()
	clip.mirror_clip()
	_mark()
	seek(t)


func _reverse_clip() -> void:
	if clip == null:
		return
	_snap()
	clip.reverse_clip()
	sel_key = -1
	_mark()
	seek(t)


# ================================================================= undo
## Remember the state before an edit. Edits with the same tag close together
## (dragging a slider) share one undo step.
func _snap(tag := "") -> void:
	var now := Time.get_ticks_msec()
	if tag != "" and tag == _last_edit and now - _last_edit_t < 800:
		_last_edit_t = now
		return
	_last_edit = tag
	_last_edit_t = now
	_undo.append(_state())
	if _undo.size() > 150:
		_undo.pop_front()
	_redo.clear()


func _state() -> Dictionary:
	return {"clip": clip.to_dict() if clip else {}, "pose": pose.duplicate(), "sel": sel_key, "t": t}


func _restore(st: Dictionary) -> void:
	if clip and not (st.clip as Dictionary).is_empty():
		clip.from_dict(st.clip)
	pose = (st.pose as Dictionary).duplicate()
	sel_key = int(st.sel)
	t = float(st.t)
	_last_edit = ""
	_apply_pose()
	_sync_sliders()
	_update_clip_ui()
	_mark()


func undo() -> void:
	if _undo.is_empty():
		_status("Nothing to undo.")
		return
	_redo.append(_state())
	_restore(_undo.pop_back())
	_status("Undo.")


func redo() -> void:
	if _redo.is_empty():
		_status("Nothing to redo.")
		return
	_undo.append(_state())
	_restore(_redo.pop_back())
	_status("Redo.")


# ================================================================= compact layout
## A toolbar row: one line high. Short labels never wrap (they were wrapping one
## letter per line, which made the whole row, and every button in it, very tall).
func _slim_row(row: Container) -> void:
	for ch in row.get_children():
		if not (ch is Control):
			continue
		var c := ch as Control
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if c is Label:
			(c as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		elif c is Button:
			c.custom_minimum_size.y = WsUI.s(24)
		elif c is VSeparator:
			c.custom_minimum_size.y = WsUI.s(20)


## The animation tab packs a lot in, so its controls are smaller than the rest of
## the Workshop's: shorter buttons, smaller text, tighter spacing.
const COMPACT := 0.72


func _compact(n: Node) -> void:
	if n is Control and not (n is JointOverlay or n is DopeSheet) and not n.has_meta("vb_compact"):
		n.set_meta("vb_compact", true)
		_compact_one(n as Control)
	for ch in n.get_children():
		_compact(ch)


func _compact_one(c: Control) -> void:
	# in a row, keep things their own height (an HFlow row otherwise stretches every
	# button to its tallest item) and keep short labels on one line
	var par := c.get_parent()
	if par is HFlowContainer or par is HBoxContainer:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if c is Label and (c as Label).text.length() < 24:
			(c as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	if c is ScrollContainer:
		# don't let a wide row push the panel off screen: scroll sideways instead
		(c as ScrollContainer).horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	for prop in ["separation", "h_separation", "v_separation"]:
		if c.has_theme_constant_override(prop):
			c.add_theme_constant_override(prop, maxi(1, int(c.get_theme_constant(prop) * 0.6)))
	if c is BoxContainer and not c.has_theme_constant_override("separation"):
		c.add_theme_constant_override("separation", int(WsUI.s(3)))
	if c is Button or c is Label or c is LineEdit:
		c.add_theme_font_size_override("font_size", maxi(WsUI.fs(10), int(c.get_theme_font_size("font_size") * COMPACT)))
	if c is OptionButton:
		(c as OptionButton).get_popup().add_theme_font_size_override("font_size", WsUI.fs(12))
	elif c is MenuButton:
		(c as MenuButton).get_popup().add_theme_font_size_override("font_size", WsUI.fs(12))
	if c is Button:
		var b := c as Button
		b.custom_minimum_size = Vector2(b.custom_minimum_size.x * COMPACT, WsUI.s(22))
		# a long label may not force the panel wider: trim it (full text in the tooltip)
		if not (b is OptionButton) and b.text.length() > 0:
			var f := b.get_theme_font("font")
			var w := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x + WsUI.s(14)
			if w > WsUI.s(150):
				if b.tooltip_text == "":
					b.tooltip_text = b.text
				b.clip_text = true
				b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, WsUI.s(150))
	elif c is SpinBox:
		var sb := c as SpinBox
		sb.custom_minimum_size.x *= COMPACT
		sb.get_line_edit().add_theme_font_size_override("font_size", WsUI.fs(12))
		sb.get_line_edit().add_theme_constant_override("minimum_character_width", 0)
	elif c is LineEdit:
		c.custom_minimum_size.y = WsUI.s(22)
	elif c is HSlider:
		c.custom_minimum_size.x *= COMPACT
	elif c is GridContainer:
		c.add_theme_constant_override("h_separation", int(WsUI.s(3)))
		c.add_theme_constant_override("v_separation", int(WsUI.s(3)))
	elif c is PanelContainer:
		var st := c.get_theme_stylebox("panel")
		if st is StyleBoxFlat:
			var sb2 := (st as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb2.content_margin_left = WsUI.s(6)
			sb2.content_margin_right = WsUI.s(6)
			sb2.content_margin_top = WsUI.s(5)
			sb2.content_margin_bottom = WsUI.s(5)
			c.add_theme_stylebox_override("panel", sb2)


# ================================================================= hands
## The joints shown and clickable (finger joints can be hidden).
func visible_roles() -> Array:
	if rig == null:
		return []
	var roles := rig.posable_roles()
	if show_fingers:
		return roles
	return roles.filter(func(r): return not AnimClip.FINGER_ROLES.has(r) or r == selected_role)


func _set_show_fingers(on: bool) -> void:
	show_fingers = on
	if _finger_check:
		_finger_check.set_pressed_no_signal(on)
	if not on and AnimClip.FINGER_ROLES.has(selected_role):
		_select_role(selected_role.substr(0, 1) + "_hand")
	if _overlay:
		_overlay.queue_redraw()


func _set_hand_side(v) -> void:
	_hand_side = str(v)


## Which hands the hand tools work on.
func _hand_sides() -> Array:
	match _hand_side:
		"l":
			return ["l"]
		"r":
			return ["r"]
		"auto":
			if selected_role.begins_with("l_"):
				return ["l"]
			if selected_role.begins_with("r_"):
				return ["r"]
	return ["l", "r"]


func _apply_hand(shape: String) -> void:
	_hand_shape = shape
	_hand_curl = 1.0
	if _curl_slider:
		_curl_slider.set_value_no_signal(1.0)
	_snap()
	_put_hand()


func _set_hand_curl(v: float) -> void:
	_hand_curl = v
	_snap("curl")
	_put_hand()


func _erase_fingers(side: String) -> void:
	for f in AnimClip.FINGERS:
		for j in 3:
			pose.erase("%s_%s%d" % [side, f, j + 1])


func _put_hand() -> void:
	var names := []
	for side in _hand_sides():
		_erase_fingers(side)
		pose.merge(AnimClip.hand_pose(_hand_shape, side, _hand_curl), true)
		names.append("left" if side == "l" else "right")
	if _shape_label:
		_shape_label.text = "%s hand, curl %d%%  (%s)" % [_hand_shape.capitalize(), roundi(_hand_curl * 100.0), ", ".join(names)]
	_after_pose_change()


func _clear_fingers() -> void:
	_snap()
	for side in _hand_sides():
		_erase_fingers(side)
	_after_pose_change()


func _cycle_hand(dir: int) -> void:
	var shapes: Array = AnimClip.HAND_SHAPES.keys()
	var i := shapes.find(_hand_shape)
	var keep := _hand_side
	if _hand_side == "both" and not (selected_role in ["hips", "spine", "chest", "head"]):
		_hand_side = "auto"
	_apply_hand(str(shapes[posmod(i + dir, shapes.size())]))
	_hand_side = keep


# ================================================================= default clips
func _use_defaults() -> void:
	if _char == null:
		_status("Pick a character in the bar above first.", true)
		return
	if Defaults.missing():
		Defaults.make_all(false)
		EditorInterface.get_resource_filesystem().scan()
	var n := 0
	for st in AnimClip.STATES:
		if str(_assign.get(st, "")) == "" and FileAccess.file_exists(Defaults.path_of(st)):
			_assign[st] = Defaults.path_of(st)
			n += 1
	_fill_assign_ui()
	_status("%d state(s) now use the default clips. Press APPLY TO CHARACTER to save that." % n)


func _ask_rebuild_defaults() -> void:
	WsUI.confirm(self, "Make the default clips again from the built-in motion?\nAny edits you made to %s/default_*.tres are lost." % Defaults.DIR, _rebuild_defaults)


func _rebuild_defaults() -> void:
	var n := Defaults.make_all(true)
	EditorInterface.get_resource_filesystem().scan()
	if clip and _clip_path.begins_with(Defaults.DIR):
		_clip_dirty = false
		_open_clip(_clip_path)
	_refresh_clips()
	_status("Rebuilt %d default clips in %s." % [n, Defaults.DIR])


# ================================================================= keyboard
## Shortcuts are caught before the editor's own, while the mouse is over this tab.
func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _modal != "":
		if _modal_input(ev):
			get_viewport().set_input_as_handled()
		return
	if not (ev is InputEventKey) or not ev.is_pressed():
		return
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		return
	if _shortcut(ev as InputEventKey):
		get_viewport().set_input_as_handled()


func _shortcut(k: InputEventKey) -> bool:
	var code := k.keycode
	if k.is_echo() and not (code in [KEY_LEFT, KEY_RIGHT]):
		return false
	if k.ctrl_pressed or k.meta_pressed:
		match code:
			KEY_Z:
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_S:
				_save_clip()
			KEY_C:
				_copy_pose()
			KEY_V:
				_paste_pose(k.shift_pressed)
			_:
				return false
		return true
	if k.alt_pressed:
		match code:
			KEY_I:
				_delete_key_at_playhead()
			KEY_R:
				_reset_joint()
			KEY_G:
				_reset_root()
			_:
				return false
		return true
	match code:
		KEY_SPACE:
			_toggle_play()
		KEY_I, KEY_K:
			_key_now()
		KEY_X, KEY_DELETE:
			_delete_sel_key()
		KEY_LEFT:
			if k.shift_pressed:
				_go_start()
			else:
				step_frame(-1)
		KEY_RIGHT:
			if k.shift_pressed:
				_go_end()
			else:
				step_frame(1)
		KEY_UP:
			_next_key()
		KEY_DOWN:
			_prev_key()
		KEY_R, KEY_E:
			_modal_begin("rotate")
		KEY_G, KEY_W:
			_modal_begin("grab")
		KEY_TAB:
			_cycle_joint(-1 if k.shift_pressed else 1)
		KEY_M:
			_mirror_pose()
		KEY_H:
			_cycle_hand(-1 if k.shift_pressed else 1)
		KEY_J:
			_set_show_fingers(not show_fingers)
		KEY_F, KEY_HOME:
			_frame_view()
		KEY_1, KEY_KP_1:
			_view(0.0, 0.0)
		KEY_3, KEY_KP_3:
			_view(PI * 0.5, 0.0)
		KEY_7, KEY_KP_7:
			_view(0.0, -1.45)
		KEY_ESCAPE:
			playing = false
			sel_key = -1
			_sync_time()
		_:
			return false
	return true


func _frame_view() -> void:
	if rig:
		_stage.frame(rig.height)


func _view(yaw: float, pitch: float) -> void:
	_stage.yaw = yaw
	_stage.pitch = pitch
	_stage._update_cam()


func _show_shortcuts() -> void:
	var d := AcceptDialog.new()
	d.title = "Animation shortcuts (mouse over the animation tab)"
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", int(WsUI.s(18)))
	g.add_theme_constant_override("v_separation", int(WsUI.s(6)))
	for sc in SHORTCUTS:
		var k := WsUI.label(sc[0], 14, WsUI.C_GOLD)
		k.autowrap_mode = TextServer.AUTOWRAP_OFF
		g.add_child(k)
		var desc := WsUI.label(sc[1], 14, WsUI.C_TEXT)
		desc.custom_minimum_size.x = WsUI.s(460)
		g.add_child(desc)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.y = WsUI.s(420)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(g)
	d.add_child(sc)
	d.canceled.connect(d.queue_free)
	d.confirmed.connect(d.queue_free)
	WsUI.popup(self, d, 640)


# ================================================================= playback
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _overlay:
		_overlay.queue_redraw()
	if _test_state == "swing" and rig:
		_swing_t -= delta
		if _swing_t <= 0.0:
			rig.swing()
			_swing_t = 1.4
	if playing and clip:
		var nt := t + delta * play_speed
		if nt > clip.length:
			if clip.loop:
				nt = fposmod(nt, clip.length)
			else:
				nt = clip.length
				playing = false
		t = nt
		pose = clip.sample(t)
		_apply_pose()
		_sync_time()


# ================================================================= use in game
func _load_assign() -> void:
	_assign = {}
	if _char:
		for st in _char.animations:
			var v = _char.animations[st]
			if v is AnimClip:
				_assign[st] = (v as AnimClip).resource_path
			elif str(v) != "":
				_assign[st] = str(v)
	_fill_assign_ui()


func _fill_assign_ui() -> void:
	if _assign_box == null:
		return
	WsUI.clear(_assign_box)
	if _char == null:
		_assign_box.add_child(WsUI.label("Pick a character in the bar above to give it animations.", 12, WsUI.C_DIM))
		return
	var choices := [["— procedural —", ""]]
	for c in Lib.all_clips():
		choices.append(["clip: " + c.label, c.path])
	if rig:
		for a in rig.model_animations():
			choices.append(["in model: " + a, "model:" + a])
	for st in AnimClip.STATES:
		var h := WsUI.hbox(4)
		var l := WsUI.label(st, 13, WsUI.C_TEXT)
		l.custom_minimum_size.x = WsUI.s(96)
		l.tooltip_text = AnimClip.STATE_HELP.get(st, "")
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(l)
		var o := WsUI.options(choices, _assign.get(st, ""), _on_assign.bind(st))
		o.tooltip_text = AnimClip.STATE_HELP.get(st, "")
		o.clip_text = true
		h.add_child(WsUI.expand(o))
		_assign_box.add_child(h)
	_compact(_assign_box)


func _on_assign(value, state: String) -> void:
	if str(value) == "":
		_assign.erase(state)
	else:
		_assign[state] = str(value)
	if _test_state != "":
		_set_test(_test_state)


func _apply_assign() -> void:
	if _char == null:
		return
	if clip and _clip_dirty:
		_write_clip()
	var d := {}
	for k in _assign:
		var v := str(_assign[k])
		if v.begins_with("model:"):
			d[k] = v
		elif ResourceLoader.exists(v):
			d[k] = load(v)
	_char.animations = d
	if Lib.save(_char, _char.resource_path) != OK:
		_status("Could not save %s" % _char.resource_path, true)
		return
	_status("Animations for %s saved into %s." % [_char.display_name, _char.resource_path])


func _on_test_picked(i: int) -> void:
	_set_test(str(_test_opt.get_item_metadata(i)))


## Preview a game state the way the game plays it (with the choices as they are now).
func _set_test(state: String) -> void:
	_test_state = state
	if rig == null:
		return
	if state == "":
		rig.anims = {}
		rig.override_pose = pose
		return
	playing = false
	var anims := {}
	for k in _assign:
		var v := str(_assign[k])
		if v.begins_with("model:"):
			anims[k] = v
		elif clip and v == _clip_path:
			anims[k] = clip
		elif ResourceLoader.exists(v):
			var c = load(v)
			if c is AnimClip:
				anims[k] = c
	# the clip being edited also plays in the tested state if nothing is chosen yet
	if clip and not anims.has(state):
		anims[state] = clip
	rig.override_pose = null
	rig.anims = anims
	rig.pose = TEST[state][0]
	rig.speed = TEST[state][1]
	_swing_t = 0.2


# ================================================================= drawing
## Joints and bones over the 3D view (like an armature in Blender).
class JointOverlay extends Control:
	var ed

	func _draw() -> void:
		if ed == null or ed.rig == null or ed._test_state != "":
			return
		var rig: CharacterRig = ed.rig
		var roles: Array = ed.visible_roles()
		var pts := {}
		for r in roles:
			var sp = ed._stage.to_screen(rig.role_position(r))
			if sp != null:
				pts[r] = sp
		var sc: float = WsUI.s(1.0)
		# bones
		for r in pts:
			var par: String = AnimClip.PARENT[r]
			while par != "" and not pts.has(par):
				par = AnimClip.PARENT[par]
			if par != "":
				var thin: bool = AnimClip.FINGER_ROLES.has(r)
				draw_line(pts[par], pts[r], Color(0.9, 0.9, 1.0, 0.25 if thin else 0.35), (1.0 if thin else 2.0) * sc, true)
		# joints (fingers smaller, drawn first so body joints stay on top)
		var order: Array = pts.keys()
		order.sort_custom(func(a, b): return AnimClip.FINGER_ROLES.has(a) and not AnimClip.FINGER_ROLES.has(b))
		for r in order:
			var sel: bool = r == ed.selected_role
			var keyed: bool = ed.pose.has(r)
			var p: Vector2 = pts[r]
			var f: float = 0.5 if AnimClip.FINGER_ROLES.has(r) else 1.0
			draw_circle(p, (9.0 if sel else 6.0 * f) * sc, Color(0, 0, 0, 0.65))
			draw_circle(p, (7.0 if sel else 4.5 * f) * sc, WsUI.C_GOLD if sel else (Color(1.0, 0.55, 0.35) if keyed else Color(0.85, 0.88, 0.95)))
			if sel:
				draw_string(get_theme_default_font(), p + Vector2(12, -10) * sc, str(r).replace("_", " "), HORIZONTAL_ALIGNMENT_LEFT, -1, WsUI.fs(15), WsUI.C_GOLD)
		# rotating: a line from the joint to the mouse
		if ed._modal == "rotate" and pts.has(ed.selected_role):
			draw_line(pts[ed.selected_role], get_local_mouse_position(), Color(1, 1, 1, 0.6), 1.5 * sc, true)
			draw_arc(pts[ed.selected_role], 26.0 * sc, 0, TAU, 40, WsUI.C_GOLD, 1.5 * sc, true)


## The timeline: frame ruler, keys (coloured by blend), playhead.
class DopeSheet extends Control:
	var ed
	var _drag := ""
	var _drag_key := -1
	var _moved := false
	var _menu: PopupMenu
	var _menu_t := 0.0
	var _menu_key := -1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		_menu = PopupMenu.new()
		add_child(_menu)
		_menu.id_pressed.connect(_on_menu)

	func _len() -> float:
		if ed and ed.clip:
			return ed.clip.length
		return 1.0

	func _pad() -> float:
		return WsUI.s(14)

	func x_of(time: float) -> float:
		return _pad() + time / maxf(_len(), 0.0001) * (size.x - _pad() * 2.0)

	func t_of(x: float) -> float:
		return clampf((x - _pad()) / maxf(size.x - _pad() * 2.0, 1.0), 0.0, 1.0) * _len()

	func _key_at(x: float) -> int:
		if ed == null or ed.clip == null:
			return -1
		var best := -1
		var bd := WsUI.s(9)
		for i in ed.clip.keys.size():
			var d := absf(x_of(ed.clip.keys[i].t) - x)
			if d < bd:
				bd = d
				best = i
		return best

	func _draw() -> void:
		var sc := WsUI.s(1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.06, 0.08))
		var font := get_theme_default_font()
		var fsz := WsUI.fs(11)
		var ruler_h := 18.0 * sc
		draw_rect(Rect2(0, 0, size.x, ruler_h), Color(0.12, 0.09, 0.12))
		if ed == null or ed.clip == null:
			draw_string(font, Vector2(_pad(), size.y * 0.6), "Make or pick a clip to animate (＋ New in the bar at the top).", HORIZONTAL_ALIGNMENT_LEFT, -1, WsUI.fs(13), WsUI.C_DIM)
			return
		var frames := int(round(_len() * FPS))
		var ppf := (size.x - _pad() * 2.0) / maxf(frames, 1)
		var every := 1
		for n in [1, 2, 5, 10, 15, 30, 60, 150, 300]:
			every = n
			if ppf * n >= 34.0 * sc:
				break
		for f in frames + 1:
			var x := x_of(f / FPS)
			if f % every == 0:
				draw_line(Vector2(x, ruler_h - 8 * sc), Vector2(x, size.y), Color(1, 1, 1, 0.08), 1.0)
				draw_line(Vector2(x, ruler_h - 8 * sc), Vector2(x, ruler_h), Color(1, 1, 1, 0.5), 1.0)
				draw_string(font, Vector2(x + 3 * sc, ruler_h - 5 * sc), str(f), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(1, 1, 1, 0.6))
			elif ppf >= 5.0 * sc:
				draw_line(Vector2(x, ruler_h - 4 * sc), Vector2(x, ruler_h), Color(1, 1, 1, 0.25), 1.0)
		var row_y := ruler_h + (size.y - ruler_h) * 0.5
		draw_line(Vector2(_pad(), row_y), Vector2(size.x - _pad(), row_y), Color(1, 1, 1, 0.1), 1.0)
		var keys: Array = ed.clip.keys
		# the blend between keys
		for i in keys.size() - 1:
			var col: Color = INTERP_COLORS.get(str(keys[i].get("i", "smooth")), Color.WHITE)
			col.a = 0.35
			draw_line(Vector2(x_of(keys[i].t), row_y), Vector2(x_of(keys[i + 1].t), row_y), col, 3.0 * sc)
		for i in keys.size():
			var x := x_of(keys[i].t)
			var r := 7.0 * sc
			var col2: Color = INTERP_COLORS.get(str(keys[i].get("i", "smooth")), Color.WHITE)
			if i == ed.sel_key:
				var big := PackedVector2Array([Vector2(x, row_y - r - 3), Vector2(x + r + 3, row_y), Vector2(x, row_y + r + 3), Vector2(x - r - 3, row_y)])
				draw_colored_polygon(big, Color.WHITE)
			var pts := PackedVector2Array([Vector2(x, row_y - r), Vector2(x + r, row_y), Vector2(x, row_y + r), Vector2(x - r, row_y)])
			draw_colored_polygon(pts, col2)
		# playhead
		var px := x_of(ed.t)
		draw_line(Vector2(px, 0), Vector2(px, size.y), WsUI.C_RED, 2.0 * sc)
		var label := str(int(round(ed.t * FPS)))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 8 * sc
		draw_rect(Rect2(px - w * 0.5, 0, w, ruler_h), WsUI.C_RED)
		draw_string(font, Vector2(px - w * 0.5 + 4 * sc, ruler_h - 5 * sc), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color.WHITE)

	func _gui_input(ev: InputEvent) -> void:
		if ed == null or ed.clip == null:
			return
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					var k := _key_at(mb.position.x)
					if k >= 0:
						ed.select_key(k)
						_drag = "key"
						_drag_key = k
						_moved = false
					else:
						_drag = "scrub"
						ed.scrub_to(t_of(mb.position.x))
				else:
					_drag = ""
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				_menu_t = snappedf(t_of(mb.position.x), 1.0 / FPS)
				_menu_key = _key_at(mb.position.x)
				_fill_menu()
				_menu.position = Vector2i(get_screen_position() + mb.position)
				_menu.popup()
				accept_event()
			elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				ed.step_frame(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
				accept_event()
		elif ev is InputEventMouseMotion and _drag != "":
			var mm := ev as InputEventMouseMotion
			if _drag == "scrub":
				ed.scrub_to(t_of(mm.position.x))
			elif _drag == "key":
				if not _moved:
					ed.key_move_begin()
					_moved = true
				_drag_key = ed.move_key_to(_drag_key, t_of(mm.position.x))
			accept_event()

	func _fill_menu() -> void:
		_menu.clear()
		if _menu_key >= 0:
			_menu.add_item("Delete this key  (X)", 1)
			_menu.add_item("Copy this key's pose", 2)
			_menu.add_separator("Blend into the next key")
			var cur := str(ed.clip.keys[_menu_key].get("i", "smooth"))
			var id := 10
			for pair in INTERP_NAMES:
				_menu.add_radio_check_item(pair[0], id)
				_menu.set_item_checked(_menu.get_item_index(id), pair[1] == cur)
				id += 1
		else:
			_menu.add_item("Insert key here  (I)", 0)
			_menu.add_item("Paste pose as a key here", 3)

	func _on_menu(id: int) -> void:
		match id:
			0:
				ed.insert_key_at(_menu_t)
			1:
				ed.select_key(_menu_key)
				ed._delete_sel_key()
			2:
				ed.copy_key(_menu_key)
			3:
				ed.paste_key_at(_menu_t)
			_:
				if id >= 10 and id < 10 + INTERP_NAMES.size():
					ed.set_key_interp_at(_menu_key, INTERP_NAMES[id - 10][1])

@tool
extends Window
## Workshop: edit the parts of a library prop or of the open map's model.
## Click parts in the 3D view (or pick them in the list), remove them, move
## them, and choose how players bump into each one (exact shape, a wrapped
## hull, a box, or nothing - for a door you want to walk through, say).
##   Prop (LIBRARY > Edit parts): SAVE bakes it into the prop, so every copy
##     already placed in a level changes too. Ctrl+Z in the library undoes it.
##   Map (Voidbound Map dock > Edit map parts): APPLY changes the open map
##     scene (parts of an imported model can't be deleted from a scene, so
##     removed parts are hidden: no picture, no collision). Ctrl+Z in the
##     editor undoes it; Ctrl+S saves the map.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")

## (card path, what undo restores: {"scene": the prop's scene path, "backup": copy of the old one or "", "old": scene used before})
signal saved(card: String, undo: Dictionary)

## How players bump into a part ("" = the prop's own setting).
const MODES := [
	["The prop's setting", ""],
	["Exact shape", "exact"],
	["Wrapped hull (fast, fills gaps)", "hull"],
	["A box around it", "box"],
	["Nothing (walk through it)", "none"],
]

var card := ""
var _pd: PropData
var _root: Node3D                 # the model in the preview
var _parts: Array = []            # see _collect()
var _sel: Array = []              # indices into _parts
var _list: ItemList
var _view: SubViewport
var _box: SubViewportContainer
var _cam: Camera3D
var _info: Label
var _mode: OptionButton
var _mx: SpinBox
var _my: SpinBox
var _mz: SpinBox
var _hl: StandardMaterial3D
var _center := Vector3.ZERO
var _yaw := 0.7
var _pitch := -0.45
var _dist := 6.0
var _press_at := Vector2.ZERO
var _dragged := false
var _changed := false
var _live: Node3D = null          # map mode: the open scene's model node
var _scene_root: Node = null      # map mode: the open scene
var _btn_save: Button


func open_for(path: String) -> void:
	card = path
	_pd = load(path) as PropData
	if _pd == null or _pd.scene == null:
		queue_free()
		return
	title = "Edit parts: %s" % _pd.display_name
	_build_ui()
	_load_model()
	_fill_list()
	_show_sel()
	min_size = Vector2i(WsUI.v2(Vector2(980, 620)))
	size = Vector2i(WsUI.v2(Vector2(1240, 780)))
	popup_centered(size)


## Map mode: edit the parts of `model` (a node of the scene open in the editor,
## usually "Model": the imported map). Library props placed on the map are left
## out (edit those in the LIBRARY).
func open_for_map(scene_root: Node, model: Node3D) -> void:
	_scene_root = scene_root
	_live = model
	title = "Edit map parts: %s" % scene_root.name
	_build_ui()
	# a fresh copy of the model for the preview, then the live parts' state on it
	if model.scene_file_path != "":
		var ps = load(model.scene_file_path)
		_root = (ps as PackedScene).instantiate() as Node3D if ps is PackedScene else null
	if _root == null:
		_root = model.duplicate() as Node3D
	_root.transform = Transform3D.IDENTITY
	_view.add_child(_root)
	var all := collect(_root)
	_parts = []
	for p in all:
		if _under_prop(p.node, _root):
			continue
		var live := model.get_node_or_null(p.path) as MeshInstance3D
		if live == null or _under_prop(live, model):
			continue
		(p.node as MeshInstance3D).transform = live.transform
		p.xf = live.transform
		p.removed = live.has_meta("vb_removed")
		p.mode = str(live.get_meta("vb_collision", ""))
		_parts.append(p)
	for p in _root.find_children("*", "Node3D", true, false):    # props placed on the map: not in this view
		if p.has_meta("vb_prop"):
			p.visible = false
	_frame_all()
	_from_editor_camera()
	_mode.set_item_text(0, "Default (its exact shape)")
	_btn_save.text = "Apply to map"
	_btn_save.tooltip_text = "Change the open map (Ctrl+Z in the editor undoes it; Ctrl+S saves the map)"
	_fill_list()
	_show_sel()
	min_size = Vector2i(WsUI.v2(Vector2(980, 620)))
	size = Vector2i(WsUI.v2(Vector2(1240, 780)))
	popup_centered(size)


static func _under_prop(n: Node, top: Node) -> bool:
	var q := n
	while q != null and q != top:
		if q.has_meta("vb_prop"):
			return true
		q = q.get_parent()
	return false


## Start the preview where the editor's 3D view is looking.
func _from_editor_camera() -> void:
	if not Engine.is_editor_hint() or _live == null:
		return
	var vp := EditorInterface.get_editor_viewport_3d(0)
	var ec := vp.get_camera_3d() if vp else null
	if ec == null:
		return
	var xf: Transform3D = _live.global_transform.affine_inverse() * ec.global_transform
	var fwd := -xf.basis.z.normalized()
	_dist = clampf(_dist * 0.25, 4.0, 30.0)
	_center = xf.origin + fwd * _dist
	# _place_cam puts the camera at center + (sin(yaw)cos(pitch), -sin(pitch), cos(yaw)cos(pitch)) * dist = center - fwd * dist
	_pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), -1.5, 1.5)
	_yaw = atan2(-fwd.x, -fwd.z)
	_place_cam()


# ---------------------------------------------------------------- building
func _build_ui() -> void:
	wrap_controls = false
	transient = true
	exclusive = false
	close_requested.connect(_cancel)
	var bg := WsUI.panel()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := WsUI.vbox(8)
	bg.add_child(v)
	v.add_child(WsUI.label("Click a part to pick it (Ctrl / Shift-click for more). Right-drag to turn the view, middle-drag to slide it, wheel to zoom. Removed parts disappear when you save.", 12, WsUI.C_DIM))
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(split)

	# left: the parts
	var left := WsUI.vbox(4)
	left.custom_minimum_size.x = WsUI.s(300)
	left.add_child(WsUI.header("Parts"))
	_list = ItemList.new()
	_list.select_mode = ItemList.SELECT_MULTI
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.multi_selected.connect(func(_i, _on): _sel_from_list())
	_list.item_selected.connect(func(_i): _sel_from_list())
	left.add_child(_list)
	var lh := WsUI.hbox(4)
	lh.add_child(WsUI.button("All", _select_all.bind(true)))
	lh.add_child(WsUI.button("None", _select_all.bind(false)))
	left.add_child(lh)
	split.add_child(left)

	# middle: the 3D view
	_box = SubViewportContainer.new()
	_box.stretch = true
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.custom_minimum_size = WsUI.v2(Vector2(520, 460))
	_box.gui_input.connect(_view_input)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_box.add_child(_view)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.13, 0.11, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.75, 0.78)
	e.ambient_light_energy = 0.6
	env.environment = e
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.near = 0.02
	_cam.far = 4000.0
	_view.add_child(_cam)
	var mid := WsUI.vbox(0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(_box)
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(mid)

	# right: what to do with the picked parts
	var right := WsUI.vbox(8)
	right.custom_minimum_size.x = WsUI.s(310)
	right.add_child(WsUI.header("Picked parts"))
	_info = WsUI.label("", 13, WsUI.C_DIM)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_info)
	var rh := WsUI.hbox(4)
	rh.add_child(WsUI.button("Remove", _set_removed.bind(true), 0, "Take the picked parts out of the prop"))
	rh.add_child(WsUI.button("Bring back", _set_removed.bind(false), 0, "Undo removing the picked parts"))
	right.add_child(rh)
	right.add_child(WsUI.header("Bump into"))
	_mode = WsUI.options(MODES, "", _set_mode)
	_mode.tooltip_text = "How players and bots bump into the picked parts.\nNothing = walk through (a door, a curtain, leaves)."
	right.add_child(_mode)
	right.add_child(WsUI.header("Move by (m)"))
	_mx = WsUI.spin(0.0, -100.0, 100.0, 0.01, func(_v): pass)
	_my = WsUI.spin(0.0, -100.0, 100.0, 0.01, func(_v): pass)
	_mz = WsUI.spin(0.0, -100.0, 100.0, 0.01, func(_v): pass)
	right.add_child(WsUI.row("X (sideways)", _mx, 110))
	right.add_child(WsUI.row("Y (up)", _my, 110))
	right.add_child(WsUI.row("Z (front/back)", _mz, 110))
	var mh := WsUI.hbox(4)
	mh.add_child(WsUI.button("Move", _move_sel, 0, "Move the picked parts by these amounts"))
	mh.add_child(WsUI.button("Put back", _reset_move, 0, "Undo moving the picked parts"))
	right.add_child(mh)
	split.add_child(right)

	var bottom := WsUI.hbox(8)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_child(WsUI.button("Cancel", _cancel, 110))
	_btn_save = WsUI.button("Save", _save, 140, "Bake the changes into the prop (Ctrl+Z in the library undoes it)")
	bottom.add_child(_btn_save)
	v.add_child(bottom)

	_hl = StandardMaterial3D.new()
	_hl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hl.albedo_color = Color(1.0, 0.55, 0.1, 0.45)
	_hl.cull_mode = BaseMaterial3D.CULL_DISABLED


func _load_model() -> void:
	_root = _pd.scene.instantiate() as Node3D
	if _root == null:
		_root = Node3D.new()
	_view.add_child(_root)
	_parts = collect(_root)
	_frame_all()


func _frame_all() -> void:
	var box := AABB()
	var first := true
	for p in _parts:
		var b: AABB = p.node.global_transform * (p.node as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	_center = box.get_center()
	_dist = maxf(box.size.length() * 1.1, 1.0)
	_place_cam()


## Every mesh part of a model: [{path, node, name, tris, removed, offset, mode, xf, faces}]
static func collect(root: Node) -> Array:
	var out := []
	var nodes: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.push_front(root)
	for n in nodes:
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		out.append({
			"path": root.get_path_to(mi),
			"node": mi,
			"name": str(mi.name),
			"tris": mi.mesh.get_faces().size() / 3,
			"removed": false,
			"offset": Vector3.ZERO,
			"mode": str(mi.get_meta("vb_collision", "")),
			"xf": mi.transform,
			"faces": PackedVector3Array(),
		})
	return out


# ---------------------------------------------------------------- the list
func _fill_list() -> void:
	_list.clear()
	for i in _parts.size():
		var p: Dictionary = _parts[i]
		var bits := PackedStringArray()
		bits.append("%d tris" % p.tris)
		if p.mode != "":
			bits.append(_mode_name(p.mode))
		if p.offset != Vector3.ZERO:
			bits.append("moved")
		_list.add_item(("✕ " if p.removed else "") + p.name + "  ·  " + ", ".join(bits))
		_list.set_item_tooltip(i, str(p.path))
		if p.removed:
			_list.set_item_custom_fg_color(i, WsUI.C_RED)
	for i in _sel:
		_list.select(i, false)


func _mode_name(m: String) -> String:
	for e in MODES:
		if e[1] == m:
			return e[0]
	return m


func _sel_from_list() -> void:
	_sel = Array(_list.get_selected_items())
	_show_sel()


func _select_all(on: bool) -> void:
	_sel = range(_parts.size()) if on else []
	_fill_list()
	_show_sel()


func _show_sel() -> void:
	for i in _parts.size():
		var p: Dictionary = _parts[i]
		(p.node as MeshInstance3D).material_overlay = _hl if _sel.has(i) else null
		(p.node as MeshInstance3D).visible = not p.removed
	if _sel.is_empty():
		_info.text = "Nothing picked. %d parts in this prop." % _parts.size()
		return
	var tris := 0
	var modes := {}
	for i in _sel:
		tris += int(_parts[i].tris)
		modes[_parts[i].mode] = true
	_info.text = "%d part%s picked (%d triangles)." % [_sel.size(), "" if _sel.size() == 1 else "s", tris]
	if modes.size() == 1:
		for k in MODES.size():
			if MODES[k][1] == modes.keys()[0]:
				_mode.select(k)


# ---------------------------------------------------------------- edits
func _set_removed(on: bool) -> void:
	for i in _sel:
		_parts[i].removed = on
	_changed = true
	_fill_list()
	_show_sel()


func _set_mode(m) -> void:
	for i in _sel:
		_parts[i].mode = str(m)
	_changed = true
	_fill_list()


func _move_sel() -> void:
	var d := Vector3(_mx.value, _my.value, _mz.value)
	if d == Vector3.ZERO or _sel.is_empty():
		return
	for i in _sel:
		_parts[i].offset += d
		apply_offset(_root, _parts[i])
	_changed = true
	_fill_list()


func _reset_move() -> void:
	for i in _sel:
		_parts[i].offset = Vector3.ZERO
		apply_offset(_root, _parts[i])
	_fill_list()


## Put a part at its first place plus its offset (in the prop's own space, so
## "up" is up even inside rotated or scaled parent nodes).
static func apply_offset(root: Node3D, p: Dictionary) -> void:
	var n := p.node as Node3D
	var parent_xf := Transform3D()
	var q := n.get_parent()
	var chain := []
	while q != null and q != root:
		chain.push_front(q)
		q = q.get_parent()
	for c in chain:
		if c is Node3D:
			parent_xf = parent_xf * (c as Node3D).transform
	var xf: Transform3D = p.xf
	xf.origin += parent_xf.basis.inverse() * (p.offset as Vector3)
	n.transform = xf


# ---------------------------------------------------------------- the 3D view
func _place_cam() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.global_position = _center + dir * _dist
	_cam.look_at(_center, Vector3.UP)


func _view_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist = maxf(_dist * 0.88, 0.1)
			_place_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist *= 1.14
			_place_cam()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_at = mb.position
				_dragged = false
			elif not _dragged:
				pick_at(mb.position, mb.ctrl_pressed or mb.shift_pressed or mb.meta_pressed)
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_LEFT):
			if mm.position.distance_to(_press_at) > 4.0 or mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
				_dragged = true
				_yaw -= mm.relative.x * 0.008
				_pitch = clampf(_pitch - mm.relative.y * 0.008, -1.5, 1.5)
				_place_cam()
		elif mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			var b := _cam.global_transform.basis
			_center += (-b.x * mm.relative.x + b.y * mm.relative.y) * _dist * 0.0015
			_place_cam()


## Pick the part under a point of the 3D view (nearest one the ray hits).
func pick_at(pos: Vector2, add: bool) -> void:
	var i := part_at(_cam.project_ray_origin(pos), _cam.project_ray_normal(pos))
	if not add:
		_sel = []
	if i >= 0:
		if _sel.has(i) and add:
			_sel.erase(i)
		elif not _sel.has(i):
			_sel.append(i)
	_list.deselect_all()
	for k in _sel:
		_list.select(k, false)
	if i >= 0:
		_list.ensure_current_is_visible()
	_show_sel()


## Index of the nearest visible part hit by a ray (world space), or -1.
## Parts are tried nearest-box-first and the search stops once a hit is nearer
## than the next box (a whole map has thousands of parts).
func part_at(from: Vector3, dir: Vector3) -> int:
	var cands := []
	for i in _parts.size():
		var p: Dictionary = _parts[i]
		if p.removed or not (p.node as MeshInstance3D).is_visible_in_tree():
			continue
		var mi := p.node as MeshInstance3D
		var wbox: AABB = mi.global_transform * mi.get_aabb()
		var entry = wbox.grow(0.01).intersects_ray(from, dir)
		if entry == null:
			if not wbox.grow(0.01).has_point(from):
				continue
			entry = from
		cands.append([from.distance_to(entry as Vector3), i])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var best := -1
	var best_d := INF
	for c in cands:
		if c[0] > best_d:
			break
		var p: Dictionary = _parts[c[1]]
		var mi := p.node as MeshInstance3D
		var inv := mi.global_transform.affine_inverse()
		var o := inv * from
		var d := inv.basis * dir
		if (p.faces as PackedVector3Array).is_empty():
			p.faces = mi.mesh.get_faces()
		var f: PackedVector3Array = p.faces
		for t in range(0, f.size() - 2, 3):
			var hit = Geometry3D.ray_intersects_triangle(o, d, f[t], f[t + 1], f[t + 2])
			if hit == null:
				continue
			var dist := from.distance_to(mi.global_transform * (hit as Vector3))
			if dist < best_d:
				best_d = dist
				best = c[1]
	return best


# ---------------------------------------------------------------- saving
func _cancel() -> void:
	queue_free()


func _save() -> void:
	if not _changed:
		queue_free()
		return
	if _live != null:
		apply_to_map(_scene_root, _live, _parts)
		queue_free()
		return
	var r := bake(card, _parts)
	if not r.ok:
		push_warning("[Workshop] " + str(r.error))
		return
	saved.emit(card, r.undo)
	queue_free()


## Bake part edits into the prop. A scene the Workshop made (textured, split,
## edited: a .scn next to the card) is saved over - so copies already placed in
## levels change too - after keeping the old one as *_prev.scn for undo. A prop
## still using its imported model file gets a new <id>_edited.scn.
## Returns {"ok", "scene", "in_place", "undo", "error"}.
static func bake(card_path: String, parts: Array) -> Dictionary:
	var pd = load(card_path)
	if not (pd is PropData) or pd.scene == null:
		return {"ok": false, "error": "Couldn't load %s." % card_path}
	var src := (pd.scene as PackedScene).instantiate() as Node3D
	if src == null:
		return {"ok": false, "error": "%s isn't a 3D model." % pd.display_name}
	for p in parts:
		var n := src.get_node_or_null(p.path) as MeshInstance3D
		if n == null:
			continue
		if p.removed:
			if n.get_child_count() == 0 and n != src:
				n.get_parent().remove_child(n)
				n.free()
			else:
				n.mesh = null                       # keep any parts hanging under it
			continue
		if p.offset != Vector3.ZERO:
			var q: Dictionary = p.duplicate()
			q.node = n
			apply_offset(src, q)
		if str(p.mode) != "":
			n.set_meta("vb_collision", str(p.mode))
		elif n.has_meta("vb_collision"):
			n.remove_meta("vb_collision")
	src.scene_file_path = ""                        # save it whole
	for c in src.get_children():
		_own(c, src)
	var ps := PackedScene.new()
	if ps.pack(src) != OK:
		src.free()
		return {"ok": false, "error": "Couldn't pack the edited model."}
	src.free()
	var dir: String = card_path.get_base_dir()
	var old_scene: String = pd.scene.resource_path
	var in_place := old_scene.get_extension() == "scn" and old_scene.begins_with(dir + "/")
	var out := old_scene if in_place else dir.path_join(str(pd.id) + "_edited.scn")
	var backup := ""
	if in_place:
		backup = old_scene.get_basename() + "_prev.scn"
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(old_scene), ProjectSettings.globalize_path(backup)) != OK:
			return {"ok": false, "error": "Couldn't keep a copy of %s for undo." % old_scene}
	if ResourceSaver.save(ps, out) != OK:
		return {"ok": false, "error": "Couldn't save %s." % out}
	ps.take_over_path(out)
	pd.scene = ps
	if ResourceSaver.save(pd, card_path) != OK:
		return {"ok": false, "error": "Couldn't save %s." % card_path}
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(out)
		EditorInterface.get_resource_filesystem().update_file(card_path)
	return {"ok": true, "scene": out, "in_place": in_place, "undo": {"scene": out, "backup": backup, "old": old_scene}, "error": ""}


static func _own(n: Node, owner: Node) -> void:
	n.owner = owner
	for c in n.get_children():
		_own(c, owner)


## Map mode: put the edits on the open scene's nodes, as one editor undo step.
## Parts of an imported model can only be changed, not deleted, in a scene:
## removed parts are hidden and marked (map collision skips hidden meshes).
static func apply_to_map(scene_root: Node, model: Node3D, parts: Array) -> int:
	var ur = EditorInterface.get_editor_undo_redo() if Engine.is_editor_hint() else null
	if ur:
		ur.create_action("Edit map parts", UndoRedo.MERGE_DISABLE, scene_root)
	var n_changed := 0
	for p in parts:
		var n := model.get_node_or_null(p.path) as MeshInstance3D
		if n == null:
			continue
		var was_removed := n.has_meta("vb_removed")
		var new_xf: Transform3D = (p.node as Node3D).transform
		var old_mode := str(n.get_meta("vb_collision", ""))
		var changes := []          # [do Callable, undo Callable]
		if bool(p.removed) != was_removed:
			if p.removed:
				changes.append([n.set.bind("visible", false), n.set.bind("visible", n.visible)])
				changes.append([n.set_meta.bind("vb_removed", true), n.remove_meta.bind("vb_removed")])
			else:
				changes.append([n.set.bind("visible", true), n.set.bind("visible", n.visible)])
				changes.append([n.remove_meta.bind("vb_removed"), n.set_meta.bind("vb_removed", true)])
		if not new_xf.is_equal_approx(n.transform):
			changes.append([n.set.bind("transform", new_xf), n.set.bind("transform", n.transform)])
		if str(p.mode) != old_mode:
			var do_c: Callable = n.set_meta.bind("vb_collision", str(p.mode)) if str(p.mode) != "" else n.remove_meta.bind("vb_collision")
			var undo_c: Callable = n.set_meta.bind("vb_collision", old_mode) if old_mode != "" else n.remove_meta.bind("vb_collision")
			changes.append([do_c, undo_c])
		if changes.is_empty():
			continue
		n_changed += 1
		for c in changes:
			if ur:
				_ur_add(ur, "add_do_method", c[0])
				_ur_add(ur, "add_undo_method", c[1])
			else:
				(c[0] as Callable).call()
	# overrides on an imported model's parts are only saved when its children are editable
	if n_changed > 0 and model != scene_root and model.scene_file_path != "":
		if ur:
			ur.add_do_method(scene_root, "set_editable_instance", model, true)
		else:
			scene_root.set_editable_instance(model, true)
	if ur:
		ur.commit_action()
		EditorInterface.mark_scene_as_unsaved()
	return n_changed


static func _ur_add(ur: Object, what: String, c: Callable) -> void:
	ur.callv(what, [c.get_object(), c.get_method()] + c.get_bound_arguments())

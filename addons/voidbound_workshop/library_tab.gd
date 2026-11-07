@tool
extends HSplitContainer
## Workshop LIBRARY tab: your decoration library. Add models from anywhere
## (one by one or a whole folder at a time) and they're copied into
## res://library/props/<category>/ with their textures, ready to place and
## scatter in the level editor. Sort them into categories, tag them, set how
## big they are and how players bump into them. Build it up over time.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const PropLib := preload("res://addons/voidbound_workshop/prop_library.gd")
const PreviewStage := preload("res://addons/voidbound_workshop/preview_stage.gd")

var ws     # workshop_screen.gd
var _cat := ""                  # "" = every category
var _cats: VBoxContainer
var _search: LineEdit
var _list: ItemList
var _count: Label
var _form: VBoxContainer
var _stage: PreviewStage
var _cur_path := ""
var _cur: PropData
var _busy := false
var _pick_dlg: ConfirmationDialog
var _pick_checks: Array = []


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# left: categories and adding
	var left := WsUI.panel()
	left.custom_minimum_size.x = WsUI.s(200)
	add_child(left)
	var lv := WsUI.vbox(4)
	left.add_child(WsUI.scroll(lv))
	lv.add_child(WsUI.header("LIBRARY"))
	lv.add_child(WsUI.button("＋ Add models…", _add_files, 0, "Pick one or more model files: they're copied into the library (with their textures)"))
	lv.add_child(WsUI.button("＋ Add a folder…", _add_folder, 0, "Pick a folder: choose which of the models in it to add"))
	lv.add_child(WsUI.label("They go into the category picked below.", 11, WsUI.C_DIM))
	lv.add_child(HSeparator.new())
	lv.add_child(WsUI.label("CATEGORIES", 13, WsUI.C_GOLD))
	_cats = WsUI.vbox(2)
	lv.add_child(_cats)
	lv.add_child(WsUI.button("New category…", _new_category))
	lv.add_child(HSeparator.new())
	lv.add_child(WsUI.label("Works with .glb .gltf .fbx .obj .dae (and .blend when Blender is set up). MMD .pmx: convert to .glb in Blender first.", 11, WsUI.C_DIM))
	# middle: search + gallery
	var rest := HSplitContainer.new()
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(rest)
	var mid := WsUI.vbox(4)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.6
	rest.add_child(mid)
	var top := WsUI.hbox(4)
	mid.add_child(top)
	_search = LineEdit.new()
	_search.placeholder_text = "Search names, categories and tags…"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t): _fill_list())
	top.add_child(_search)
	_count = WsUI.label("", 12, WsUI.C_DIM)
	_count.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(_count)
	_list = WsUI.gallery(96)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i): _open(str(_list.get_item_metadata(i))))
	_list.item_clicked.connect(_on_item_clicked)
	mid.add_child(_list)
	# right: the selected prop
	var right := WsUI.panel()
	right.custom_minimum_size.x = WsUI.s(290)
	rest.add_child(right)
	var rv := WsUI.vbox(5)
	right.add_child(WsUI.scroll(rv))
	_stage = PreviewStage.new()
	_stage.custom_minimum_size = WsUI.v2(Vector2(260, 220))
	_stage.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	rv.add_child(_stage)
	_form = WsUI.vbox(5)
	rv.add_child(_form)
	_fill_cats()
	_fill_list()
	_show_empty()


func on_shown() -> void:
	_fill_cats()
	_fill_list()


# ---------------------------------------------------------------- lists
func _fill_cats() -> void:
	WsUI.clear(_cats)
	var all := PropLib.all()
	var counts := {}
	for p in all:
		counts[p.res.category] = int(counts.get(p.res.category, 0)) + 1
	var group := ButtonGroup.new()
	var rows := [["", "Everything (%d)" % all.size()]]
	for c in PropLib.categories():
		rows.append([c, "%s (%d)" % [c, int(counts.get(c, 0))]])
	for r in rows:
		var b := Button.new()
		b.text = r[1]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.button_pressed = r[0] == _cat
		b.pressed.connect(_set_cat.bind(r[0]))
		_cats.add_child(b)


func _set_cat(c: String) -> void:
	_cat = c
	_fill_list()


func _fill_list() -> void:
	if _list == null:
		return
	WsUI.gallery_reset(_list)
	var n := 0
	for p in PropLib.all():
		var r: PropData = p.res
		if (_cat != "" and r.category != _cat) or not PropLib.matches(r, _search.text):
			continue
		var pic: String = r.scene.resource_path if r.scene else ""
		var i := WsUI.gallery_add(_list, r.display_name, pic, p.path, "%s\n%s%s" % [r.display_name, r.category, ("\n" + ", ".join(r.tags)) if not r.tags.is_empty() else ""])
		if p.path == _cur_path:
			_list.select(i)
		n += 1
	_count.text = "%d prop%s" % [n, "" if n == 1 else "s"]


func _on_item_clicked(i: int, _pos: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		_ask_delete(str(_list.get_item_metadata(i)))


# ---------------------------------------------------------------- adding
func _target_cat() -> String:
	return _cat if _cat != "" else "Misc"


func _add_files() -> void:
	WsUI.pick_many(self, "props", _import, "Add models to the library (%s)" % _target_cat())


func _add_folder() -> void:
	WsUI.pick_many(self, "folder", _folder_chosen, "Pick a folder of models")


func _folder_chosen(paths: PackedStringArray) -> void:
	if paths.is_empty():
		return
	var found := PropLib.find_models(paths[0])
	if found.is_empty():
		ws.status("No models in %s." % paths[0], true)
		return
	# let the user pick which ones
	if _pick_dlg:
		_pick_dlg.queue_free()
	_pick_dlg = ConfirmationDialog.new()
	_pick_dlg.title = "Add which models to %s?" % _target_cat()
	_pick_dlg.ok_button_text = "Add"
	var v := WsUI.vbox(3)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = WsUI.v2(Vector2(560, 360))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var inner := WsUI.vbox(2)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	var head := WsUI.hbox(4)
	head.add_child(WsUI.button("All", _tick_all.bind(true)))
	head.add_child(WsUI.button("None", _tick_all.bind(false)))
	v.add_child(head)
	v.add_child(sc)
	_pick_checks.clear()
	for f in found:
		var why := PropLib.problem(f)
		var cb := CheckBox.new()
		cb.text = f.trim_prefix(paths[0] + "/") + ("   — " + why if why != "" else "")
		cb.button_pressed = why == ""
		cb.disabled = why != ""
		cb.clip_text = true
		cb.tooltip_text = why if why != "" else f
		cb.set_meta("path", f)
		inner.add_child(cb)
		_pick_checks.append(cb)
	_pick_dlg.add_child(v)
	_pick_dlg.confirmed.connect(_import_picked)
	WsUI.popup(self, _pick_dlg, 600)


func _import_picked() -> void:
	var chosen := PackedStringArray()
	for c in _pick_checks:
		if (c as CheckBox).button_pressed and not (c as CheckBox).disabled:
			chosen.append(str(c.get_meta("path")))
	_import(chosen)


func _tick_all(on: bool) -> void:
	for c in _pick_checks:
		if not (c as CheckBox).disabled:
			(c as CheckBox).button_pressed = on


func _import(paths: PackedStringArray) -> void:
	if paths.is_empty():
		return
	if _busy:
		ws.status("Still adding the last batch…", true)
		return
	_busy = true
	var cat := _target_cat()
	var ok := 0
	var errors := []
	var last := ""
	for i in paths.size():
		ws.status("Adding %d / %d: %s…" % [i + 1, paths.size(), paths[i].get_file()])
		var r: Dictionary = await PropLib.add(paths[i], cat)
		if r.ok:
			ok += 1
			last = r.path
		else:
			errors.append(r.error)
	_busy = false
	EditorInterface.get_resource_filesystem().scan()
	_fill_cats()
	_fill_list()
	if last != "":
		_open(last)
	if errors.is_empty():
		ws.status("Added %d model%s to %s." % [ok, "" if ok == 1 else "s", cat])
	else:
		ws.status("Added %d, skipped %d: %s" % [ok, errors.size(), errors[0]], true)
		for e in errors:
			push_warning("[Library] " + str(e))


func _new_category() -> void:
	WsUI.ask_text(self, "Name of the new category", "New Category", _make_category)


func _make_category(t: String) -> void:
	var cname := t.strip_edges().replace("/", "-")
	if cname == "":
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PropLib.ROOT.path_join(cname)))
	_cat = cname
	_fill_cats()
	_fill_list()
	ws.status("Made the category %s. New models go into it while it's picked." % cname)


# ---------------------------------------------------------------- one prop
func _show_empty() -> void:
	_cur = null
	_cur_path = ""
	_stage.clear()
	WsUI.clear(_form)
	_form.add_child(WsUI.header("No prop picked"))
	_form.add_child(WsUI.label("Your decoration library. Add models with the buttons on the left; " +
			"they're copied into res://library/props with their textures. Click one to set it up, " +
			"right-click to delete it.\n\nIn the LEVEL EDITOR (DECORATE mode) pick props from here to place them one at a time or scatter them with a brush.", 12, WsUI.C_DIM))


func _open(path: String) -> void:
	var r = load(path)
	if not (r is PropData):
		return
	_cur_path = path
	_cur = r
	_stage.show_prop(_cur.scene, _cur.scale)
	_build_form()


func _build_form() -> void:
	WsUI.clear(_form)
	var r := _cur
	_form.add_child(WsUI.header(r.display_name.to_upper()))
	_form.add_child(WsUI.label(_cur_path.get_base_dir(), 11, WsUI.C_DIM))
	_form.add_child(WsUI.row("Name", WsUI.line(r.display_name, _put.bind("display_name")), 90))
	var cats := []
	for c in PropLib.categories():
		cats.append([c, c])
	_form.add_child(WsUI.row("Category", WsUI.options(cats, r.category, _move_to), 90))
	_form.add_child(WsUI.row("Tags", WsUI.line(", ".join(r.tags), _put_tags), 90))
	_form.add_child(WsUI.row("Size", WsUI.spin(r.scale, 0.001, 1000, 0.05, _put_scale), 90))
	_form.add_child(WsUI.row("Bump into", WsUI.options([["Its shape", "mesh"], ["A box around it", "box"], ["Nothing (walk through)", "none"]], r.collision, _put.bind("collision")), 90))
	_form.add_child(WsUI.check("Random turn when placed", r.random_yaw, _put.bind("random_yaw")))
	_form.add_child(WsUI.row("Size wobble ±", WsUI.spin(r.scale_jitter, 0.0, 0.9, 0.05, _put.bind("scale_jitter")), 90))
	_form.add_child(WsUI.row("Sink into floor", WsUI.spin(r.sink, 0.0, 5.0, 0.02, _put.bind("sink")), 90))
	var box: AABB = Lib.measure(_stage.prop, false) if _stage.prop else AABB()
	if box.size.length() > 0.0:
		_form.add_child(WsUI.label("About %.1f × %.1f × %.1f m at this size." % [box.size.x * r.scale, box.size.y * r.scale, box.size.z * r.scale], 12, WsUI.C_DIM))
	if r.source_file != "":
		var src := WsUI.label("From: " + r.source_file, 11, WsUI.C_DIM)
		_form.add_child(src)
	var bh := HFlowContainer.new()
	bh.add_child(WsUI.button("Place in level", _place, 0, "Open the level editor's DECORATE mode with this prop picked"))
	bh.add_child(WsUI.button("Show files", _show_files))
	bh.add_child(WsUI.button("Delete…", _ask_delete.bind(_cur_path)))
	_form.add_child(bh)


func _show_files() -> void:
	EditorInterface.get_file_system_dock().navigate_to_path(_cur_path)


func _save() -> void:
	if _cur and Lib.save(_cur, _cur_path) != OK:
		ws.status("Couldn't save %s" % _cur_path, true)


func _put(v, prop: String) -> void:
	_cur.set(prop, v)
	_save()
	if prop == "display_name":
		_fill_list()


func _put_tags(v: String) -> void:
	var tags := PackedStringArray()
	for t in v.split(",", false):
		if t.strip_edges() != "":
			tags.append(t.strip_edges().to_lower())
	_cur.tags = tags
	_save()


func _put_scale(v: float) -> void:
	_cur.scale = v
	_save()
	_stage.show_prop(_cur.scene, _cur.scale)


## Change category: the prop's folder moves to the new category's folder.
func _move_to(cat) -> void:
	var c := str(cat)
	if c == _cur.category:
		return
	var from := _cur_path.get_base_dir()
	var to := PropLib.ROOT.path_join(c).path_join(from.get_file())
	if DirAccess.dir_exists_absolute(to):
		ws.status("%s already has a %s." % [c, from.get_file()], true)
		_build_form()
		return
	_cur.category = c
	_save()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to.get_base_dir()))
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))
	if err != OK:
		ws.status("Couldn't move the folder (error %d). The category is changed but the files stay in %s." % [err, from], true)
	else:
		_cur_path = to.path_join(_cur_path.get_file())
		EditorInterface.get_resource_filesystem().scan()
		ws.status("Moved to %s. (Placed copies in maps that are open elsewhere keep the old path until reopened.)" % c)
	_fill_cats()
	_fill_list()


func _place() -> void:
	if ws == null or _cur == null:
		return
	ws.show_tab("level")
	var le = ws.editors.get("level")
	if le and le.has_method("use_prop"):
		le.use_prop(_cur_path)


func _ask_delete(path: String) -> void:
	var dir := path.get_base_dir()
	var used := Lib.users_of(path, PackedStringArray())
	var model := ""
	var r = load(path)
	if r is PropData and r.scene:
		model = r.scene.resource_path
		used.append_array(Lib.users_of(model, PackedStringArray([dir])))
	var text := "Move %s (its model and textures) to the trash?" % dir
	if not used.is_empty():
		text += "\n\nIt's placed in: %s\nThose copies will be missing their model." % ", ".join(Array(used).map(func(u): return str(u).get_file()))
	WsUI.delete_dialog(self, "Delete prop", text, [], _do_delete.bind(dir))


func _do_delete(_picked: PackedStringArray, dir: String) -> void:
	if Lib.trash(dir) != OK:
		ws.status("Couldn't move %s to the trash." % dir, true)
		return
	EditorInterface.get_resource_filesystem().scan()
	if _cur_path.begins_with(dir):
		_show_empty()
	_fill_cats()
	_fill_list()
	ws.status("Moved %s to the trash." % dir)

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
const PartsEditor := preload("res://addons/voidbound_workshop/parts_editor.gd")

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
var _undo: Array = []           # [what, Callable] — newest last
var _rec_key := ""              # path|prop of the last recorded edit (typing makes one step, not one per key)
const BIN := "res://library/.deleted"   # deleted props wait here (hidden from Godot) so they can be undone
var _pick_dlg: ConfirmationDialog
var _pick_checks: Array = []
var _split_on_add := false      # split each added file into its separate models
var _split_dlg: ConfirmationDialog
var _split_checks: Array = []
var _menu: PopupMenu
const NEW_CAT := "\u0001new"   # "New category…" in the move lists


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
	lv.add_child(WsUI.label("Or drag model files / folders from your file manager onto this tab. They go into the category picked below; with \"Everything\" picked, each one gets a best guess from its folder and file name.", 11, WsUI.C_DIM))
	var sc := WsUI.check("Split files of several models into separate props", _split_on_add, func(on): _split_on_add = on)
	sc.tooltip_text = "For packs (a whole set of furniture or rocks in one file): each model in it becomes its own prop.\nLeave off for single models built from several pieces (a chair whose legs are separate objects)."
	lv.add_child(sc)
	lv.add_child(HSeparator.new())
	lv.add_child(WsUI.label("CATEGORIES", 13, WsUI.C_GOLD))
	_cats = WsUI.vbox(2)
	lv.add_child(_cats)
	lv.add_child(WsUI.button("New category…", _new_category))
	lv.add_child(WsUI.button("Make missing pictures", _make_missing_thumbs, 0, "Render a picture for every prop that has none yet"))
	lv.add_child(HSeparator.new())
	lv.add_child(WsUI.button("Undo  (Ctrl+Z)", undo, 0, "Undo the last change in the library (edits, moves and deletes)"))
	lv.add_child(WsUI.button("Empty deleted props…", _ask_empty_bin, 0, "Deleted props wait in res://library/.deleted so you can undo; this sends them to the system trash"))
	lv.add_child(HSeparator.new())
	lv.add_child(WsUI.label("Works with .glb .gltf .fbx .blend .obj .dae (.blend needs Blender set in Editor Settings). MMD .pmx and other formats: convert to .glb in Blender first.", 11, WsUI.C_DIM))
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
	_list.select_mode = ItemList.SELECT_MULTI
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(_i): _on_selection())
	_list.multi_selected.connect(func(_i, _on): _on_selection())
	_list.item_clicked.connect(_on_item_clicked)
	mid.add_child(WsUI.label("Click to edit · Ctrl / Shift-click to pick several · right-click for move / delete", 11, WsUI.C_DIM))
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
	get_window().files_dropped.connect(_on_files_dropped)


func _exit_tree() -> void:
	if get_window() and get_window().files_dropped.is_connected(_on_files_dropped):
		get_window().files_dropped.disconnect(_on_files_dropped)


## Files / folders dragged in from the file manager.
func _on_files_dropped(files: PackedStringArray) -> void:
	if not is_visible_in_tree():
		return
	var models := PackedStringArray()
	for f in files:
		if DirAccess.dir_exists_absolute(f):
			_folder_chosen(PackedStringArray([f]))
			return
		models.append(f)
	_import(models)


# ---------------------------------------------------------------- undo
func _push(what: String, cb: Callable) -> void:
	_undo.append([what, cb])
	if _undo.size() > 200:
		_undo.pop_front()


## Remember a prop setting before it changes. Typing into a box (same prop,
## same setting) is one step, not one per key.
func _record(path: String, prop: String, old) -> void:
	var key := path + "|" + prop
	if key == _rec_key:
		return
	_rec_key = key
	_push("change " + prop.replace("_", " "), _restore.bind([[path, prop, old]]))


func _restore(list: Array) -> void:
	for e in list:
		var r = load(e[0])
		if r is PropData:
			r.set(e[1], e[2])
			Lib.save(r, e[0])


func undo() -> void:
	if _undo.is_empty():
		ws.status("Nothing to undo in the library.")
		return
	var e: Array = _undo.pop_back()
	_rec_key = ""
	await (e[1] as Callable).call()
	EditorInterface.get_resource_filesystem().scan()
	_fill_cats()
	_fill_list()
	if _cur_path != "" and FileAccess.file_exists(_cur_path):
		_open(_cur_path)
	else:
		_show_empty()
	ws.status("Undid: %s." % e[0])


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	var k := event as InputEventKey
	if not (k.ctrl_pressed and k.keycode == KEY_Z):
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	get_viewport().set_input_as_handled()
	undo()


## Point every map, card and scene that used files in `old_dir` at `new_dir`
## (Godot finds moved files by their uid anyway; this keeps the paths right too).
func _repoint(old_dir: String, new_dir: String) -> int:
	var n := 0
	var a := old_dir.trim_suffix("/") + "/"
	var b := new_dir.trim_suffix("/") + "/"
	for f in Lib._text_files("res://"):
		if not f.get_extension() in ["tscn", "tres"]:
			continue
		var txt := FileAccess.get_file_as_string(f)
		if not txt.contains(a):
			continue
		var fa := FileAccess.open(f, FileAccess.WRITE)
		if fa:
			fa.store_string(txt.replace(a, b))
			fa.close()
			n += 1
	return n


## Move a folder (props are whole folders). Fixes the paths that point into it.
func _move_dir(from: String, to: String, repoint := true) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to.get_base_dir()))
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to)) != OK:
		return false
	if repoint:
		_repoint(from, to)
	return true


## _repoint for many moved folders in one pass over the project's files.
func _repoint_many(pairs: Array) -> int:
	if pairs.is_empty():
		return 0
	var n := 0
	for f in Lib._text_files("res://"):
		if not f.get_extension() in ["tscn", "tres"]:
			continue
		var txt := FileAccess.get_file_as_string(f)
		var out := txt
		for pr in pairs:
			out = out.replace((pr[0] as String).trim_suffix("/") + "/", (pr[1] as String).trim_suffix("/") + "/")
		if out == txt:
			continue
		var fa := FileAccess.open(f, FileAccess.WRITE)
		if fa:
			fa.store_string(out)
			fa.close()
			n += 1
	return n


func _ask_empty_bin() -> void:
	if not DirAccess.dir_exists_absolute(BIN) or DirAccess.get_directories_at(BIN).is_empty():
		ws.status("No deleted props waiting.")
		return
	WsUI.delete_dialog(self, "Empty deleted props", "Send the %d deleted props to the system trash? They can't be undone from here after that." % DirAccess.get_directories_at(BIN).size(), [], _empty_bin)


func _empty_bin(_picked: PackedStringArray) -> void:
	if Lib.trash(BIN) == OK:
		_undo = _undo.filter(func(e): return not str(e[0]).begins_with("delete"))
		ws.status("Emptied the deleted props into the system trash.")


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
	var favs := all.filter(func(p): return p.res.favorite).size()
	var rows := [["", "Everything (%d)" % all.size()], [PropLib.FAVORITES, "%s (%d)" % [PropLib.FAVORITES, favs]]]
	if not PropLib.recent.is_empty():
		rows.append([PropLib.RECENT, "%s (%d)" % [PropLib.RECENT, PropLib.recent.size()]])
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
		if not PropLib.in_category(r, p.path, _cat) or not PropLib.matches(r, _search.text):
			continue
		var i := WsUI.gallery_add(_list, ("★ " if r.favorite else "") + r.display_name, PropLib.picture_of(r), p.path, "%s\n%s%s" % [r.display_name, r.category, ("\n" + ", ".join(r.tags)) if not r.tags.is_empty() else ""])
		if p.path == _cur_path:
			_list.select(i)
		n += 1
	_count.text = "%d prop%s" % [n, "" if n == 1 else "s"]


func _on_item_clicked(i: int, _pos: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_RIGHT:
		return
	var path := str(_list.get_item_metadata(i))
	var sel := _selected_paths()
	if not sel.has(path):                   # right-clicked outside the selection: just that one
		_list.deselect_all()
		_list.select(i)
		sel = PackedStringArray([path])
		_on_selection()
	_show_menu(sel)


func _menu_pick(id: int, paths: PackedStringArray) -> void:
	match id:
		1:
			_find_textures(paths)
		2:
			_remake_thumbs(paths)
		3:
			if paths.size() == 1:
				_ask_delete(paths[0])
			else:
				_ask_delete_many(paths)
		4:
			_edit_parts(paths[0])


## Right-click menu for the picked props: move them, textures, pictures, delete.
func _show_menu(paths: PackedStringArray) -> void:
	if _menu:
		_menu.queue_free()
	_menu = PopupMenu.new()
	var cats := PropLib.categories()
	var sub := PopupMenu.new()
	for k in cats.size():
		sub.add_item(cats[k], k)
	sub.add_separator()
	sub.add_item("New category…", 100000)
	sub.id_pressed.connect(func(id: int): _bulk_move(NEW_CAT if id == 100000 else cats[id], paths))
	_menu.add_child(sub)
	var what := "this prop" if paths.size() == 1 else "%d props" % paths.size()
	_menu.add_submenu_node_item("Move %s to" % what, sub)
	if paths.size() == 1:
		_menu.add_item("Edit parts…", 4)
	_menu.add_item("Find textures", 1)
	_menu.add_item("Remake picture" + ("" if paths.size() == 1 else "s"), 2)
	_menu.add_separator()
	_menu.add_item("Delete %s…" % what, 3)
	_menu.id_pressed.connect(_menu_pick.bind(paths))
	add_child(_menu)
	_menu.popup(Rect2i(Vector2i(get_screen_position() + get_local_mouse_position()), Vector2i.ZERO))


# ---------------------------------------------------------------- adding
## The category new models go into ("" = guess one for each).
func _target_cat() -> String:
	return "" if _cat in ["", PropLib.FAVORITES, PropLib.RECENT] else _cat


func _add_files() -> void:
	WsUI.pick_many(self, "props", _import, "Add models to the library (%s)" % (_target_cat() if _target_cat() != "" else "best-guess categories"))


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
	_pick_dlg.title = "Add which models%s?" % ((" to " + _target_cat()) if _target_cat() != "" else "")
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
	var dups := 0
	var scaled := 0
	var split_files := 0
	var split_parts := 0
	var errors := []
	var last := ""
	for i in paths.size():
		ws.status("Adding %d / %d: %s…" % [i + 1, paths.size(), paths[i].get_file()])
		var r: Dictionary = await PropLib.add(paths[i], cat)
		if r.ok:
			if r.get("dup", false):
				dups += 1
			else:
				ok += 1
				if r.get("scaled", false):
					scaled += 1
			last = r.path
			if _split_on_add and not r.get("dup", false) and PropLib.part_names(r.path).size() >= 2:
				ws.status("Splitting %s into separate props…" % paths[i].get_file())
				var sr: Dictionary = await PropLib.split(r.path)
				if sr.ok:
					split_files += 1
					split_parts += sr.made.size()
					last = sr.made[0]
		else:
			errors.append(r.error)
	_busy = false
	EditorInterface.get_resource_filesystem().scan()
	_fill_cats()
	_fill_list()
	if last != "":
		_open(last)
	var notes := ""
	if split_files > 0:
		notes += "  Split %d file%s into %d separate props." % [split_files, "" if split_files == 1 else "s", split_parts]
	if dups > 0:
		notes += "  %d already in the library." % dups
	if scaled > 0:
		notes += "  %d were huge (centimetres?) and got scaled down: check their Size." % scaled
	if errors.is_empty():
		ws.status("Added %d model%s%s.%s" % [ok, "" if ok == 1 else "s", (" to " + cat) if cat != "" else "", notes])
	else:
		ws.status("Added %d, skipped %d: %s%s" % [ok, errors.size(), errors[0], notes], true)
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


func _selected_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for i in _list.get_selected_items():
		out.append(str(_list.get_item_metadata(i)))
	return out


func _on_selection() -> void:
	var sel := _selected_paths()
	if sel.size() == 1:
		_open(sel[0])
	elif sel.size() > 1:
		_bulk_form(sel)


func _make_missing_thumbs() -> void:
	var todo := PackedStringArray()
	for p in PropLib.all():
		if (p.res as PropData).thumbnail == null:
			todo.append(p.path)
	await _remake_thumbs(todo)


func _remake_thumbs(paths: PackedStringArray) -> void:
	if _busy:
		return
	_busy = true
	var done := 0
	for i in paths.size():
		ws.status("Drawing pictures %d / %d…" % [i + 1, paths.size()])
		if await PropLib.make_thumbnail(PropLib.get_maker(), paths[i]):
			done += 1
	_busy = false
	EditorInterface.get_resource_filesystem().scan()
	_fill_list()
	ws.status("Drew %d picture%s." % [done, "" if done == 1 else "s"])


# ---------------------------------------------------------------- several props at once
func _bulk_form(paths: PackedStringArray) -> void:
	_cur = null
	_cur_path = ""
	_stage.clear()
	WsUI.clear(_form)
	_form.add_child(WsUI.header("%d PROPS" % paths.size()))
	_form.add_child(WsUI.label("Changes here apply to all of them.", 12, WsUI.C_DIM))
	var cats := [["(keep)", ""]]
	for c in PropLib.categories():
		cats.append([c, c])
	cats.append(["New category…", NEW_CAT])
	_form.add_child(WsUI.row("Move to", WsUI.options(cats, "", _bulk_move.bind(paths)), 90))
	_form.add_child(WsUI.row("Bump into", WsUI.options([["(keep)", ""], ["Its shape (fast: wrapped, openings kept)", "mesh"], ["Its exact shape (always)", "exact"], ["A box around it", "box"], ["Nothing", "none"]], "", _bulk_set.bind(paths, "collision")), 90))
	_form.add_child(WsUI.row("Random turn", WsUI.options([["(keep)", ""], ["Yes", true], ["No", false]], "", _bulk_set.bind(paths, "random_yaw")), 90))
	_form.add_child(WsUI.row("Lean on slopes", WsUI.options([["(keep)", ""], ["Yes", true], ["No", false]], "", _bulk_set.bind(paths, "align_to_floor")), 90))
	var tl := LineEdit.new()
	tl.placeholder_text = "type a tag, press Enter"
	tl.text_submitted.connect(_bulk_tag.bind(paths))
	_form.add_child(WsUI.row("Add a tag", tl, 90))
	var bh := HFlowContainer.new()
	bh.add_child(WsUI.button("★ Star all", _bulk_set.bind(true, paths, "favorite")))
	bh.add_child(WsUI.button("Unstar all", _bulk_set.bind(false, paths, "favorite")))
	bh.add_child(WsUI.button("Remake pictures", _remake_thumbs.bind(paths)))
	bh.add_child(WsUI.button("Find textures", _find_textures.bind(paths), 0, "Put loose texture files on each model's materials, matched by name"))
	bh.add_child(WsUI.button("Delete all…", _ask_delete_many.bind(paths)))
	_form.add_child(bh)


func _bulk_set(v, paths: PackedStringArray, prop: String) -> void:
	if typeof(v) == TYPE_STRING and str(v) == "":
		return
	var old := []
	for p in paths:
		var r = load(p)
		if r is PropData:
			old.append([p, prop, r.get(prop)])
			r.set(prop, v)
			Lib.save(r, p)
	_push("set %s on %d props" % [prop.replace("_", " "), old.size()], _restore.bind(old))
	_fill_cats()
	_fill_list()
	ws.status("Set %s on %d props." % [prop.replace("_", " "), paths.size()])


func _bulk_tag(v: String, paths: PackedStringArray) -> void:
	var t := v.strip_edges().to_lower()
	if t == "":
		return
	var old := []
	for p in paths:
		var r = load(p)
		if r is PropData and not (r as PropData).tags.has(t):
			old.append([p, "tags", (r.tags as PackedStringArray).duplicate()])
			var tags: PackedStringArray = r.tags.duplicate()
			tags.append(t)
			r.tags = tags
			Lib.save(r, p)
	_push("tag %d props" % old.size(), _restore.bind(old))
	ws.status("Tagged %d props \"%s\"." % [paths.size(), t])


func _bulk_move(cat, paths: PackedStringArray) -> void:
	var c := str(cat)
	if c == "":
		return
	if c == NEW_CAT:
		WsUI.ask_text(self, "Name of the new category", "New Category", _new_cat_then_move.bind(paths))
		return
	var moved := PackedStringArray()
	var back := []
	var pairs := []
	var skipped := 0
	for i in paths.size():
		var p := paths[i]
		var r = load(p)
		if not (r is PropData):
			continue
		if i % 8 == 0:
			ws.status("Moving %d / %d…" % [i + 1, paths.size()])
		var was: String = r.category
		var np := _move_one(p, c, false)
		if np == "":
			skipped += 1
			continue
		moved.append(np)
		back.append([np, was])
		pairs.append([p.get_base_dir(), np.get_base_dir()])
	_repoint_many(pairs)                      # one pass over the project for all of them
	if not back.is_empty():
		_push("move %d props" % back.size(), _move_back.bind(back))
	EditorInterface.get_resource_filesystem().scan()
	_fill_cats()
	_fill_list()
	if moved.size() == 1:
		_open(moved[0])
	else:
		_show_empty()
	ws.status("Moved %d prop%s to %s.%s" % [moved.size(), "" if moved.size() == 1 else "s", c,
			("  %d were already there." % skipped) if skipped > 0 else ""])


func _new_cat_then_move(t: String, paths: PackedStringArray) -> void:
	var cname := t.strip_edges().replace("/", "-")
	if cname == "":
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PropLib.ROOT.path_join(cname)))
	_bulk_move(cname, paths)


func _ask_delete_many(paths: PackedStringArray) -> void:
	var dirs := PackedStringArray()
	for p in paths:
		dirs.append(p.get_base_dir())
	WsUI.delete_dialog(self, "Delete props", "Delete these %d props (models and textures)? Ctrl+Z brings them back until you empty the deleted props.\nCopies already placed in maps will be missing their model meanwhile." % dirs.size(), [], _do_delete_many.bind(dirs))


func _do_delete_many(_picked: PackedStringArray, dirs: PackedStringArray) -> void:
	var done := []
	for d in dirs:
		var binned := _bin(d)
		if binned != "":
			done.append([binned, d])
	_push("delete %d props" % done.size(), _unbin.bind(done))
	EditorInterface.get_resource_filesystem().scan()
	_show_empty()
	_fill_cats()
	_fill_list()
	ws.status("Deleted %d props (Ctrl+Z brings them back)." % done.size())


## Move a prop's folder into the hidden bin. Returns where it went, or "".
func _bin(dir: String) -> String:
	var to := BIN.path_join("%d_%s" % [Time.get_unix_time_from_system(), dir.get_file()])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BIN))
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(dir), ProjectSettings.globalize_path(to)) != OK:
		ws.status("Couldn't delete %s." % dir, true)
		return ""
	return to


func _unbin(list: Array) -> void:
	for e in list:
		if DirAccess.dir_exists_absolute(e[0]) and not DirAccess.dir_exists_absolute(e[1]):
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path((e[1] as String).get_base_dir()))
			DirAccess.rename_absolute(ProjectSettings.globalize_path(e[0]), ProjectSettings.globalize_path(e[1]))


func _move_back(list: Array) -> void:
	var pairs := []
	for e in list:
		var np := _move_one(e[0], e[1], false)
		if np != "":
			pairs.append([(e[0] as String).get_base_dir(), np.get_base_dir()])
	_repoint_many(pairs)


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
	if path != _cur_path:
		_rec_key = ""
	_cur_path = path
	_cur = r
	_stage.show_prop(_cur.scene, _cur.scale)
	_stage.show_person(true)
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
	_form.add_child(WsUI.row("Bump into", WsUI.options([["Its shape (fast: wrapped, openings kept)", "mesh"], ["Its exact shape (always: slow to rub against)", "exact"], ["A box around it", "box"], ["Nothing (walk through)", "none"]], r.collision, _put.bind("collision")), 90))
	_form.add_child(WsUI.check("Random turn when placed", r.random_yaw, _put.bind("random_yaw")))
	_form.add_child(WsUI.row("Size wobble ±", WsUI.spin(r.scale_jitter, 0.0, 0.9, 0.05, _put.bind("scale_jitter")), 90))
	_form.add_child(WsUI.row("Sink into floor", WsUI.spin(r.sink, 0.0, 5.0, 0.02, _put.bind("sink")), 90))
	_form.add_child(WsUI.check("Lean with the slope (rocks, debris)", r.align_to_floor, _put.bind("align_to_floor")))
	_form.add_child(WsUI.check("★ Favourite", r.favorite, _put.bind("favorite")))
	var box: AABB = Lib.measure(_stage.prop, false) if _stage.prop else AABB()
	if box.size.length() > 0.0:
		_form.add_child(WsUI.label("About %.1f × %.1f × %.1f m at this size." % [box.size.x * r.scale, box.size.y * r.scale, box.size.z * r.scale], 12, WsUI.C_DIM))
	if r.source_file != "":
		var src := WsUI.label("From: " + r.source_file, 11, WsUI.C_DIM)
		_form.add_child(src)
	var bh := HFlowContainer.new()
	bh.add_child(WsUI.button("Place in level", _place, 0, "Open the level editor's DECORATE mode with this prop picked"))
	bh.add_child(WsUI.button("Edit parts…", _edit_parts.bind(_cur_path), 0, "Pick parts of the model: remove them, move them, or choose how each is bumped into (walk through a door, say)"))
	bh.add_child(WsUI.button("Find textures", _find_textures.bind(PackedStringArray([_cur_path])), 0, "Put loose texture files (albedo, normal, roughness, metallic, AO, height, emission) on the model's materials, matched by name"))
	if r.part_of == "":
		bh.add_child(WsUI.button("Split into separate props…", _ask_split, 0, "This file holds several models (a pack)? Make each one its own prop"))
	elif FileAccess.file_exists(r.part_of):
		bh.add_child(WsUI.button("Show the whole file again", _unhide_pack.bind(r.part_of), 0, "Put the file this prop was split from back in the lists (as one prop)"))
	bh.add_child(WsUI.button("Remake picture", _remake_thumbs.bind(PackedStringArray([_cur_path]))))
	bh.add_child(WsUI.button("Show files", _show_files))
	bh.add_child(WsUI.button("Delete…", _ask_delete.bind(_cur_path)))
	_form.add_child(bh)


func _show_files() -> void:
	EditorInterface.get_file_system_dock().navigate_to_path(_cur_path)


func _save() -> void:
	if _cur and Lib.save(_cur, _cur_path) != OK:
		ws.status("Couldn't save %s" % _cur_path, true)


func _put(v, prop: String) -> void:
	_record(_cur_path, prop, _cur.get(prop))
	_cur.set(prop, v)
	_save()
	if prop in ["display_name", "favorite"]:
		_fill_list()
	if prop == "favorite":
		_fill_cats()


func _put_tags(v: String) -> void:
	var tags := PackedStringArray()
	for t in v.split(",", false):
		if t.strip_edges() != "":
			tags.append(t.strip_edges().to_lower())
	_record(_cur_path, "tags", _cur.tags.duplicate())
	_cur.tags = tags
	_save()


func _put_scale(v: float) -> void:
	_record(_cur_path, "scale", _cur.scale)
	_cur.scale = v
	_save()
	_stage.show_prop(_cur.scene, _cur.scale)
	_stage.show_person(true)


## Change category: the prop's folder moves to the new category's folder.
func _move_to(cat) -> void:
	var c := str(cat)
	if c == _cur.category:
		return
	var was := _cur.category
	var np := _move_one(_cur_path, c)
	if np != "":
		_push("move to " + c, _move_back.bind([[np, was]]))
		_cur_path = np
		_cur = load(np)
		EditorInterface.get_resource_filesystem().scan()
		ws.status("Moved to %s." % c)
	_fill_cats()
	_fill_list()
	_build_form()


## Move one prop's folder into another category. Returns its new card path, or
## "" (already in that category, or it couldn't be moved). With `repoint` off the
## caller fixes the paths afterwards (one pass for many moves).
func _move_one(path: String, c: String, repoint := true) -> String:
	var r = load(path)
	if not (r is PropData):
		return ""
	var from := path.get_base_dir()
	var cat_dir := PropLib.ROOT.path_join(c)
	if from.get_base_dir() == cat_dir:
		return ""                                    # already there
	var to := cat_dir.path_join(from.get_file())
	var n := 2
	while DirAccess.dir_exists_absolute(to):         # a prop with that folder name is there: use name_2
		to = cat_dir.path_join("%s_%d" % [from.get_file(), n])
		n += 1
	var was: String = r.category
	r.category = c
	Lib.save(r, path)
	if not _move_dir(from, to, repoint):
		r.category = was
		Lib.save(r, path)
		ws.status("Couldn't move %s." % from, true)
		return ""
	return to.path_join(path.get_file())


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
	var text := "Delete %s (its model and textures)? Ctrl+Z in the library brings it back until you empty the deleted props." % dir
	if not used.is_empty():
		text += "\n\nIt's placed in: %s\nThose copies will be missing their model." % ", ".join(Array(used).map(func(u): return str(u).get_file()))
	WsUI.delete_dialog(self, "Delete prop", text, [], _do_delete.bind(dir))


func _do_delete(_picked: PackedStringArray, dir: String) -> void:
	var binned := _bin(dir)
	if binned == "":
		return
	_push("delete " + dir.get_file(), _unbin.bind([[binned, dir]]))
	EditorInterface.get_resource_filesystem().scan()
	if _cur_path.begins_with(dir):
		_show_empty()
	_fill_cats()
	_fill_list()
	ws.status("Deleted %s (Ctrl+Z brings it back)." % dir.get_file())


# ---------------------------------------------------------------- splitting packs
func _ask_split() -> void:
	if _cur == null or _busy:
		return
	var names := PropLib.part_names(_cur_path)
	if names.is_empty():
		ws.status("%s is one model (or a rigged character), so there's nothing to split." % _cur.display_name, true)
		return
	if _split_dlg:
		_split_dlg.queue_free()
	_split_dlg = ConfirmationDialog.new()
	_split_dlg.title = "Split %s" % _cur.display_name
	_split_dlg.ok_button_text = "Split"
	var v := WsUI.vbox(3)
	v.add_child(WsUI.label("This file holds %d models. Each one ticked becomes its own prop (with its own picture and size); the whole file is then hidden from the lists. Untick pieces that aren't models of their own." % names.size(), 12, WsUI.C_DIM))
	var head := WsUI.hbox(4)
	head.add_child(WsUI.button("All", _tick_split.bind(true)))
	head.add_child(WsUI.button("None", _tick_split.bind(false)))
	v.add_child(head)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = WsUI.v2(Vector2(420, mini(360, 30 * names.size() + 10)))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var inner := WsUI.vbox(2)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	v.add_child(sc)
	_split_checks.clear()
	for n in names:
		var cb := CheckBox.new()
		cb.text = n
		cb.button_pressed = true
		cb.clip_text = true
		cb.set_meta("part", n)
		inner.add_child(cb)
		_split_checks.append(cb)
	_split_dlg.add_child(v)
	_split_dlg.confirmed.connect(_do_split.bind(_cur_path))
	WsUI.popup(self, _split_dlg, 460)


func _tick_split(on: bool) -> void:
	for c in _split_checks:
		(c as CheckBox).button_pressed = on


func _do_split(card: String) -> void:
	var only := PackedStringArray()
	for c in _split_checks:
		if (c as CheckBox).button_pressed:
			only.append(str((c as CheckBox).get_meta("part")))
	if only.is_empty():
		return
	_busy = true
	ws.status("Splitting into %d props…" % only.size())
	var r: Dictionary = await PropLib.split(card, only)
	_busy = false
	EditorInterface.get_resource_filesystem().scan()
	_fill_cats()
	_fill_list()
	if not r.ok:
		ws.status(r.error, true)
		return
	_push("split " + card.get_base_dir().get_file(), _undo_split.bind(card, r.made))
	_open(r.made[0])
	ws.status("Split into %d separate props (Ctrl+Z puts it back as one)." % r.made.size())


## Undo a split: the parts go to the deleted props, the whole file shows again.
func _undo_split(card: String, made: PackedStringArray) -> void:
	for p in made:
		_bin(p.get_base_dir())
	PropLib.unhide_pack(card)


func _unhide_pack(card: String) -> void:
	if PropLib.unhide_pack(card):
		_fill_cats()
		_fill_list()
		ws.status("The whole file is back in the lists (its separate props stay too).")


# ---------------------------------------------------------------- textures
func _find_textures(paths: PackedStringArray) -> void:
	if _busy:
		return
	_busy = true
	var done := 0
	var surfaces := 0
	var last_err := ""
	for i in paths.size():
		ws.status("Finding textures %d / %d…" % [i + 1, paths.size()])
		var r: Dictionary = await PropLib.apply_textures(paths[i])
		if r.ok:
			done += 1
			surfaces += int(r.filled)
		else:
			last_err = r.error
	_busy = false
	EditorInterface.get_resource_filesystem().scan()
	_fill_list()
	if _cur_path != "" and FileAccess.file_exists(_cur_path):
		_open(_cur_path)
	if done == 0:
		ws.status(last_err, true)
	elif paths.size() == 1:
		ws.status("Put textures on %d material%s." % [surfaces, "" if surfaces == 1 else "s"])
	else:
		ws.status("Textured %d of %d props (%d materials).%s" % [done, paths.size(), surfaces, ("  Last problem: " + last_err) if last_err != "" else ""])


# ---------------------------------------------------------------- parts
func _edit_parts(path: String) -> void:
	if path == "" or not FileAccess.file_exists(path):
		return
	var pe := PartsEditor.new()
	add_child(pe)
	pe.saved.connect(_parts_saved)
	pe.open_for(path)


func _parts_saved(card: String, undo: Dictionary) -> void:
	_push("edit parts", _undo_parts.bind(card, undo))
	await PropLib.make_thumbnail(PropLib.get_maker(), card)
	_fill_list()
	_open(card)
	ws.status("Saved the part changes (Ctrl+Z undoes them)." + (" Copies already placed in levels change too." if undo.backup != "" else " Copies placed before this keep the old version."))


## Undo a parts save: put the old model back (over the same file when it was
## saved in place, so placed copies go back too).
func _undo_parts(card: String, undo: Dictionary) -> void:
	var pd = load(card)
	if not (pd is PropData):
		return
	if str(undo.backup) != "" and FileAccess.file_exists(undo.backup):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(undo.backup), ProjectSettings.globalize_path(undo.scene))
		var back = ResourceLoader.load(undo.scene, "", ResourceLoader.CACHE_MODE_REPLACE)
		if back is PackedScene:
			pd.scene = back
	else:
		var old = load(undo.old)
		if old is PackedScene:
			pd.scene = old
	Lib.save(pd, card)
	EditorInterface.get_resource_filesystem().update_file(undo.scene)
	PropLib.make_thumbnail(PropLib.get_maker(), card)

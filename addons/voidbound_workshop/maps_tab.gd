@tool
extends HSplitContainer
## Workshop MAPS tab: every map in every chapter (built-in ones too).
## Pick one to rename it, write its description, set its picture, see whether it
## has every spot it needs, open it in the 3D editor, test it, or delete it.
## Building the map itself happens in the 3D view with the "Voidbound Map" dock
## (spots, auto-place, navigation); OPEN IN 3D takes you there.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")

const SPOTS := [["survivor", "Survivor spawns", 4], ["killer", "Killer spawn", 1], ["generator", "Generators", 7], ["hook", "Hooks", 4], ["gate", "Exit gates", 2]]

var ws     # workshop_screen.gd
var _gallery: ItemList
var _form: VBoxContainer
var _path := ""                # the MapData .tres
var _md: MapData
var _dirty := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := WsUI.panel()
	left.custom_minimum_size.x = WsUI.s(330)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	var lv := WsUI.vbox(5)
	left.add_child(lv)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", int(WsUI.s(8)))
	lv.add_child(top)
	var title := WsUI.header("MAPS")
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(title)
	top.add_child(WsUI.button("＋ New map", _new_map_level, 0, "From a map model or a blank floor, opened in the level editor"))
	lv.add_child(WsUI.label("Click a map to see it · double-click to edit the level · right-click to delete", 13, WsUI.C_DIM))
	_gallery = WsUI.gallery(150)
	_gallery.fixed_icon_size = Vector2i(int(WsUI.s(190)), int(WsUI.s(107)))
	_gallery.fixed_column_width = int(WsUI.s(210))
	_gallery.item_clicked.connect(_on_gallery_click)
	_gallery.item_activated.connect(_on_gallery_activate)
	lv.add_child(_gallery)
	var right := WsUI.panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size.x = WsUI.s(280)
	add_child(right)
	_form = WsUI.vbox(6)
	right.add_child(WsUI.scroll(_form))
	_rebuild_list()
	_show_empty()


func on_shown() -> void:
	_rebuild_list()
	if _path != "" and not _dirty and ResourceLoader.exists(_path):
		_open(_path)


# ---------------------------------------------------------------- list
func _rebuild_list() -> void:
	if _gallery == null:
		return
	_gallery.clear()
	var maps := Lib.all_maps()
	maps.sort_custom(func(a, b): return a.chapter + a.res.display_name < b.chapter + b.res.display_name)
	for m in maps:
		var pic := ""
		if m.res.preview and m.res.preview.resource_path != "":
			pic = m.res.preview.resource_path
		elif m.res.scene:
			pic = m.res.scene.resource_path
		var name_: String = m.res.display_name if m.res.display_name != "" else m.res.id
		var i := WsUI.gallery_add(_gallery, "%s\n%s" % [name_, Lib.chapter_label(m.chapter)], pic, m.path,
				"%s\n%s\n\nDouble-click to edit the level · right-click to delete" % [name_, m.path])
		if m.path == _path:
			_gallery.select(i)


func _on_gallery_click(index: int, _at: Vector2, button: int) -> void:
	var path := str(_gallery.get_item_metadata(index))
	if button == MOUSE_BUTTON_RIGHT:
		_ask_delete(path)
	elif button == MOUSE_BUTTON_LEFT and path != _path:
		_guard(_open.bind(path))


func _on_gallery_activate(index: int) -> void:
	_path = str(_gallery.get_item_metadata(index))
	_md = load(_path)
	_edit_level()


func _guard(cb: Callable) -> void:
	if _dirty:
		WsUI.confirm(self, "Discard the unsaved changes to this map?", _discard_then.bind(cb))
	else:
		cb.call()


func _discard_then(cb: Callable) -> void:
	_dirty = false
	cb.call()


# ---------------------------------------------------------------- form
func _show_empty() -> void:
	WsUI.clear(_form)
	_form.add_child(WsUI.header("No map open"))
	_form.add_child(WsUI.label("Pick a map on the left, or make one with \"New map…\".\n\n" +
			"A map is a scene with the map model, a Navigation node (where bots can walk) and spots: " +
			"4 survivor spawns, 1 killer spawn, 7 generators, 4+ hooks and 2 exit gates.\n\n" +
			"Build it in the LEVEL EDITOR tab (EDIT LEVEL on a map): click to place the spots, block out, " +
			"paint where bots can walk, light it and test it.", 13, WsUI.C_DIM))


func _open(path: String) -> void:
	var md = load(path)
	if not (md is MapData):
		return
	_md = md
	_path = path
	_dirty = false
	_build_form()


func _build_form() -> void:
	WsUI.clear(_form)
	var top := HFlowContainer.new()
	_form.add_child(top)
	var title := WsUI.header("MAP")
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.x = WsUI.s(80)
	top.add_child(title)
	top.add_child(WsUI.button("SAVE", _save, 80))
	top.add_child(WsUI.button("EDIT LEVEL", _edit_level, 0, "Open it in the Workshop's level editor"))
	top.add_child(WsUI.button("OPEN IN 3D", _open_3d, 0, "Open the map scene in the 3D view (use the Voidbound Map dock there)"))
	top.add_child(WsUI.button("Test as survivor", _test.bind(1)))
	top.add_child(WsUI.button("Test as killer", _test.bind(0)))
	top.add_child(WsUI.button("Delete…", _ask_delete.bind(_path)))
	_form.add_child(WsUI.label("%s  ·  %s" % [Lib.chapter_label(_chapter_of(_path)), _path], 11, WsUI.C_DIM))
	_form.add_child(WsUI.row("Name", WsUI.line(_md.display_name, _put_field.bind("display_name"))))
	var idl := WsUI.line(_md.id, _set_id)
	idl.tooltip_text = "Used by the host's map list and the test buttons. Change it only if nobody depends on it."
	_form.add_child(WsUI.row("ID", idl))
	var desc := TextEdit.new()
	desc.text = _md.description
	desc.custom_minimum_size.y = WsUI.s(60)
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.text_changed.connect(func(): _put_field(desc.text, "description"))
	_form.add_child(WsUI.row("Description", desc))
	_form.add_child(WsUI.check("Enabled (shows up in the host's map list)", _md.enabled, _put_field.bind("enabled")))
	# picture
	var ph := WsUI.hbox(4)
	var pv: TextureRect
	if _md.preview:
		pv = TextureRect.new()
		pv.texture = _md.preview
		pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		pv = WsUI.thumb(_md.scene.resource_path if _md.scene else "", 90)
		pv.tooltip_text = "No picture yet: this is the editor's preview of the scene."
	pv.custom_minimum_size = WsUI.v2(Vector2(240, 135))
	ph.add_child(pv)
	var pb := WsUI.vbox(4)
	pb.add_child(WsUI.button("Take it from the 3D view", _snap_preview, 0, "Open the map in 3D, frame a good shot in the 3D view, then press this"))
	pb.add_child(WsUI.button("Choose picture…", _pick_preview))
	if _md.preview:
		pb.add_child(WsUI.button("Remove picture", _clear_preview))
	ph.add_child(pb)
	_form.add_child(WsUI.row("Picture", ph))
	# scene + checks
	var scene_path := _md.scene.resource_path if _md.scene else ""
	_form.add_child(WsUI.row("Scene", WsUI.label(scene_path if scene_path != "" else "(none)", 12, WsUI.C_TEXT)))
	_form.add_child(WsUI.label("WHAT IT HAS", 14, WsUI.C_GOLD))
	if scene_path == "" or not FileAccess.file_exists(scene_path):
		_form.add_child(WsUI.label("✗ No scene: this map can't be played.", 13, WsUI.C_RED))
		return
	var txt := FileAccess.get_file_as_string(scene_path)
	for sp in SPOTS:
		var have := txt.count("\"spot_%s\"" % sp[0])
		var ok: bool = have >= int(sp[2]) or (str(sp[0]) == "generator" and have >= 5)
		_form.add_child(WsUI.label("%s %s  %d / %d" % ["✓" if have >= int(sp[2]) else ("~" if ok else "✗"), sp[1], have, sp[2]], 13, WsUI.C_OK if ok else WsUI.C_RED))
	var nav := txt.contains("NavigationRegion3D") and (txt.contains("_nav.res") or txt.contains("NavigationMesh"))
	_form.add_child(WsUI.label("✓ Navigation baked" if nav else "✗ Navigation not baked: bots bake it when the match loads (slow). Bake it in the 3D view.", 13, WsUI.C_OK if nav else WsUI.C_DIM))


func _put_field(v, prop: String) -> void:
	_md.set(prop, v)
	_dirty = true


func _set_id(t: String) -> void:
	_md.id = AnimClip.slug(t)
	_dirty = true


func _pick_preview() -> void:
	WsUI.pick_file(self, "image", _preview_chosen, "A picture for the map list")


func _preview_chosen(path: String) -> void:
	var res := Lib.bring_in(path, _chapter_of(_path).path_join("maps"))
	if res == "":
		return
	ws.status("Importing %s…" % res.get_file())
	var ok: bool = await Lib.wait_for_import(PackedStringArray([res]))
	if not ok:
		ws.status("%s is still importing; pick it again in a moment." % res.get_file(), true)
		return
	_md.preview = load(res)
	_dirty = true
	_build_form()


## Photograph the editor's 3D view (frame the shot there first) as the map's picture.
func _snap_preview() -> void:
	if _md == null:
		return
	var open_root := EditorInterface.get_edited_scene_root()
	if _md.scene == null or open_root == null or open_root.scene_file_path != _md.scene.resource_path:
		_open_3d()
		ws.status("Opened %s in the 3D view. Line up a nice shot there, come back and press \"Take it from the 3D view\" again." % _md.display_name)
		return
	var vp := EditorInterface.get_editor_viewport_3d(0)
	if vp == null:
		return
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		ws.status("Couldn't read the 3D view. Switch to it once, then try again.", true)
		return
	var w := 960
	img.resize(w, int(w * float(img.get_height()) / maxf(img.get_width(), 1.0)), Image.INTERPOLATE_LANCZOS)
	var path := _chapter_of(_path).path_join("maps").path_join("%s_preview.png" % (_md.id if _md.id != "" else "map"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if img.save_png(ProjectSettings.globalize_path(path)) != OK:
		ws.status("Could not save %s" % path, true)
		return
	ws.status("Saving %s…" % path.get_file())
	var ok: bool = await Lib.wait_for_import(PackedStringArray([path]))
	if not ok:
		ws.status("%s is still importing; try again in a moment." % path.get_file(), true)
		return
	_md.preview = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	_dirty = true
	_build_form()
	ws.status("Took the picture (%s). Press SAVE to keep it." % path.get_file())


func _clear_preview() -> void:
	_md.preview = null
	_dirty = true
	_build_form()


func _save() -> void:
	if _md == null:
		return
	if _md.id == "":
		ws.status("The map needs an ID.", true)
		return
	for m in Lib.all_maps():
		if m.path != _path and m.res.id == _md.id:
			ws.status("Another map already uses the id '%s'." % _md.id, true)
			return
	if Lib.save(_md, _path) != OK:
		ws.status("Could not save %s" % _path, true)
		return
	_dirty = false
	ws.status("Saved %s." % _path)
	_rebuild_list()


func _chapter_of(path: String) -> String:
	for c in Lib.chapters():
		if path.begins_with(c[0] + "/"):
			return c[0]
	return ws.chapter_dir


# ---------------------------------------------------------------- actions
func _new_map_level() -> void:
	ws.show_tab("level")
	var ed = ws.editors.get("level")
	if ed:
		ed._new_map_dialog()


func _new_map() -> void:
	var dock = ws.plugin.get("map_dock") if ws.plugin else null
	if dock and dock.has_method("_new_map_dialog"):
		dock._new_map_dialog()
	else:
		ws.status("The Voidbound Map dock isn't loaded; re-enable the plugin.", true)


func _edit_level() -> void:
	if _dirty:
		_save()
	ws.show_tab("level")
	var ed = ws.editors.get("level")
	if ed:
		ed.open_map(_path)


func _go_3d() -> void:
	EditorInterface.set_main_screen_editor("3D")


func _open_3d() -> void:
	if _md and _md.scene:
		EditorInterface.open_scene_from_path(_md.scene.resource_path)
		EditorInterface.set_main_screen_editor("3D")


func _test(seat: int) -> void:
	if _md == null:
		return
	if _dirty:
		_save()
	Lib.play_test("-- --test-map=%s --seat=%d" % [_md.id, seat])
	ws.status("Running the game on %s…" % _md.display_name)


func _ask_delete(path: String) -> void:
	var md = load(path)
	if not (md is MapData):
		return
	if Lib.all_maps().size() <= 1:
		ws.status("That's the last map; the game needs at least one.", true)
		return
	var extras := []
	var gone := PackedStringArray([path])
	var files := PackedStringArray()
	if md.scene:
		files.append(md.scene.resource_path)
		var nav: String = md.scene.resource_path.get_basename() + "_nav.res"
		if FileAccess.file_exists(nav):
			files.append(nav)
	if md.preview and md.preview.resource_path != "":
		files.append(md.preview.resource_path)
	for f in files:
		var users := Lib.users_of(f, gone + files)
		if users.is_empty():
			extras.append(["File: %s" % f.get_file(), f, true, true])
		else:
			extras.append(["File: %s  (also used by %s)" % [f.get_file(), users[0].get_file()], f, false, false])
	WsUI.delete_dialog(self, "Delete map", "Move the map \"%s\" (%s) to the trash?\nThe model file it uses stays." % [md.display_name, path],
			extras, _do_delete.bind(path))


func _do_delete(also: PackedStringArray, path: String) -> void:
	for p in PackedStringArray([path]) + also:
		Lib.trash(p)
	EditorInterface.get_resource_filesystem().scan()
	if path == _path:
		_path = ""
		_md = null
		_dirty = false
		_show_empty()
	_rebuild_list()
	ws.status("Moved %s to the trash." % path.get_file())

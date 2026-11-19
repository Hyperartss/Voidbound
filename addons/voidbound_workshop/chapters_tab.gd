@tool
extends HSplitContainer
## Workshop CHAPTERS tab: every chapter (res://chapters/<folder>/chapter.tres),
## built-in ones too. Rename them, set the order, colour, deck box and card frame, turn them on or
## off, see what's in them, make new ones and delete old ones (the whole folder
## goes to the trash). Also cleans up the leftover files from older versions
## (the list in OBSOLETE_FILES.txt).

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")

var ws     # workshop_screen.gd
var _list: VBoxContainer
var _form: VBoxContainer
var _dir := ""
var _ch: ChapterData
var _dirty := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := WsUI.panel()
	left.custom_minimum_size.x = WsUI.s(220)
	add_child(left)
	var lv := WsUI.vbox(5)
	left.add_child(lv)
	lv.add_child(WsUI.header("CHAPTERS"))
	lv.add_child(WsUI.button("New chapter…", _new_chapter))
	lv.add_child(WsUI.button("Clean up leftover files…", _cleanup, 0, "Trash the old stub files listed in OBSOLETE_FILES.txt"))
	lv.add_child(HSeparator.new())
	_list = WsUI.vbox(2)
	lv.add_child(WsUI.scroll(_list))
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
	if _dir != "" and not _dirty and DirAccess.dir_exists_absolute(_dir):
		_open(_dir)


func _rebuild_list() -> void:
	if _list == null:
		return
	WsUI.clear(_list)
	for c in Lib.chapters():
		var ch: ChapterData = c[1]
		var row := WsUI.hbox(2)
		row.add_child(CardUI.deck_icon(ch, WsUI.v2(Vector2(26, 32))))
		var b := WsUI.button("%s%s" % [ch.display_name, "" if ch.enabled else "  (off)"], _guard.bind(_open.bind(c[0])))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.tooltip_text = c[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if c[0] == _dir:
			b.add_theme_color_override("font_color", WsUI.C_GOLD)
		row.add_child(b)
		row.add_child(WsUI.button("✕", _ask_delete.bind(c[0]), 0, "Delete this chapter and everything in it"))
		_list.add_child(row)


func _guard(cb: Callable) -> void:
	if _dirty:
		WsUI.confirm(self, "Discard the unsaved changes to this chapter?", _discard_then.bind(cb))
	else:
		cb.call()


func _discard_then(cb: Callable) -> void:
	_dirty = false
	cb.call()


func _show_empty() -> void:
	WsUI.clear(_form)
	_form.add_child(WsUI.header("No chapter open"))
	_form.add_child(WsUI.label("A chapter is a folder in res://chapters/ holding characters, suites, tonics, chips, animations and maps. " +
			"The game finds every chapter by itself and lists its cards together, in the chapter's colour, with its deck box.\n\n" +
			"Pick one on the left to edit it, or make a new one.", 13, WsUI.C_DIM))


func _open(dir: String) -> void:
	var ch = load(dir.path_join("chapter.tres"))
	if not (ch is ChapterData):
		return
	_dir = dir
	_ch = ch
	_dirty = false
	ws.chapter_dir = dir
	_build_form()
	_rebuild_list()


func _build_form() -> void:
	WsUI.clear(_form)
	var top := HFlowContainer.new()
	_form.add_child(top)
	var title := WsUI.header("CHAPTER")
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.x = WsUI.s(110)
	top.add_child(title)
	top.add_child(WsUI.button("SAVE", _save, 80))
	top.add_child(WsUI.button("Show files", _show_files))
	top.add_child(WsUI.button("Sort files into folders…", _ask_tidy, 0,
			"Give every character, suite, tonic and chip its own folder (characters/<name>/art, model, audio, suites/…) and move the files only it uses into it"))
	top.add_child(WsUI.button("Delete…", _ask_delete.bind(_dir)))
	_form.add_child(WsUI.label(_dir, 11, WsUI.C_DIM))
	_form.add_child(WsUI.row("Name", WsUI.line(_ch.display_name, _put_field.bind("display_name"))))
	_form.add_child(WsUI.row("Subtitle", WsUI.line(_ch.subtitle, _put_field.bind("subtitle"))))
	var desc := TextEdit.new()
	desc.text = _ch.description
	desc.custom_minimum_size.y = WsUI.s(60)
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.text_changed.connect(func(): _put_field(desc.text, "description"))
	_form.add_child(WsUI.row("Description", desc))
	_form.add_child(WsUI.row("Order (lower = first)", WsUI.spin(_ch.order, 0, 9999, 1, _set_int.bind("order"))))
	_form.add_child(WsUI.row("Colour", WsUI.color_btn(_ch.deck_color, _put_field.bind("deck_color"))))
	_form.add_child(WsUI.check("Enabled (its cards and maps are in the game)", _ch.enabled, _put_field.bind("enabled")))
	_form.add_child(_png_row("Deck box PNG", "icon", "A 512×640 PNG, transparent (start from templates/deck_box_blank.png)"))
	_form.add_child(_png_row("Card frame PNG", "card_frame", "A 500×700 PNG with a see-through window (start from templates/card_frame_blank.png)"))
	_form.add_child(WsUI.label("WHAT'S IN IT", 14, WsUI.C_GOLD))
	for k in ["characters", "skins", "perks", "items"]:
		var names := []
		for c in Lib.cards(_dir, k):
			names.append(c.res.display_name)
		_form.add_child(WsUI.label("%s (%d): %s" % [Lib.name_of(k, true), names.size(), ", ".join(names) if not names.is_empty() else "—"], 13, WsUI.C_TEXT))
	var maps := []
	for m in Lib.all_maps():
		if m.chapter == _dir:
			maps.append(m.res.display_name)
	_form.add_child(WsUI.label("Maps (%d): %s" % [maps.size(), ", ".join(maps) if not maps.is_empty() else "—"], 13, WsUI.C_TEXT))


## A row to pick one of the chapter's PNGs.
func _png_row(text: String, prop: String, tip: String) -> Control:
	var fr := WsUI.hbox(4)
	var cur = _ch.get(prop)
	var fpath: String = (cur as Resource).resource_path if cur is Resource else ""
	fr.add_child(WsUI.thumb(fpath, 56))
	var fl := WsUI.label(fpath.get_file() if fpath != "" else "— (drawn)", 12, WsUI.C_TEXT if fpath != "" else WsUI.C_DIM)
	fl.autowrap_mode = TextServer.AUTOWRAP_OFF
	fl.clip_text = true
	fr.add_child(WsUI.expand(fl))
	fr.add_child(WsUI.button("Choose…", _choose_png.bind(prop), 0, tip))
	if fpath != "":
		fr.add_child(WsUI.button("✕", _set_png.bind("", prop), 0, "Back to the drawn one"))
	return WsUI.row(text, fr)


func _choose_png(prop: String) -> void:
	WsUI.pick_file(self, "image", _bring_png.bind(prop), "Choose the PNG")


func _bring_png(path: String, prop: String) -> void:
	var res := Lib.bring_in(path, _dir.path_join("art"))
	if res == "":
		ws.status("Could not copy %s into the project." % path.get_file(), true)
		return
	ws.status("Importing %s…" % res.get_file())
	if not await Lib.wait_for_import(PackedStringArray([res])):
		ws.status("Godot hasn't finished importing %s yet; pick it again in a moment." % res.get_file(), true)
		return
	_set_png(res, prop)


func _set_png(res: String, prop: String) -> void:
	_ch.set(prop, load(res) if res != "" else null)
	_dirty = true
	_build_form()
	ws.status("Set. SAVE the chapter to keep it." if res != "" else "Removed. SAVE to keep it.")


func _put_field(v, prop: String) -> void:
	_ch.set(prop, v)
	_dirty = true


func _set_int(v: float, prop: String) -> void:
	_ch.set(prop, int(v))
	_dirty = true


func _save() -> void:
	if _ch == null:
		return
	if Lib.save(_ch, _dir.path_join("chapter.tres")) != OK:
		ws.status("Could not save the chapter.", true)
		return
	_dirty = false
	ws.status("Saved %s." % _dir.path_join("chapter.tres"))
	_rebuild_list()


func _show_files() -> void:
	EditorInterface.get_file_system_dock().navigate_to_path(_dir.path_join("chapter.tres"))


func _new_chapter() -> void:
	WsUI.ask_text(self, "Name of the new chapter", "New Chapter", _make_chapter)


func _make_chapter(display_name: String) -> void:
	var dir := Lib.new_chapter(display_name)
	EditorInterface.get_resource_filesystem().scan()
	await get_tree().process_frame
	_rebuild_list()
	_open(dir)
	ws.status("Made %s. Set its colour and deck box, then fill it from the other tabs." % dir)


func _ask_delete(dir: String) -> void:
	if Lib.chapters().size() <= 1:
		ws.status("That's the last chapter.", true)
		return
	var counts := []
	for k in ["characters", "skins", "perks", "items"]:
		var n := Lib.cards(dir, k).size()
		if n > 0:
			counts.append("%d %s" % [n, Lib.name_of(k, n != 1).to_lower()])
	var n_clips := Lib.tres_files(dir.path_join("anims")).size()
	if n_clips > 0:
		counts.append("%d animation clip%s" % [n_clips, "" if n_clips == 1 else "s"])
	var n_maps := Lib.all_maps().filter(func(m): return m.chapter == dir).size()
	if n_maps > 0:
		counts.append("%d map%s" % [n_maps, "" if n_maps == 1 else "s"])
	# the game needs a killer, a survivor and a map left over
	for need in [["killers", func(c): return c.res is KillerData], ["survivors", func(c): return c.res is SurvivorData]]:
		var found: Array = Lib.all_cards("characters").filter(need[1])
		if not found.is_empty() and found.all(func(c): return c.chapter == dir):
			ws.status("%s holds every one of the %s; the game needs at least one. Make one somewhere else first." % [Lib.chapter_label(dir), need[0]], true)
			return
	var maps_all := Lib.all_maps()
	if not maps_all.is_empty() and maps_all.all(func(m): return m.chapter == dir):
		ws.status("%s holds every map; the game needs at least one." % Lib.chapter_label(dir), true)
		return
	WsUI.delete_dialog(self, "Delete chapter", "Move the whole folder %s to the trash?\nThat's %s." % [dir, ", ".join(counts) if not counts.is_empty() else "nothing but the chapter itself"],
			[], _do_delete.bind(dir))


func _do_delete(_also: PackedStringArray, dir: String) -> void:
	if Lib.trash(dir) != OK:
		ws.status("Could not move %s to the trash." % dir, true)
		return
	EditorInterface.get_resource_filesystem().scan()
	if dir == _dir:
		_dir = ""
		_ch = null
		_dirty = false
		_show_empty()
	if ws.chapter_dir == dir:
		ws.chapter_dir = Lib.chapters()[0][0] if not Lib.chapters().is_empty() else ""
	_rebuild_list()
	ws.status("Moved %s to the trash." % dir)


# ---------------------------------------------------------------- leftovers
## The files OBSOLETE_FILES.txt lists that still exist.
func _leftovers() -> PackedStringArray:
	var out := PackedStringArray()
	if not FileAccess.file_exists("res://OBSOLETE_FILES.txt"):
		return out
	for line in FileAccess.get_file_as_string("res://OBSOLETE_FILES.txt").split("\n"):
		var t := line.strip_edges().replace("Whole folder:", "").replace("(whole folder)", "").strip_edges()
		if t == "" or t.contains(" ") or not (t.begins_with("chapters/") or t.begins_with("scripts/") or t.begins_with("packs")):
			continue
		var p := "res://" + t.trim_suffix("/")
		if (FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p)) and not out.has(p):
			out.append(p)
	# a folder covers what's inside it
	var keep := PackedStringArray()
	for p in out:
		var inside := false
		for q in out:
			if q != p and p.begins_with(q + "/"):
				inside = true
		if not inside:
			keep.append(p)
	return keep


func _cleanup() -> void:
	var files := _leftovers()
	if files.is_empty():
		ws.status("No leftover files to clean up.")
		return
	var extras := []
	for f in files:
		var users := Lib.users_of(f, files)
		if DirAccess.dir_exists_absolute(f):
			extras.append(["Folder: " + f.trim_prefix("res://"), f, true, true])
		elif users.is_empty():
			extras.append([f.trim_prefix("res://"), f, true, true])
		else:
			extras.append(["%s  (still used by %s)" % [f.trim_prefix("res://"), users[0].get_file()], f, false, false])
	WsUI.delete_dialog(self, "Clean up leftover files", "These are empty stubs from older versions (OBSOLETE_FILES.txt). Tick the ones to trash:",
			extras, _do_cleanup)


func _do_cleanup(picked: PackedStringArray) -> void:
	var n := 0
	for p in picked:
		if Lib.trash(p) == OK:
			n += 1
	EditorInterface.get_resource_filesystem().scan()
	ws.status("Moved %d leftover file(s) / folder(s) to the trash." % n)
	_rebuild_list()


# ---------------------------------------------------------------- sorting files
func _ask_tidy() -> void:
	if _dir == "":
		return
	ws.status("Working out where everything goes…")
	var moves := Lib.tidy_plan(Lib.chapter_card_paths(_dir))
	if moves.is_empty():
		ws.status("%s is already sorted: every card and its files are in their own folders." % Lib.chapter_label(_dir))
		return
	var lines := PackedStringArray()
	for old in moves:
		lines.append("%s  →  %s" % [old.trim_prefix("res://"), (moves[old] as String).trim_prefix(_dir + "/")])
	var shown := lines.slice(0, 14)
	if lines.size() > 14:
		shown.append("… and %d more" % (lines.size() - 14))
	WsUI.confirm(self, "Move %d file(s) of %s into per-card folders?\n\n%s\n\nReferences are updated. Files other things also use stay where they are. (Commit to git first if you want an easy undo.)" % [
			moves.size(), Lib.chapter_label(_dir), "\n".join(shown)], _do_tidy.bind(moves))


func _do_tidy(moves: Dictionary) -> void:
	ws.status("Moving %d file(s)…" % moves.size())
	var done := Lib.tidy_apply(moves)
	await Lib.after_tidy(done)
	var missed := moves.size() - done.size()
	ws.status("Sorted %d file(s) into folders%s." % [done.size(), "" if missed == 0 else " (%d couldn't move: something was already there)" % missed], missed > 0)
	_open(_dir)

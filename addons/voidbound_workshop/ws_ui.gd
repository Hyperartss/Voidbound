@tool
extends RefCounted
## Small UI builders shared by the Workshop's editor panels (casino colours).

const C_TEXT := Color(0.95, 0.92, 0.85)
const C_DIM := Color(0.7, 0.64, 0.58)
const C_GOLD := Color(1.0, 0.8, 0.35)
const C_RED := Color(0.85, 0.2, 0.22)
const C_OK := Color(0.45, 0.85, 0.45)
const C_PANEL := Color(0.06, 0.03, 0.05, 0.92)


## The editor's display scale (Editor Settings > Interface > Display Scale).
## Every size in the Workshop goes through this, so it isn't tiny on big screens.
static func s(v: float) -> float:
	return v * (EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0)


static func v2(v: Vector2) -> Vector2:
	return v * s(1.0)


static func fs(size: int) -> int:
	return int(round(s(size)))


static func panel(c := C_PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(c))
	return p


static func style(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.border_color = Color(0.55, 0.4, 0.2, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(s(8)))
	sb.content_margin_left = s(12)
	sb.content_margin_right = s(12)
	sb.content_margin_top = s(10)
	sb.content_margin_bottom = s(10)
	return sb


static func label(text: String, size := 15, color := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size + 1))
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func header(text: String) -> Label:
	return label(text, 21, C_GOLD)


static func button(text: String, cb: Callable, min_w := 0.0, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(s(min_w), s(36))
	b.add_theme_font_size_override("font_size", fs(15))
	b.tooltip_text = tooltip
	b.pressed.connect(cb)
	return b


static func vbox(sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(s(sep + 2)))
	return v


static func hbox(sep := 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(s(sep + 2)))
	return h


static func scroll(child: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(child)
	return sc


static func clear(c: Node) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()


static func expand(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


## "Label   [control]" row.
static func row(text: String, ctrl: Control, label_w := 135.0) -> HBoxContainer:
	var h := hbox(8)
	var l := label(text, 14, C_DIM)
	l.custom_minimum_size.x = s(label_w)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.tooltip_text = text
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctrl)
	return h


static func spin(value: float, min_v: float, max_v: float, step: float, cb: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = step
	sb.value = value
	sb.allow_greater = true
	sb.allow_lesser = true
	sb.custom_minimum_size.x = s(110)
	sb.value_changed.connect(cb)
	return sb


static func line(text: String, cb: Callable, placeholder := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.text_changed.connect(cb)
	return e


static func check(text: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(cb)
	return c


static func color_btn(c: Color, cb: Callable) -> ColorPickerButton:
	var b := ColorPickerButton.new()
	b.color = c
	b.custom_minimum_size = v2(Vector2(80, 32))
	b.color_changed.connect(cb)
	return b


## OptionButton from [[label, value], ...]; cb gets the value.
static func options(items: Array, selected, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.fit_to_longest_item = false
	var sel := 0
	for i in items.size():
		o.add_item(str(items[i][0]), i)
		o.set_item_metadata(i, items[i][1])
		if str(items[i][1]) == str(selected):
			sel = i
	if items.size() > 0:
		o.select(sel)
	o.item_selected.connect(func(i): cb.call(o.get_item_metadata(i)))
	return o


static func slider(value: float, min_v: float, max_v: float, step: float, cb: Callable) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step
	sl.value = value
	sl.custom_minimum_size.x = s(140)
	sl.value_changed.connect(cb)
	return sl


# ---------------------------------------------------------------- files
const FILTERS := {
	"model": ["*.glb, *.gltf, *.fbx, *.blend, *.obj, *.dae ; 3D models"],
	"props": ["*.glb, *.gltf, *.fbx, *.blend, *.obj, *.dae ; 3D models", "*.pmx, *.pmd, *.mqo, *.x, *.3ds, *.stl, *.ply, *.vrm, *.usdz ; Models that need converting first"],
	"image": ["*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga, *.svg ; Images"],
	"audio": ["*.wav, *.ogg, *.mp3 ; Sounds"],
	"script": ["*.gd ; GDScript"],
}
static var _last_dir := ""


## Opens a file picker over the whole computer; cb gets the absolute path.
static func pick_file(owner: Node, kind: String, cb: Callable, title := "") -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.filters = PackedStringArray(FILTERS.get(kind, []))
	fd.title = title if title != "" else "Choose a file"
	fd.use_native_dialog = true
	fd.size = Vector2i(900, 600)
	if _last_dir != "":
		fd.current_dir = _last_dir
	elif OS.get_environment("HOME") != "":
		fd.current_dir = OS.get_environment("HOME")
	fd.file_selected.connect(func(path: String):
		_last_dir = path.get_base_dir()
		cb.call(path)
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	owner.add_child(fd)
	fd.popup_centered()


## Pick several files (cb gets a PackedStringArray) or, with kind "folder", one folder (cb gets [path]).
static func pick_many(owner: Node, kind: String, cb: Callable, title := "") -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_DIR if kind == "folder" else FileDialog.FILE_MODE_OPEN_FILES
	fd.access = FileDialog.ACCESS_FILESYSTEM
	if kind != "folder":
		fd.filters = PackedStringArray(FILTERS.get(kind, []))
	fd.title = title if title != "" else "Choose files"
	fd.use_native_dialog = true
	fd.size = Vector2i(900, 600)
	if _last_dir != "":
		fd.current_dir = _last_dir
	elif OS.get_environment("HOME") != "":
		fd.current_dir = OS.get_environment("HOME")
	fd.files_selected.connect(func(paths: PackedStringArray):
		if not paths.is_empty():
			_last_dir = paths[0].get_base_dir()
		cb.call(paths)
		fd.queue_free())
	fd.dir_selected.connect(func(path: String):
		_last_dir = path
		cb.call(PackedStringArray([path]))
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	owner.add_child(fd)
	fd.popup_centered()


## A small text prompt (name of a new pack, a clip ...).
static func ask_text(owner: Node, title: String, initial: String, cb: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = title
	var e := LineEdit.new()
	e.text = initial
	e.custom_minimum_size.x = s(360)
	d.add_child(e)
	d.register_text_enter(e)
	d.confirmed.connect(func():
		var t := e.text.strip_edges()
		if t != "":
			cb.call(t)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	popup(owner, d, 400)
	e.grab_focus.call_deferred()
	e.select_all.call_deferred()


static func confirm(owner: Node, text: String, cb: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = text
	d.get_label().custom_minimum_size.x = s(400)
	d.confirmed.connect(func():
		cb.call()
		d.queue_free())
	d.canceled.connect(d.queue_free)
	popup(owner, d, 440)


## Pick one entry from a list (animations inside a model ...).
static func choose(owner: Node, title: String, items: PackedStringArray, cb: Callable, multi := false) -> void:
	var d := ConfirmationDialog.new()
	d.title = title
	var list := ItemList.new()
	list.custom_minimum_size = v2(Vector2(420, 320))
	list.select_mode = ItemList.SELECT_MULTI if multi else ItemList.SELECT_SINGLE
	for it in items:
		list.add_item(it)
	d.add_child(list)
	d.confirmed.connect(func():
		var picked := PackedStringArray()
		for i in list.get_selected_items():
			picked.append(items[i])
		if not picked.is_empty():
			cb.call(picked)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	popup(owner, d, 460)


## "Delete X?" with a tick box for each extra thing that can go with it.
## extras: [[label, path, checked, enabled], ...]; cb gets the ticked paths.
static func delete_dialog(owner: Node, title: String, text: String, extras: Array, cb: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = title
	d.ok_button_text = "Move to trash"
	var v := vbox(4)
	v.custom_minimum_size = v2(Vector2(480, 0))
	v.add_child(_wide(label(text, 14, C_TEXT), 480))
	var boxes := []
	if not extras.is_empty():
		v.add_child(label("Also move to the trash:", 13, C_DIM))
		var list := vbox(2)
		for e in extras:
			var c := CheckBox.new()
			c.text = str(e[0])
			c.button_pressed = bool(e[2])
			c.disabled = not bool(e[3])
			c.tooltip_text = str(e[1])
			list.add_child(c)
			boxes.append([c, str(e[1])])
		var sc := ScrollContainer.new()
		sc.custom_minimum_size.y = s(mini(260, 30 * extras.size() + 8))
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		v.add_child(sc)
	v.add_child(_wide(label("Files go to your system trash, so you can get them back.", 12, C_DIM), 480))
	d.add_child(v)
	d.confirmed.connect(func():
		var picked := PackedStringArray()
		for b in boxes:
			if (b[0] as CheckBox).button_pressed and not (b[0] as CheckBox).disabled:
				picked.append(b[1])
		cb.call(picked)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	popup(owner, d, 520)


## A wrapping label sized for a dialog: without a width it wraps every word onto
## its own line and the dialog comes out very tall.
static func _wide(l: Label, w: float) -> Label:
	l.custom_minimum_size.x = s(w)
	return l


## Show a dialog at a fixed width and only as tall as its contents.
static func popup(owner: Node, d: AcceptDialog, w: float) -> void:
	owner.add_child(d)
	d.popup_centered(Vector2i(int(s(w)), 1))
	_fit.call_deferred(d)


static func _fit(d: Window) -> void:
	if is_instance_valid(d) and d.visible:
		d.reset_size()
		d.move_to_center()


# ---------------------------------------------------------------- thumbnails
## A small picture of any project file: images show as themselves, models,
## scenes and materials get the editor's own rendered preview (like the
## FileSystem dock). Empty path = an empty box of the same size.
static func thumb(path: String, px := 48) -> TextureRect:
	var t := Thumb.new()
	t.custom_minimum_size = v2(Vector2(px, px))
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.load_path(path)
	return t


class Thumb extends TextureRect:
	var _want := ""

	func load_path(path: String) -> void:
		_want = path
		texture = null
		tooltip_text = path
		if path == "" or not ResourceLoader.exists(path):
			return
		var lower := path.get_extension().to_lower()
		if lower in ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]:
			var tex = load(path)
			if tex is Texture2D:
				texture = tex
				return
		EditorInterface.get_resource_previewer().queue_resource_preview(path, self, "_on_preview", path)

	func _on_preview(path: String, preview: Texture2D, _small: Texture2D, _userdata) -> void:
		if path == _want and preview:
			texture = preview


# ---------------------------------------------------------------- galleries
## A grid of pictures with names under them (like a file browser in thumbnail view).
static func gallery(px := 96) -> ItemList:
	var il := ItemList.new()
	il.icon_mode = ItemList.ICON_MODE_TOP
	il.max_columns = 0
	il.same_column_width = true
	il.fixed_column_width = int(s(px + 28))
	il.fixed_icon_size = Vector2i(int(s(px)), int(s(px)))
	il.max_text_lines = 2
	il.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	il.size_flags_vertical = Control.SIZE_EXPAND_FILL
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	il.add_theme_font_size_override("font_size", fs(13))
	il.add_theme_constant_override("h_separation", int(s(10)))
	il.add_theme_constant_override("v_separation", int(s(10)))
	return il


## Add an entry; `picture` is any project file (image, model, scene) or "".
## The entry's metadata is `meta`.
static func gallery_add(il: ItemList, text: String, picture: String, meta, tooltip := "") -> int:
	var i := il.add_item(text)
	il.set_item_metadata(i, meta)
	il.set_item_tooltip(i, tooltip if tooltip != "" else text)
	if picture == "" or not ResourceLoader.exists(picture):
		il.set_item_icon(i, _blank_icon())
		return i
	if picture.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]:
		var tex = load(picture)
		il.set_item_icon(i, tex if tex is Texture2D else _blank_icon())
		return i
	il.set_item_icon(i, _blank_icon())
	var sink := GallerySink.new()
	sink.il = il
	il.add_child(sink)
	EditorInterface.get_resource_previewer().queue_resource_preview(picture, sink, "_on_preview", [i, meta])
	return i


static var _blank: Texture2D


static func _blank_icon() -> Texture2D:
	if _blank == null:
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0.06))
		_blank = ImageTexture.create_from_image(img)
	return _blank


class GallerySink extends Node:
	var il: ItemList

	func _on_preview(_path: String, preview: Texture2D, _small: Texture2D, ud) -> void:
		var i: int = ud[0]
		if preview and is_instance_valid(il) and i < il.item_count and str(il.get_item_metadata(i)) == str(ud[1]):
			il.set_item_icon(i, preview)
		queue_free()


## Add an entry whose picture is the game's own card for `r` (the same card the
## lobby and the bar show, placeholder art included). kind: characters / skins /
## perks / items.
static func gallery_add_card(il: ItemList, text: String, r: Resource, kind: String, meta, tooltip := "") -> int:
	var i := il.add_item(text)
	il.set_item_metadata(i, meta)
	il.set_item_tooltip(i, tooltip if tooltip != "" else text)
	il.set_item_icon(i, _blank_icon())
	var card: Control = null
	var sz := Vector2.ZERO
	match kind:
		"characters":
			sz = Vector2(204, 288)
			card = CardUI.character_card(r, null, sz)
		"skins":
			sz = Vector2(165, 225)
			card = CardUI.skin_card(r, sz)
		"perks":
			sz = Vector2(165, 225)
			card = CardUI.perk_card(r, sz)
		"items":
			sz = Vector2(165, 195)
			card = CardUI.item_token(r, sz)
	if card == null:
		return i
	_shooter(il).add(i, meta, card, sz)
	return i


static func _shooter(il: ItemList) -> CardShot:
	for c in il.get_children():
		if c is CardShot:
			return c
	var cs := CardShot.new()
	cs.il = il
	il.add_child(cs)
	return cs


## Forget queued card pictures (call before refilling the gallery).
static func gallery_reset(il: ItemList) -> void:
	il.clear()
	for c in il.get_children():
		if c is CardShot:
			(c as CardShot).queue.clear()


## Renders cards into pictures one at a time in a hidden viewport.
class CardShot extends Node:
	var il: ItemList
	var queue: Array = []
	var busy := false

	func add(i: int, meta, card: Control, sz: Vector2) -> void:
		queue.append([i, meta, card, sz])
		if not busy:
			_run()

	func _run() -> void:
		busy = true
		while not queue.is_empty() and is_inside_tree():
			var job: Array = queue.pop_front()
			var vp := SubViewport.new()
			vp.transparent_bg = true
			vp.size = Vector2i(job[3])
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			vp.gui_disable_input = true
			add_child(vp)
			var card: Control = job[2]
			vp.add_child(card)
			card.position = Vector2.ZERO
			card.size = job[3]
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if is_instance_valid(il) and int(job[0]) < il.item_count and str(il.get_item_metadata(job[0])) == str(job[1]):
				var img := vp.get_texture().get_image()
				if img and not img.is_empty():
					il.set_item_icon(job[0], ImageTexture.create_from_image(img))
			vp.queue_free()
		busy = false

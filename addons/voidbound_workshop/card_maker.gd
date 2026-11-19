@tool
extends VBoxContainer
## One Workshop tab per kind: CHARACTERS (model in -> character out), SUITES (skins),
## TONICS (perks: icon in -> tonic out) and CHIPS (items). `fixed_kind` picks which.
## Two pages: a gallery of every one of that kind in every chapter (built-in ones
## too) with their pictures, and the editor (its fields on the left; the model on the
## game's rig and the card as the lobby shows it on the right). Click a card to edit
## it, right-click to delete it. SAVE writes ordinary .tres files into the chapter.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const PreviewStage := preload("res://addons/voidbound_workshop/preview_stage.gd")

var ws     # workshop_screen.gd
## "characters", "skins", "perks" or "items" (set before it's added).
var fixed_kind := "characters"

const PREVIEW_POSES := ["idle", "move", "crouch", "work", "downed", "carried", "hooked", "carry", "stunned"]

var kind := ""
var entry := {}
var _path := ""                # the card's .tres ("" = not saved yet)
var _chapter := ""             # chapter folder it lives in / will be saved in
var _model_path := ""          # where its fitted model scene lives
var _id_touched := false
var _dirty := false
var _busy := false

var _gallery: ItemList
var _gallery_page: VBoxContainer
var _edit_page: HSplitContainer
var _empty: Label
var _filter := ""              # chapter folder shown in the list ("" = all)
var _filter_opt: OptionButton
var _form: VBoxContainer
var _stage: PreviewStage
var _stage_box: VBoxContainer
var _card_box: CenterContainer
var _rig_info: Label
var _preview_pose := "idle"
var _id_edit: LineEdit


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var has_model := fixed_kind in ["characters", "skins"]
	# ================= page 1: the gallery
	_gallery_page = WsUI.vbox(6)
	_gallery_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_gallery_page)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", int(WsUI.s(8)))
	top.add_theme_constant_override("v_separation", int(WsUI.s(6)))
	_gallery_page.add_child(top)
	var title := WsUI.header(Lib.name_of(fixed_kind, true).to_upper())
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.x = WsUI.s(150)
	top.add_child(title)
	match fixed_kind:
		"characters":
			top.add_child(WsUI.button("＋ Survivor from a model", _quick.bind("model", "survivor")))
			top.add_child(WsUI.button("＋ Killer from a model", _quick.bind("model", "killer")))
			top.add_child(WsUI.button("＋ Blank survivor", _blank.bind("survivor")))
			top.add_child(WsUI.button("＋ Blank killer", _blank.bind("killer")))
		"skins":
			top.add_child(WsUI.button("＋ Suite from a model", _quick.bind("model", "skin")))
			top.add_child(WsUI.button("＋ Suite from card art", _quick.bind("image", "skin")))
			top.add_child(WsUI.button("＋ Colour-only suite", _blank.bind("skin")))
		"perks":
			top.add_child(WsUI.button("＋ Tonic from an icon", _quick.bind("image", "perk")))
			top.add_child(WsUI.button("＋ Blank tonic", _blank.bind("perk")))
		"items":
			top.add_child(WsUI.button("＋ Chip from an icon", _quick.bind("image", "item")))
			top.add_child(WsUI.button("＋ Blank chip", _blank.bind("item")))
	var fh := WsUI.hbox(4)
	fh.add_child(WsUI.label("Chapter:", 13, WsUI.C_DIM))
	_filter_opt = OptionButton.new()
	_filter_opt.focus_mode = Control.FOCUS_NONE
	_filter_opt.custom_minimum_size.x = WsUI.s(180)
	_filter_opt.item_selected.connect(_on_filter)
	fh.add_child(_filter_opt)
	top.add_child(fh)
	_gallery_page.add_child(WsUI.label("Click one to edit it · right-click to delete it", 13, WsUI.C_DIM))
	_empty = WsUI.label("None yet. Make one with the ＋ buttons above.", 15, WsUI.C_DIM)
	_empty.visible = false
	_gallery_page.add_child(_empty)
	_gallery = WsUI.gallery(132)
	var icon: Vector2 = {"characters": Vector2(136, 192), "skins": Vector2(118, 161), "perks": Vector2(118, 161), "items": Vector2(118, 140)}.get(fixed_kind, Vector2(120, 160))
	_gallery.fixed_icon_size = Vector2i(WsUI.v2(icon))
	_gallery.fixed_column_width = int(WsUI.s(icon.x + 30))
	_gallery.item_clicked.connect(_on_gallery_click)
	_gallery_page.add_child(_gallery)
	# ================= page 2: the editor
	_edit_page = HSplitContainer.new()
	_edit_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_edit_page.visible = false
	add_child(_edit_page)
	var mid := WsUI.panel()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.2
	mid.custom_minimum_size.x = WsUI.s(340)
	_edit_page.add_child(mid)
	_form = WsUI.vbox(6)
	mid.add_child(WsUI.scroll(_form))
	var right := WsUI.panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size.x = WsUI.s(260)
	_edit_page.add_child(right)
	var rv := WsUI.vbox(6)
	right.add_child(rv)
	_stage_box = WsUI.vbox(4)
	_stage_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_box.size_flags_stretch_ratio = 1.6
	_stage_box.visible = has_model
	rv.add_child(_stage_box)
	_stage = PreviewStage.new()
	_stage.auto_turn = true
	_stage.custom_minimum_size = WsUI.v2(Vector2(240, 240))
	_stage_box.add_child(_stage)
	var ph := HFlowContainer.new()
	_stage_box.add_child(ph)
	ph.add_child(WsUI.label("Pose", 13, WsUI.C_DIM))
	var pose_items := []
	for p in PREVIEW_POSES:
		pose_items.append([p, p])
	ph.add_child(WsUI.options(pose_items, "idle", _set_preview_pose))
	ph.add_child(WsUI.button("Swing", _swing))
	ph.add_child(WsUI.check("Turn", true, _set_turn))
	var ah := HFlowContainer.new()
	_stage_box.add_child(ah)
	ah.add_child(WsUI.button("Use this view as card art", _snap_art.bind("card_art"), 0, "Save what the preview shows as a PNG and put it on the card"))
	if fixed_kind == "characters":
		ah.add_child(WsUI.button("…as HUD portrait", _snap_art.bind("portrait"), 0, "Save the preview as the small portrait used on the HUD"))
	_rig_info = WsUI.label("", 12, WsUI.C_DIM)
	_stage_box.add_child(_rig_info)
	var card_scroll := ScrollContainer.new()
	card_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_scroll.custom_minimum_size.y = WsUI.s(300)
	rv.add_child(card_scroll)
	_card_box = CenterContainer.new()
	_card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_scroll.add_child(_card_box)
	_fill_filter()
	_rebuild_list()
	_show_empty()


func on_shown() -> void:
	_fill_filter()
	_rebuild_list()


func on_chapter_changed() -> void:
	on_shown()


func _swing() -> void:
	if _stage.rig:
		_stage.rig.swing()


func _set_turn(on: bool) -> void:
	_stage.auto_turn = on


func _set_preview_pose(v) -> void:
	_preview_pose = str(v)
	if _stage.rig:
		_stage.rig.pose = _preview_pose
		_stage.rig.speed = 2.3 if _preview_pose in ["move", "carry"] else (0.6 if _preview_pose == "crouch" else 0.0)


## Photograph the preview stage into chapters/<chapter>/art/<id>_<prop>.png.
func _snap_art(prop: String) -> void:
	if kind == "" or _stage.rig == null:
		ws.status("Open a character or suite with a model first.", true)
		return
	if _chapter == "":
		ws.status("Pick a chapter first.", true)
		return
	var turning := _stage.auto_turn
	_stage.auto_turn = false
	await RenderingServer.frame_post_draw
	var img := _stage.viewport.get_texture().get_image()
	_stage.auto_turn = turning
	if img == null:
		return
	# square, centred crop (cards are about square)
	var side := mini(img.get_width(), img.get_height())
	img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	var px := 700 if prop == "card_art" else 256
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	var id := AnimClip.slug(str(entry.get("id", "card")))
	var path := _home().path_join("art").path_join("%s_%s.png" % [id, "card" if prop == "card_art" else "portrait"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if img.save_png(ProjectSettings.globalize_path(path)) != OK:
		ws.status("Could not save %s" % path, true)
		return
	ws.status("Saving %s…" % path.get_file())
	var ok: bool = await Lib.wait_for_import(PackedStringArray([path]))
	if not ok:
		ws.status("%s is still importing; try again in a moment." % path.get_file(), true)
		return
	# a re-taken picture: make sure the new pixels are used
	var tex = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	entry[prop] = path
	_dirty = true
	_build_form()
	_refresh_preview(false)
	ws.status("Card art saved to %s (press SAVE to keep it on the card)." % path if tex else "Saved %s." % path)


func _chapter_path(sub: String) -> String:
	return _chapter.path_join(sub)


## This card's own folder (see Lib.home_of): chapters/<chapter>/characters/<id>/ ...
func _home() -> String:
	return Lib.home_of(_chapter, kind, str(entry.get("id", "")), str(entry.get("character_id", "")))


# ---------------------------------------------------------------- list
func _fill_filter() -> void:
	if _filter_opt == null:
		return
	_filter_opt.clear()
	_filter_opt.add_item("All chapters")
	_filter_opt.set_item_metadata(0, "")
	for c in Lib.chapters():
		_filter_opt.add_item(c[1].display_name)
		_filter_opt.set_item_metadata(_filter_opt.item_count - 1, c[0])
		if c[0] == _filter:
			_filter_opt.select(_filter_opt.item_count - 1)


func _on_filter(i: int) -> void:
	_filter = str(_filter_opt.get_item_metadata(i))
	_rebuild_list()


func _rebuild_list() -> void:
	if _gallery == null or ws == null:
		return
	WsUI.gallery_reset(_gallery)
	var shown := 0
	for c in Lib.all_cards(fixed_kind):
		if _filter != "" and c.chapter != _filter:
			continue
		var r: Resource = c.res
		var name_: String = r.display_name if r.display_name != "" else r.id
		var sub := Lib.chapter_label(c.chapter)
		if r is CharacterData:
			sub = ("Killer · " if r.is_killer() else "Survivor · ") + sub
		elif r is SkinData:
			sub = "for " + r.character_id
		var i := WsUI.gallery_add_card(_gallery, "%s\n%s" % [name_, sub], r, fixed_kind, c.path,
				"%s\n%s\n%s\n\nClick to edit · right-click to delete" % [name_, Lib.chapter_label(c.chapter), c.path])
		if c.path == _path:
			_gallery.select(i)
		shown += 1
	_empty.visible = shown == 0


func _on_gallery_click(index: int, _at: Vector2, button: int) -> void:
	var path := str(_gallery.get_item_metadata(index))
	if button == MOUSE_BUTTON_RIGHT:
		_ask_delete(path)
	elif button == MOUSE_BUTTON_LEFT:
		_guard(_open.bind(path))


func _show_page(editing: bool) -> void:
	_gallery_page.visible = not editing
	_edit_page.visible = editing


func _back() -> void:
	_guard(_go_gallery)


func _go_gallery() -> void:
	kind = ""
	entry = {}
	_path = ""
	_dirty = false
	_stage.clear()
	_rebuild_list()
	_show_page(false)


## The best picture for a card in the list: its art / icon, else its model.
static func _picture_of(r: Resource) -> String:
	for prop in ["card_art", "icon", "portrait", "model_scene"]:
		var v = r.get(prop)
		if v is Resource and (v as Resource).resource_path != "":
			return (v as Resource).resource_path
	return ""


var _sound: AudioStreamPlayer


func _play_sound(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	if _sound == null:
		_sound = AudioStreamPlayer.new()
		add_child(_sound)
	_sound.stream = load(path)
	_sound.play()


func _guard(cb: Callable) -> void:
	if _dirty:
		WsUI.confirm(self, "Discard the unsaved changes?", _discard_then.bind(cb))
	else:
		cb.call()


func _discard_then(cb: Callable) -> void:
	_dirty = false
	cb.call()


# ---------------------------------------------------------------- creating
func _blank(what: String) -> void:
	_guard(_new_entry.bind(what, {}))


func _quick(file_kind: String, what: String) -> void:
	_guard(_pick_new.bind(file_kind, what))


func _pick_new(file_kind: String, what: String) -> void:
	var title := "Choose a %s for the new %s" % ["model" if file_kind == "model" else "picture", _word(what)]
	WsUI.pick_file(self, file_kind, _new_from_file.bind(what), title)


func _new_from_file(path: String, what: String) -> void:
	var nice := path.get_file().get_basename().replace("_", " ").replace("-", " ").strip_edges().capitalize()
	var prop := ""
	match what:
		"survivor", "killer":
			prop = "model_source"
		"skin":
			prop = "model_source" if Lib.kind_of_file(path) == "model" else "card_art"
		"perk", "item":
			prop = "icon"
	_new_entry(what, {"display_name": nice})
	_bring_file(path, prop, Lib.kind_of_file(path))


func _new_entry(what: String, preset: Dictionary) -> void:
	match what:
		"survivor", "killer":
			kind = "characters"
		"skin":
			kind = "skins"
		"perk":
			kind = "perks"
		"item":
			kind = "items"
	entry = _defaults(what)
	entry.merge(preset, true)
	if str(entry.get("display_name", "")) == "":
		entry["display_name"] = "New " + _word(what)
	_chapter = _filter if _filter != "" else ws.chapter_dir
	entry["id"] = _unique_id(AnimClip.slug(entry.display_name))
	_path = ""
	_model_path = ""
	_id_touched = false
	_dirty = true
	_show_page(true)
	_build_form()
	_refresh_preview(true)
	ws.status("New %s (not saved yet). Pick its chapter, fill it in and press SAVE." % _word(what).to_lower())


func _open(path: String) -> void:
	var r = load(path)
	kind = Lib.kind_of(r)
	if kind == "" or kind == "anims":
		return
	entry = _entry_from(r)
	_path = path
	_chapter = _chapter_of(path)
	_id_touched = true
	_dirty = false
	_show_page(true)
	_build_form()
	_refresh_preview(true)
	# saved before auto-rigging existed: the preview is rigged now, SAVE keeps it
	if kind in ["characters", "skins"] and _model_path != "" and ResourceLoader.exists(_model_path) \
			and not Lib.has_skeleton(load(_model_path)) and _needs_bake(entry) and bool(entry.get("model_autorig", true)):
		_dirty = true
		ws.status("%s's model has no skeleton, so the Workshop auto-rigged it (see the preview). Press SAVE to keep the rig." % entry.get("display_name", ""))


## "survivor" -> "Survivor", "perk" -> "Tonic" ...
static func _word(what: String) -> String:
	return {"survivor": "Survivor", "killer": "Killer", "skin": "Suite", "perk": "Tonic", "item": "Chip"}.get(what, what.capitalize())


func _chapter_of(path: String) -> String:
	for c in Lib.chapters():
		if path.begins_with(c[0] + "/"):
			return c[0]
	return ws.chapter_dir


## Fresh entry with the game's default numbers.
func _defaults(what: String) -> Dictionary:
	var r: Resource
	match what:
		"killer":
			r = KillerData.new()
		"survivor":
			r = SurvivorData.new()
		"skin":
			r = SkinData.new()
		"perk":
			r = PerkData.new()
		_:
			r = ItemData.new()
	var d := _entry_from(r)
	d["is_free"] = true
	d["bloodpoint_cost"] = 0
	match what:
		"survivor":
			# SurvivorData values from the Unity project (Hunk)
			d["walk_speed"] = 2.3
			d["sprint_speed"] = 4.0
			d["crouch_speed"] = 1.1
		"skin":
			var chars := Lib.all_characters()
			if not chars.is_empty():
				var ch: CharacterData = chars[0]
				d["character_id"] = ch.id
				d["model_height"] = (ch as KillerData).body_height if ch is KillerData else 1.8
	d["model_fit"] = true
	return d


## Resource -> editable dictionary (file fields hold res:// paths).
func _entry_from(r: Resource) -> Dictionary:
	var e := {}
	for prop in r.get_property_list():
		if not (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v = r.get(prop.name)
		match typeof(v):
			TYPE_OBJECT:
				e[prop.name] = (v as Resource).resource_path if v is Resource else ""
			TYPE_COLOR:
				e[prop.name] = Lib.color_hex(v)
			TYPE_DICTIONARY:
				e[prop.name] = (v as Dictionary).duplicate()
			TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR3:
				e[prop.name] = v
	if r is CharacterData:
		e["role"] = "killer" if (r as CharacterData).is_killer() else "survivor"
	elif r is PerkData:
		e["role"] = ["killer", "survivor", "both"][(r as PerkData).role]
	# the model: either a scene the Workshop fitted, or a plain model file
	var h := (r as KillerData).body_height if r is KillerData else 1.8
	if r is SkinData:
		var ch := _character(str(e.get("character_id", "")))
		h = (ch as KillerData).body_height if ch is KillerData else 1.8
	e["model_height"] = h
	e["model_yaw"] = 0.0
	e["model_scale"] = 1.0
	e["model_fit"] = false
	e["model_autorig"] = true
	e["model_source"] = ""
	_model_path = ""
	if r.get("model_scene") is PackedScene:
		var ms: PackedScene = r.get("model_scene")
		var fit := Lib.fit_of(ms)
		if fit.is_empty():
			e["model_source"] = ms.resource_path
		else:
			_model_path = ms.resource_path
			e["model_source"] = str(fit.get("source", ""))
			e["model_height"] = float(fit.get("height", h))
			e["model_yaw"] = float(fit.get("yaw", 0.0))
			e["model_scale"] = float(fit.get("scale", 1.0))
			e["model_fit"] = bool(fit.get("fit", true))
			e["model_autorig"] = bool(fit.get("auto_rig", true))
	e.erase("model_scene")
	return e


## Write the dictionary into a resource (loads the files it points at).
func _apply(r: Resource, e: Dictionary, model: PackedScene) -> void:
	for prop in r.get_property_list():
		if not (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var n: String = prop.name
		if n in ["role", "animations", "model_scene"] or not e.has(n):
			continue
		var v = e[n]
		match int(prop.type):
			TYPE_OBJECT:
				var p := str(v)
				r.set(n, load(p) if p != "" and ResourceLoader.exists(p) else null)
			TYPE_COLOR:
				r.set(n, Lib.to_color(v, r.get(n)))
			TYPE_VECTOR3:
				if v is Vector3:
					r.set(n, v)
			TYPE_BOOL:
				r.set(n, bool(v))
			TYPE_INT:
				r.set(n, int(v))
			TYPE_FLOAT:
				r.set(n, float(v))
			TYPE_STRING:
				r.set(n, str(v))
	if r is PerkData:
		(r as PerkData).role = {"killer": CharacterData.Role.KILLER, "both": CharacterData.Role.BOTH}.get(str(e.get("role", "")), CharacterData.Role.SURVIVOR)
	if r is CharacterData or r is SkinData:
		r.set("model_scene", model)


func _needs_fit(e: Dictionary) -> bool:
	return bool(e.get("model_fit", false)) or absf(float(e.get("model_yaw", 0.0))) > 0.01 or absf(float(e.get("model_scale", 1.0)) - 1.0) > 0.0001


## Fitting, or auto-rigging a model that has no skeleton.
func _needs_bake(e: Dictionary) -> bool:
	if _needs_fit(e):
		return true
	if not bool(e.get("model_autorig", true)):
		return false
	var src := str(e.get("model_source", ""))
	if src == "" or not ResourceLoader.exists(src):
		return false
	var ps := Lib.model_scene(src)
	return ps != null and not Lib.has_skeleton(ps)


## The model scene for the entry (fitted / auto-rigged in memory when needed).
func _model_for(e: Dictionary) -> PackedScene:
	var src := str(e.get("model_source", ""))
	if src == "" or not ResourceLoader.exists(src):
		return null
	var ps := Lib.model_scene(src)
	if ps == null:
		return null
	if not _needs_bake(e):
		return ps
	return Lib.fit_model(ps, {"height": float(e.get("model_height", 1.8)), "yaw": float(e.get("model_yaw", 0.0)),
			"scale": float(e.get("model_scale", 1.0)), "fit": bool(e.get("model_fit", true)),
			"auto_rig": bool(e.get("model_autorig", true))})


func _character(id: String) -> CharacterData:
	for c in Lib.all_characters():
		if c.id == id:
			return c
	return null


func _unique_id(base: String) -> String:
	if base == "":
		base = "card"
	var id := base
	var n := 2
	while Lib.id_taken(kind, id, _path):
		id = "%s_%d" % [base, n]
		n += 1
	return id


# ---------------------------------------------------------------- the form
func _spec() -> Array:
	var model := [
		["", "3D MODEL", "head"],
		["model_source", "Model file (.glb .gltf .fbx .blend .obj .dae)", "file", ["models", "model"]],
		["model_fit", "Auto-fit: scale to the height, feet on the floor", "bool"],
		["model_autorig", "Auto-rig it when it has no skeleton", "bool"],
		["model_height", "Height (m)", "float", [0.2, 10.0, 0.05]],
		["model_yaw", "Model faces", "enum", [["+Z  (Unity / Mixamo)", 0.0], ["-Z  (turn it 180°)", 180.0], ["+X  (turn -90°)", -90.0], ["-X  (turn 90°)", 90.0]]],
		["model_scale", "Scale (when auto-fit is off)", "float", [0.001, 1000.0, 0.01]],
	]
	var store := [
		["", "STORE (THE BAR)", "head"],
		["bloodpoint_cost", "Price ($ cash)", "int", [0, 1000000, 500]],
		["shard_cost", "Price (◆ gold)", "int", [0, 100000, 10]],
		["is_free", "Free: everyone owns it", "bool"],
	]
	match kind:
		"characters":
			var s := [
				["", "CARD", "head"],
				["role", "Side", "enum", [["Survivor", "survivor"], ["Killer", "killer"]]],
				["display_name", "Name", "text"],
				["id", "ID (saves use it, don't change it later)", "id"],
				["description", "Description", "multiline"],
				["card_face", "Your card PNG (whole card, replaces the drawn one)", "file", ["art", "image"]],
				["card_art", "Card art (picture on the drawn card)", "file", ["art", "image"]],
				["portrait", "HUD portrait (optional)", "file", ["art", "image"]],
				["body_color", "Colour (card trim / mannequin)", "color"],
			] + model
			if str(entry.get("role", "survivor")) == "killer":
				s += [
					["", "KILLER STATS", "head"],
					["move_speed", "Move speed (m/s)", "float", [1.0, 12.0, 0.1]],
					["carry_speed_mult", "Speed while carrying", "float", [0.3, 1.0, 0.01]],
					["terror_radius", "Terror radius (m)", "float", [0.0, 100.0, 1.0]],
					["attack_range", "Attack range (m)", "float", [0.5, 10.0, 0.1]],
					["attack_angle", "Attack cone (°)", "float", [10.0, 180.0, 1.0]],
					["attack_cooldown", "Cooldown after a hit (s)", "float", [0.2, 10.0, 0.1]],
					["hook_range", "Hook reach (m)", "float", [1.0, 8.0, 0.1]],
					["field_of_view", "First-person FOV (°)", "float", [50.0, 130.0, 1.0]],
					["", "POWER  (needs a script to do anything)", "head"],
					["power_name", "Power name", "text"],
					["power_description", "Power description", "multiline"],
					["power_cooldown", "Power cooldown (s)", "float", [0.0, 300.0, 0.5]],
					["power_script", "Power script", "script", "KillerPower"],
				]
			else:
				s += [
					["", "SURVIVOR STATS", "head"],
					["walk_speed", "Walk speed (m/s)", "float", [0.5, 10.0, 0.1]],
					["sprint_speed", "Sprint speed (m/s)", "float", [0.5, 12.0, 0.1]],
					["crouch_speed", "Crouch speed (m/s)", "float", [0.2, 6.0, 0.1]],
					["injured_speed_mult", "Speed when injured", "float", [0.3, 1.0, 0.01]],
					["repair_speed_mult", "Repair speed", "float", [0.5, 2.0, 0.01]],
					["heal_speed_mult", "Healing speed", "float", [0.5, 2.0, 0.01]],
					["unhook_speed_mult", "Unhook speed", "float", [0.5, 2.0, 0.01]],
					["", "SOUNDS", "head"],
					["hurt_sound", "Hurt sound", "file", ["audio", "audio"]],
					["sacrifice_sound", "Sacrifice sound", "file", ["audio", "audio"]],
					["", "ABILITY (Q)  (needs a script to do anything)", "head"],
					["ability_name", "Ability name", "text"],
					["ability_description", "Ability description", "multiline"],
					["ability_cooldown", "Cooldown (s)", "float", [0.0, 300.0, 0.5]],
					["ability_script", "Ability script", "script", "SurvivorAbility"],
				]
			s += [["", "", "anims"]]
			return s + store
		"skins":
			return [
				["", "SUITE", "head"],
				["character_id", "For character", "character"],
				["display_name", "Name", "text"],
				["id", "ID", "id"],
				["description", "Description", "multiline"],
				["is_default", "This character's default suite", "bool"],
				["suit", "Suit", "enum", [["(none)", ""], ["♠ Spades", "♠"], ["♥ Hearts", "♥"], ["♣ Clubs", "♣"], ["♦ Diamonds", "♦"], ["★ Star", "★"]]],
				["card_face", "Your card PNG (whole card, optional)", "file", ["art", "image"]],
				["card_art", "Card art (optional)", "file", ["art", "image"]],
				["body_color", "Colour", "color"],
			] + model + store
		"perks":
			return [
				["", "TONIC", "head"],
				["display_name", "Name", "text"],
				["id", "ID", "id"],
				["role", "Who can equip it", "enum", [["Survivors", "survivor"], ["Killers", "killer"], ["Both", "both"]]],
				["description", "Description", "multiline"],
				["art", "Your tonic PNG (whole bottle, replaces the drawn one)", "file", ["art", "image"]],
				["icon", "Label art (on the drawn bottle)", "file", ["art", "image"]],
				["drink_color", "Drink colour (clear = chapter's)", "color"],
				["owner_character", "Taught by (optional)", "character_opt"],
				["", "EFFECT  (empty = W.I.P card)", "head"],
				["effect_script", "Effect script", "script", "PerkEffect"],
			] + store
		"items":
			return [
				["", "CHIP", "head"],
				["display_name", "Name", "text"],
				["id", "ID", "id"],
				["description", "Description", "multiline"],
				["category", "Category", "enum", [["Med-Kit", 0], ["Toolbox", 1], ["Flashlight", 2], ["Map", 3], ["Key", 4], ["Flashbang", 5]]],
				["art", "Your chip PNG (whole chip, replaces the drawn one)", "file", ["art", "image"]],
				["icon", "Icon (on the drawn chip)", "file", ["art", "image"]],
				["token_color", "Chip colour (drawn chip)", "color"],
				["rarity", "Rarity (0-4)", "int", [0, 4, 1]],
				["max_charges", "Charges", "float", [1.0, 500.0, 1.0]],
				["", "EFFECT  (empty = does nothing)", "head"],
				["effect_script", "Effect script", "script", "ItemEffect"],
			] + store
	return []


func _show_empty() -> void:
	WsUI.clear(_form)
	for c in _card_box.get_children():
		c.queue_free()
	_stage.clear()
	_rig_info.text = ""
	_show_page(false)


func _build_form() -> void:
	WsUI.clear(_form)
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", int(WsUI.s(6)))
	top.add_theme_constant_override("v_separation", int(WsUI.s(6)))
	_form.add_child(top)
	top.add_child(WsUI.button("← All " + Lib.name_of(fixed_kind, true).to_lower(), _back))
	var title := WsUI.header(("NEW " if _path == "" else "") + Lib.name_of(kind).to_upper())
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.x = WsUI.s(140)
	top.add_child(title)
	top.add_child(WsUI.button("SAVE", _save, 90))
	if kind == "characters":
		top.add_child(WsUI.button("TEST IN A MATCH", _test, 0, "Save, then run the game straight into a practice match as this character"))
	if _path != "":
		top.add_child(WsUI.button("Inspector", _inspect, 0, "Open the .tres in the Inspector"))
		top.add_child(WsUI.button("Delete…", _ask_delete.bind(_path)))
	# the chapter it's in (picked for new ones)
	if _path == "":
		var items := []
		for c in Lib.chapters():
			items.append([c[1].display_name, c[0]])
		_form.add_child(WsUI.row("Chapter", WsUI.options(items, _chapter, _set_chapter)))
	else:
		_form.add_child(WsUI.label("%s  ·  %s" % [Lib.chapter_label(_chapter), _path], 11, WsUI.C_DIM))
	for f in _spec():
		_form.add_child(_field(f))


func _set_chapter(v) -> void:
	_chapter = str(v)
	ws.chapter_dir = _chapter


func _field(f: Array) -> Control:
	var prop: String = f[0]
	var text: String = f[1]
	var type: String = f[2]
	var opts = f[3] if f.size() > 3 else null
	match type:
		"head":
			var l := WsUI.label(text, 14, WsUI.C_GOLD)
			l.custom_minimum_size.y = WsUI.s(28)
			l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			return l
		"anims":
			return _anim_summary()
		"text":
			return WsUI.row(text, WsUI.line(str(entry.get(prop, "")), _put.bind(prop)))
		"id":
			_id_edit = WsUI.line(str(entry.get(prop, "")), _on_id_typed)
			return WsUI.row(text, _id_edit)
		"multiline":
			var te := TextEdit.new()
			te.text = str(entry.get(prop, ""))
			te.custom_minimum_size.y = WsUI.s(60)
			te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			te.text_changed.connect(func(): _put(te.text, prop))
			return WsUI.row(text, te)
		"float":
			return WsUI.row(text, WsUI.spin(float(entry.get(prop, 0.0)), opts[0], opts[1], opts[2], _put.bind(prop)))
		"int":
			return WsUI.row(text, WsUI.spin(float(entry.get(prop, 0)), opts[0], opts[1], opts[2], _put_int.bind(prop)))
		"bool":
			return WsUI.check(text, bool(entry.get(prop, false)), _put.bind(prop))
		"color":
			return WsUI.row(text, WsUI.color_btn(Lib.to_color(entry.get(prop, "#00000000" if prop == "drink_color" else "#999999"), Color.GRAY), _put_color.bind(prop)))
		"enum":
			return WsUI.row(text, WsUI.options(opts, entry.get(prop, opts[0][1]), _on_enum.bind(prop)))
		"character", "character_opt":
			var items := []
			if type == "character_opt":
				items.append(["(nobody)", ""])
			for c in Lib.all_characters():
				items.append(["%s  (%s)" % [c.display_name, "killer" if c.is_killer() else "survivor"], c.id])
			return WsUI.row(text, WsUI.options(items, entry.get(prop, ""), _on_character.bind(prop)))
		"file":
			return _file_row(prop, text, opts[1])
		"script":
			return _script_row(prop, text, str(opts))
	return Control.new()


func _file_row(prop: String, text: String, file_kind: String) -> Control:
	var h := WsUI.hbox(4)
	var val := str(entry.get(prop, ""))
	if file_kind in ["image", "model"]:
		h.add_child(WsUI.thumb(val, 56))
	var shown := WsUI.label(val.get_file() if val != "" else "—", 12, WsUI.C_TEXT if val != "" else WsUI.C_DIM)
	shown.autowrap_mode = TextServer.AUTOWRAP_OFF
	shown.clip_text = true
	shown.tooltip_text = val
	h.add_child(WsUI.expand(shown))
	if file_kind == "audio" and val != "":
		h.add_child(WsUI.button("▶", _play_sound.bind(val), 0, "Listen"))
	h.add_child(WsUI.button("Choose…", _choose_file.bind(prop, file_kind)))
	if val != "":
		h.add_child(WsUI.button("✕", _set_file.bind("", prop), 0, "Remove"))
	return WsUI.row(text, h)


func _script_row(prop: String, text: String, base: String) -> Control:
	var h := WsUI.hbox(4)
	var val := str(entry.get(prop, ""))
	var shown := WsUI.label(val.get_file() if val != "" else "— (W.I.P)", 12, WsUI.C_TEXT if val != "" else WsUI.C_DIM)
	shown.autowrap_mode = TextServer.AUTOWRAP_OFF
	shown.clip_text = true
	shown.tooltip_text = val
	h.add_child(WsUI.expand(shown))
	if val == "":
		h.add_child(WsUI.button("New…", _new_script.bind(prop, base), 0, "Write a %s script with every hook ready, and open it" % base))
		h.add_child(WsUI.button("Choose…", _choose_file.bind(prop, "script")))
	else:
		h.add_child(WsUI.button("Edit", _edit_script.bind(val)))
		h.add_child(WsUI.button("✕", _set_file.bind("", prop), 0, "Remove (the file stays)"))
	return WsUI.row(text, h)


func _anim_summary() -> Control:
	var v := WsUI.vbox(3)
	var h := WsUI.hbox(6)
	v.add_child(h)
	h.add_child(WsUI.expand(WsUI.label("ANIMATIONS", 14, WsUI.C_GOLD)))
	h.add_child(WsUI.button("Edit animations…", _edit_anims))
	var a: Dictionary = entry.get("animations", {})
	var parts := []
	for st in a:
		var val = a[st]
		parts.append("%s: %s" % [st, (val as Resource).resource_path.get_file().get_basename() if val is Resource else str(val)])
	v.add_child(WsUI.label(", ".join(parts) if not parts.is_empty() else "Procedural (walk, crouch, repair, hooked …, works on any humanoid skeleton). Make or import clips in the ANIMATIONS tab.", 12, WsUI.C_DIM))
	return v


# ---------------------------------------------------------------- editing
func _put(value, prop: String) -> void:
	entry[prop] = value
	_dirty = true
	if prop == "display_name" and not _id_touched and _path == "":
		entry["id"] = _unique_id(AnimClip.slug(str(value)))
		if _id_edit:
			_id_edit.text = entry.id
	_refresh_preview(prop in ["model_height", "model_yaw", "model_fit", "model_scale", "model_autorig", "body_color"])


func _put_int(value: float, prop: String) -> void:
	_put(int(value), prop)


func _put_color(c: Color, prop: String) -> void:
	_put(Lib.color_hex(c), prop)


func _on_id_typed(t: String) -> void:
	_id_touched = true
	entry["id"] = AnimClip.slug(t)
	_dirty = true


func _on_enum(v, prop: String) -> void:
	if prop == "role" and kind == "characters" and str(v) != str(entry.get("role", "")):
		# the stats differ per side: start from that side's defaults, keep the rest
		var keep := entry.duplicate()
		entry = _defaults(str(v))
		for k in ["display_name", "id", "description", "card_face", "card_art", "portrait", "body_color", "model_source",
				"model_yaw", "model_fit", "model_scale", "model_autorig", "animations", "is_free", "bloodpoint_cost", "shard_cost"]:
			if keep.has(k):
				entry[k] = keep[k]
		entry["role"] = str(v)
		entry["model_height"] = 2.3 if str(v) == "killer" else 1.8
		_dirty = true
		_build_form()
		_refresh_preview(true)
		return
	_put(v, prop)
	if prop == "model_yaw":
		_refresh_preview(true)


func _on_character(v, prop: String) -> void:
	_put(v, prop)
	if prop == "character_id":
		var ch := _character(str(v))
		if ch:
			entry["model_height"] = (ch as KillerData).body_height if ch is KillerData else 1.8
			_build_form()
		_refresh_preview(true)


func _choose_file(prop: String, file_kind: String) -> void:
	WsUI.pick_file(self, file_kind, _bring_file.bind(prop, file_kind))


## Copy the picked file into the chapter, let Godot import it, then use it.
func _bring_file(path: String, prop: String, file_kind: String) -> void:
	if path == "" or prop == "":
		return
	var sub := {"model": "model", "image": "art", "audio": "audio", "script": ""}.get(file_kind, "art") as String
	var res := Lib.bring_in(path, _home().path_join(sub))
	if res == "":
		ws.status("Could not copy %s into the project." % path.get_file(), true)
		return
	_busy = true
	ws.status("Importing %s…" % res.get_file())
	var ok: bool = await Lib.wait_for_import(PackedStringArray([res]))
	_busy = false
	if not ok:
		ws.status("Godot hasn't finished importing %s yet; pick it again in a moment." % res.get_file(), true)
		return
	if prop == "model_source" and str(entry.get("display_name", "")).begins_with("New "):
		entry["display_name"] = res.get_file().get_basename().replace("_", " ").capitalize()
	ws.status("%s is in the project: %s" % [res.get_file(), res])
	_set_file(res, prop)


func _set_file(res: String, prop: String) -> void:
	entry[prop] = res
	_dirty = true
	_build_form()
	_refresh_preview(prop == "model_source")


func _new_script(prop: String, base: String) -> void:
	var id := str(entry.get("id", "card"))
	var path: String = _home().path_join(id + ("_power" if base == "KillerPower" else ("_ability" if base == "SurvivorAbility" else "")) + ".gd")
	if not FileAccess.file_exists(path):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			ws.status("Could not write %s" % path, true)
			return
		f.store_string(_script_template(base, str(entry.get("display_name", id))))
		f.close()
	ws.status("Writing %s…" % path.get_file())
	await Lib.wait_for_import(PackedStringArray([path]))
	_set_file(path, prop)
	_edit_script(path)


func _edit_script(path: String) -> void:
	if ResourceLoader.exists(path):
		EditorInterface.edit_script(load(path))
		EditorInterface.set_main_screen_editor("Script")


static func _script_template(base: String, card_name: String) -> String:
	match base:
		"PerkEffect":
			return """extends PerkEffect
## %s. Runs on the host. Override only what you need (scripts/powers/perk_effect.gd).
## `owner` is the Survivor or Killer who equipped it, `cooldown` counts down by itself.


## Events: survivor "hit", "downed", "picked_up", "hooked", "unhooked", "rescued_someone",
## "healed_someone", "gen_done", "escaped" · killer "hit", "downed", "hooked", "kick", "stunned", "gen_done"
func on_event(event: String, _args := {}) -> void:
	pass


func speed_mult() -> float:
	return 1.0


func repair_mult() -> float:
	return 1.0
""" % card_name
		"ItemEffect":
			return """extends ItemEffect
## %s. Runs on the host. Hold F / right mouse to use (scripts/powers/item_effect.gd).


## Every tick while the use key is held. spend(amount) uses charges.
func use(delta: float) -> void:
	pass


## Bots: return true to hold the use key.
func ai_wants_use(_ai) -> bool:
	return false
""" % card_name
		"KillerPower":
			return """extends KillerPower
## %s's power. Runs on the host. Q = primary(), F = secondary() (scripts/powers/killer_power.gd).


func primary() -> void:
	if primary_cd > 0.0:
		return
	primary_cd = data.power_cooldown


func speed_mult() -> float:
	return 1.0


## Bots: set killer.want_ability = true when the power should fire.
func ai_use(_ai, _target, _dist: float, _visible: bool) -> void:
	pass
""" % card_name
		_:
			return """extends SurvivorAbility
## %s's ability (Q). Runs on the host (scripts/powers/survivor_ability.gd).


## Return true if it did something.
func use() -> bool:
	if not is_ready():
		return false
	start_cooldown()
	return true


## Bots: set survivor.want_ability = true when it should fire.
func ai_use(_ai, _killer_dist: float, _threatened: bool) -> void:
	pass
""" % card_name


func _edit_anims() -> void:
	if _dirty or _path == "":
		ws.status("Save the card first, then edit its animations.", true)
		return
	ws.show_tab("anims")
	var ed = ws.editors.get("anims")
	if ed:
		ed.select_character(str(entry.get("id", "")))


func _inspect() -> void:
	if _path != "":
		EditorInterface.edit_resource(load(_path))


# ---------------------------------------------------------------- preview
func _temp_resource() -> Resource:
	var r: Resource
	match kind:
		"characters":
			r = KillerData.new() if str(entry.get("role", "")) == "killer" else SurvivorData.new()
		"skins":
			r = SkinData.new()
		"perks":
			r = PerkData.new()
		"items":
			r = ItemData.new()
	if r == null:
		return null
	_apply(r, entry, null)
	if r is KillerData:
		(r as KillerData).body_height = float(entry.get("model_height", 2.3))
	return r


func _refresh_preview(model_changed := false) -> void:
	for c in _card_box.get_children():
		c.queue_free()
	if kind == "":
		return
	var r := _temp_resource()
	if r == null:
		return
	var card: Control
	match kind:
		"characters":
			card = CardUI.character_card(r, null, WsUI.v2(Vector2(240, 336)))
		"skins":
			card = CardUI.skin_card(r, WsUI.v2(Vector2(180, 252)))
		"perks":
			card = CardUI.perk_card(r, WsUI.v2(Vector2(192, 264)))
		"items":
			card = CardUI.item_token(r, WsUI.v2(Vector2(192, 228)))
	if card:
		_card_box.add_child(card)
	if not model_changed:
		return
	if kind in ["characters", "skins"]:
		var model := _model_for(entry)
		var ch: CharacterData = r if r is CharacterData else _character(str(entry.get("character_id", "")))
		if model == null and r is SkinData and ch:
			model = ch.model_scene
		var rig := _stage.show_model(model, float(entry.get("model_height", 1.8)), Lib.to_color(entry.get("body_color", ""), Color(0.6, 0.6, 0.65)), ch.animations if ch else {})
		rig.pose = _preview_pose
		if rig.skel and bool(Lib.fit_of(model).get("auto_rigged", false)):
			_rig_info.text = "Auto-rigged: the model had no skeleton, so the Workshop built one (hips, spine, head, arms, legs) and skinned the mesh to it. Try the poses; if left and right look swapped, change \"Model faces\"."
		elif rig.skel:
			var all_roles: Array = rig.posable_roles()
			var fingers: int = all_roles.filter(func(x): return AnimClip.FINGER_ROLES.has(x)).size()
			var found: int = all_roles.size() - fingers
			_rig_info.text = "Skeleton: %d of 16 body joints and %d of 30 finger joints recognised%s" % [found, fingers,
					"" if found >= 12 else ". The rig may not move every limb (it looks for bone names like LeftArm, mixamorig:LeftUpLeg, Left knee …)."]
		elif model:
			_rig_info.text = "This model has no skeleton, so it can't be animated. Tick \"Auto-rig it when it has no skeleton\" or use a rigged humanoid model."
		else:
			_rig_info.text = "No model: the game shows the mannequin in this colour."
		if bool(Lib.fit_of(model).get("uprighted", false)) and _rig_info.text != "":
			_rig_info.text += " The model came in upside down or on its side, so the Workshop stood it upright."
	else:
		_stage.clear()
		_rig_info.text = ""


# ---------------------------------------------------------------- save / delete / test
func _save() -> bool:
	if _chapter == "":
		ws.status("Pick a chapter first (make one in the CHAPTERS tab).", true)
		return false
	if _busy:
		ws.status("Wait for the import to finish.", true)
		return false
	var name_ := str(entry.get("display_name", "")).strip_edges()
	if name_ == "":
		ws.status("Give it a name first.", true)
		return false
	var id := AnimClip.slug(str(entry.get("id", "")))
	if id == "":
		id = AnimClip.slug(name_)
	if Lib.id_taken(kind, id, _path):
		ws.status("The id '%s' is already used by another card. Change the ID field." % id, true)
		return false
	entry["id"] = id
	entry["display_name"] = name_
	# the resource (re-used when it exists and the side didn't change)
	var r: Resource = null
	if _path != "" and ResourceLoader.exists(_path):
		r = load(_path)
	var want_killer := kind == "characters" and str(entry.get("role", "")) == "killer"
	if r == null or (kind == "characters" and (r is KillerData) != want_killer):
		var old_anims: Dictionary = r.animations if r is CharacterData else {}
		r = _temp_resource()
		if r is CharacterData:
			(r as CharacterData).animations = old_anims
	var path := _path
	if path == "":
		match kind:
			"skins":
				path = _home().path_join("skin_" + id + ".tres")
			_:
				path = _home().path_join(id + ".tres")
		if FileAccess.file_exists(path):
			ws.status("%s already exists. Change the ID." % path, true)
			return false
	# the model: a fitted scene next to the card's models, or the model file itself
	var model: PackedScene = null
	if kind in ["characters", "skins"] and str(entry.get("model_source", "")) != "":
		if _needs_bake(entry):
			var mp: String = _model_path if _model_path != "" else _home().path_join("model").path_join(id + "_model.tscn")
			var ps := _model_for(entry)
			if ps and Lib.save(ps, mp) == OK:
				_model_path = mp
				model = load(mp)
			else:
				ws.status("Could not save the fitted model scene.", true)
				return false
		else:
			model = Lib.model_scene(str(entry.model_source))
	_apply(r, entry, model)
	if r is KillerData:
		var h := float(entry.get("model_height", 2.3))
		(r as KillerData).body_height = h
		(r as KillerData).camera_position = Vector3(0, snappedf(h * 0.95, 0.01), 0.1)
	if Lib.save(r, path) != OK:
		ws.status("Could not save %s" % path, true)
		return false
	_path = path
	if kind == "characters" and not _has_default_skin(id):
		var sk := SkinData.new()
		sk.id = id + "_default"
		sk.display_name = "Default"
		sk.character_id = id
		sk.is_default = true
		sk.is_free = true
		sk.bloodpoint_cost = 0
		sk.body_color = Lib.to_color(entry.get("body_color", ""), sk.body_color)
		Lib.save(sk, Lib.home_of(_chapter, "skins", sk.id, id).path_join("skin_%s_default.tres" % id))
	_id_touched = true
	_dirty = false
	ws.status("Saved %s. It's in the game the next time you press Play." % path)
	_build_form()
	_rebuild_list()
	_tidy_after_save()
	return true


var _tidying := false


## Put the card and the files only it uses into its own folder (renamed cards,
## models picked from elsewhere in the project ...). Shared files stay put.
func _tidy_after_save() -> void:
	if _path == "":
		return
	var moves := Lib.tidy_plan([_path])
	if moves.is_empty():
		return
	_tidying = true
	_busy = true
	ws.status("Sorting %d file(s) into %s…" % [moves.size(), Lib.home_of_card(_path, load(_path))])
	var done := Lib.tidy_apply(moves)
	await Lib.after_tidy(done)
	_busy = false
	_tidying = false
	if done.is_empty():
		return
	_path = done.get(_path, _path)
	_model_path = done.get(_model_path, _model_path)
	for k in entry.keys():
		if entry[k] is String and done.has(entry[k]):
			entry[k] = done[entry[k]]
	ws.status("Saved. Its files are in %s." % _path.get_base_dir())
	_build_form()
	_rebuild_list()


func _has_default_skin(char_id: String) -> bool:
	for c in Lib.chapters():
		for e in Lib.cards(c[0], "skins"):
			if e.res.character_id == char_id and e.res.is_default:
				return true
	return false


## Delete a card (any chapter, built-in ones too). Offers to take its suites and
## the files only it uses (art, model, sounds, script) along with it.
func _ask_delete(path: String) -> void:
	var r = load(path)
	if r == null:
		return
	var k := Lib.kind_of(r)
	if r is CharacterData:
		var same := Lib.all_cards("characters").filter(func(c): return c.res.is_killer() == r.is_killer())
		if same.size() <= 1:
			ws.status("%s is the last %s; the game needs at least one. Make another first." % [r.display_name, "killer" if r.is_killer() else "survivor"], true)
			return
	var gone := PackedStringArray([path])
	var extras := []
	if r is CharacterData:
		for sk in Lib.all_cards("skins"):
			if sk.res.character_id == r.id:
				gone.append(sk.path)
				extras.append(["Suite: %s" % sk.res.display_name, sk.path, true, true])
	var files := Lib.files_of(r)
	if r is CharacterData:
		for sk in Lib.all_cards("skins"):
			if sk.res.character_id == r.id:
				for f in Lib.files_of(sk.res):
					if not files.has(f):
						files.append(f)
	for f in files:
		var users := Lib.users_of(f, gone + files)
		if users.is_empty():
			extras.append(["File: %s" % f.get_file(), f, true, true])
		else:
			extras.append(["File: %s  (also used by %s)" % [f.get_file(), users[0].get_file()], f, false, false])
	WsUI.delete_dialog(self, "Delete %s" % Lib.name_of(k).to_lower(),
			"Move \"%s\" (%s) to the trash?" % [r.display_name, path], extras, _do_delete.bind(path))


func _do_delete(also: PackedStringArray, path: String) -> void:
	var failed := []
	for p in PackedStringArray([path]) + also:
		if Lib.trash(p) != OK:
			failed.append(p.get_file())
	EditorInterface.get_resource_filesystem().scan()
	if path == _path:
		kind = ""
		entry = {}
		_path = ""
		_dirty = false
		_show_empty()
	_rebuild_list()
	if failed.is_empty():
		ws.status("Moved %s%s to the trash." % [path.get_file(), "" if also.is_empty() else " and %d more file(s)" % also.size()])
	else:
		ws.status("Couldn't trash: %s" % ", ".join(failed), true)


func _test() -> void:
	if (_dirty or _path == "") and not _save():
		return
	while _tidying:
		await get_tree().process_frame
	Lib.play_test("-- --as=%s" % entry.id)
	ws.status("Running the game as %s (bots in the other seats)…" % entry.display_name)

@tool
extends RefCounted
## Project helpers for the Workshop: chapters, finding cards, bringing outside
## files into the project (and waiting for Godot to import them), model fitting.

const CHAPTERS := "res://chapters"
const MODEL_EXT := ["glb", "gltf", "fbx", "blend", "obj"]
const IMAGE_EXT := ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const AUDIO_EXT := ["wav", "ogg", "mp3"]
const FIT_META := "voidbound_fit"


# ---------------------------------------------------------------- chapters
## [[folder, ChapterData], ...] sorted by order. "_template" and friends are skipped.
static func chapters() -> Array:
	var out := []
	for sub in DirAccess.get_directories_at(CHAPTERS):
		if sub.begins_with("_") or sub.begins_with("."):
			continue
		var dir := CHAPTERS.path_join(sub)
		var p := dir.path_join("chapter.tres")
		if not ResourceLoader.exists(p):
			continue
		var ch = load(p)
		if ch is ChapterData:
			out.append([dir, ch])
	out.sort_custom(func(a, b): return a[1].order < b[1].order)
	return out


static func new_chapter(display_name: String) -> String:
	var id := AnimClip.slug(display_name)
	if id == "":
		id = "chapter"
	var base := id
	var n := 2
	while DirAccess.dir_exists_absolute(CHAPTERS.path_join(id)):
		id = "%s_%d" % [base, n]
		n += 1
	var dir := CHAPTERS.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var ch := ChapterData.new()
	ch.id = id
	ch.display_name = display_name
	var order := 0
	for c in chapters():
		order = maxi(order, c[1].order)
	ch.order = order + 10
	ResourceSaver.save(ch, dir.path_join("chapter.tres"))
	return dir


## Every .tres under a folder (recursively).
static func tres_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tres"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(tres_files(dir.path_join(d)))
	return out


## Cards in one chapter: [{"path", "res"}] of the given kind ("characters", "skins", "perks", "items").
static func cards(dir: String, kind: String) -> Array:
	var out := []
	for f in tres_files(dir):
		if f.get_file() == "chapter.tres":
			continue
		var r = load(f)
		if kind_of(r) == kind:
			out.append({"path": f, "res": r})
	out.sort_custom(func(a, b): return str(a.res.display_name) < str(b.res.display_name))
	return out


static func kind_of(r) -> String:
	if r is CharacterData:
		return "characters"
	if r is SkinData:
		return "skins"
	if r is PerkData:
		return "perks"
	if r is ItemData:
		return "items"
	if r is AnimClip:
		return "anims"
	return ""


## Every character in every chapter.
static func all_characters() -> Array:
	var out := []
	for c in chapters():
		for e in cards(c[0], "characters"):
			out.append(e.res)
	return out


## Every animation clip in every chapter: [{"path", "res", "label"}].
static func all_clips() -> Array:
	var out := []
	for c in chapters():
		for f in tres_files(c[0]):
			if f.get_base_dir().get_file() != "anims":
				continue
			var r = load(f)
			if r is AnimClip:
				out.append({"path": f, "res": r, "label": "%s / %s" % [c[0].get_file(), r.display_name if r.display_name != "" else r.id]})
	return out


## True if some card of this kind (in any chapter) already uses the id.
static func id_taken(kind: String, id: String, except_path := "") -> bool:
	for c in chapters():
		for e in cards(c[0], kind):
			if e.path != except_path and str(e.res.id) == id:
				return true
	return false


# ---------------------------------------------------------------- files
static func kind_of_file(path: String) -> String:
	var e := path.get_extension().to_lower()
	if e in MODEL_EXT:
		return "model"
	if e in IMAGE_EXT:
		return "image"
	if e in AUDIO_EXT:
		return "audio"
	if e == "gd":
		return "script"
	return ""


## Copy an outside file into `res_dir` (keeps project files where they are)
## and return its res:// path. Call wait_for_import() before load()ing it.
static func bring_in(src: String, res_dir: String) -> String:
	if src.begins_with("res://"):
		return src
	var local := ProjectSettings.localize_path(src)
	if local.begins_with("res://"):
		return local          # it's already inside the project
	DirAccess.make_dir_recursive_absolute(res_dir)
	var file := _safe_name(src.get_file())
	var dest := res_dir.path_join(file)
	var n := 2
	while FileAccess.file_exists(dest) and FileAccess.get_md5(dest) != FileAccess.get_md5(src):
		dest = res_dir.path_join("%s_%d.%s" % [file.get_basename(), n, file.get_extension()])
		n += 1
	if not FileAccess.file_exists(dest):
		var err := DirAccess.copy_absolute(src, ProjectSettings.globalize_path(dest))
		if err != OK:
			push_warning("[Workshop] could not copy %s (error %d)" % [src, err])
			return ""
		if src.get_extension().to_lower() == "gltf":
			_copy_gltf_parts(src, res_dir)
	return dest


static func _copy_gltf_parts(src: String, res_dir: String) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(src))
	if typeof(d) != TYPE_DICTIONARY:
		return
	for key in ["buffers", "images"]:
		for b in d.get(key, []):
			var u := str(b.get("uri", ""))
			if u == "" or u.begins_with("data:"):
				continue
			u = u.uri_decode()
			var to := ProjectSettings.globalize_path(res_dir.path_join(u))
			DirAccess.make_dir_recursive_absolute(to.get_base_dir())
			if not FileAccess.file_exists(to):
				DirAccess.copy_absolute(src.get_base_dir().path_join(u), to)


static func _safe_name(f: String) -> String:
	var out := ""
	for ch in f:
		out += ch if (ch.is_valid_identifier() or ch in ".-" or ch.is_valid_int()) else "_"
	return out


## Let Godot notice (and import) new files, then wait until they can be loaded.
static func wait_for_import(paths: PackedStringArray) -> bool:
	var efs := EditorInterface.get_resource_filesystem()
	var tree := Engine.get_main_loop() as SceneTree
	efs.scan()
	for i in 1200:              # up to ~20 s for big models
		await tree.process_frame
		if efs.is_scanning():
			continue
		var ok := true
		for p in paths:
			if not ResourceLoader.exists(p):
				ok = false
		if ok:
			return true
	return false


## Save a resource and tell the editor about it.
static func save(r: Resource, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := ResourceSaver.save(r, path)
	if err == OK:
		r.take_over_path(path)
		EditorInterface.get_resource_filesystem().update_file(path)
	return err


# ---------------------------------------------------------------- names shown in the Workshop
## The game's words for each kind (the code keeps its old names: PerkData is a Tonic ...).
const NAMES := {
	"characters": ["Character", "Characters"],
	"skins": ["Suite", "Suites"],
	"perks": ["Tonic", "Tonics"],
	"items": ["Chip", "Chips"],
	"maps": ["Map", "Maps"],
	"anims": ["Animation", "Animations"],
}


static func name_of(kind: String, plural := false) -> String:
	return NAMES.get(kind, [kind, kind])[1 if plural else 0]


## Every card of a kind in every chapter: [{"path", "res", "chapter"}].
static func all_cards(kind: String) -> Array:
	var out := []
	for c in chapters():
		for e in cards(c[0], kind):
			e["chapter"] = c[0]
			out.append(e)
	return out


## Every MapData card: [{"path", "res", "chapter"}].
static func all_maps() -> Array:
	var out := []
	for c in chapters():
		for f in tres_files(c[0]):
			if not FileAccess.get_file_as_string(f).contains("script_class=\"MapData\""):
				continue
			var r = load(f)
			if r is MapData:
				out.append({"path": f, "res": r, "chapter": c[0]})
	out.sort_custom(func(a, b): return str(a.res.display_name) < str(b.res.display_name))
	return out


static func chapter_label(dir: String) -> String:
	var p := dir.path_join("chapter.tres")
	if ResourceLoader.exists(p):
		var ch = load(p)
		if ch is ChapterData:
			return ch.display_name
	return dir.get_file()


# ---------------------------------------------------------------- deleting
## Move a file or folder to the system trash (with Godot's .import / .uid side files).
static func trash(path: String) -> Error:
	var full := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
		return ERR_FILE_NOT_FOUND
	var err := OS.move_to_trash(full)
	for side in [".import", ".uid"]:
		if FileAccess.file_exists(path + side):
			OS.move_to_trash(full + side)
	return err


## Text files (.tres .tscn .gd .godot) in the project that mention `path`, except `ignore`.
static func users_of(path: String, ignore: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var out := PackedStringArray()
	var uid := ""
	if FileAccess.file_exists(path + ".uid"):
		uid = FileAccess.get_file_as_string(path + ".uid").strip_edges()
	elif ResourceLoader.exists(path):
		var id := ResourceLoader.get_resource_uid(path)
		if id != ResourceUID.INVALID_ID:
			uid = ResourceUID.id_to_text(id)
	for f in _text_files("res://"):
		if f == path or ignore.has(f):
			continue
		var txt := FileAccess.get_file_as_string(f)
		if txt.contains(path) or (uid != "" and txt.contains(uid)):
			out.append(f)
	return out


static func _text_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if dir.begins_with("res://.godot") or dir.begins_with("res://refrence") or dir.begins_with("res://.git"):
		return out
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["tres", "tscn", "gd", "godot"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_text_files(dir.path_join(d)))
	return out


## Files a card points at (art, model, sounds, scripts) as res:// paths.
static func files_of(r: Resource) -> PackedStringArray:
	var out := PackedStringArray()
	for prop in r.get_property_list():
		if not (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v = r.get(prop.name)
		if v is Resource and (v as Resource).resource_path.begins_with("res://") and not (v as Resource).resource_path.contains("::"):
			if not (v is AnimClip):
				out.append((v as Resource).resource_path)
	# a model the Workshop fitted also has its source file
	var ms = r.get("model_scene")
	if ms is PackedScene:
		var src := str(fit_of(ms).get("source", ""))
		if src != "" and not out.has(src):
			out.append(src)
	return out


# ---------------------------------------------------------------- running the game
## Run the game (main scene) with extra command-line arguments, e.g.
## "-- --test-map=rpd --seat=1" or "-- --as=hunk" (see scripts/main.gd).
static func play_test(args: String) -> void:
	const KEY := "editor/run/main_run_args"
	var old = ProjectSettings.get_setting(KEY, "")
	ProjectSettings.set_setting(KEY, args)
	EditorInterface.play_main_scene()
	await (Engine.get_main_loop() as SceneTree).create_timer(3.0).timeout
	ProjectSettings.set_setting(KEY, old)


# ---------------------------------------------------------------- models
## Wrap a model so it fits the game: scaled to `height`, feet on the floor,
## centred, turned by `yaw` degrees. The settings ride along as metadata so the
## Workshop can re-open them. Returns an unsaved PackedScene.
static func fit_model(src: PackedScene, opts: Dictionary) -> PackedScene:
	if src == null:
		return null
	var raw: Node = src.instantiate()
	if not (raw is Node3D):
		raw.free()
		return null
	var root := Node3D.new()
	root.name = src.resource_path.get_file().get_basename().validate_node_name() if src.resource_path != "" else "Model"
	var fit := Node3D.new()
	fit.name = "Fit"
	root.add_child(fit)
	fit.add_child(raw)
	fit.owner = root
	raw.owner = root
	var box := measure(raw, true)
	var s := float(opts.get("scale", 1.0))
	var h := float(opts.get("height", 0.0))
	var on := bool(opts.get("fit", true))
	if on and h > 0.0 and box.size.y > 0.0001:
		s = h / box.size.y
	fit.basis = Basis(Vector3.UP, deg_to_rad(float(opts.get("yaw", 0.0)))).scaled(Vector3.ONE * s)
	if on:
		var c := box.get_center()
		fit.position = fit.basis * Vector3(-c.x, -box.position.y, -c.z)
	var meta := opts.duplicate()
	meta["source"] = src.resource_path
	root.set_meta(FIT_META, meta)
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps


## The fit settings of a model made by fit_model, or {} for a plain model.
static func fit_of(ps: PackedScene) -> Dictionary:
	if ps == null:
		return {}
	var n := ps.instantiate()
	var m = n.get_meta(FIT_META, {})
	n.free()
	return m if m is Dictionary else {}


static func measure(n: Node, include_self := false) -> AABB:
	var acc := {"box": AABB(), "any": false}
	_measure(n, Transform3D.IDENTITY, acc, not include_self)
	return acc.box


static func _measure(n: Node, xf: Transform3D, acc: Dictionary, skip_own: bool) -> void:
	var here := xf
	if n is Node3D and not skip_own:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var b: AABB = here * (n as MeshInstance3D).mesh.get_aabb()
		acc.box = (acc.box as AABB).merge(b) if acc.any else b
		acc.any = true
	for c in n.get_children():
		_measure(c, here, acc, false)


static func color_hex(c: Color) -> String:
	return "#" + c.to_html(c.a < 1.0)


static func to_color(v, fallback: Color) -> Color:
	if v is Color:
		return v
	var s := str(v)
	return Color.html(s) if s.is_valid_html_color() else fallback

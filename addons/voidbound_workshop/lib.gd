@tool
extends RefCounted
## Project helpers for the Workshop: chapters, finding cards, bringing outside
## files into the project (and waiting for Godot to import them), model fitting.

const CHAPTERS := "res://chapters"
## Every model format Godot can import (see ws_ui.FILTERS for the file-picker side).
## .blend needs Blender set in Editor Settings › FileSystem › Import › Blender.
const MODEL_EXT := ["glb", "gltf", "fbx", "blend", "obj", "dae"]
const IMAGE_EXT := ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const AUDIO_EXT := ["wav", "ogg", "mp3"]
const FIT_META := "voidbound_fit"
const AutoRig := preload("res://addons/voidbound_workshop/auto_rig.gd")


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
		elif src.get_extension().to_lower() == "obj":
			_copy_obj_parts(dest, src)
	return dest


## An .obj names its material file: copy that (.mtl) and the pictures it names
## next to the copied model, or the model comes into Godot grey.
static func _copy_obj_parts(dest: String, src: String) -> void:
	var dir := dest.get_base_dir()
	for line in FileAccess.get_file_as_string(src).split("\n"):
		var t := line.strip_edges()
		if not t.to_lower().begins_with("mtllib "):
			continue
		var mtl := t.substr(7).strip_edges().replace("\\", "/")
		var from := src.get_base_dir().path_join(mtl)
		if mtl == "" or not FileAccess.file_exists(from):
			continue
		var to := dir.path_join(mtl)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to.get_base_dir()))
		if not FileAccess.file_exists(to):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))
		_copy_mtl_pictures(from, to)


## The pictures a .mtl points at, as files next to it (missing ones left out).
static func _mtl_textures(mtl: String) -> PackedStringArray:
	const PICS := ["map_kd", "map_ka", "map_ks", "map_ke", "map_d", "map_ns", "map_bump", "bump", "norm", "refl", "disp", "decal"]
	var out := PackedStringArray()
	for line in FileAccess.get_file_as_string(mtl).split("\n"):
		var t := line.strip_edges()
		var words := t.split(" ", false)
		if words.is_empty() or not PICS.has(words[0].to_lower()) or words.size() < 2:
			continue
		var u := words[words.size() - 1].replace("\\", "/")      # options may come first (-bm 1)
		var from := mtl.get_base_dir().path_join(u)
		if not FileAccess.file_exists(from):
			from = mtl.get_base_dir().path_join(u.get_file())
		if FileAccess.file_exists(from) and not out.has(from):
			out.append(from)
	return out


## The texture files a .mtl points at, copied with the paths it uses to find them.
static func _copy_mtl_pictures(mtl_from: String, mtl_to: String) -> void:
	for from in _mtl_textures(mtl_from):
		var to := mtl_to.get_base_dir().path_join(from.get_file())
		if FileAccess.file_exists(to):
			continue
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to.get_base_dir()))
		DirAccess.copy_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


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
	# a scene made by model_scene() out of a bare Mesh (.obj) keeps its file here
	var src_path := src.resource_path
	if src_path == "" and raw.has_meta("source"):
		src_path = str(raw.get_meta("source"))
	# Godot's axes are up +Y, left +X, facing +Z: models from other tools can be
	# Y-down, Z-up or rolled 90° (RE2MV .obj files are), so stand them up first
	var fix := upright_fix(raw as Node3D)
	var uprighted := fix != Basis.IDENTITY
	if uprighted:
		(raw as Node3D).basis = fix * (raw as Node3D).basis
	# no skeleton: build one and skin the mesh to it (so the game can animate it)
	var rigged := false
	if bool(opts.get("auto_rig", true)) and raw.find_children("*", "Skeleton3D", true, false).is_empty():
		var baked: Node3D = AutoRig.rig(raw as Node3D, float(opts.get("yaw", 0.0)), src_path)
		if baked:
			raw.free()
			raw = baked
			rigged = true
	var root := Node3D.new()
	root.name = src_path.get_file().get_basename().validate_node_name() if src_path != "" else "Model"
	var fit := Node3D.new()
	fit.name = "Fit"
	root.add_child(fit)
	fit.add_child(raw)
	fit.owner = root
	raw.owner = root
	# a rigged model is rebuilt from scratch, and a scene wrapped out of a bare Mesh
	# (.obj) has no file of its own: both get written into the fitted scene
	if rigged or src.resource_path == "":
		_own(raw, root)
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
	meta["source"] = src_path
	meta["auto_rigged"] = rigged
	meta["uprighted"] = uprighted
	root.set_meta(FIT_META, meta)
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps


static func _own(n: Node, to: Node) -> void:
	for c in n.get_children():
		c.owner = to
		_own(c, to)


## Load a model file (or resource) as a scene. Godot imports some formats as a
## bare Mesh instead of a scene — .obj always does (its .import says type="Mesh") —
## so a mesh is wrapped in a scene here and the rest of the Workshop only ever
## deals with PackedScenes. Returns null when there's no 3D model in it.
static func model_scene(v) -> PackedScene:
	var r = v
	if v is String:
		var path := str(v)
		if path == "" or not ResourceLoader.exists(path):
			return null
		r = load(path)
	if r is PackedScene:
		return r as PackedScene
	if r is Mesh:
		return _wrap_mesh(r as Mesh)
	return null


## A scene holding one MeshInstance3D, for a model Godot imported as a bare Mesh.
static func _wrap_mesh(mesh: Mesh) -> PackedScene:
	var root := Node3D.new()
	var n := (mesh.resource_path.get_file().get_basename() if mesh.resource_path != "" else "Model").validate_node_name()
	root.name = n
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	root.set_meta("source", mesh.resource_path)      # fit_model keeps the file here
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps


## Godot's idea of a standing character: up +Y, its left +X, facing +Z. Models
## from other tools often come Y-down, Z-up or rolled 90° (the RE2MV .obj exports
## do): this is the rotation that stands one up. Basis.IDENTITY when it already is.
static func upright_fix(raw: Node3D) -> Basis:
	var pts := AutoRig.vertices(raw)
	if pts.size() < 8:
		return Basis.IDENTITY
	var lo := pts[0]
	var hi := pts[0]
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var size := hi - lo
	var up_i := 1                                   # a standing figure is tallest along Y
	if size.x > size[up_i]:
		up_i = 0
	if size.z > size[up_i]:
		up_i = 2
	if size[up_i] < 0.0001:
		return Basis.IDENTITY
	var a := (up_i + 1) % 3
	var b := (up_i + 2) % 3
	var lat_i := a if size[a] >= size[b] else b     # left to right is the wider of the other two
	# the feet are the wide, spread-out end: when that end is on top it's upside down
	var low_w := _slab_width(pts, up_i, lo[up_i], lo[up_i] + size[up_i] * 0.1, lat_i)
	var high_w := _slab_width(pts, up_i, hi[up_i] - size[up_i] * 0.1, hi[up_i], lat_i)
	var feet_up := high_w > low_w * 1.2
	var e_up := _axis_vec(up_i) * (-1.0 if feet_up else 1.0)
	var e_lat := _axis_vec(lat_i)
	var e_fwd := e_lat.cross(e_up)
	return Basis(e_lat, e_up, e_fwd).transposed()


static func _axis_vec(i: int) -> Vector3:
	if i == 0:
		return Vector3.RIGHT
	return Vector3.BACK if i == 2 else Vector3.UP


## How wide the points in one slice (along `up_i`) are along `lat_i`.
static func _slab_width(pts: PackedVector3Array, up_i: int, from: float, to: float, lat_i: int) -> float:
	var mn := INF
	var mx := -INF
	for p in pts:
		if p[up_i] < from or p[up_i] > to:
			continue
		mn = minf(mn, p[lat_i])
		mx = maxf(mx, p[lat_i])
	return mx - mn if mx >= mn else 0.0


## True when the model has a Skeleton3D (it can be animated as it is).
static func has_skeleton(ps: PackedScene) -> bool:
	if ps == null:
		return false
	var n := ps.instantiate()
	var has := not n.find_children("*", "Skeleton3D", true, false).is_empty()
	n.free()
	return has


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


# ---------------------------------------------------------------- tidy folders
## Every card gets its own folder, and its files sit in it:
##   <chapter>/characters/<id>/                 the character (+ its power / ability script)
##       art/  audio/  model/                   its pictures, sounds, model (+ textures)
##       suites/<suite>/                        each suite of it, with its own art/ and model/
##   <chapter>/perks/<id>/   <chapter>/items/<id>/   tonics and chips, art/ beside them
## Anims, maps and the chapter's own deck box / card frame stay where they are.
static func home_of(chapter: String, kind: String, id: String, character_id := "") -> String:
	id = AnimClip.slug(id)
	if id == "":
		id = "unnamed"
	match kind:
		"characters":
			return chapter.path_join("characters").path_join(id)
		"skins":
			var who := AnimClip.slug(character_id)
			if who == "":
				return chapter.path_join("characters").path_join("_no_character").path_join("suites").path_join(id)
			# "hunk_default" -> suites/default
			var short := id.trim_prefix(who + "_") if id.begins_with(who + "_") and id.length() > who.length() + 1 else id
			return chapter.path_join("characters").path_join(who).path_join("suites").path_join(short)
		"perks":
			return chapter.path_join("perks").path_join(id)
		"items":
			return chapter.path_join("items").path_join(id)
	return chapter


## The home of a card resource (see home_of).
static func home_of_card(path: String, r: Resource) -> String:
	var ch := chapter_dir_of(path)
	if ch == "" or r == null:
		return ""
	return home_of(ch, kind_of(r), str(r.get("id")), str(r.get("character_id")) if r is SkinData else "")


## The subfolder of a card's home for a file: model/, art/, audio/ or the home itself.
static func sub_for(path: String) -> String:
	var e := path.get_extension().to_lower()
	if kind_of_file(path) == "model" or e in ["tscn", "scn", "bin"]:
		return "model"
	if kind_of_file(path) == "image":
		return "art"
	if kind_of_file(path) == "audio":
		return "audio"
	return ""


## res://chapters/<folder> a path is in ("" = none).
static func chapter_dir_of(path: String) -> String:
	if not path.begins_with(CHAPTERS + "/"):
		return ""
	var rest := path.trim_prefix(CHAPTERS + "/")
	if not rest.contains("/"):
		return ""
	return CHAPTERS.path_join(rest.get_slice("/", 0))


## Only files of the chapters and the assets folder get moved, never code or templates.
static func _movable(f: String) -> bool:
	if f == "" or f.contains("::"):
		return false
	if not (f.begins_with(CHAPTERS + "/") or f.begins_with("res://assets/")):
		return false
	return FileAccess.file_exists(f)


## Folders that hold many models' files: only a model's own files move out of them.
static func _shared_folder(dir: String) -> bool:
	if dir in ["res://", "res://assets", "res://assets/characters", "res://assets/maps", "res://assets/objects", CHAPTERS]:
		return true
	if dir.get_base_dir() == CHAPTERS:
		return true                      # a chapter's top folder
	return dir.get_file() in ["models", "model", "art", "audio", "textures", "characters", "suites", "perks", "items"]


## Files that belong with a model file: its glTF buffers / pictures, the textures
## Godot pulled out of it ("hunk_body_albedo.png" for hunk.glb) and, when the model
## sits alone in its own folder, everything else in that folder (textures/ too).
static func model_companions(f: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := f.get_base_dir()
	var stem := f.get_file().get_basename()
	var models := 0
	for x in DirAccess.get_files_at(dir):
		if kind_of_file(x) == "model":
			models += 1
	if f.get_extension().to_lower() == "gltf":
		var d = JSON.parse_string(FileAccess.get_file_as_string(f))
		if typeof(d) == TYPE_DICTIONARY:
			for key in ["buffers", "images"]:
				for b in d.get(key, []):
					var u := str(b.get("uri", ""))
					if u != "" and not u.begins_with("data:"):
						var p := dir.path_join(u.uri_decode()).simplify_path()
						if FileAccess.file_exists(p) and not out.has(p):
							out.append(p)
	var own := models == 1 and not _shared_folder(dir)
	for p in (_all_files(dir) if own else _files_here(dir)):
		if p == f or out.has(p):
			continue
		var x := p.get_file()
		if own or (x.begins_with(stem + "_") and kind_of_file(x) == "image") or (x.get_basename() == stem and x.get_extension().to_lower() in ["bin", "mtl"]):
			out.append(p)
	# an .obj's material file and the pictures it names
	for p in out.duplicate():
		if p.get_extension().to_lower() != "mtl":
			continue
		for t in _mtl_textures(p):
			if FileAccess.file_exists(t) and not out.has(t):
				out.append(t)
	return out


static func _files_here(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for x in DirAccess.get_files_at(dir):
		if not (x.ends_with(".import") or x.ends_with(".uid")):
			out.append(dir.path_join(x))
	return out


static func _all_files(dir: String) -> PackedStringArray:
	var out := _files_here(dir)
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			out.append_array(_all_files(dir.path_join(d)))
	return out


## Text of every .tres / .tscn / .gd / .godot in the project, for finding who uses what.
static func text_index() -> Dictionary:
	var idx := {}
	for f in _text_files("res://"):
		idx[f] = FileAccess.get_file_as_string(f)
	return idx


static func users_in(idx: Dictionary, path: String, ignore: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	var uid := ""
	if FileAccess.file_exists(path + ".uid"):
		uid = FileAccess.get_file_as_string(path + ".uid").strip_edges()
	elif ResourceLoader.exists(path):
		var id := ResourceLoader.get_resource_uid(path)
		if id != ResourceUID.INVALID_ID:
			uid = ResourceUID.id_to_text(id)
	for f in idx:
		if f == path or ignore.has(f):
			continue
		var txt: String = idx[f]
		if txt.contains("\"%s\"" % path) or (uid != "" and txt.contains("\"%s\"" % uid)):
			out.append(f)
	return out


## What would move to put these cards (and the files only they use) in their homes:
## {old res:// path: new res:// path}. Files other things use too stay where they are.
static func tidy_plan(card_paths: Array, idx := {}) -> Dictionary:
	if idx.is_empty():
		idx = text_index()
	var moves := {}
	var taken := {}
	for path in card_paths:
		if not ResourceLoader.exists(path):
			continue
		var r = load(path)
		var kind := kind_of(r)
		if kind == "" or kind == "anims":
			continue
		var home := home_of_card(path, r)
		if home == "":
			continue
		var files := files_of(r)
		var mine := PackedStringArray([path])
		mine.append_array(files)
		# a character and its suites are one family: art they share goes with the character
		mine.append_array(_family_of(r))
		var wanted := {}
		for f in files:
			if not _movable(f):
				continue
			var sub := sub_for(f)
			var dest := home.path_join(sub).path_join(f.get_file())
			if f.get_base_dir() == dest.get_base_dir():
				continue
			if not users_in(idx, f, mine).is_empty():
				continue             # shared with something else: leave it
			wanted[f] = dest
			if kind_of_file(f) == "model":
				for c in model_companions(f):
					if wanted.has(c) or not users_in(idx, c, mine).is_empty():
						continue
					wanted[c] = home.path_join(sub).path_join(c.trim_prefix(f.get_base_dir() + "/"))
		if path.get_base_dir() != home:
			wanted[path] = home.path_join(path.get_file())
		for old in wanted:
			if moves.has(old):
				continue
			moves[old] = _free_dest(wanted[old], taken)
			taken[moves[old]] = true
	return moves


## The character and every suite of it (cards and the files they use), for `r`
## being a character or a suite.
static func _family_of(r: Resource) -> PackedStringArray:
	var who := ""
	if r is CharacterData:
		who = str(r.id)
	elif r is SkinData:
		who = str(r.character_id)
	var out := PackedStringArray()
	if who == "":
		return out
	for k in ["characters", "skins"]:
		for c in all_cards(k):
			var id := str(c.res.id) if k == "characters" else str(c.res.character_id)
			if id == who:
				out.append(c.path)
				out.append_array(files_of(c.res))
	return out


## `dest`, or dest_2, dest_3 ... when something is (or will be) there already.
static func _free_dest(dest: String, taken: Dictionary) -> String:
	var out := dest
	var n := 2
	while taken.has(out) or FileAccess.file_exists(out):
		out = dest.get_base_dir().path_join("%s_%d.%s" % [dest.get_file().get_basename(), n, dest.get_extension()])
		n += 1
	return out


## Move the files (with their .import / .uid), point every reference at the new
## paths and drop the folders left empty. Returns {old: new} of what moved.
## Call after_tidy() next so Godot re-reads the moved files.
static func tidy_apply(moves: Dictionary) -> Dictionary:
	var done := {}
	for old in moves:
		var new: String = moves[old]
		if not FileAccess.file_exists(old) or FileAccess.file_exists(new):
			continue
		DirAccess.make_dir_recursive_absolute(new.get_base_dir())
		if DirAccess.rename_absolute(ProjectSettings.globalize_path(old), ProjectSettings.globalize_path(new)) != OK:
			push_warning("[Workshop] could not move %s" % old)
			continue
		for side in [".import", ".uid"]:
			if FileAccess.file_exists(old + side):
				DirAccess.rename_absolute(ProjectSettings.globalize_path(old + side), ProjectSettings.globalize_path(new + side))
		done[old] = new
	if done.is_empty():
		return done
	# rewrite the paths in every text file (and the moved files' .import)
	var targets := _text_files("res://")
	for new in done.values():
		if FileAccess.file_exists(new + ".import"):
			targets.append(new + ".import")
	for f in targets:
		var txt := FileAccess.get_file_as_string(f)
		var out := txt
		for old in done:
			out = out.replace("\"%s\"" % old, "\"%s\"" % done[old])
		if out != txt:
			var fa := FileAccess.open(f, FileAccess.WRITE)
			if fa:
				fa.store_string(out)
				fa.close()
	# copies the editor already loaded follow their files
	for old in done:
		if ResourceLoader.has_cached(old):
			var r = load(old)
			if r is Resource:
				(r as Resource).take_over_path(done[old])
	# empty folders left behind
	var dirs := {}
	for old in done:
		dirs[old.get_base_dir()] = true
	for d in dirs:
		_drop_empty(d)
	return done


static func _drop_empty(dir: String) -> void:
	while dir.begins_with("res://") and not _shared_folder(dir) and DirAccess.dir_exists_absolute(dir):
		if not DirAccess.get_files_at(dir).is_empty() or not DirAccess.get_directories_at(dir).is_empty():
			return
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(dir)) != OK:
			return
		dir = dir.get_base_dir()


## After tidy_apply: let Godot find the moved files and re-import the models
## (the textures they reference moved with them).
static func after_tidy(done: Dictionary) -> void:
	if done.is_empty():
		return
	await wait_for_import(PackedStringArray(done.values()))
	var models := PackedStringArray()
	for new in done.values():
		if kind_of_file(new) == "model" and FileAccess.file_exists(new + ".import"):
			models.append(new)
	if not models.is_empty():
		EditorInterface.get_resource_filesystem().reimport_files(models)
		await wait_for_import(models)


## Every card in a chapter (characters first, so suites follow their character).
static func chapter_card_paths(dir: String) -> Array:
	var out := []
	for k in ["characters", "skins", "perks", "items"]:
		for e in cards(dir, k):
			out.append(e.path)
	return out

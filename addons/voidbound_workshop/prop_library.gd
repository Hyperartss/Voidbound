@tool
extends RefCounted
## The prop library: decorations kept in res://library/props/<category>/<name>/,
## each a model (+ its textures) and a PropData card. Add to it over time from
## any folder of models; the level editor places and scatters them.

const Lib := preload("res://addons/voidbound_workshop/lib.gd")

const ROOT := "res://library/props"
const DEFAULT_CATS := ["Furniture", "Structures", "Nature", "Items", "Lights", "Clutter", "Misc"]
## Model files Godot can import.
const SUPPORTED := ["glb", "gltf", "fbx", "obj", "dae", "blend"]
const IMAGES := ["png", "jpg", "jpeg", "webp", "bmp", "tga", "dds", "exr", "hdr"]
## Texture folders next to a model that get copied with it.
const TEX_DIRS := ["textures", "texture", "tex", "maps", "images", "materials", "mats", "img"]
## Why a file can't be added, and what to do instead.
const TIPS := {
	"pmx": "MMD models (.pmx / .pmd) need converting first: open them in Blender with the MMD Tools add-on, then export .glb and add that.",
	"pmd": "MMD models (.pmx / .pmd) need converting first: open them in Blender with the MMD Tools add-on, then export .glb and add that.",
	"mqo": "Metasequoia models (.mqo) need converting first: import them into Blender (MQO add-on) and export .glb.",
	"x": "DirectX .x models need converting first: import into Blender and export .glb.",
	"3ds": "3ds Max .3ds files need converting first: import into Blender and export .glb.",
	"max": ".max files only open in 3ds Max: export .fbx or .glb from there.",
	"zip": "Unzip it first, then add the model inside.",
	"7z": "Unzip it first, then add the model inside.",
	"rar": "Unzip it first, then add the model inside.",
}
const MAX_COPY_FILES := 300
const MAX_COPY_BYTES := 300 * 1024 * 1024
## Pseudo-categories in the browsers.
const FAVORITES := "★ Favourites"
const RECENT := "Recently used"
## Words in a file's path that say which category it belongs in.
const GUESS := [
	["Lights", ["light", "lamp", "lantern", "candle", "torch", "chandelier", "sconce"]],
	["Furniture", ["furniture", "chair", "table", "desk", "bed", "sofa", "couch", "shelf", "cabinet", "bench", "stool", "wardrobe", "locker"]],
	["Nature", ["nature", "tree", "rock", "stone", "plant", "grass", "bush", "flower", "log", "stump", "foliage", "mushroom"]],
	["Structures", ["location", "building", "house", "wall", "door", "window", "stair", "fence", "bridge", "room", "map", "level", "stage", "tower", "ruin"]],
	["Clutter", ["clutter", "junk", "trash", "debris", "box", "crate", "barrel", "bottle", "can", "paper", "book", "pile"]],
	["Items", ["item", "prop", "weapon", "tool", "object"]],
]
## Files to never copy along (they'd be huge or useless in the project).
const SKIP_EXT := ["psd", "blend1", "zip", "7z", "rar", "txt", "db"]

## Props used in the level editor this session, newest first (paths).
static var recent: PackedStringArray = PackedStringArray()


static func note_used(path: String) -> void:
	var i := recent.find(path)
	if i >= 0:
		recent.remove_at(i)
	recent.insert(0, path)
	if recent.size() > 30:
		recent.resize(30)


## Does `r` (at `path`) belong in browser category `cat` ("" = everything)?
static func in_category(r: PropData, path: String, cat: String) -> bool:
	match cat:
		"":
			return true
		FAVORITES:
			return r.favorite
		RECENT:
			return recent.has(path)
	return r.category == cat


## Category for a file, from the words in its path ("" = no idea).
static func guess_category(src: String) -> String:
	var words := _path_words(src)
	for g in GUESS:
		for w in g[1]:
			for pw in words:
				if pw == w or pw == w + "s" or (w.length() > 4 and pw.begins_with(w)):
					return g[0]
	return ""


## Tags from the folders a file sits in and its name ("Sketchfab/Items/old_chair.fbx" -> sketchfab, items, old, chair).
static func guess_tags(src: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in _path_words(src):
		if w.length() >= 3 and not w.is_valid_int() and not out.has(w) and not w in ["home", "media", "storage", "hdd", "asset", "library", "models", "model", "desktop", "downloads", "users", "the", "and", "fbx", "obj", "glb", "gltf", "new", "final"]:
			out.append(w)
	return out


static func _path_words(src: String) -> PackedStringArray:
	var parts := src.get_base_dir().split("/", false)
	var tail := Array(parts).slice(maxi(0, parts.size() - 3))
	var text := (" ".join(tail) + " " + src.get_file().get_basename()).to_lower()
	var clean := ""
	for ch in text:
		clean += ch if (ch.is_valid_identifier() and ch != "_") or ch.is_valid_int() else " "
	return clean.split(" ", false)


## The library prop already made from this exact file, or "".
static func duplicate_of(src: String) -> String:
	var md5 := FileAccess.get_md5(src)
	if md5 == "":
		return ""
	for p in all():
		if (p.res as PropData).source_md5 == md5:
			return p.path
	return ""


static func categories() -> PackedStringArray:
	var out := PackedStringArray(DEFAULT_CATS)
	var d := DirAccess.open(ROOT)
	if d:
		for sub in d.get_directories():
			if not out.has(sub):
				out.append(sub)
	return out


## Every prop: [{path, res}], by category then name.
static func all() -> Array:
	var out := []
	_scan(ROOT, out, 0)
	out.sort_custom(func(a, b): return (a.res.category + "\n" + a.res.display_name.to_lower()) < (b.res.category + "\n" + b.res.display_name.to_lower()))
	return out


static func _scan(dir: String, out: Array, depth: int) -> void:
	var d := DirAccess.open(dir)
	if d == null or depth > 4:
		return
	for f in d.get_files():
		if f.get_extension() == "tres":
			var p := dir.path_join(f)
			var r = load(p)
			if r is PropData:
				out.append({"path": p, "res": r})
	for sub in d.get_directories():
		_scan(dir.path_join(sub), out, depth + 1)


static func matches(r: PropData, words: String) -> bool:
	var q := words.strip_edges().to_lower()
	if q == "":
		return true
	var hay := ("%s %s %s" % [r.display_name, r.category, " ".join(r.tags)]).to_lower()
	for w in q.split(" ", false):
		if not hay.contains(w):
			return false
	return true


static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		out += ch if (ch.is_valid_identifier() or ch.is_valid_int()) else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.strip_edges().trim_prefix("_").trim_suffix("_") if out != "" else "prop"


## Why `path` can't be added ("" if it can).
static func problem(path: String) -> String:
	var ext := path.get_extension().to_lower()
	if SUPPORTED.has(ext):
		return ""
	return TIPS.get(ext, "%s files aren't a model Godot can import (use .glb, .gltf, .fbx, .obj or .dae)." % ext)


## Model files in `dir` (and below, a few levels deep).
static func find_models(dir: String, depth := 0) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null or depth > 4:
		return out
	for f in d.get_files():
		var ext := f.get_extension().to_lower()
		if SUPPORTED.has(ext) or (TIPS.has(ext) and not (ext in ["zip", "7z", "rar"])):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(find_models(dir.path_join(sub), depth + 1))
	return out


## Add one model to the library. Returns {"ok": bool, "path": PropData path, "error": text}.
static func add(src: String, category: String) -> Dictionary:
	var why := problem(src)
	if why != "":
		return {"ok": false, "error": "%s: %s" % [src.get_file(), why]}
	var dup := duplicate_of(src)
	if dup != "":
		return {"ok": true, "path": dup, "error": "", "dup": true}
	if category == "":
		category = guess_category(src)
		if category == "":
			category = "Misc"
	var base := slug(src.get_file().get_basename())
	var dir := ROOT.path_join(category).path_join(base)
	var n := 2
	while DirAccess.dir_exists_absolute(dir) and _source_of(dir) != src:
		dir = ROOT.path_join(category).path_join("%s_%d" % [base, n])
		n += 1
	var card := dir.path_join(base + ".tres")
	if FileAccess.file_exists(card):
		return {"ok": true, "path": card, "error": ""}        # already in the library
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var model := _copy(src, dir)
	if model == "":
		return {"ok": false, "error": "Couldn't copy %s into the project." % src.get_file()}
	_copy_companions(src, dir)
	if not await Lib.wait_for_import(PackedStringArray([model])):
		return {"ok": false, "error": "%s didn't import (for .blend files, Godot needs Blender set in Editor Settings › FileSystem › Import)." % src.get_file()}
	var ps = load(model)
	if not (ps is PackedScene):
		return {"ok": false, "error": "%s didn't import as a model." % src.get_file()}
	var pd := PropData.new()
	pd.id = base
	pd.display_name = src.get_file().get_basename().replace("_", " ").strip_edges()
	pd.category = category
	pd.scene = ps
	pd.source_file = src
	pd.tags = guess_tags(src)
	pd.source_md5 = FileAccess.get_md5(src)
	pd.scale = guess_scale(ps)
	if Lib.save(pd, card) != OK:
		return {"ok": false, "error": "Couldn't save %s" % card}
	await make_thumbnail(get_maker(), card)
	return {"ok": true, "path": card, "error": "", "scaled": pd.scale != 1.0}


## Models from other tools often come in centimetres (or worse): if it would be
## taller than a building, scale it down to something sensible.
static func guess_scale(ps: PackedScene) -> float:
	var n := ps.instantiate()
	if not (n is Node3D):
		n.free()
		return 1.0
	var box := Lib.measure(n, false)
	n.free()
	var h := maxf(box.size.y, maxf(box.size.x, box.size.z))
	if h > 4000.0:
		return 0.001
	if h > 60.0:
		return 0.01
	return 1.0


static func _source_of(dir: String) -> String:
	var d := DirAccess.open(dir)
	if d:
		for f in d.get_files():
			if f.get_extension() == "tres":
				var r = load(dir.path_join(f))
				if r is PropData:
					return r.source_file
	return ""


static func _copy(src: String, dir: String) -> String:
	var dest := dir.path_join(Lib._safe_name(src.get_file()))
	var err := DirAccess.copy_absolute(src, ProjectSettings.globalize_path(dest))
	if err != OK:
		push_warning("[Library] could not copy %s (error %d)" % [src, err])
		return ""
	if src.get_extension().to_lower() == "gltf":
		Lib._copy_gltf_parts(src, dir)
	return dest


## The textures (and .mtl / .bin files) a model needs: for .obj the ones its
## .mtl names; for the rest, images beside it and in texture folders next to it.
static func _copy_companions(src: String, dir: String) -> void:
	var here := src.get_base_dir()
	var files := PackedStringArray()
	if src.get_extension().to_lower() == "obj":
		for line in FileAccess.get_file_as_string(src).split("\n"):
			if line.begins_with("mtllib "):
				var mtl := here.path_join(line.substr(7).strip_edges())
				files.append(mtl)
				for ml in FileAccess.get_file_as_string(mtl).split("\n"):
					var t := ml.strip_edges()
					if t.begins_with("map_") or t.begins_with("bump") or t.begins_with("disp"):
						var parts := t.split(" ", false)
						if parts.size() >= 2:
							files.append(here.path_join(parts[parts.size() - 1].replace("\\", "/")))
	else:
		_images_in(here, "", files, 0)
	var count := 0
	var bytes := 0
	for f in files:
		if count >= MAX_COPY_FILES or bytes >= MAX_COPY_BYTES or not FileAccess.file_exists(f):
			continue
		var rel := f.trim_prefix(here + "/")
		var to := ProjectSettings.globalize_path(dir.path_join(rel))
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		if not FileAccess.file_exists(to) and DirAccess.copy_absolute(f, to) == OK:
			count += 1
			var fa := FileAccess.open(f, FileAccess.READ)
			if fa:
				bytes += fa.get_length()


static func _images_in(dir: String, _rel: String, out: PackedStringArray, depth: int) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		var ext := f.get_extension().to_lower()
		if (IMAGES.has(ext) or ext in ["mtl", "bin"]) and not SKIP_EXT.has(ext):
			out.append(dir.path_join(f))
	if depth < 2:
		for sub in d.get_directories():
			if TEX_DIRS.has(sub.to_lower()):
				_images_in(dir.path_join(sub), "", out, depth + 1)


## Make a placed copy of a prop (for the level editor).
static func instance(pd: PropData, rng_scale := 1.0) -> Node3D:
	if pd == null or pd.scene == null:
		return null
	var n := pd.scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	if n == null:
		return null
	n.scale = Vector3.ONE * pd.scale * rng_scale
	n.set_meta("vb_prop", pd.resource_path)
	if pd.collision != "mesh":
		n.set_meta("vb_collision", pd.collision)
	return n


## Renders library props to little pictures (an off-screen 3D view).
## Add it to the tree once, then: var img: Image = await maker.render(pd)
class ThumbMaker extends SubViewport:
	var _cam: Camera3D
	var _holder: Node3D

	func _init() -> void:
		size = Vector2i(192, 192)
		own_world_3d = true
		transparent_bg = true
		msaa_3d = Viewport.MSAA_4X
		render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.6, 0.6, 0.65)
		env.ambient_light_energy = 0.8
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var we := WorldEnvironment.new()
		we.environment = env
		add_child(we)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-40, 35, 0)
		key.light_energy = 1.3
		add_child(key)
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-15, 200, 0)
		rim.light_energy = 0.6
		rim.light_color = Color(1.0, 0.8, 0.6)
		add_child(rim)
		_cam = Camera3D.new()
		_cam.fov = 35.0
		_cam.far = 20000.0
		add_child(_cam)
		_holder = Node3D.new()
		add_child(_holder)

	func render(pd: PropData) -> Image:
		for c in _holder.get_children():
			c.free()
		if pd == null or pd.scene == null:
			return null
		var n := pd.scene.instantiate() as Node3D
		if n == null:
			return null
		_holder.add_child(n)
		var box: AABB = Lib.measure(n, true)
		var c := box.get_center()
		var r := maxf(0.05, box.size.length() * 0.5)
		var dir := Vector3(0.75, 0.55, 1.0).normalized()
		var dist := r / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
		_cam.near = maxf(0.01, dist * 0.01)
		_cam.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), c + dir * dist)
		for i in 3:
			await RenderingServer.frame_post_draw
		var img := get_texture().get_image()
		for ch in _holder.get_children():
			ch.free()
		return img


static var _maker: ThumbMaker


## The shared off-screen picture maker (lives under the editor's main window).
static func get_maker() -> ThumbMaker:
	if _maker == null or not is_instance_valid(_maker):
		_maker = ThumbMaker.new()
		EditorInterface.get_base_control().add_child(_maker)
	return _maker


## Make (or remake) a prop's picture: renders it and saves <card>_thumb.png beside it.
static func make_thumbnail(maker: ThumbMaker, path: String) -> bool:
	var pd = load(path)
	if not (pd is PropData):
		return false
	var img: Image = await maker.render(pd)
	if img == null or img.is_empty():
		return false
	var png := path.get_basename() + "_thumb.png"
	if img.save_png(ProjectSettings.globalize_path(png)) != OK:
		return false
	if not await Lib.wait_for_import(PackedStringArray([png])):
		return false
	var tex = load(png)
	if tex is Texture2D:
		(pd as PropData).thumbnail = tex
		return Lib.save(pd, path) == OK
	return false


## The picture to show for a prop: its thumbnail, else the model (Godot's own preview).
static func picture_of(r: PropData) -> String:
	if r.thumbnail and r.thumbnail.resource_path != "":
		return r.thumbnail.resource_path
	return r.scene.resource_path if r.scene else ""

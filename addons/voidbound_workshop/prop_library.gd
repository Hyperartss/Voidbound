@tool
extends RefCounted
## The prop library: decorations kept in res://library/props/<category>/<name>/,
## each a model (+ its textures) and a PropData card. Add to it over time from
## any folder of models; the level editor places and scatters them.

const Lib := preload("res://addons/voidbound_workshop/lib.gd")

const ROOT := "res://library/props"
const DEFAULT_CATS := ["Furniture", "Structures", "Nature", "Items", "Lights", "Clutter", "Misc"]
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
	"stl": "STL prints (.stl) have no materials or UVs: open it in Blender (or another tool) and export .glb.",
	"ply": "PLY scans (.ply) need converting first: import into Blender and export .glb.",
	"vrm": "VRM avatars are glTF inside: rename the file to .glb and add that.",
	"usdz": "USD files (.usdz / .usd) need converting first: import into Blender and export .glb.",
	"usd": "USD files (.usdz / .usd) need converting first: import into Blender and export .glb.",
	"usda": "USD files (.usdz / .usd) need converting first: import into Blender and export .glb.",
	"usdc": "USD files (.usdz / .usd) need converting first: import into Blender and export .glb.",
	"md5mesh": "Doom 3 .md5mesh models need converting first: import into Blender and export .glb.",
	"smd": "Source .smd models need converting first: import into Blender and export .glb.",
	"b3d": "Blitz3D .b3d models need converting first: import into Blender and export .glb.",
	"skp": "SketchUp .skp files need exporting first: File › Export › 3D Model, then convert to .glb.",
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
	for p in all(true):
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


## Every prop: [{path, res}], by category then name. Files that were split into
## separate props are left out unless `include_hidden`.
static func all(include_hidden := false) -> Array:
	var out := []
	_scan(ROOT, out, 0)
	if not include_hidden:
		# a split file stays hidden while any of its separate props exist, wherever they were moved
		var split := {}
		for p in out:
			var po: String = (p.res as PropData).part_of
			if po != "":
				split[po] = true
		out = out.filter(func(p): return not (p.res as PropData).pack_hidden or not split.has(p.path))
	out.sort_custom(func(a, b): return (a.res.category + "\n" + a.res.display_name.to_lower()) < (b.res.category + "\n" + b.res.display_name.to_lower()))
	return out


## Does a split file still have its separate props? (If they were all deleted
## or the split was undone, the file shows in the lists again.)
static func _has_parts(card: String) -> bool:
	var d := card.get_base_dir().path_join("parts")
	if not DirAccess.dir_exists_absolute(d):
		return false
	for sub in DirAccess.get_directories_at(d):
		for f in DirAccess.get_files_at(d.path_join(sub)):
			if f.get_extension() == "tres":
				return true
	return false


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


## Why `path` can't be added ("" if it can). The model formats are Lib.MODEL_EXT
## (glb, gltf, fbx, blend, obj, dae).
static func problem(path: String) -> String:
	var ext := path.get_extension().to_lower()
	if Lib.MODEL_EXT.has(ext):
		if ext == "blend" and not bool(ProjectSettings.get_setting("filesystem/import/blender/enabled", true)):
			return "Blender files (.blend) need Blender set up first: Editor Settings › FileSystem › Import › Blender. Until then, export a .glb from Blender and add that."
		return ""
	return TIPS.get(ext, "%s files aren't a model Godot can import (use .glb, .gltf, .fbx, .blend, .obj or .dae)." % ext)


## Model files in `dir` (and below, a few levels deep).
static func find_models(dir: String, depth := 0) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null or depth > 4:
		return out
	for f in d.get_files():
		var ext := f.get_extension().to_lower()
		if Lib.MODEL_EXT.has(ext) or (TIPS.has(ext) and not (ext in ["zip", "7z", "rar"])):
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
	var ps := Lib.model_scene(model)
	if ps == null:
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
	var tr: Dictionary = await apply_textures(card, false)   # loose texture files -> its materials
	await make_thumbnail(get_maker(), card)
	if tr.ok:
		return {"ok": true, "path": card, "error": "", "scaled": pd.scale != 1.0, "textured": tr.filled}
	return {"ok": true, "path": card, "error": "", "scaled": pd.scale != 1.0}


# ---------------------------------------------------------------- splitting packs
## The separate models inside a file, for splitting it into one prop each.
## Wrapper nodes ("RootNode", "Sketchfab_model", one group around everything)
## are looked through. Returns [] when the file is one piece, or rigged (a
## skeleton: splitting a character would break it).
static func parts_of(root: Node) -> Array:
	if not root.find_children("*", "Skeleton3D", true, false).is_empty():
		return []
	var n := root
	while true:
		var kids := n.get_children().filter(func(c): return c is Node3D and _has_mesh(c))
		if kids.size() == 1 and not (kids[0] is MeshInstance3D):
			n = kids[0]
			continue
		return kids if kids.size() >= 2 else []
	return []


static func _has_mesh(n: Node) -> bool:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return true
	for c in n.get_children():
		if _has_mesh(c):
			return true
	return false


## Names of the parts a prop would split into ([] = can't be split).
static func part_names(card: String) -> PackedStringArray:
	var out := PackedStringArray()
	var pd = load(card)
	if not (pd is PropData) or pd.scene == null:
		return out
	var root: Node = pd.scene.instantiate()
	for p in parts_of(root):
		out.append(str(p.name))
	root.free()
	return out


## Split a prop made from a file of several models into one prop per model
## (only the parts named in `only`, or all of them). Each part gets its own
## folder under the file's folder, its own picture, and the file's settings.
## The original prop is hidden afterwards. Returns {"ok", "made": [cards], "error"}.
static func split(card: String, only: PackedStringArray = PackedStringArray()) -> Dictionary:
	var pd = load(card)
	if not (pd is PropData) or pd.scene == null:
		return {"ok": false, "made": [], "error": "Couldn't load %s." % card}
	var root := pd.scene.instantiate() as Node3D
	if root == null:
		return {"ok": false, "made": [], "error": "%s isn't a 3D model." % pd.display_name}
	var parts := parts_of(root)
	if parts.is_empty():
		root.free()
		return {"ok": false, "made": [], "error": "%s is one piece (or rigged with a skeleton), so there's nothing to split." % pd.display_name}
	var made := PackedStringArray()
	var used := {}
	var base_dir: String = card.get_base_dir().path_join("parts")
	for part in parts:
		if not only.is_empty() and not only.has(str(part.name)):
			continue
		var pname := slug(str(part.name))
		var n := 2
		var unique := pname
		while used.has(unique):
			unique = "%s_%d" % [pname, n]
			n += 1
		used[unique] = true
		# a scene with just this part, its wrappers' turn and scale kept, standing
		# on the floor at the middle (packs lay their models out side by side)
		var holder := Node3D.new()
		holder.name = unique
		var copy := part.duplicate() as Node3D
		holder.add_child(copy)
		copy.transform = _xf_in(root, part)
		_own(copy, holder)
		var box := Lib.measure(holder, false)
		if box.size == Vector3.ZERO:
			holder.free()
			continue
		var mid := box.get_center()
		copy.transform = Transform3D(Basis(), -Vector3(mid.x, box.position.y, mid.z)) * copy.transform
		var ps := PackedScene.new()
		var err := ps.pack(holder)
		holder.free()
		if err != OK:
			continue
		var pdir := base_dir.path_join(unique)
		var scn := pdir.path_join(unique + ".scn")
		if Lib.save(ps, scn) != OK:
			continue
		var np := PropData.new()
		np.id = "%s_%s" % [pd.id, unique]
		np.display_name = str(part.name).replace("_", " ").strip_edges()
		var guess := guess_category(unique)
		np.category = guess if (pd.category == "Misc" and guess != "") else pd.category
		np.scene = load(scn)
		np.source_file = "%s › %s" % [pd.source_file, part.name]
		np.part_of = card
		var tags: PackedStringArray = pd.tags.duplicate()
		for w in guess_tags(unique):
			if not tags.has(w):
				tags.append(w)
		np.tags = tags
		np.scale = pd.scale
		np.collision = pd.collision
		np.random_yaw = pd.random_yaw
		np.scale_jitter = pd.scale_jitter
		np.sink = pd.sink
		np.align_to_floor = pd.align_to_floor
		var npath := pdir.path_join(unique + ".tres")
		if Lib.save(np, npath) != OK:
			continue
		await make_thumbnail(get_maker(), npath)
		made.append(npath)
	root.free()
	if made.is_empty():
		return {"ok": false, "made": [], "error": "Couldn't make any parts out of %s." % pd.display_name}
	pd.pack_hidden = true
	Lib.save(pd, card)
	return {"ok": true, "made": made, "error": ""}


## `n`'s transform in `root`'s space (the wrappers above it included).
static func _xf_in(root: Node, n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return root.transform * xf if root is Node3D else xf


static func _own(n: Node, owner: Node) -> void:
	n.owner = owner
	for c in n.get_children():
		_own(c, owner)


## Bring back a split file (show the whole file in the lists again).
static func unhide_pack(card: String) -> bool:
	var pd = load(card)
	if not (pd is PropData):
		return false
	pd.pack_hidden = false
	return Lib.save(pd, card) == OK


# ---------------------------------------------------------------- loose textures
## Packs often ship their textures as loose files (Chair_Albedo.png,
## Chair_Normal.png, Chair_Height.png ...) that the model file doesn't point at,
## so the model comes in grey. These words at the end of a texture's name say
## which slot of the material it goes in.
const CHANNELS := {
	"albedo": ["albedo", "basecolor", "basecolour", "diffuse", "diff", "color", "colour", "col", "alb", "d", "albedotransparency", "basemap", "maintex"],
	"normal": ["normal", "normals", "normalmap", "nrm", "nor", "norm", "normalgl", "normalopengl", "normaldx", "normaldirectx", "nrml", "bumpnormal", "n"],
	"roughness": ["roughness", "rough", "rgh", "r"],
	"metallic": ["metallic", "metalness", "metal", "met", "m"],
	"ao": ["ao", "ambientocclusion", "occlusion", "occ", "ambient", "mixedao"],
	"height": ["height", "heightmap", "displacement", "displace", "disp", "bump", "bumpmap", "parallax", "h"],
	"emission": ["emission", "emissive", "emit", "glow", "illumination", "e"],
	"orm": ["orm", "arm", "occlusionroughnessmetallic", "occlusionroughmet", "occroughmet", "aoroughmetal", "aoroughnessmetallic", "aoroughmet", "roughnessmetallicao"],
	# recognised so they're never taken for the colour, but not used
	"opacity": ["opacity", "alpha", "transparency", "transparent", "mask", "cutout", "o"],
	"other": ["specular", "spec", "gloss", "glossiness", "smoothness", "metallicsmoothness", "subsurface", "sss", "curvature", "thickness", "id", "matid", "cavity"],
}
## Name bits that don't help match a texture to a material.
const NAME_NOISE := ["t", "tx", "tex", "texture", "m", "mat", "mi", "material", "mtl", "sm", "mesh", "lod0"]


## Copy texture files that sit near the original model but weren't copied with
## it: images beside it, in texture folders beside it, and in texture folders
## one level up (pack/FBX/chair.fbx + pack/Textures/*.png). They go in <dir>/textures.
static func gather_textures(src: String, dir: String) -> int:
	if src == "" or not FileAccess.file_exists(src):
		return 0
	var here := src.get_base_dir()
	var found := PackedStringArray()
	_images_in(here, "", found, 0)
	var up := here.get_base_dir()
	if up != here:
		var d := DirAccess.open(up)
		if d:
			for sub in d.get_directories():
				if TEX_DIRS.has(sub.to_lower()):
					_images_in(up.path_join(sub), "", found, 1)
	var n := 0
	for f in found:
		if f.get_extension().to_lower() in ["mtl", "bin"]:
			continue
		var to := ProjectSettings.globalize_path(dir.path_join("textures").path_join(f.get_file()))
		if FileAccess.file_exists(to) or _has_image_named(dir, f.get_file()):
			continue
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		if DirAccess.copy_absolute(f, to) == OK:
			n += 1
	return n


static func _has_image_named(dir: String, file: String) -> bool:
	var all := PackedStringArray()
	_images_under(dir, all, 0)
	for p in all:
		if p.get_file() == file:
			return true
	return false


## Every image under a prop's folder (not its thumbnails, not split parts).
static func _images_under(dir: String, out: PackedStringArray, depth: int) -> void:
	var d := DirAccess.open(dir)
	if d == null or depth > 4:
		return
	for f in d.get_files():
		if IMAGES.has(f.get_extension().to_lower()) and not f.ends_with("_thumb.png"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		if sub != "parts" and not sub.begins_with("."):
			_images_under(dir.path_join(sub), out, depth + 1)


static func _tokens(s: String) -> PackedStringArray:
	# "OcclusionRoughMet" -> occlusion rough met: split where a small letter meets a capital
	var spaced := ""
	var prev := ""
	for ch in s:
		if prev != "" and prev == prev.to_lower() and prev != prev.to_upper() and ch == ch.to_upper() and ch != ch.to_lower():
			spaced += " "
		spaced += ch
		prev = ch
	var clean := ""
	for ch in spaced.to_lower():
		clean += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else " "
	var t := clean.split(" ", false)
	# drop resolution / numbering bits at the end ("_2k", "_4096", "_01")
	while t.size() > 1 and (t[t.size() - 1].is_valid_int() or (t[t.size() - 1].ends_with("k") and t[t.size() - 1].trim_suffix("k").is_valid_int())):
		t.remove_at(t.size() - 1)
	return t


static func _key(tokens: PackedStringArray) -> String:
	var out := ""
	for w in tokens:
		if not NAME_NOISE.has(w):
			out += w
	return out


## [set name, channel, named?] for a texture file. A file whose name says no
## channel ("chair.png") counts as the colour, but isn't "named".
static func _classify(f: String) -> Array:
	var t := _tokens(f.get_file().get_basename())
	if t.is_empty():
		return ["", "", false]
	for k in [4, 3, 2, 1]:
		if t.size() < k:
			continue
		var tail := "".join(t.slice(t.size() - k))
		for c in CHANNELS:
			if (CHANNELS[c] as Array).has(tail) and (tail.length() > 1 or t.size() > k):
				return [_key(t.slice(0, t.size() - k)), c, true]
	return [_key(t), "albedo", false]


## Texture files grouped into sets: {set name: {channel: path, "_tagged": true}}.
static func texture_sets(files: PackedStringArray) -> Dictionary:
	var sets := {}
	for f in files:
		var words := _tokens(f.get_file().get_basename())
		if words.is_empty() or Array(words).any(func(w): return w in ["preview", "thumbnail", "thumb", "screenshot", "render", "icon", "cover"]):
			continue
		var c := _classify(f)
		if c[1] in ["opacity", "other"]:
			continue
		var setname: String = c[0]
		if not sets.has(setname):
			sets[setname] = {}
		if not (sets[setname] as Dictionary).has(c[1]):
			sets[setname][c[1]] = f
		if c[2]:
			sets[setname]["_tagged"] = true
		sets[setname]["_name"] = setname
	return sets


## The texture set that goes with a material (by its name, the mesh's name,
## the model's name), or {} if none fits. One named set only = it fits everything.
static func _pick_set(sets: Dictionary, names: Array) -> Dictionary:
	if sets.size() == 1:
		var only: Dictionary = sets.values()[0]
		if only.has("_tagged"):
			return only
	for n in names:
		var k := _key(_tokens(str(n)))
		if k.length() >= 2 and sets.has(k):
			return sets[k]
	# closest name that contains the other: "ATM_shader" fits "ATM_ATM_shader",
	# and "Pallet_shader" fits "Pallet_Pallet_shader" better than "..._shader2"
	for n in names:
		var k := _key(_tokens(str(n)))
		if k.length() < 3:
			continue
		var best := ""
		var best_gap := 1 << 30
		for s in sets:
			var sk: String = s
			if sk.length() < 3 or not (k.contains(sk) or sk.contains(k)):
				continue
			var gap := absi(sk.length() - k.length())
			if gap < best_gap:
				best_gap = gap
				best = sk
		if best != "":
			return sets[best]
	return {}


## Is `t` one of our texture files that belongs in another slot (a packed
## roughness map sitting in the colour slot, say)? Then it's swapped out.
static func _wrong(t: Texture2D, wants: Array, setname: String) -> bool:
	if t == null or t.resource_path == "" or t.resource_path.contains("::"):
		return false
	var c := _classify(t.resource_path)
	if not c[2]:
		return false
	return not wants.has(c[1]) or (setname != "" and c[0] != setname)   # wrong slot, or another model's texture


## Put a texture set into a material's slots (empty ones, or ones holding a
## texture that's clearly for a different slot). True if anything changed.
static func _fill(m: StandardMaterial3D, ts: Dictionary) -> bool:
	var changed := false
	var sn: String = ts.get("_name", "")
	if _wrong(m.albedo_texture, ["albedo"], sn):
		m.albedo_texture = null
		changed = true
	if _wrong(m.normal_texture, ["normal"], sn):
		m.normal_texture = null
		changed = true
	if _wrong(m.roughness_texture, ["roughness", "orm"], sn):
		m.roughness_texture = null
		changed = true
	if _wrong(m.metallic_texture, ["metallic", "orm"], sn):
		m.metallic_texture = null
		changed = true
	if _wrong(m.ao_texture, ["ao", "orm"], sn):
		m.ao_texture = null
		changed = true
	if _wrong(m.heightmap_texture, ["height"], sn):
		m.heightmap_texture = null
		m.heightmap_enabled = false
		changed = true
	if _wrong(m.emission_texture, ["emission"], sn) or (m.emission_texture != null and not _useful_emission(m.emission_texture.resource_path)):
		m.emission_texture = null
		m.emission_enabled = false
		changed = true
	var tex := func(c: String) -> Texture2D:
		return load(ts[c]) as Texture2D if ts.has(c) else null
	var a: Texture2D = tex.call("albedo")
	if a and m.albedo_texture == null:
		m.albedo_texture = a
		m.albedo_color = Color.WHITE
		changed = true
	var nm: Texture2D = tex.call("normal")
	if nm and m.normal_texture == null:
		m.normal_enabled = true
		m.normal_texture = nm
		changed = true
	var orm: Texture2D = tex.call("orm")
	var r: Texture2D = tex.call("roughness")
	if r == null and orm:
		r = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if r and m.roughness_texture == null:
		m.roughness_texture = r
		m.roughness = 1.0
		changed = true
	var mt: Texture2D = tex.call("metallic")
	if mt == null and orm:
		mt = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	if mt and m.metallic_texture == null:
		m.metallic_texture = mt
		m.metallic = 1.0
		changed = true
	var ao: Texture2D = tex.call("ao")
	if ao == null and orm:
		ao = orm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if ao and m.ao_texture == null:
		m.ao_enabled = true
		m.ao_texture = ao
		changed = true
	var h: Texture2D = tex.call("height")
	if h and m.heightmap_texture == null:
		m.heightmap_enabled = true
		m.heightmap_texture = h
		m.heightmap_scale = 1.5
		changed = true
	var e: Texture2D = tex.call("emission")
	if e and m.emission_texture == null and _useful_emission(ts["emission"]):
		m.emission_enabled = true
		m.emission = Color.WHITE
		m.emission_texture = e
		changed = true
	return changed


## Packs often include an all-black emission map for every model: skip those
## (and any emission map that won't open). An emission texture that fails to
## load turns into plain white, which makes the whole model glow white.
## Reads the image file itself, so it doesn't depend on Godot's import.
static func _useful_emission(path: String) -> bool:
	if path == "" or path.contains("::"):
		return true                               # built into the model: trust it
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return false
	img.resize(32, 32, Image.INTERPOLATE_BILINEAR)
	for y in 32:
		for x in 32:
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 0.06:
				return true
	return false


## A StandardMaterial3D with the look of another built-in material (an
## ORMMaterial3D from some importers), so its slots can be filled one by one.
static func _as_standard(b: BaseMaterial3D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if b == null:
		return m
	m.resource_name = b.resource_name
	m.albedo_color = b.albedo_color
	m.albedo_texture = b.albedo_texture
	m.normal_enabled = b.normal_enabled
	m.normal_texture = b.normal_texture
	m.transparency = b.transparency
	m.cull_mode = b.cull_mode
	m.vertex_color_use_as_albedo = b.vertex_color_use_as_albedo
	m.emission_enabled = b.emission_enabled
	m.emission = b.emission
	m.emission_texture = b.emission_texture
	return m


## Give each texture the import settings its slot needs (normal maps as normal
## maps, everything compressed for 3D) and reimport them once, up front. If this
## isn't done, Godot reimports each texture by itself the moment it lands on a
## material, and with dozens at once those reimports collide and leave broken
## ("corrupt") texture files: the model then shows its plain placeholder colours.
static func _prepare_imports(sets: Dictionary) -> void:
	var changed := PackedStringArray()
	for sname in sets:
		var ts: Dictionary = sets[sname]
		for c in ts:
			if str(c).begins_with("_"):
				continue
			var path: String = ts[c]
			var cf := ConfigFile.new()
			if cf.load(path + ".import") != OK:
				continue
			var want := {
				"compress/mode": 2,                                  # VRAM compressed
				"compress/normal_map": 1 if c == "normal" else 2,    # enable / disable (no "detect")
				"mipmaps/generate": true,
				"roughness/mode": 1,                                 # disabled (no "detect")
				"detect_3d/compress_to": 0,                          # already set for 3D
			}
			var diff := false
			for k in want:
				if cf.get_value("params", k, null) != want[k]:
					cf.set_value("params", k, want[k])
					diff = true
			if diff:
				cf.save(path + ".import")
				changed.append(path)
	if changed.is_empty():
		return
	# Let Godot's own file scan see the new settings and reimport them in its
	# queue. Starting a reimport ourselves while it's busy (with the model, say)
	# makes two reimports collide ("Task 'reimport' already exists").
	var efs := EditorInterface.get_resource_filesystem()
	var tree := Engine.get_main_loop() as SceneTree
	await _until_idle(efs, tree)
	efs.scan()
	await tree.process_frame
	for i in 1800:                                 # up to ~30 s for big packs
		if not _busy(efs) and _all_imported(changed):
			break
		await tree.process_frame
	await _until_idle(efs, tree)


static func _busy(efs: EditorFileSystem) -> bool:
	return efs.is_scanning() or (efs.has_method("is_importing") and efs.call("is_importing"))


static func _until_idle(efs: EditorFileSystem, tree: SceneTree) -> void:
	for i in 1800:
		if not _busy(efs):
			return
		await tree.process_frame


## Have these files been imported since their import settings last changed?
static func _all_imported(paths: PackedStringArray) -> bool:
	for p in paths:
		var cf := ConfigFile.new()
		if cf.load(p + ".import") != OK:
			continue
		var set_at := FileAccess.get_modified_time(p + ".import")
		for d in cf.get_value("deps", "dest_files", []):
			if not FileAccess.file_exists(d) or FileAccess.get_modified_time(d) < set_at:
				return false
	return true


## Find the loose textures that belong to a prop's model and put them on its
## materials (only slots that are empty). The textured model is saved as a scene
## beside the prop. Returns {"ok", "filled": surfaces changed, "error"}.
static func apply_textures(card: String, thumb := true) -> Dictionary:
	var pd = load(card)
	if not (pd is PropData) or pd.scene == null:
		return {"ok": false, "filled": 0, "error": "Couldn't load %s." % card}
	var home: String = card.get_base_dir()
	var src: String = pd.source_file
	if pd.part_of != "" and FileAccess.file_exists(pd.part_of):
		home = (pd.part_of as String).get_base_dir()     # parts use the file's textures
		var pack = load(pd.part_of)
		if pack is PropData:
			src = pack.source_file
	gather_textures(src, home)
	var files := PackedStringArray()
	_images_under(home, files, 0)
	if files.is_empty():
		return {"ok": false, "filled": 0, "error": "No texture files next to %s (or in a Textures folder beside it or one level up). Add the images to %s and try again." % [pd.display_name, home]}
	if not await Lib.wait_for_import(files):
		return {"ok": false, "filled": 0, "error": "The texture files didn't import."}
	var sets := texture_sets(files)
	await _prepare_imports(sets)
	var root := pd.scene.instantiate() as Node3D
	if root == null:
		return {"ok": false, "filled": 0, "error": "%s isn't a 3D model." % pd.display_name}
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	var filled := 0
	for mi in meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat: Material = (mi as MeshInstance3D).get_surface_override_material(i)
			if mat == null:
				mat = mesh.surface_get_material(i)
			var ts := _pick_set(sets, [mat.resource_name if mat else "", mi.name, pd.display_name, src.get_file().get_basename()])
			if ts.is_empty():
				continue
			if mat and not (mat is BaseMaterial3D):
				continue                            # a custom shader: leave it alone
			var m: StandardMaterial3D = (mat.duplicate() as StandardMaterial3D) if mat is StandardMaterial3D else _as_standard(mat as BaseMaterial3D)
			if _fill(m, ts):
				(mi as MeshInstance3D).set_surface_override_material(i, m)
				filled += 1
	if filled == 0:
		root.free()
		return {"ok": false, "filled": 0, "error": "%s's materials already have their textures, or none of the %d texture files matched its material names." % [pd.display_name, files.size()]}
	root.scene_file_path = ""                       # save it whole, not as a copy of the file
	for c in root.get_children():
		_own(c, root)
	var ps := PackedScene.new()
	if ps.pack(root) != OK:
		root.free()
		return {"ok": false, "filled": 0, "error": "Couldn't save the textured model."}
	root.free()
	var old_path: String = pd.scene.resource_path
	var out := old_path if (old_path.get_extension() == "scn" and old_path.begins_with(card.get_base_dir())) else card.get_base_dir().path_join(str(pd.id) + "_textured.scn")
	if Lib.save(ps, out) != OK:
		return {"ok": false, "filled": 0, "error": "Couldn't save %s." % out}
	pd.scene = load(out)
	Lib.save(pd, card)
	if thumb:
		await make_thumbnail(get_maker(), card)
	return {"ok": true, "filled": filled, "error": ""}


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
		var up := here.get_base_dir()
		if up != here:
			var ud := DirAccess.open(up)
			if ud:
				for sub in ud.get_directories():
					if TEX_DIRS.has(sub.to_lower()):
						_images_in(up.path_join(sub), "", files, 1)
	var count := 0
	var bytes := 0
	for f in files:
		if count >= MAX_COPY_FILES or bytes >= MAX_COPY_BYTES or not FileAccess.file_exists(f):
			continue
		var rel := f.trim_prefix(here + "/") if f.begins_with(here + "/") else "textures/" + f.get_file()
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

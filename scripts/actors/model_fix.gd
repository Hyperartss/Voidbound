@tool
class_name ModelFix
extends RefCounted
## Cleans up a character model so it looks right in the game and the Workshop:
##  * removes the lights, cameras and environments that came inside the model file
##    (Blender exports its scene light with a huge strength, which turns the whole
##    character white),
##  * finds the texture when the model file points at a missing one (e.g. a path
##    on someone else's PC) by looking next to the model,
##  * turns off a white glow (emission) with no texture behind it,
##  * stops near-black vertex colours (junk from captures) from darkening it.
## CharacterRig calls clean() on every model it shows; the Workshop bakes the same
## fixes into auto-rigged models.

const IMAGE_EXT := ["png", "jpg", "jpeg", "webp", "bmp", "tga"]


## Strip lights / cameras / environments and fix the materials. `source` is the
## model file's path (used to look for its textures); "" = work it out.
static func clean(root: Node, source := "") -> void:
	if root == null:
		return
	if source == "":
		source = source_of(root)
	strip_scene_extras(root)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		fix_instance(mi as MeshInstance3D, source)


## The model file a node came from: the Workshop's fit settings, else the scene file.
static func source_of(root: Node) -> String:
	var fit = root.get_meta("voidbound_fit", {})
	if fit is Dictionary and str(fit.get("source", "")) != "":
		return str(fit.source)
	if root.scene_file_path != "":
		return root.scene_file_path
	for c in root.find_children("*", "Node3D", true, false):
		if c.scene_file_path != "":
			return c.scene_file_path
	return ""


static func strip_scene_extras(root: Node) -> void:
	var junk: Array = []
	for t in ["Light3D", "Camera3D", "WorldEnvironment"]:
		junk.append_array(root.find_children("*", t, true, false))
	for n in junk:
		if n == root or not is_instance_valid(n):
			continue
		n.get_parent().remove_child(n)
		n.queue_free()


static func fix_instance(mi: MeshInstance3D, source: String) -> void:
	if mi.mesh == null:
		return
	if mi.material_override:
		var mo := fix_material(mi.material_override, mi.mesh, 0, source)
		if mo != mi.material_override:
			mi.material_override = mo
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s)
		var fixed := fix_material(m, mi.mesh, s, source)
		if fixed != m:
			mi.set_surface_override_material(s, fixed)


## The fixed material (a copy) or the same one when nothing needed fixing.
static func fix_material(m: Material, mesh: Mesh, surface: int, source: String) -> Material:
	if m != null and not (m is BaseMaterial3D):
		return m            # shader materials: leave them alone
	var bm := m as BaseMaterial3D
	var tex: Texture2D = bm.albedo_texture if bm else null
	var found: Texture2D = null
	if tex == null and _has_uv(mesh, surface):
		found = find_texture(source, m.resource_name if m else "")
	var glow_bad := bm != null and bm.emission_enabled and bm.emission_texture == null \
			and bm.emission.get_luminance() * bm.emission_energy_multiplier > 0.3
	var vc_bad := bm != null and bm.vertex_color_use_as_albedo and _dark_vertex_colors(mesh, surface)
	if m == null and found == null:
		return m
	if bm != null and found == null and not glow_bad and not vc_bad:
		return m
	var out: BaseMaterial3D = bm.duplicate() if bm else StandardMaterial3D.new()
	if found:
		out.albedo_texture = found
		out.albedo_color = Color(1, 1, 1, out.albedo_color.a if bm else 1.0)
	if glow_bad:
		out.emission_enabled = false
	if vc_bad:
		out.vertex_color_use_as_albedo = false
	return out


static func _has_uv(mesh: Mesh, surface: int) -> bool:
	if not (mesh is ArrayMesh) or surface >= mesh.get_surface_count():
		return mesh != null
	return (mesh as ArrayMesh).surface_get_format(surface) & Mesh.ARRAY_FORMAT_TEX_UV != 0


## Average vertex colour is close to black (junk data rather than painted colour).
static func _dark_vertex_colors(mesh: Mesh, surface: int) -> bool:
	if not (mesh is ArrayMesh) or surface >= mesh.get_surface_count():
		return false
	var arrays := (mesh as ArrayMesh).surface_get_arrays(surface)
	var cols = arrays[Mesh.ARRAY_COLOR]
	if not (cols is PackedColorArray) or (cols as PackedColorArray).is_empty():
		return false
	var sum := 0.0
	var step := maxi(1, cols.size() / 512)
	var n := 0
	for i in range(0, cols.size(), step):
		sum += (cols[i] as Color).get_luminance()
		n += 1
	return sum / maxf(1.0, n) < 0.3


## A texture next to the model: one named like the material or the model, else the
## only picture in its folder (or its textures / tex subfolder).
static func find_texture(source: String, mat_name := "") -> Texture2D:
	if source == "" or not source.begins_with("res://"):
		return null
	var dir := source.get_base_dir()
	var pics := PackedStringArray()
	for d in [dir, dir.path_join("textures"), dir.path_join("Textures"), dir.path_join("tex"), dir.get_base_dir().path_join("textures")]:
		pics.append_array(_images_in(d))
	if pics.is_empty():
		return null
	var want := [_stem(mat_name), _stem(source.get_file().get_basename())]
	for w in want:
		if w == "":
			continue
		for p in pics:
			if _stem(p.get_file().get_basename()) == w:
				return _load_tex(p)
	for w in want:
		if w.length() < 3:
			continue
		for p in pics:
			var s := _stem(p.get_file().get_basename())
			if s.begins_with(w) or w.begins_with(s):
				return _load_tex(p)
	# only one picture beside the model: that's its texture
	var near := _images_in(dir)
	if near.size() == 1:
		return _load_tex(near[0])
	return null


static func _images_in(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		# exported games list "x.png.import" / "x.png.remap" instead of "x.png"
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.get_extension().to_lower() in IMAGE_EXT and not out.has(dir.path_join(name)):
			out.append(dir.path_join(name))
	return out


## "HUNK_albedo" -> "hunk": lower case, no texture-map suffix.
static func _stem(n: String) -> String:
	n = n.to_lower().strip_edges()
	for suf in ["_albedo", "_basecolor", "_base_color", "_diffuse", "_diff", "_col", "_color", "_d"]:
		if n.ends_with(suf):
			n = n.trim_suffix(suf)
	return n


static func _load_tex(p: String) -> Texture2D:
	if not ResourceLoader.exists(p):
		return null
	var t = load(p)
	return t if t is Texture2D else null

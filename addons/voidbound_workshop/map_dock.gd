@tool
extends VBoxContainer
## "Voidbound Map" dock: map tools for the normal 3D view.
##   NEW MAP          makes chapters/<chapter>/maps/<id>.tscn (+ the MapData card) from a
##                    map model or a blank floor, and opens it
##   + spots          survivor / killer spawns, generators, hooks, exit gates (drawn in
##                    the view; move them with the usual gizmo, PgDn snaps to the floor)
##   AUTO-PLACE       fills in the missing spots on floor the survivors can reach
##   BAKE NAVIGATION  works out where bots can walk and saves it next to the scene
##   TEST AS ...      saves and runs the game straight into a practice match on it
## Works on whatever scene is open, so the built-in maps (RPD, Station Square) too.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const Gizmo := preload("res://addons/voidbound_workshop/marker_gizmo.gd")
const PartsEditor := preload("res://addons/voidbound_workshop/parts_editor.gd")

const SPOTS := [["survivor", "Survivor spawn"], ["killer", "Killer spawn"], ["generator", "Generator"], ["hook", "Hook"], ["gate", "Exit gate"],
		["pallet", "Pallet"], ["window", "Window"], ["locker", "Locker"], ["chest", "Chest"], ["totem", "Totem"], ["hatch", "Hatch"]]
## How many each map needs (0 = optional; generators go anywhere at random unless the map says otherwise).
const NEED := {"survivor": 4, "killer": 1, "generator": 0, "hook": 4, "gate": 2,
		"pallet": 0, "window": 0, "locker": 0, "chest": 0, "totem": 0, "hatch": 0}

var plugin: EditorPlugin
var _checks: Label
var _info: Label
var _t := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", int(WsUI.s(5)))
	add_child(WsUI.label("VOIDBOUND MAP", 16, WsUI.C_GOLD))
	_info = WsUI.label("", 12, WsUI.C_DIM)
	add_child(_info)
	add_child(WsUI.button("New map…", _new_map_dialog))
	add_child(WsUI.button("Make this scene a map", _make_map, 0, "Add the missing Markers / Navigation / light nodes and a MapData card for the open scene"))
	add_child(WsUI.button("Edit map parts…", _edit_map_parts, 0, "Pick parts of the map's model: remove them, move them, or choose how each is bumped into (walk through a door, say)"))
	add_child(HSeparator.new())
	add_child(WsUI.label("ADD A SPOT (in front of the camera)", 12, WsUI.C_DIM))
	var g := GridContainer.new()
	g.columns = 2
	add_child(g)
	for s in SPOTS:
		g.add_child(WsUI.expand(WsUI.button("+ " + s[1], _add_spot.bind(s[0]))))
	add_child(WsUI.label("Move them with the gizmo. PgDn = snap to the floor.", 11, WsUI.C_DIM))
	add_child(HSeparator.new())
	_checks = WsUI.label("", 12, WsUI.C_TEXT)
	add_child(_checks)
	add_child(WsUI.button("Auto-place missing spots", _auto_place, 0, "Spread the missing spawns, hooks, gates, lockers, chests, totems and hatch spots over reachable floor (bakes navigation first if needed)"))
	add_child(WsUI.button("Bake navigation", _bake_button))
	var th := WsUI.hbox(4)
	add_child(th)
	th.add_child(WsUI.expand(WsUI.button("Test as survivor", _test.bind(1))))
	th.add_child(WsUI.expand(WsUI.button("Test as killer", _test.bind(0))))


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not is_visible_in_tree():
		return
	_t = 0.5
	_update_checks()


func _edit_map_parts() -> void:
	var root := _root()
	if root == null:
		_info.text = "Open a map scene first."
		return
	var model := root.get_node_or_null("Model") as Node3D
	if model == null:
		model = root
	var pe := PartsEditor.new()
	add_child(pe)
	pe.open_for_map(root, model)
	_info.text = "Edit the parts, then Apply to map. Ctrl+Z undoes it, Ctrl+S saves the map; bake navigation again if walls or doors changed."


# ---------------------------------------------------------------- the open scene
func _root() -> Node3D:
	return EditorInterface.get_edited_scene_root() as Node3D


func _spots(root: Node) -> Array:
	var out := []
	for n in root.find_children("*", "Marker3D", true, false):
		var t := Gizmo.spot_type(n)
		if t != "":
			out.append([t.trim_prefix("spot_"), n])
	return out


func _counts(root: Node) -> Dictionary:
	var c := {}
	for s in _spots(root):
		c[s[0]] = int(c.get(s[0], 0)) + 1
	return c


func _update_checks() -> void:
	var root := _root()
	if root == null:
		_info.text = "Open a map scene (or make one with New map)."
		_checks.text = ""
		return
	_info.text = root.scene_file_path.get_file() if root.scene_file_path != "" else "(unsaved scene)"
	var c := _counts(root)
	var lines := []
	for s in SPOTS:
		var have: int = c.get(s[0], 0)
		var need: int = NEED[s[0]]
		if need == 0:
			lines.append("· %s  %d" % [s[1], have])
			continue
		lines.append("%s %s  %d / %d" % ["✓" if have >= need else "✗", s[1], have, need])
	var nav := _nav_region(root)
	lines.append("✓ Navigation baked" if nav and nav.navigation_mesh and nav.navigation_mesh.get_polygon_count() > 0 else "✗ Navigation not baked (bots need it)")
	lines.append("✓ Has a MapData card" if _find_map_data(root.scene_file_path) != "" else "~ No MapData card yet (Test makes one)")
	_checks.text = "\n".join(lines)


func _nav_region(root: Node) -> NavigationRegion3D:
	var regs := root.find_children("*", "NavigationRegion3D", true, false)
	return regs[0] if not regs.is_empty() else null


func _markers_parent(root: Node3D) -> Node3D:
	var m := root.get_node_or_null("Markers") as Node3D
	if m == null:
		m = Node3D.new()
		m.name = "Markers"
		root.add_child(m)
		m.owner = root
	return m


## A spot a few metres in front of the editor camera.
func _in_front() -> Transform3D:
	var vp := EditorInterface.get_editor_viewport_3d(0)
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam == null:
		return Transform3D.IDENTITY
	var fwd := -cam.global_basis.z
	var flat := Vector3(fwd.x, 0, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else Vector3.FORWARD
	var p := cam.global_position + fwd * 6.0
	return Transform3D(Basis(Vector3.UP, atan2(-flat.x, -flat.z) + PI), p)


# ---------------------------------------------------------------- adding spots
func _add_spot(type: String) -> void:
	var root := _root()
	if root == null:
		_info.text = "Open a map scene first."
		return
	var parent := _markers_parent(root)
	var n := _new_marker(type, parent)
	var root_inv := parent.global_transform.affine_inverse()
	n.transform = root_inv * _in_front()
	var ur := plugin.get_undo_redo()
	ur.create_action("Add %s spot" % type)
	ur.add_do_method(parent, "add_child", n, true)
	ur.add_do_property(n, "owner", root)
	ur.add_do_reference(n)
	ur.add_undo_method(parent, "remove_child", n)
	ur.commit_action()
	var sel := EditorInterface.get_selection()
	sel.clear()
	sel.add_node(n)


func _new_marker(type: String, parent: Node) -> Marker3D:
	var n := Marker3D.new()
	n.add_to_group("spot_" + type, true)
	n.gizmo_extents = 1.0
	var count := 0
	for c in parent.get_children():
		if c.is_in_group("spot_" + type):
			count += 1
	n.name = "%s%d" % [type.capitalize(), count + 1]
	return n


# ---------------------------------------------------------------- new map
var _nm_dialog: ConfirmationDialog
var _nm_name: LineEdit
var _nm_chapter: OptionButton
var _nm_model := ""
var _nm_model_label: Label


func _new_map_dialog() -> void:
	if _nm_dialog:
		_nm_dialog.queue_free()
	_nm_dialog = ConfirmationDialog.new()
	_nm_dialog.title = "New map"
	_nm_dialog.ok_button_text = "Create"
	var v := WsUI.vbox(6)
	v.custom_minimum_size = WsUI.v2(Vector2(460, 0))
	_nm_name = LineEdit.new()
	_nm_name.text = "New Map"
	v.add_child(WsUI.row("Name", _nm_name, 110))
	_nm_chapter = OptionButton.new()
	for c in Lib.chapters():
		_nm_chapter.add_item("%s  (%s)" % [c[1].display_name, c[0].get_file()])
		_nm_chapter.set_item_metadata(_nm_chapter.item_count - 1, c[0])
	v.add_child(WsUI.row("Chapter", _nm_chapter, 110))
	_nm_model = ""
	_nm_model_label = WsUI.label("(none: start from a flat floor)", 12, WsUI.C_DIM)
	_nm_model_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_nm_model_label.clip_text = true
	var mh := WsUI.hbox(4)
	mh.add_child(WsUI.expand(_nm_model_label))
	mh.add_child(WsUI.button("Choose…", _nm_pick_model))
	v.add_child(WsUI.row("Map model", mh, 110))
	_nm_dialog.add_child(v)
	_nm_dialog.confirmed.connect(_nm_confirmed)
	WsUI.popup(self, _nm_dialog, 500)


func _nm_pick_model() -> void:
	WsUI.pick_file(_nm_dialog, "model", _nm_model_chosen, "Choose the map model")


func _nm_model_chosen(p: String) -> void:
	_nm_model = p
	_nm_model_label.text = p.get_file()


func _nm_confirmed() -> void:
	if _nm_chapter.item_count > 0:
		_create_map(_nm_name.text.strip_edges(), str(_nm_chapter.get_item_metadata(_nm_chapter.selected)), _nm_model)


## Makes the scene + MapData and returns the scene path ("" on failure).
func _create_map(display_name: String, chapter_dir: String, model_src: String, open_in_3d := true) -> String:
	if display_name == "":
		display_name = "New Map"
	var id := AnimClip.slug(display_name)
	var dir := chapter_dir.path_join("maps")
	var base := id
	var n := 2
	while FileAccess.file_exists(dir.path_join(id + ".tscn")) or FileAccess.file_exists(dir.path_join(id + ".tres")):
		id = "%s_%d" % [base, n]
		n += 1
	DirAccess.make_dir_recursive_absolute(dir)
	var model_scene: PackedScene = null
	if model_src != "":
		var res := Lib.bring_in(model_src, dir)
		if res == "":
			_info.text = "Could not copy the model into the project."
			return ""
		_info.text = "Importing %s… (big maps take a while)" % res.get_file()
		var ok: bool = await Lib.wait_for_import(PackedStringArray([res]))
		model_scene = Lib.model_scene(res) if ok else null
		if model_scene == null:
			_info.text = "%s didn't import as a model." % res.get_file()
			return ""
	var root := Node3D.new()
	root.name = display_name.to_pascal_case().validate_node_name()
	var model: Node3D
	if model_scene:
		model = model_scene.instantiate()
		model.name = "Model"
		root.add_child(model)
		model.owner = root
	else:
		model = Node3D.new()
		model.name = "Model"
		root.add_child(model)
		model.owner = root
		var floor_mi := MeshInstance3D.new()
		floor_mi.name = "Floor"
		var bm := BoxMesh.new()
		bm.size = Vector3(60, 0.2, 60)
		floor_mi.mesh = bm
		floor_mi.position.y = -0.1
		floor_mi.material_override = CharacterRig._mat(Color(0.24, 0.23, 0.21), 0.0, 0.95)
		model.add_child(floor_mi)
		floor_mi.owner = root
	_add_scene_basics(root)
	var path := dir.path_join(id + ".tscn")
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	if Lib.save(ps, path) != OK:
		_info.text = "Could not save %s" % path
		return ""
	var md := MapData.new()
	md.id = id
	md.display_name = display_name
	md.scene = load(path)
	Lib.save(md, dir.path_join(id + ".tres"))
	if open_in_3d:
		EditorInterface.open_scene_from_path(path)
	_info.text = "Made %s. Add the spots, bake navigation, then test it." % path


## Sun, sky, Navigation and Markers like the built-in maps (only what's missing).
	return path


func _add_scene_basics(root: Node3D) -> void:
	if root.get_node_or_null("Sun") == null:
		var sun := DirectionalLight3D.new()
		sun.name = "Sun"
		sun.rotation_degrees = Vector3(-55, -140, 0)
		sun.position.y = 30
		sun.light_energy = 0.8
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 80.0
		root.add_child(sun)
		sun.owner = root
	if root.find_children("*", "WorldEnvironment", true, false).is_empty():
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.12, 0.14, 0.22)
		sky_mat.sky_horizon_color = Color(0.3, 0.3, 0.36)
		sky_mat.ground_bottom_color = Color(0.1, 0.1, 0.12)
		sky_mat.ground_horizon_color = Color(0.18, 0.18, 0.22)
		var sky := Sky.new()
		sky.sky_material = sky_mat
		var env := Environment.new()
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.45, 0.45, 0.52)
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.fog_enabled = true
		env.fog_light_color = Color(0.12, 0.13, 0.16)
		env.fog_density = 0.006
		var we := WorldEnvironment.new()
		we.name = "WorldEnvironment"
		we.environment = env
		root.add_child(we)
		we.owner = root
	if root.find_children("*", "NavigationRegion3D", true, false).is_empty():
		var reg := NavigationRegion3D.new()
		reg.name = "Navigation"
		root.add_child(reg)
		reg.owner = root
	_markers_parent(root)


func _make_map() -> void:
	var root := _root()
	if root == null or root.scene_file_path == "":
		_info.text = "Open a saved scene first."
		return
	_add_scene_basics(root)
	EditorInterface.mark_scene_as_unsaved()
	_ensure_map_data(root)


## The MapData card that points at this scene (made if there isn't one). Returns its path.
func _ensure_map_data(root: Node) -> String:
	var found := _find_map_data(root.scene_file_path)
	if found != "":
		return found
	var path := root.scene_file_path.get_basename() + ".tres"
	if FileAccess.file_exists(path):
		path = root.scene_file_path.get_basename() + "_map.tres"
	var md := MapData.new()
	md.id = AnimClip.slug(root.scene_file_path.get_file().get_basename())
	md.display_name = root.name.capitalize()
	md.scene = load(root.scene_file_path)
	Lib.save(md, path)
	_md_cache.erase(root.scene_file_path)
	_info.text = "Made the map card %s (id '%s'). Change its name in the Inspector." % [path.get_file(), md.id]
	return path


var _md_cache := {}


## Finds the MapData .tres for a scene by reading the text (cheap: no map gets loaded).
func _find_map_data(scene_path: String) -> String:
	if scene_path == "":
		return ""
	if _md_cache.has(scene_path) and (_md_cache[scene_path] == "" or FileAccess.file_exists(_md_cache[scene_path])):
		if _md_cache[scene_path] != "" or Time.get_ticks_msec() < int(_md_cache.get("_t_" + scene_path, 0)):
			return _md_cache[scene_path]
	var found := ""
	for c in Lib.chapters():
		for f in Lib.tres_files(c[0]):
			var txt := FileAccess.get_file_as_string(f)
			if txt.contains("script_class=\"MapData\"") and txt.contains("path=\"%s\"" % scene_path):
				found = f
				break
		if found != "":
			break
	_md_cache[scene_path] = found
	_md_cache["_t_" + scene_path] = Time.get_ticks_msec() + 5000
	return found


func _map_id(path: String) -> String:
	var txt := FileAccess.get_file_as_string(path)
	var i := txt.find("\nid = \"")
	if i < 0:
		return ""
	var start := i + 7
	return txt.substr(start, txt.find("\"", start) - start)


# ---------------------------------------------------------------- navigation
func _bake_button() -> void:
	var root := _root()
	if root == null:
		return
	_info.text = "Baking navigation… (big maps take a while)"
	await get_tree().process_frame
	await get_tree().process_frame
	_bake(root)


## Bakes from the meshes under "Model" with the game's agent size and saves the result.
func _bake(root: Node3D) -> NavigationMesh:
	var src_root: Node = root.get_node_or_null("Model")
	if src_root == null:
		src_root = root
	# Same settings as the game, baked from the same collision the game builds:
	# hidden parts, parts set to "walk through", props' boxes and hulls etc.
	# count for bots exactly as for players.
	var nm := MapTools.new_navmesh()
	var t0 := Time.get_ticks_msec()
	var col: StaticBody3D = MapTools.add_collision(src_root as Node3D, false) if src_root is Node3D else null
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, col if col else src_root)
	if col:
		col.get_parent().remove_child(col)
		col.free()
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	if nm.get_polygon_count() == 0:
		_info.text = "Nothing walkable found under \"Model\". Is there a floor, at a sensible scale?"
		return null
	var path := (root.scene_file_path.get_basename() if root.scene_file_path != "" else "res://chapters/unsaved_map") + "_nav.res"
	ResourceSaver.save(nm, path, ResourceSaver.FLAG_COMPRESS)
	EditorInterface.get_resource_filesystem().update_file(path)
	var saved: NavigationMesh = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	var reg := _nav_region(root)
	if reg == null:
		reg = NavigationRegion3D.new()
		reg.name = "Navigation"
		root.add_child(reg)
		reg.owner = root
	reg.navigation_mesh = saved
	EditorInterface.mark_scene_as_unsaved()
	_info.text = "Navigation baked in %.1f s (%d areas) → %s. Save the scene." % [(Time.get_ticks_msec() - t0) / 1000.0, nm.get_polygon_count(), path.get_file()]
	return saved


# ---------------------------------------------------------------- auto-place
func _auto_place() -> void:
	var root := _root()
	if root == null:
		return
	var reg := _nav_region(root)
	var nm: NavigationMesh = reg.navigation_mesh if reg else null
	if nm == null or nm.get_polygon_count() == 0:
		_info.text = "Baking navigation first…"
		await get_tree().process_frame
		nm = _bake(root)
		if nm == null:
			return
	var have := {}
	for s in SPOTS:
		have[s[0]] = []
	for s in _spots(root):
		have[s[0]].append((s[1] as Node3D).global_position)
	# only floor connected to where the survivors start
	var anchor: Vector3 = have.survivor[0] if not have.survivor.is_empty() else (have.killer[0] if not have.killer.is_empty() else Vector3.INF)
	var reg_xf: Transform3D = reg.global_transform if reg else Transform3D.IDENTITY
	var pts := _reachable_points(nm, reg_xf, anchor, 4000)
	if pts.size() < 10:
		_info.text = "Not enough walkable floor to place spots."
		return
	var center := Vector3.ZERO
	for p in pts:
		center += p
	center /= pts.size()
	var taken: Array = []
	for t in have:
		taken.append_array(have[t])
	var add := []        # [type, position]
	var need_s: int = NEED.survivor - have.survivor.size()
	if need_s > 0:
		var base: Vector3 = have.survivor[0] if not have.survivor.is_empty() else _farthest(pts, have.killer if not have.killer.is_empty() else [center])
		var near := pts.filter(func(p): return Vector2(p.x - base.x, p.z - base.z).length() < 7.0 and absf(p.y - base.y) < 1.0)
		var seeds: Array = have.survivor.duplicate() if not have.survivor.is_empty() else [base]
		var got := _spread(near, seeds, need_s, 1.6, [], 1.5)
		if have.survivor.is_empty() and not got.is_empty():
			got[got.size() - 1] = base
		for p in got:
			add.append(["survivor", p])
			have.survivor.append(p)
			taken.append(p)
	if have.killer.is_empty():
		var kp := _farthest(pts, have.survivor)
		add.append(["killer", kp])
		taken.append(kp)
	# generators go anywhere at random in a match, so they aren't placed here;
	# pallets and windows belong in gaps and walls, so place those yourself
	for spec in [["hook", 8, 7.0, 4.0], ["gate", 2, 25.0, 9.0], ["locker", 4, 12.0, 3.0], ["chest", 3, 12.0, 4.0],
			["totem", 5, 12.0, 4.0], ["hatch", 2, 25.0, 6.0]]:
		var t: String = spec[0]
		var need: int = int(spec[1]) - have[t].size()
		if need <= 0:
			continue
		for p in _spread(pts, have[t], need, spec[2], taken, spec[3]):
			add.append([t, p])
			taken.append(p)
	if add.is_empty():
		_info.text = "Nothing missing."
		return
	var parent := _markers_parent(root)
	var inv := parent.global_transform.affine_inverse()
	var ur := plugin.get_undo_redo()
	ur.create_action("Auto-place %d spots" % add.size())
	var made := {}
	for a in add:
		var t: String = a[0]
		var p: Vector3 = a[1]
		var n := Marker3D.new()
		n.add_to_group("spot_" + t, true)
		n.gizmo_extents = 1.0
		made[t] = int(made.get(t, 0)) + 1
		n.name = "%s_auto%d" % [t.capitalize(), made[t]]
		var d := center - p
		# everything faces the middle (a gate's doorway too; its way out is behind it)
		n.transform = inv * Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), p)
		ur.add_do_method(parent, "add_child", n, true)
		ur.add_do_property(n, "owner", root)
		ur.add_do_reference(n)
		ur.add_undo_method(parent, "remove_child", n)
	ur.commit_action()
	_info.text = "Placed %d spots. Move any you don't like, then save the scene." % add.size()


## Random points on the navigation mesh, only on the part connected to `anchor`
## (or the biggest connected part when there's no anchor).
static func _reachable_points(nm: NavigationMesh, xf: Transform3D, anchor: Vector3, count: int) -> Array:
	var verts := nm.get_vertices()
	var polys := []
	for i in nm.get_polygon_count():
		polys.append(nm.get_polygon(i))
	# connect polygons that share an edge (or a vertex position)
	var parent := range(polys.size())
	var find := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	var owner_of := {}
	for i in polys.size():
		for vi in polys[i]:
			var key: Vector3 = verts[vi].snapped(Vector3.ONE * 0.01)
			if owner_of.has(key):
				var a: int = find.call(i)
				var b: int = find.call(owner_of[key])
				if a != b:
					parent[a] = b
			else:
				owner_of[key] = i
	# pick the component
	var comp := -1
	if anchor != Vector3.INF:
		var local := xf.affine_inverse() * anchor
		var bd := INF
		for i in polys.size():
			var c := Vector3.ZERO
			for vi in polys[i]:
				c += verts[vi]
			c /= float(polys[i].size())
			var d := c.distance_to(local)
			if d < bd:
				bd = d
				comp = find.call(i)
	else:
		var sizes := {}
		for i in polys.size():
			var r: int = find.call(i)
			sizes[r] = int(sizes.get(r, 0)) + 1
		var best := -1
		for r in sizes:
			if sizes[r] > best:
				best = sizes[r]
				comp = r
	# area-weighted random points in that component
	var tris := []
	var acc := []
	var total := 0.0
	for i in polys.size():
		if find.call(i) != comp:
			continue
		var poly: PackedInt32Array = polys[i]
		for j in range(1, poly.size() - 1):
			var a := verts[poly[0]]
			var b := verts[poly[j]]
			var c := verts[poly[j + 1]]
			var ar := (b - a).cross(c - a).length() * 0.5
			if ar <= 0.0001:
				continue
			tris.append([a, b, c])
			total += ar
			acc.append(total)
	var out := []
	if tris.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in count:
		var r := rng.randf() * total
		var lo := 0
		var hi := acc.size() - 1
		while lo < hi:
			var mid := (lo + hi) / 2
			if acc[mid] < r:
				lo = mid + 1
			else:
				hi = mid
		var tri: Array = tris[lo]
		var u := rng.randf()
		var v := rng.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var p: Vector3 = tri[0] + (tri[1] - tri[0]) * u + (tri[2] - tri[0]) * v
		out.append(xf * p)
	return out


static func _hd(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _farthest(pts: Array, from: Array) -> Vector3:
	var best: Vector3 = pts[0]
	var bd := -1.0
	for p in pts:
		var d := INF
		for f in from:
			d = minf(d, (p as Vector3).distance_to(f))
		if d > bd:
			bd = d
			best = p
	return best


## k points from cands, spread out (farthest first), at least avoid_d from `avoid`.
static func _spread(cands: Array, seeds: Array, k: int, min_d: float, avoid: Array, avoid_d: float) -> Array:
	var chosen: Array = seeds.duplicate()
	var out := []
	var pool := cands.filter(func(c): return avoid.all(func(a): return _hd(a, c) >= avoid_d))
	while out.size() < k and not pool.is_empty():
		var best = null
		var bd := -1.0
		for p in pool:
			var d := INF if chosen.is_empty() else 0.0
			if not chosen.is_empty():
				d = INF
				for c in chosen:
					d = minf(d, _hd(p, c))
			if d > bd:
				bd = d
				best = p
		if best == null or (not chosen.is_empty() and bd < min_d * 0.5):
			break
		out.append(best)
		chosen.append(best)
		pool = pool.filter(func(p): return _hd(p, best) >= min_d * 0.5)
	return out


# ---------------------------------------------------------------- test
func _test(seat: int) -> void:
	var root := _root()
	if root == null or root.scene_file_path == "":
		_info.text = "Open (and save) a map scene first."
		return
	var c := _counts(root)
	if int(c.get("survivor", 0)) < 1 or int(c.get("killer", 0)) < 1 or int(c.get("generator", 0)) < 5 or int(c.get("hook", 0)) < 1 or int(c.get("gate", 0)) < 1:
		_info.text = "The map needs at least 1 survivor spawn, 1 killer spawn, 5 generators, 1 hook and 1 gate (Auto-place can add them)."
		return
	EditorInterface.save_scene()
	var md := _ensure_map_data(root)
	var id := _map_id(md)
	if id == "":
		_info.text = "Couldn't read the map id from %s." % md
		return
	Lib.play_test("-- --test-map=%s --seat=%d" % [id, seat])
	_info.text = "Running the game on %s…" % id

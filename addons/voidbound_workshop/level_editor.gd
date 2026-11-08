@tool
extends HSplitContainer
## Workshop LEVEL EDITOR: build a map without leaving the Workshop. Three modes:
##   DECORATE  block out with boxes, ramps and pillars, drop in prop models, light and sky
##   GAMEPLAY  spawns, hooks, exit gates, pallets, windows, lockers, chests, totems,
##             hatch spots, and how the generators are placed (at random by default)
##   NAV MESH  bake the bots' walkable area and add / erase squares of it with a pen
## Then the map's name and picture, save, test as survivor / killer.
## It edits the map's own .tscn, so everything stays ordinary project content.
##
## Camera: hold right mouse + WASD / QE to fly (Shift = fast, wheel = speed),
## middle-drag to pan, wheel to move in and out, F to look at the selection.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const PropLib := preload("res://addons/voidbound_workshop/prop_library.gd")
const LevelGizmo := preload("res://addons/voidbound_workshop/level_gizmo.gd")

const SPOT_TYPES := ["survivor", "killer", "generator", "hook", "gate", "pallet", "window", "locker", "chest", "totem", "hatch"]
const SPOT_INFO := {
	"survivor": ["Survivor spawn", Color(0.3, 0.55, 1.0), "Where survivors start. Place 4 (they're used in order)."],
	"killer": ["Killer spawn", Color(1.0, 0.2, 0.2), "Where the killer starts. Place 1 (the first one is used)."],
	"generator": ["Generator spot", Color(1.0, 0.85, 0.3), "Optional. Generators appear at random all over the walkable area; spots are only used when the map's Generators setting (GAMEPLAY panel) says so."],
	"hook": ["Hook", Color(0.9, 0.4, 0.25), "Every hook spot gets a hook. 4 or more, spread around."],
	"gate": ["Exit gate", Color(0.4, 1.0, 0.55), "Every gate spot gets an exit gate. The arrow points out of the map (the way out)."],
	"pallet": ["Pallet", Color(0.85, 0.6, 0.3), "Put it in a gap about 2.3 m wide, the arrows along the way through. Survivors throw it down on the killer (stun), then it blocks the gap until the killer breaks it. Survivors can vault it."],
	"window": ["Window", Color(0.6, 0.8, 1.0), "A vault window, 1.7 m wide. Set it into a wall, the arrows along the way through. Survivors vault it (fast when sprinting); the killer climbs through slowly."],
	"locker": ["Locker", Color(0.55, 0.65, 0.7), "Survivors hide in it. The killer can open it and grab whoever is inside. The door faces the arrow."],
	"chest": ["Chest", Color(0.95, 0.75, 0.35), "Searching it gives a random chip. Each match uses 3 of the chest spots at random, so place more than 3."],
	"totem": ["Totem", Color(0.95, 0.95, 0.8), "Survivors can cleanse it (killer perks can use them). Each match uses 5 of the totem spots at random."],
	"hatch": ["Hatch", Color(0.5, 0.7, 1.0), "Opens when only one survivor is left: they can jump in and escape. Each match uses 1 of the hatch spots at random. Place 2 or more."],
}
## The editor's modes and the tools in each: [id, name, key, help]
const MODES := [
	["decorate", "DECORATE", "Blocks, props, light and sky"],
	["gameplay", "GAMEPLAY", "Spawns, hooks, gates, pallets, windows, lockers, chests, totems, the hatch and generators"],
	["nav", "NAV MESH", "Where the bots can walk"],
]
const MODE_TOOLS := {
	"decorate": [
		["select", "Select / move", "V", "Click a block or prop to select it. Drag it to slide it over the floor, or use the gizmo: W move, E turn, R resize (hold Ctrl for no snapping). Del deletes, Ctrl+D copies."],
		["block", "Block (box / ramp / pillar)", "1", "Click to place a solid block. Players and bots walk on it. Change its size in the panel on the right."],
		["prop", "Place a prop", "2", "Pick a prop in the library list below: a see-through copy follows the mouse. R / Shift+R turns it, click to place it. Pick several and you get one of them at random each time."],
		["scatter", "Scatter props (brush)", "3", "Hold and drag to scatter the props picked below over the floor (rocks, grass, junk). Shift + drag removes library props under the brush."],
	],
	"gameplay": [
		["select", "Select / move", "V", "Click a spot to select it. Drag it to slide it over the floor, or use the gizmo: W move, E turn (hold Ctrl for no snapping). Del deletes, Ctrl+D copies."],
		["survivor", "Survivor spawn", "1", ""],
		["killer", "Killer spawn", "2", ""],
		["hook", "Hook", "3", ""],
		["gate", "Exit gate", "4", ""],
		["pallet", "Pallet", "5", ""],
		["window", "Window", "6", ""],
		["locker", "Locker", "7", ""],
		["chest", "Chest", "8", ""],
		["totem", "Totem", "9", ""],
		["hatch", "Hatch", "0", ""],
		["generator", "Generator spot (optional)", "G", ""],
	],
	"nav": [
		["nav_add", "Add walkable", "1", "Paint where bots can walk. Every blue square you paint over becomes walkable, on the floor under it (stairs and ramps too). Shows at once."],
		["nav_erase", "Erase walkable", "2", "Rub out where bots can walk (ledges, holes, behind fences). Removes the blue squares under the pen. Shows at once."],
	],
}
const GEN_MODES := [["Random, anywhere walkable", "random"], ["Only at my generator spots", "spots"], ["My spots first, then random", "mixed"]]
const MARKER_LAYER_NAME := "Markers"
const NAV_EDITS := "NavEdits"
## The bots' walkable area is a grid of squares this big (metres): baking fills
## it from the floors, the nav pens add or erase squares.
const NAV_CELL := 0.5
const NAV_CHUNK := 16            # squares per side in one drawn chunk

var ws     # workshop_screen.gd

# the map being edited
var _md_path := ""
var _md: MapData
var _scene_path := ""
var root: Node3D                # the map scene, as it will be saved
var _dirty := false
var _nav_stale := false

# view
var _view: SubViewportContainer
var _vp: SubViewport
var _world: Node3D
var cam: Camera3D
var _overlay: Node3D            # editor-only visuals (never saved)
var _nav_vis: Node3D             # holds the blue chunks
var _cells := {}                # Vector3i(ix, iz, round(y)) -> y
var _chunk_cells := {}          # Vector2i chunk -> {cell key: true}
var _chunk_vis := {}            # Vector2i chunk -> MeshInstance3D
var _dirty_chunks := {}
var _nav_mat: StandardMaterial3D
var _brush_vis: MeshInstance3D
var _sel_box: MeshInstance3D
var _yaw := 0.6
var _pitch := -0.55
var _fly_speed := 8.0
var _looking := false
var _panning := false

# editing
var tool := "select"
var selected: Node3D = null
var _dragging := false
var _drag_start := Transform3D()
var _painting := false
var _stroke: Array = []         # nodes added / removed in this paint stroke
var _last_paint := Vector3.INF
var brush := 1.5
var snap := true
var show_nav := false          # show the walkable area outside the NAV MESH mode too
var mode := "gameplay"
var _lib_list: ItemList
var _lib_search: LineEdit
var _lib_cat: OptionButton
var _scatter_row: Control
var scatter_density := 0.4      # props per square metre-ish per dab
var _scatter_nodes: Array = []  # placed / removed in this brush stroke
var _scatter_erase := false
# the transform gizmo
var _gizmo: LevelGizmo
var _gz_btns := {}
var _gz_drag := ""              # handle being dragged ("" = none)
var _gz_node: Node3D
var _gz_xf0 := Transform3D()
var _gz_size0 := Vector3.ONE
var _gz_axis := Vector3.ZERO
var _gz_t0 := 0.0
var _gz_v0 := Vector3.ZERO
var _gz_mouse0 := Vector2.ZERO
# picking
var _hover_box: MeshInstance3D
var _hover_t := 0.0
var _press_pos := Vector2.ZERO
var _last_click := Vector2(-999, -999)
const DRAG_START_PX := 6.0      # the mouse must move this far before a click becomes a drag
# the see-through copy of the next prop that follows the mouse (Place a prop)
var _ghost: Node3D
var _ghost_pd: PropData
var _ghost_yaw := 0.0
var _ghost_jit := 1.0
var _ghost_at := Vector3.INF
var _ghost_n := Vector3.UP
var _undo: Array = []           # Callables that undo one step each

# picking: [MeshInstance3D, TriangleMesh or PackedVector3Array faces]
var _pick: Array = []
var _tri_cache := {}
var _spot_vis := {}             # Marker3D -> visual Node3D
var _edit_vis := {}             # nav edit node -> visual

# UI
var _map_opt: OptionButton
var _tool_btns := {}
var _tool_help: Label
var _counts: Label
var _insp: VBoxContainer
var _brush_row: Control
var _prop_row: Control
var _mode_btns := {}
var _tools_box: VBoxContainer
var _sections := {}             # mode -> Control shown only in that mode
var _gen_opt: OptionButton
var _gen_ghosts: Array = []
var _prop_label: Label
var _hint: Label


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_left()
	var rest := HSplitContainer.new()
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(rest)
	_build_view(rest)
	var right := WsUI.panel()
	right.custom_minimum_size.x = WsUI.s(260)
	rest.add_child(right)
	_insp = WsUI.vbox(5)
	right.add_child(WsUI.scroll(_insp))
	_set_mode(mode)
	_fill_maps()
	_show_inspector()


func on_shown() -> void:
	_fill_maps()
	_fill_library()


# ---------------------------------------------------------------- UI
func _build_left() -> void:
	var left := WsUI.panel()
	left.custom_minimum_size.x = WsUI.s(210)
	add_child(left)
	var lv := WsUI.vbox(4)
	left.add_child(WsUI.scroll(lv))
	lv.add_child(WsUI.header("LEVEL"))
	_map_opt = OptionButton.new()
	_map_opt.focus_mode = Control.FOCUS_NONE
	_map_opt.clip_text = true
	_map_opt.item_selected.connect(_on_map_picked)
	lv.add_child(_map_opt)
	var mh := GridContainer.new()
	mh.columns = 2
	lv.add_child(mh)
	mh.add_child(WsUI.expand(WsUI.button("New map…", _new_map_dialog)))
	mh.add_child(WsUI.expand(WsUI.button("SAVE", save_level, 0, "Ctrl+S")))
	mh.add_child(WsUI.expand(WsUI.button("Test survivor", _test.bind(1))))
	mh.add_child(WsUI.expand(WsUI.button("Test killer", _test.bind(0))))
	lv.add_child(WsUI.button("Undo  (Ctrl+Z)", undo))
	lv.add_child(HSeparator.new())
	# the three modes, each with its own tools
	var mb := HBoxContainer.new()
	mb.add_theme_constant_override("separation", int(WsUI.s(2)))
	lv.add_child(mb)
	var mgroup := ButtonGroup.new()
	for md in MODES:
		var b := Button.new()
		b.text = md[1]
		b.toggle_mode = true
		b.button_group = mgroup
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.tooltip_text = "%s  (F%d)" % [md[2], MODES.find(md) + 1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = WsUI.s(34)
		b.pressed.connect(_set_mode.bind(md[0]))
		mb.add_child(b)
		_mode_btns[md[0]] = b
	_tools_box = WsUI.vbox(2)
	lv.add_child(_tools_box)
	_tool_help = WsUI.label("", 12, WsUI.C_DIM)
	lv.add_child(_tool_help)
	# DECORATE
	var dec := WsUI.vbox(4)
	_sections["decorate"] = dec
	lv.add_child(dec)
	_prop_row = WsUI.vbox(3)
	_prop_row.add_child(WsUI.label("LIBRARY  (Ctrl / Shift-click to pick several)", 12, WsUI.C_GOLD))
	_lib_search = LineEdit.new()
	_lib_search.placeholder_text = "Search…"
	_lib_search.clear_button_enabled = true
	_lib_search.text_changed.connect(func(_t): _fill_library())
	_prop_row.add_child(_lib_search)
	_lib_cat = OptionButton.new()
	_lib_cat.focus_mode = Control.FOCUS_NONE
	_lib_cat.clip_text = true
	_lib_cat.item_selected.connect(func(_i): _fill_library())
	_prop_row.add_child(_lib_cat)
	_lib_list = WsUI.gallery(56)
	_lib_list.select_mode = ItemList.SELECT_MULTI
	_lib_list.custom_minimum_size.y = WsUI.s(240)
	_lib_list.multi_selected.connect(func(_i, _on): _on_lib_pick())
	_lib_list.item_selected.connect(func(_i): _on_lib_pick())
	_prop_row.add_child(_lib_list)
	_prop_label = WsUI.label("Nothing picked", 11, WsUI.C_DIM)
	_prop_row.add_child(_prop_label)
	var lb := HFlowContainer.new()
	lb.add_child(WsUI.button("Add models…", _lib_add_files, 0, "Copy model files into the library (category: Misc; sort them in the LIBRARY tab)"))
	lb.add_child(WsUI.button("LIBRARY tab", func(): ws.show_tab("library")))
	_prop_row.add_child(lb)
	dec.add_child(_prop_row)
	_scatter_row = WsUI.vbox(2)
	var sl := WsUI.label("Brush: %.1f m  ( [ and ] )" % brush, 12, WsUI.C_DIM)
	_scatter_row.add_child(sl)
	var ss := WsUI.slider(brush, 0.3, 12.0, 0.1, func(v):
		brush = v
		sl.text = "Brush: %.1f m  ( [ and ] )" % brush
		_update_brush_mesh())
	ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scatter_row.add_child(ss)
	_scatter_row.add_child(WsUI.label("How thick", 12, WsUI.C_DIM))
	var ds := WsUI.slider(scatter_density, 0.05, 2.0, 0.05, func(v): scatter_density = v)
	ds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scatter_row.add_child(ds)
	dec.add_child(_scatter_row)
	dec.add_child(WsUI.check("Snap to 0.5 m grid", snap, func(on): snap = on))
	dec.add_child(WsUI.label("Light, sky, fog, the map's name and picture: in the panel on the right (click empty space to see it).", 11, WsUI.C_DIM))
	# GAMEPLAY
	var gp := WsUI.vbox(4)
	_sections["gameplay"] = gp
	lv.add_child(gp)
	gp.add_child(WsUI.label("GENERATORS", 13, WsUI.C_GOLD))
	_gen_opt = OptionButton.new()
	_gen_opt.focus_mode = Control.FOCUS_NONE
	_gen_opt.clip_text = true
	for g in GEN_MODES:
		_gen_opt.add_item(g[0])
		_gen_opt.set_item_metadata(_gen_opt.item_count - 1, g[1])
	_gen_opt.item_selected.connect(_on_gen_mode)
	gp.add_child(_gen_opt)
	gp.add_child(WsUI.button("Preview a random roll", _preview_gens, 0, "Show where 7 generators could land this match (each match rolls again)"))
	gp.add_child(WsUI.label("Spots: each match picks 7 of your generator spots at random (place more than 7 for variety). Random: spread over the walkable area.", 11, WsUI.C_DIM))
	gp.add_child(WsUI.check("Snap to 0.5 m grid", snap, func(on): snap = on))
	# NAV MESH
	var nv := WsUI.vbox(4)
	_sections["nav"] = nv
	lv.add_child(nv)
	_brush_row = WsUI.vbox(2)
	var bl := WsUI.label("Pen size: %.1f m  ( [ and ] )" % brush, 12, WsUI.C_DIM)
	_brush_row.add_child(bl)
	var bs := WsUI.slider(brush, 0.3, 8.0, 0.1, func(v):
		brush = v
		bl.text = "Pen size: %.1f m  ( [ and ] )" % brush
		_update_brush_mesh())
	bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brush_row.add_child(bs)
	nv.add_child(_brush_row)
	nv.add_child(WsUI.button("Bake from the floors", _ask_bake, 0, "Fill the walkable area from the map's floors (starts it over)"))
	nv.add_child(WsUI.button("Clear it all", _ask_clear_nav, 0, "Erase the whole walkable area"))
	nv.add_child(WsUI.label("Bake once, then touch it up: 1 adds squares, 2 erases them. Pallets and windows don't need gaps in it: bots vault them.", 11, WsUI.C_DIM))
	lv.add_child(HSeparator.new())
	lv.add_child(WsUI.check("Show the walkable area in every mode", show_nav, _set_show_nav))
	lv.add_child(WsUI.label("CHECKLIST", 13, WsUI.C_GOLD))
	_counts = WsUI.label("", 12, WsUI.C_TEXT)
	lv.add_child(_counts)


func _build_view(parent: Control) -> void:
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_stretch_ratio = 2.2
	holder.custom_minimum_size = WsUI.v2(Vector2(240, 200))
	holder.clip_contents = true
	parent.add_child(holder)
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.focus_mode = Control.FOCUS_CLICK
	_view.gui_input.connect(_on_view_input)
	holder.add_child(_view)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.handle_input_locally = false
	_view.add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	cam = Camera3D.new()
	cam.fov = 70
	cam.far = 3000
	cam.near = 0.05
	_world.add_child(cam)
	_overlay = Node3D.new()
	_overlay.name = "EditorOverlay"
	_world.add_child(_overlay)
	# a light for when the map has none yet
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-50, -30, 0)
	lamp.light_energy = 0.4
	_overlay.add_child(lamp)
	var grid := MeshInstance3D.new()
	grid.mesh = _grid_mesh(80)
	grid.material_override = _flat(Color(1, 1, 1, 0.08))
	_overlay.add_child(grid)
	_nav_vis = Node3D.new()
	_nav_mat = _flat(Color(0.25, 0.6, 1.0, 0.4))
	_overlay.add_child(_nav_vis)
	_brush_vis = MeshInstance3D.new()
	_brush_vis.visible = false
	_overlay.add_child(_brush_vis)
	_update_brush_mesh()
	_sel_box = MeshInstance3D.new()
	_sel_box.mesh = _wire_box()
	_sel_box.material_override = _flat(WsUI.C_GOLD, true)
	_sel_box.visible = false
	_overlay.add_child(_sel_box)
	_hover_box = MeshInstance3D.new()
	_hover_box.mesh = _wire_box()
	_hover_box.material_override = _flat(Color(1, 1, 1, 0.45), true)
	_hover_box.visible = false
	_overlay.add_child(_hover_box)
	_gizmo = LevelGizmo.new()
	_gizmo.cam = cam
	_overlay.add_child(_gizmo)
	_hint = WsUI.label("Pick a map at the top left (or make one).   Fly: hold right mouse + WASD / QE · pan: middle mouse · zoom: wheel", 12, WsUI.C_TEXT)
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.position = Vector2(8, 6)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	holder.add_child(_hint)
	# gizmo mode buttons, top right of the view
	var gb := HBoxContainer.new()
	gb.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	gb.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	gb.position = Vector2(-8, 4)
	gb.add_theme_constant_override("separation", int(WsUI.s(2)))
	var gg := ButtonGroup.new()
	for m in [["move", "Move  W"], ["rotate", "Turn  E"], ["scale", "Resize  R"]]:
		var b := Button.new()
		b.text = m[1]
		b.toggle_mode = true
		b.button_group = gg
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = m[0] == "move"
		b.pressed.connect(_set_gizmo_mode.bind(m[0]))
		gb.add_child(b)
		_gz_btns[m[0]] = b
	holder.add_child(gb)
	_apply_cam(Vector3(0, 12, 18))


func _set_mode(m: String) -> void:
	mode = m
	if _mode_btns.has(m):
		(_mode_btns[m] as Button).set_pressed_no_signal(true)
	for k in _sections:
		(_sections[k] as Control).visible = k == m
	WsUI.clear(_tools_box)
	_tool_btns.clear()
	var group := ButtonGroup.new()
	for t in MODE_TOOLS[m]:
		var b := Button.new()
		b.text = "%s   [%s]" % [t[1], t[2]]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.tooltip_text = t[3] if t[3] != "" else SPOT_INFO.get(t[0], ["", Color.WHITE, ""])[2]
		if SPOT_INFO.has(t[0]):
			b.add_theme_color_override("font_color", (SPOT_INFO[t[0]][1] as Color).lightened(0.2))
		b.pressed.connect(_set_tool.bind(t[0]))
		_tools_box.add_child(b)
		_tool_btns[t[0]] = b
	_clear_gen_ghosts()
	if selected and not _selectable(selected):
		_select(null)
	_set_tool(MODE_TOOLS[m][0][0])
	_refresh_nav_vis()


## Can the select tool pick `n` in this mode?
func _selectable(n: Node) -> bool:
	match mode:
		"decorate":
			return not _is_spot(n)
		"gameplay":
			return _is_spot(n)
	return false


func _set_tool(t: String) -> void:
	tool = t
	if _tool_btns.has(t):
		_tool_btns[t].set_pressed_no_signal(true)
	var help := ""
	for d in MODE_TOOLS[mode]:
		if d[0] == t:
			help = d[3]
	if SPOT_INFO.has(t):
		help = "Click on the map to place one. " + SPOT_INFO[t][2]
	_tool_help.text = help
	if t != "prop" and _ghost:
		_ghost.queue_free()
		_ghost = null
	_prop_row.visible = t in ["prop", "scatter"]
	_scatter_row.visible = t == "scatter"
	if t in ["prop", "scatter"]:
		_fill_library()
	_brush_vis.visible = false
	_update_brush_mesh()


func _set_show_nav(on: bool) -> void:
	show_nav = on
	_refresh_nav_vis()


func _nav_shown() -> bool:
	return root != null and (mode == "nav" or show_nav)


func _refresh_nav_vis() -> void:
	if _nav_vis == null:
		return
	_nav_vis.visible = _nav_shown()
	for n in _edit_vis:
		(_edit_vis[n] as Node3D).visible = _nav_shown()


# ---------------------------------------------------------------- generators
func _gen_mode() -> String:
	if root == null:
		return "random"
	return str(root.get_meta("vb_gens", "spots" if not _spots("generator").is_empty() else "random"))


func _on_gen_mode(i: int) -> void:
	if root == null:
		return
	var old := _gen_mode()
	var v := str(_gen_opt.get_item_metadata(i))
	root.set_meta("vb_gens", v)
	_undo.append(func():
		if root:
			root.set_meta("vb_gens", old)
			_sync_gen_opt()
			_update_counts())
	_dirty = true
	_update_counts()
	status({"random": "Generators: random each match.", "spots": "Generators: only at your generator spots (place 7 or more).",
			"mixed": "Generators: your spots first, the rest at random."}.get(v, ""))


func _sync_gen_opt() -> void:
	if _gen_opt == null:
		return
	var cur := _gen_mode()
	for i in _gen_opt.item_count:
		if str(_gen_opt.get_item_metadata(i)) == cur:
			_gen_opt.select(i)


func _clear_gen_ghosts() -> void:
	for g in _gen_ghosts:
		if is_instance_valid(g):
			(g as Node).queue_free()
	_gen_ghosts.clear()


## Show one possible roll of 7 random generators (the walkable squares, spread out).
func _preview_gens() -> void:
	_clear_gen_ghosts()
	if root == null:
		return
	var mine := _spots("generator")
	if _gen_mode() != "random" and not mine.is_empty():
		mine.shuffle()
		var mat2 := _flat(Color(1.0, 0.85, 0.3, 0.55))
		for mk in mine.slice(0, 7):
			var gi := MeshInstance3D.new()
			var gb := BoxMesh.new()
			gb.size = Vector3(1.3, 1.1, 0.8)
			gi.mesh = gb
			gi.material_override = mat2
			_overlay.add_child(gi)
			gi.global_position = (mk as Node3D).global_position + Vector3.UP * 0.55
			gi.rotation.y = (mk as Node3D).global_rotation.y
			_gen_ghosts.append(gi)
		status("One possible roll: %d of your %d generator spots (yellow). Every match picks again." % [mini(7, mine.size()), mine.size()]
				+ ("" if mine.size() >= 7 or _gen_mode() == "spots" and mine.size() >= 5 else " The rest go somewhere random."))
		return
	if _cells.is_empty():
		status("Bake the walkable area first (NAV MESH mode): random generators go on it.", true)
		return
	var keys := _cells.keys()
	var avoid := []
	for t in SPOT_TYPES:
		if t == "generator":
			continue
		for mk in _spots(t):
			avoid.append([(mk as Node3D).global_position, 8.0 if t in ["survivor", "killer"] else 2.5])
	var picked := []
	var spacing := 16.0
	var tries := 0
	while picked.size() < 7 and tries < 1500:
		tries += 1
		if tries % 300 == 0:
			spacing *= 0.7
		var k: Vector3i = keys.pick_random()
		var p := Vector3((k.x + 0.5) * NAV_CELL, float(_cells[k]), (k.y + 0.5) * NAV_CELL)
		var ok := true
		for q in picked:
			if (q as Vector3).distance_to(p) < spacing:
				ok = false
		for a in avoid:
			if (a[0] as Vector3).distance_to(p) < float(a[1]):
				ok = false
		if ok:
			picked.append(p)
	var mat := _flat(Color(1.0, 0.85, 0.3, 0.55))
	for p in picked:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.3, 1.1, 0.8)
		mi.mesh = bm
		mi.material_override = mat
		_overlay.add_child(mi)
		mi.global_position = (p as Vector3) + Vector3.UP * 0.55
		mi.rotation.y = randf() * TAU
		_gen_ghosts.append(mi)
	status("One possible roll: %d generators (yellow). Every match rolls again." % picked.size())


func status(t: String, bad := false) -> void:
	if ws:
		ws.status(t, bad)


# ---------------------------------------------------------------- maps
func _fill_maps() -> void:
	if _map_opt == null:
		return
	_map_opt.clear()
	_map_opt.add_item("— pick a map —")
	_map_opt.set_item_metadata(0, "")
	for m in Lib.all_maps():
		_map_opt.add_item("%s  (%s)" % [m.res.display_name, Lib.chapter_label(m.chapter)])
		_map_opt.set_item_metadata(_map_opt.item_count - 1, m.path)
		if m.path == _md_path:
			_map_opt.select(_map_opt.item_count - 1)


func _on_map_picked(i: int) -> void:
	var p := str(_map_opt.get_item_metadata(i))
	if p == "" or p == _md_path:
		return
	if _dirty:
		WsUI.confirm(self, "Discard the unsaved changes to this map?", open_map.bind(p))
		_fill_maps()
	else:
		open_map(p)


## Load a map (its MapData .tres) into the editor.
func open_map(md_path: String) -> void:
	var md = load(md_path)
	if not (md is MapData) or md.scene == null:
		status("%s has no scene to edit." % md_path, true)
		return
	_close()
	_md_path = md_path
	_md = md
	_scene_path = md.scene.resource_path
	status("Loading %s…" % _md.display_name)
	await get_tree().process_frame
	root = md.scene.instantiate(PackedScene.GEN_EDIT_STATE_MAIN) as Node3D
	if root == null:
		status("%s isn't a 3D scene." % _scene_path, true)
		return
	_world.add_child(root)
	_ensure_structure()
	_rebuild_pick()
	_rebuild_spot_vis()
	_rebuild_edit_vis()
	_cells_from_region()
	_sync_gen_opt()
	_clear_gen_ghosts()
	_refresh_nav_vis()
	_frame_all()
	_dirty = false
	_nav_stale = false
	_undo.clear()
	_fill_maps()
	_update_counts()
	_show_inspector()
	_hint.text = "%s   ·   Fly: hold right mouse + WASD / QE · pan: middle mouse · zoom: wheel · F: look at selection" % _md.display_name
	status("Editing %s (%s)" % [_md.display_name, _scene_path])


func _close() -> void:
	_select(null)
	for n in _spot_vis.values() + _edit_vis.values():
		(n as Node).queue_free()
	_spot_vis.clear()
	_edit_vis.clear()
	_pick.clear()
	if root:
		root.queue_free()
		root = null
	_set_cells({})


## Markers, Navigation and NavEdits nodes (made when missing).
func _ensure_structure() -> void:
	var created := false
	if root.get_node_or_null(MARKER_LAYER_NAME) == null:
		_new_child(root, Node3D.new(), MARKER_LAYER_NAME)
		created = true
	if _region() == null:
		_new_child(root, NavigationRegion3D.new(), "Navigation")
		created = true
	var ne := root.get_node_or_null(NAV_EDITS)
	if ne == null:
		ne = _new_child(root, Node3D.new(), NAV_EDITS)
		created = true
	if root.get_node_or_null("Model") == null:
		_new_child(root, Node3D.new(), "Model")
		created = true
	if created:
		_dirty = true


func _new_child(parent: Node, n: Node, n_name: String) -> Node:
	n.name = n_name
	parent.add_child(n, true)
	n.owner = root
	return n


func _region() -> NavigationRegion3D:
	if root == null:
		return null
	var regs := root.find_children("*", "NavigationRegion3D", true, false)
	return regs[0] if not regs.is_empty() else null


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
	v.custom_minimum_size = WsUI.v2(Vector2(440, 0))
	_nm_name = LineEdit.new()
	_nm_name.text = "New Map"
	v.add_child(WsUI.row("Name", _nm_name, 100))
	_nm_chapter = OptionButton.new()
	for c in Lib.chapters():
		_nm_chapter.add_item(c[1].display_name)
		_nm_chapter.set_item_metadata(_nm_chapter.item_count - 1, c[0])
		if c[0] == ws.chapter_dir:
			_nm_chapter.select(_nm_chapter.item_count - 1)
	v.add_child(WsUI.row("Chapter", _nm_chapter, 100))
	_nm_model = ""
	_nm_model_label = WsUI.label("(none: start from a flat floor and block it out)", 12, WsUI.C_DIM)
	_nm_model_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_nm_model_label.clip_text = true
	var mh := WsUI.hbox(4)
	mh.add_child(WsUI.expand(_nm_model_label))
	mh.add_child(WsUI.button("Choose…", _nm_pick_model))
	v.add_child(WsUI.row("Map model", mh, 100))
	_nm_dialog.add_child(v)
	_nm_dialog.confirmed.connect(_nm_confirmed)
	WsUI.popup(self, _nm_dialog, 480)


func _nm_pick_model() -> void:
	WsUI.pick_file(_nm_dialog, "model", _nm_model_chosen, "Choose the map model")


func _nm_model_chosen(p: String) -> void:
	_nm_model = p
	_nm_model_label.text = p.get_file()


func _nm_confirmed() -> void:
	if _nm_chapter.item_count == 0:
		status("Make a chapter first (CHAPTERS tab).", true)
		return
	_create_map(_nm_name.text.strip_edges(), str(_nm_chapter.get_item_metadata(_nm_chapter.selected)), _nm_model)


func _create_map(display_name: String, chapter: String, model: String) -> void:
	var dock = ws.plugin.get("map_dock") if ws and ws.plugin else null
	if dock == null or chapter == "":
		status("Can't make a map right now (no chapter, or the plugin's map dock isn't loaded).", true)
		return
	status("Making %s…" % display_name)
	var scene_path: String = await dock._create_map(display_name, chapter, model, false)
	if scene_path == "":
		status("Couldn't make the map.", true)
		return
	await Lib.wait_for_import(PackedStringArray([scene_path]))
	for m in Lib.all_maps():
		if m.res.scene and m.res.scene.resource_path == scene_path:
			open_map(m.path)
			return
	status("Made %s, but couldn't find its map card." % scene_path, true)


# ---------------------------------------------------------------- saving / testing
func save_level() -> bool:
	if root == null:
		return false
	_store_nav()
	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err != OK:
		status("Couldn't pack the map (error %d)." % err, true)
		return false
	if Lib.save(ps, _scene_path) != OK:
		status("Couldn't write %s" % _scene_path, true)
		return false
	if _md:
		# point the map card at the scene just written. (Saving moved the file's
		# path onto the new scene, so the old one has no path any more; saving the
		# card while it still pointed there copied a stale map INTO the card, and
		# the game then played that copy instead of your edits.)
		_md.scene = ps
		Lib.save(_md, _md_path)
	if EditorInterface.get_open_scenes().has(_scene_path):
		EditorInterface.reload_scene_from_path(_scene_path)
	_dirty = false
	status("Saved %s.%s" % [_scene_path, "  (The bots' walkable area is out of date: Bake now.)" if _nav_stale else ""])
	return true


func _test(seat: int) -> void:
	if root == null:
		return
	var c := _spot_counts()
	if int(c.get("survivor", 0)) < 1 or int(c.get("killer", 0)) < 1 or int(c.get("hook", 0)) < 1 or int(c.get("gate", 0)) < 1:
		status("Needs at least 1 survivor spawn, 1 killer spawn, 1 hook and 1 exit gate first (GAMEPLAY mode).", true)
		return
	if _gen_mode() == "spots" and int(c.get("generator", 0)) < 5:
		status("Generators are set to \"only at my spots\": place at least 5 generator spots (7 is best), or set them back to random.", true)
		return
	if _region() == null or _region().navigation_mesh == null or _cells.is_empty():
		await bake_nav()
	if not save_level():
		return
	Lib.play_test("-- --test-map=%s --seat=%d" % [_md.id, seat])
	status("Running the game on %s…" % _md.display_name)


# ---------------------------------------------------------------- camera
func _apply_cam(pos: Vector3) -> void:
	_pitch = clampf(_pitch, -1.55, 1.55)
	cam.transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0)), pos)


func _frame_all() -> void:
	var target := Vector3.ZERO
	var r := 20.0
	var spots := _spots("survivor")
	if not spots.is_empty():
		target = (spots[0] as Node3D).global_position
		r = 14.0
	else:
		var box := Lib.measure(root.get_node("Model"), false) if root.get_node_or_null("Model") else AABB()
		if box.size.length() > 0.1:
			target = (root.get_node("Model") as Node3D).global_transform * box.get_center()
			r = clampf(box.size.length() * 0.5, 8.0, 300.0)
	_yaw = 0.6
	_pitch = -0.6
	_fly_speed = clampf(r * 0.6, 4.0, 60.0)
	_apply_cam(target + Basis.from_euler(Vector3(_pitch, _yaw, 0)) * Vector3(0, 0, r))


func _look_at_selected() -> void:
	if selected == null:
		return
	var p := selected.global_position + Vector3.UP
	_apply_cam(p + cam.global_basis.z * 7.0)


func _set_gizmo_mode(m: String) -> void:
	if _gizmo == null:
		return
	_gizmo.set_mode(m)
	if _gz_btns.has(m):
		(_gz_btns[m] as Button).set_pressed_no_signal(true)
	status({"move": "Gizmo: move (drag an arrow, or the square to slide over the floor).", "rotate": "Gizmo: turn (drag a ring; snaps to 15° unless you hold Ctrl).",
			"scale": "Gizmo: resize (drag a cube; the middle one resizes evenly)."}[m])


func _show_hover(n: Node3D) -> void:
	if _hover_box == null:
		return
	if n == null or n == selected or not is_instance_valid(n) or not n.is_inside_tree():
		_hover_box.visible = false
		return
	var box := _local_box(n)
	_hover_box.visible = true
	_hover_box.global_transform = n.global_transform * Transform3D(Basis.from_scale(box.size * 1.02 + Vector3.ONE * 0.04), box.get_center())


## Keep the gizmo on the selection (and the right handles for what it is).
func _update_gizmo() -> void:
	if _gizmo == null:
		return
	var t: Node3D = selected if (tool == "select" and selected and is_instance_valid(selected) and selected.is_inside_tree()) else null
	var spot := t != null and _is_spot(t)
	if t != _gizmo.target or spot != _gizmo.yaw_only:
		_gizmo.target = t
		_gizmo.yaw_only = spot
		_gizmo.allow_scale = not spot
		_gizmo.set_mode(_gizmo.mode)
	_gizmo.refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _looking and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_looking = false
	if _looking:
		var v := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W):
			v.z -= 1
		if Input.is_physical_key_pressed(KEY_S):
			v.z += 1
		if Input.is_physical_key_pressed(KEY_A):
			v.x -= 1
		if Input.is_physical_key_pressed(KEY_D):
			v.x += 1
		if Input.is_physical_key_pressed(KEY_E):
			v.y += 1
		if Input.is_physical_key_pressed(KEY_Q):
			v.y -= 1
		if v != Vector3.ZERO:
			var sp := _fly_speed * (3.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
			cam.position += (cam.global_basis * v.normalized()) * sp * delta
	# keep the spot visuals on their markers
	for m in _spot_vis:
		if is_instance_valid(m) and (m as Node3D).is_inside_tree():
			(_spot_vis[m] as Node3D).global_transform = (m as Node3D).global_transform
	if selected and is_instance_valid(selected):
		_update_sel_box()
	_update_gizmo()


# ---------------------------------------------------------------- input
func _on_view_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		_mouse_button(ev as InputEventMouseButton)
		_view.accept_event()
	elif ev is InputEventMouseMotion:
		_mouse_motion(ev as InputEventMouseMotion)
		_view.accept_event()
	elif ev is InputEventKey and ev.is_pressed():
		if _key(ev as InputEventKey):
			_view.accept_event()


func _mouse_button(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_RIGHT:
			_looking = mb.pressed
			if mb.pressed:
				_view.grab_focus()
		MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed:
				return
			var up := mb.button_index == MOUSE_BUTTON_WHEEL_UP
			if _looking:
				_fly_speed = clampf(_fly_speed * (1.25 if up else 0.8), 1.0, 300.0)
				status("Fly speed %.0f m/s" % _fly_speed)
			else:
				cam.position += -cam.global_basis.z * (1.0 if up else -1.0) * maxf(1.0, _fly_speed * 0.35)
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_view.grab_focus()
				_left_down(mb.position)
			else:
				_left_up()


func _mouse_motion(mm: InputEventMouseMotion) -> void:
	if _looking:
		_yaw -= mm.relative.x * 0.004
		_pitch -= mm.relative.y * 0.004
		_apply_cam(cam.position)
		return
	if _panning:
		var k := maxf(0.01, _fly_speed * 0.004)
		cam.position += (-cam.global_basis.x * mm.relative.x + cam.global_basis.y * mm.relative.y) * k
		return
	if root == null:
		return
	if _gz_drag != "":
		_gizmo_drag(mm.position)
		return
	if tool == "select" and _gizmo and _gizmo.visible:
		_gizmo.set_hover(_gizmo.hit(mm.position))
	if tool == "select" and not _dragging and mode != "nav":
		_hover_t -= 0.016
		if _hover_t <= 0.0:
			_hover_t = 0.05
			var hv: Node3D = null
			if _gizmo == null or _gizmo.hover == "":
				hv = _pick_at(mm.position)
			_show_hover(hv)
	else:
		_show_hover(null)
	if tool == "prop":
		var hg := _ray(mm.position)
		if hg.is_empty():
			_ghost_at = Vector3.INF
			if _ghost:
				_ghost.visible = false
		else:
			_ghost_at = hg.position
			_ghost_n = hg.normal
			if _ghost == null:
				_roll_ghost()
			_pose_ghost()
		return
	if tool.begins_with("nav_") or tool == "scatter":
		var h := _ray(mm.position)
		_brush_vis.visible = not h.is_empty()
		if not h.is_empty():
			_brush_vis.global_position = (h.position as Vector3) + Vector3.UP * 0.06
			if _painting and (h.position as Vector3).distance_to(_last_paint) > maxf(NAV_CELL, brush * 0.4):
				if tool == "scatter":
					_scatter(h.position)
				else:
					_paint(h.position)
		return
	if _dragging and selected:
		if mm.position.distance_to(_press_pos) < DRAG_START_PX and selected.global_transform.is_equal_approx(_drag_start):
			return      # a click, not a drag (yet)
		var h := _ray(mm.position, selected)
		if not h.is_empty():
			var p: Vector3 = h.position
			if snap:
				p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
			if _is_block(selected):
				p.y += _block_size(selected).y * 0.5
			selected.global_position = p
			_dirty = true
			if not _is_spot(selected):
				_nav_stale = true


func _left_down(pos: Vector2) -> void:
	if root == null:
		status("Pick a map first (top left), or make a new one.", true)
		return
	match tool:
		"select":
			if selected and _gizmo and _gizmo.visible:
				var gid := _gizmo.hit(pos)
				if gid != "":
					_gizmo_begin(gid, pos)
					return
			var again := pos.distance_to(_last_click) < 5.0
			_last_click = pos
			var hit_node := _pick_at(pos, again)
			if hit_node and not _selectable(hit_node):
				# it's the other mode's thing: go there
				_set_mode("gameplay" if _is_spot(hit_node) else "decorate")
			_select(hit_node)
			_show_hover(null)
			if hit_node:
				_dragging = true
				_press_pos = pos
				_drag_start = hit_node.global_transform
		"block":
			var h := _ray(pos)
			if not h.is_empty():
				_select(_add_block(h.position))
		"prop":
			var pd := _random_pick()
			if pd == null:
				status("Pick a prop in the library list first (left panel).", true)
				return
			var h := _ray(pos)
			if not h.is_empty():
				_add_prop(h.position, pd, h.normal)
		"scatter":
			if _picked_props().is_empty():
				status("Pick one or more props in the library list first (left panel).", true)
				return
			var h := _ray(pos)
			if not h.is_empty():
				_painting = true
				_scatter_nodes = []
				_scatter_erase = Input.is_key_pressed(KEY_SHIFT)
				_scatter(h.position)
		"nav_add", "nav_erase":
			var h := _ray(pos)
			if not h.is_empty():
				_painting = true
				_stroke = []
				_paint(h.position)
		_:
			if SPOT_INFO.has(tool):
				var h := _ray(pos)
				if not h.is_empty():
					_select(_add_spot(tool, h.position))


func _left_up() -> void:
	if _gz_drag != "":
		_gizmo_end()
		return
	if _dragging and selected:
		var n := selected
		var old := _drag_start
		if not n.global_transform.is_equal_approx(old):
			_undo.append(_restore_xf.bind(n, old))
			_rebuild_pick()
			_show_inspector()
	_dragging = false
	if _painting and tool == "scatter":
		_painting = false
		_end_scatter()
	elif _painting:
		_painting = false
		if not _stroke.is_empty():
			var stroke := _stroke.duplicate()
			_undo.append(_undo_stroke.bind(stroke))
			_apply_cells_to_region()
			_update_counts()
		_stroke = []


func _key(k: InputEventKey) -> bool:
	if k.ctrl_pressed and k.keycode == KEY_Z:
		undo()
		return true
	if k.ctrl_pressed and k.keycode == KEY_S:
		save_level()
		return true
	if _looking:
		return false
	if k.ctrl_pressed and k.keycode == KEY_D:
		_duplicate_selected()
		return true
	match k.keycode:
		KEY_F1, KEY_F2, KEY_F3:
			_set_mode(MODES[k.keycode - KEY_F1][0])
		KEY_V:
			if mode != "nav":
				_set_tool("select")
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			var key := str(k.keycode - KEY_0)
			for t in MODE_TOOLS[mode]:
				if t[2] == key:
					_set_tool(t[0])
		KEY_G:
			if mode == "gameplay":
				_set_tool("generator")
		KEY_N:
			_set_mode("nav")
			_set_tool("nav_add")
		KEY_W:
			if mode != "nav":
				_set_gizmo_mode("move")
		KEY_E:
			if mode == "nav":
				_set_tool("nav_erase")
			else:
				_set_gizmo_mode("rotate")
		KEY_BRACKETLEFT:
			brush = maxf(0.3, brush * 0.8)
			_update_brush_mesh()
			status("Pen size %.1f m" % brush)
		KEY_BRACKETRIGHT:
			brush = minf(8.0, brush * 1.25)
			_update_brush_mesh()
			status("Pen size %.1f m" % brush)
		KEY_F:
			_look_at_selected()
		KEY_ESCAPE:
			_select(null)
		KEY_DELETE, KEY_BACKSPACE:
			_delete_selected()
		KEY_R:
			if tool == "prop" and _ghost:
				_ghost_yaw += deg_to_rad(-15.0 if k.shift_pressed else 15.0)
				_pose_ghost()
			elif k.shift_pressed:
				_turn_selected(15.0)
			elif mode != "nav":
				_set_gizmo_mode("scale")
		KEY_PAGEUP, KEY_PAGEDOWN:
			if selected:
				var old := selected.global_transform
				var n := selected
				selected.position.y += 0.25 if k.keycode == KEY_PAGEUP else -0.25
				_undo.append(_restore_xf.bind(n, old))
				_dirty = true
				_show_inspector()
		_:
			return false
	return true


# ---------------------------------------------------------------- gizmo dragging
## Where along the line o + axis * t the mouse ray passes closest.
static func _line_param(ro: Vector3, rd: Vector3, o: Vector3, axis: Vector3) -> float:
	var b := axis.dot(rd)
	var denom := 1.0 - b * b
	if absf(denom) < 0.0001:
		return 0.0
	var w := o - ro
	return (b * rd.dot(w) - axis.dot(w)) / denom


static func _plane_hit(ro: Vector3, rd: Vector3, p0: Vector3, nrm: Vector3) -> Vector3:
	var d := nrm.dot(rd)
	if absf(d) < 0.00001:
		return Vector3.INF
	var t := nrm.dot(p0 - ro) / d
	return ro + rd * t if t > 0.0 else Vector3.INF


func _gizmo_begin(id: String, pos: Vector2) -> void:
	_gz_drag = id
	_gz_node = selected
	_gz_xf0 = selected.global_transform
	_gz_size0 = _block_size(selected) if _is_block(selected) else Vector3.ONE
	_gz_mouse0 = pos
	var ro := cam.project_ray_origin(pos)
	var rd := cam.project_ray_normal(pos)
	var o := _gz_xf0.origin
	var axes: Array = _gizmo.axes()
	var i := ["x", "y", "z"].find(id.substr(1, 1))
	match id[0]:
		"m":
			_gz_axis = axes[i]
			_gz_t0 = _line_param(ro, rd, o, _gz_axis)
		"p":
			_gz_v0 = _plane_hit(ro, rd, o, Vector3.UP)
			if _gz_v0 == Vector3.INF:
				_gz_drag = ""
		"r":
			_gz_axis = LevelGizmo.AX[i]
			var h := _plane_hit(ro, rd, o, _gz_axis)
			if h == Vector3.INF:
				_gz_drag = ""
			else:
				_gz_v0 = h - o
		"s":
			if id != "su":
				_gz_axis = (axes[i] as Vector3).normalized()
				_gz_t0 = _line_param(ro, rd, o, _gz_axis)


func _gizmo_drag(pos: Vector2) -> void:
	var n := _gz_node
	if n == null or not is_instance_valid(n):
		_gz_drag = ""
		return
	var ro := cam.project_ray_origin(pos)
	var rd := cam.project_ray_normal(pos)
	var o := _gz_xf0.origin
	var snapping := snap != Input.is_key_pressed(KEY_CTRL)
	var id := _gz_drag
	match id[0]:
		"m":
			var d := _line_param(ro, rd, o, _gz_axis) - _gz_t0
			if snapping:
				d = snappedf(d, 0.5 if _gz_axis.y == 0.0 else 0.25)
			n.global_position = o + _gz_axis * d
		"p":
			var h := _plane_hit(ro, rd, o, Vector3.UP)
			if h != Vector3.INF:
				var p := o + Vector3(h.x - _gz_v0.x, 0.0, h.z - _gz_v0.z)
				if snapping:
					p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
				n.global_position = p
		"r":
			var h2 := _plane_hit(ro, rd, o, _gz_axis)
			if h2 != Vector3.INF:
				var v := h2 - o
				var ang := atan2(_gz_axis.dot(_gz_v0.cross(v)), _gz_v0.dot(v))
				if snapping:
					ang = snappedf(ang, deg_to_rad(15.0))
				n.global_transform = Transform3D(Basis(_gz_axis, ang) * _gz_xf0.basis, o)
				status("Turned %d°" % roundi(rad_to_deg(ang)))
		"s":
			var f := 1.0
			if id == "su":
				f = 1.0 + (_gz_mouse0.y - pos.y) * 0.01
			elif absf(_gz_t0) > 0.001:
				f = _line_param(ro, rd, o, _gz_axis) / _gz_t0
			f = clampf(f, 0.05, 50.0)
			if snapping:
				f = maxf(0.1, snappedf(f, 0.1))
			var i := ["x", "y", "z"].find(id.substr(1, 1))
			if _is_block(n):
				var sz := _gz_size0 * f if id == "su" else _gz_size0
				if id != "su":
					sz[i] = _gz_size0[i] * f
				n.set_meta("vb_size", sz)
				_shape_block(n)
				# keep it standing on the floor
				n.global_position = o + _gz_xf0.basis.y.normalized() * (sz.y - _gz_size0.y) * 0.5
			else:
				var sv := Vector3.ONE * f
				if id != "su":
					sv = Vector3.ONE
					sv[i] = f
				n.global_transform = Transform3D(_gz_xf0.basis * Basis.from_scale(sv), o)
			status("Size ×%.2f" % f)
	_dirty = true
	_update_sel_box()


func _gizmo_end() -> void:
	var n := _gz_node
	_gz_drag = ""
	if n == null or not is_instance_valid(n):
		return
	var xf0 := _gz_xf0
	if _is_block(n):
		var size0 := _gz_size0
		var size1 := _block_size(n)
		if size1 != size0 or not n.global_transform.is_equal_approx(xf0):
			_undo.append(func():
				if is_instance_valid(n):
					n.set_meta("vb_size", size0)
					_shape_block(n)
					n.global_transform = xf0)
	elif not n.global_transform.is_equal_approx(xf0):
		_undo.append(_restore_xf.bind(n, xf0))
	_changed(n)
	_show_inspector()


# ---------------------------------------------------------------- picking
## Where the mouse ray hits the map. {position, normal, collider} or {}.
func _ray(screen: Vector2, skip: Node = null) -> Dictionary:
	return _ray_from(cam.project_ray_origin(screen), cam.project_ray_normal(screen), skip)


## Where a ray from `from` along `dir` first hits the map (or the ground plane).
func _ray_from(from: Vector3, dir: Vector3, skip: Node = null) -> Dictionary:
	var best := INF
	var out := {}
	for e in _pick:
		var mi: MeshInstance3D = e[0]
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		if skip and (mi == skip or skip.is_ancestor_of(mi)):
			continue
		var xf := mi.global_transform
		if (xf * mi.get_aabb()).grow(0.05).intersects_ray(from, dir) == null:
			continue
		var inv := xf.affine_inverse()
		var lf: Vector3 = inv * from
		var ld: Vector3 = (inv.basis * dir).normalized()
		var hit := _hit_local(e[1], lf, ld)
		if hit.is_empty():
			continue
		var gp: Vector3 = xf * (hit.position as Vector3)
		var d := from.distance_to(gp)
		if d < best:
			best = d
			var nrm: Vector3 = (xf.basis * (hit.normal as Vector3)).normalized()
			out = {"position": gp, "normal": nrm, "collider": mi}
	if out.is_empty() and absf(dir.y) > 0.0001:
		# nothing there: the ground plane
		var t := -from.y / dir.y
		if t > 0.0:
			out = {"position": from + dir * t, "normal": Vector3.UP, "collider": null}
	return out


func _hit_local(shape, from: Vector3, dir: Vector3) -> Dictionary:
	if shape is Object and (shape as Object).has_method("intersect_ray"):
		var r = shape.intersect_ray(from, dir)
		if r is Dictionary and not (r as Dictionary).is_empty():
			return {"position": r.get("position", Vector3.ZERO), "normal": r.get("normal", Vector3.UP)}
		return {}
	var faces: PackedVector3Array = shape
	var best := INF
	var out := {}
	for i in range(0, faces.size() - 2, 3):
		var p = Geometry3D.ray_intersects_triangle(from, dir, faces[i], faces[i + 1], faces[i + 2])
		if p != null:
			var d := from.distance_squared_to(p)
			if d < best:
				best = d
				out = {"position": p, "normal": (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).normalized()}
	return out


## Collect every visible mesh of the map (not the nav edits) for clicking on.
func _rebuild_pick() -> void:
	_pick.clear()
	if root == null:
		return
	var ne := root.get_node_or_null(NAV_EDITS)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or (ne and ne.is_ancestor_of(mi)):
			continue
		var m: Mesh = mi.mesh
		if not _tri_cache.has(m):
			var tm = m.call("generate_triangle_mesh") if m.has_method("generate_triangle_mesh") else null
			if tm is Object and (tm as Object).has_method("intersect_ray"):
				_tri_cache[m] = tm
			else:
				_tri_cache[m] = m.get_faces()
		_pick.append([mi, _tri_cache[m]])


## The editable thing a clicked mesh belongs to (a block or a prop), or null.
func _owner_of(collider) -> Node3D:
	var n: Node = collider
	while n and n != root:
		if _is_block(n) or (n.get_parent() and n.get_parent().name == "Props"):
			return n as Node3D
		n = n.get_parent()
	return null


func _pick_spot(screen: Vector2) -> Node3D:
	var best: Node3D = null
	var bd := 26.0
	for t in SPOT_TYPES:
		for m in _spots(t):
			var p: Vector3 = (m as Node3D).global_position + Vector3.UP
			if cam.is_position_behind(p):
				continue
			var d := cam.unproject_position(p).distance_to(screen)
			if d < bd:
				bd = d
				best = m
	return best


# ---------------------------------------------------------------- spots
func _spots(t: String) -> Array:
	if root == null:
		return []
	var out := []
	for n in root.find_children("*", "Marker3D", true, false):
		if n.is_in_group("spot_" + t):
			out.append(n)
	return out


func _spot_counts() -> Dictionary:
	var c := {}
	for t in SPOT_TYPES:
		c[t] = _spots(t).size()
	return c


func _is_spot(n: Node) -> bool:
	if not (n is Marker3D):
		return false
	for t in SPOT_TYPES:
		if n.is_in_group("spot_" + t):
			return true
	return false


func _spot_type(n: Node) -> String:
	for t in SPOT_TYPES:
		if n.is_in_group("spot_" + t):
			return t
	return ""


func _add_spot(t: String, p: Vector3) -> Node3D:
	var parent := root.get_node(MARKER_LAYER_NAME) as Node3D
	var m := Marker3D.new()
	m.gizmo_extents = 1.0
	m.add_to_group("spot_" + t, true)
	m.name = "%s%d" % [t.capitalize(), _spots(t).size() + 1]
	parent.add_child(m, true)
	m.owner = root
	if snap:
		p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
	var d := cam.global_position - p
	m.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), p)
	_make_spot_vis(m)
	_after_add(m)
	return m


func _set_spot_type(t, n: Node3D) -> void:
	var old := _spot_type(n)
	if old == str(t):
		return
	n.remove_from_group("spot_" + old)
	n.add_to_group("spot_" + str(t), true)
	_undo.append(func():
		if is_instance_valid(n):
			n.remove_from_group("spot_" + str(t))
			n.add_to_group("spot_" + old, true)
			_rebuild_spot_vis()
			_update_counts())
	_rebuild_spot_vis()
	_dirty = true
	_update_counts()
	_show_inspector()


func _rebuild_spot_vis() -> void:
	for v in _spot_vis.values():
		(v as Node).queue_free()
	_spot_vis.clear()
	for t in SPOT_TYPES:
		for m in _spots(t):
			_make_spot_vis(m)


func _make_spot_vis(m: Node3D) -> void:
	var t := _spot_type(m)
	var col: Color = SPOT_INFO[t][1]
	var mat := _solid(col)
	var v := Node3D.new()
	_overlay.add_child(v)
	var add_mesh := func(mesh: Mesh, pos: Vector3, rot: Vector3):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.rotation = rot
		mi.material_override = mat
		v.add_child(mi)
	match t:
		"survivor", "killer":
			var cap := CapsuleMesh.new()
			cap.radius = 0.32 if t == "survivor" else 0.42
			cap.height = 1.8 if t == "survivor" else 2.3
			add_mesh.call(cap, Vector3(0, cap.height * 0.5, 0), Vector3.ZERO)
		"generator":
			var bx := BoxMesh.new()
			bx.size = Vector3(1.3, 1.1, 0.8)
			add_mesh.call(bx, Vector3(0, 0.55, 0), Vector3.ZERO)
		"hook":
			var post := CylinderMesh.new()
			post.top_radius = 0.07
			post.bottom_radius = 0.09
			post.height = 2.6
			add_mesh.call(post, Vector3(0, 1.3, 0), Vector3.ZERO)
			var arm := BoxMesh.new()
			arm.size = Vector3(0.1, 0.1, 0.6)
			add_mesh.call(arm, Vector3(0, 2.5, -0.3), Vector3.ZERO)
		"gate":
			for x in [-2.0, 2.0]:
				var post2 := BoxMesh.new()
				post2.size = Vector3(0.4, 4.0, 0.4)
				add_mesh.call(post2, Vector3(x, 2.0, 0), Vector3.ZERO)
			var top := BoxMesh.new()
			top.size = Vector3(4.4, 0.4, 0.4)
			add_mesh.call(top, Vector3(0, 4.1, 0), Vector3.ZERO)
		"pallet":
			var board := BoxMesh.new()
			board.size = Vector3(0.12, 2.3, 1.1)
			add_mesh.call(board, Vector3(1.6, 1.25, 0), Vector3(0, 0, -0.1))
			var gap := BoxMesh.new()               # the gap it closes
			gap.size = Vector3(2.3, 0.04, 0.3)
			add_mesh.call(gap, Vector3(0, 0.02, 0), Vector3.ZERO)
		"window":
			var sill := BoxMesh.new()
			sill.size = Vector3(1.7, 0.95, 0.35)
			add_mesh.call(sill, Vector3(0, 0.475, 0), Vector3.ZERO)
			for x in [-0.95, 0.95]:
				var post3 := BoxMesh.new()
				post3.size = Vector3(0.2, 2.5, 0.38)
				add_mesh.call(post3, Vector3(x, 1.25, 0), Vector3.ZERO)
			var lintel := BoxMesh.new()
			lintel.size = Vector3(2.1, 0.25, 0.38)
			add_mesh.call(lintel, Vector3(0, 2.45, 0), Vector3.ZERO)
		"locker":
			var lk := BoxMesh.new()
			lk.size = Vector3(1.0, 2.1, 0.7)
			add_mesh.call(lk, Vector3(0, 1.05, 0), Vector3.ZERO)
		"chest":
			var ch := BoxMesh.new()
			ch.size = Vector3(1.1, 0.64, 0.65)
			add_mesh.call(ch, Vector3(0, 0.32, 0), Vector3.ZERO)
		"totem":
			var stick := CylinderMesh.new()
			stick.top_radius = 0.12
			stick.bottom_radius = 0.2
			stick.height = 0.6
			add_mesh.call(stick, Vector3(0, 0.3, 0), Vector3.ZERO)
			var skull := SphereMesh.new()
			skull.radius = 0.16
			skull.height = 0.3
			add_mesh.call(skull, Vector3(0, 0.75, 0), Vector3.ZERO)
		"hatch":
			var hb := BoxMesh.new()
			hb.size = Vector3(1.2, 0.08, 1.2)
			add_mesh.call(hb, Vector3(0, 0.04, 0), Vector3.ZERO)
	# arrow: the way it faces (-Z); a gate's arrow shows the way out (+Z);
	# pallets and windows get two: the way through
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.6
	if t == "gate":
		add_mesh.call(cone, Vector3(0, 0.3, 1.3), Vector3(PI * 0.5, 0, 0))
	elif t in ["pallet", "window"]:
		add_mesh.call(cone, Vector3(0, 0.3, 1.0), Vector3(PI * 0.5, 0, 0))
		add_mesh.call(cone, Vector3(0, 0.3, -1.0), Vector3(-PI * 0.5, 0, 0))
	else:
		add_mesh.call(cone, Vector3(0, 0.3, -0.9), Vector3(-PI * 0.5, 0, 0))
	var lbl := Label3D.new()
	lbl.text = SPOT_INFO[t][0]
	lbl.font_size = 40
	lbl.pixel_size = 0.005
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = col.lightened(0.3)
	lbl.outline_size = 8
	lbl.position.y = {"gate": 4.8, "killer": 2.9, "hook": 2.9, "window": 2.9, "locker": 2.6, "pallet": 2.8}.get(t, 2.3 if t in ["survivor", "generator"] else 1.4)
	v.add_child(lbl)
	_spot_vis[m] = v


# ---------------------------------------------------------------- blocks & props
func _is_block(n: Node) -> bool:
	return n is MeshInstance3D and n.has_meta("vb_block")


func _block_size(n: Node) -> Vector3:
	return n.get_meta("vb_size", Vector3(2, 1, 2))


func _add_block(p: Vector3) -> Node3D:
	var model := root.get_node("Model")
	var mi := MeshInstance3D.new()
	mi.name = "Block"
	mi.set_meta("vb_block", true)
	mi.set_meta("vb_shape", "box")
	mi.set_meta("vb_size", Vector3(2, 1, 2))
	model.add_child(mi, true)
	mi.owner = root
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.48, 0.45, 0.42)
	m.roughness = 0.9
	mi.material_override = m
	_shape_block(mi)
	if snap:
		p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
	mi.global_position = p + Vector3.UP * 0.5
	_nav_stale = true
	_after_add(mi)
	return mi


func _shape_block(node: Node3D) -> void:
	var mi := node as MeshInstance3D
	if mi == null:
		return
	var size := _block_size(mi)
	match str(mi.get_meta("vb_shape", "box")):
		"ramp":
			var pm := PrismMesh.new()
			pm.left_to_right = 0.0
			pm.size = size
			mi.mesh = pm
		"cylinder":
			var cm := CylinderMesh.new()
			cm.top_radius = size.x * 0.5
			cm.bottom_radius = size.x * 0.5
			cm.height = size.y
			mi.mesh = cm
		_:
			var bm := BoxMesh.new()
			bm.size = size
			mi.mesh = bm


# ---- the prop library (DECORATE mode)
func _fill_library() -> void:
	if _lib_list == null:
		return
	var keep := _picked_paths()
	var cur_cat := str(_lib_cat.get_item_metadata(_lib_cat.selected)) if _lib_cat.item_count > 0 and _lib_cat.selected >= 0 else ""
	_lib_cat.clear()
	_lib_cat.add_item("Every category")
	_lib_cat.set_item_metadata(0, "")
	for c in [PropLib.FAVORITES, PropLib.RECENT] + Array(PropLib.categories()):
		_lib_cat.add_item(c)
		_lib_cat.set_item_metadata(_lib_cat.item_count - 1, c)
		if c == cur_cat:
			_lib_cat.select(_lib_cat.item_count - 1)
	WsUI.gallery_reset(_lib_list)
	for p in PropLib.all():
		var r: PropData = p.res
		if not PropLib.in_category(r, p.path, cur_cat) or not PropLib.matches(r, _lib_search.text):
			continue
		var i := WsUI.gallery_add(_lib_list, ("★ " if r.favorite else "") + r.display_name, PropLib.picture_of(r), p.path, "%s (%s)" % [r.display_name, r.category])
		if keep.has(p.path):
			_lib_list.select(i, false)
	_on_lib_pick()


func _picked_paths() -> PackedStringArray:
	var out := PackedStringArray()
	if _lib_list:
		for i in _lib_list.get_selected_items():
			out.append(str(_lib_list.get_item_metadata(i)))
	return out


func _picked_props() -> Array:
	var out := []
	for p in _picked_paths():
		var r = load(p)
		if r is PropData and r.scene:
			out.append(r)
	return out


func _random_pick() -> PropData:
	var l := _picked_props()
	return l.pick_random() if not l.is_empty() else null


func _on_lib_pick() -> void:
	_roll_ghost()
	var l := _picked_props()
	if _prop_label:
		_prop_label.text = "Nothing picked" if l.is_empty() else (l[0].display_name if l.size() == 1 else "%d props picked (one at random each time)" % l.size())


## Pick this prop and get ready to place it (from the LIBRARY tab).
func use_prop(path: String) -> void:
	_set_mode("decorate")
	_set_tool("prop")
	_lib_search.text = ""
	_lib_cat.select(0)
	_fill_library()
	_lib_list.deselect_all()
	for i in _lib_list.item_count:
		if str(_lib_list.get_item_metadata(i)) == path:
			_lib_list.select(i, false)
			_lib_list.ensure_current_is_visible()
	_on_lib_pick()
	status("Click on the map to place it." if root else "Open a map (top left), then click on it to place the prop.")


func _lib_add_files() -> void:
	WsUI.pick_many(self, "props", _lib_import, "Add models to the library")


func _lib_import(paths: PackedStringArray) -> void:
	var last := ""
	var errors := []
	for i in paths.size():
		status("Adding %d / %d: %s…" % [i + 1, paths.size(), paths[i].get_file()])
		var r: Dictionary = await PropLib.add(paths[i], "Misc")
		if r.ok:
			last = r.path
		else:
			errors.append(r.error)
	EditorInterface.get_resource_filesystem().scan()
	if last != "":
		use_prop(last)
	if not errors.is_empty():
		status("Skipped %d: %s" % [errors.size(), errors[0]], true)


func _props_parent() -> Node3D:
	var model := root.get_node("Model")
	var props := model.get_node_or_null("Props")
	if props == null:
		props = _new_child(model, Node3D.new(), "Props")
	return props as Node3D


## A copy of `pd` standing at `p` on a floor facing `normal`. yaw / jit NAN: roll
## them (random turn / size if the prop says so). No undo step.
func _place_prop(pd: PropData, p: Vector3, normal := Vector3.UP, yaw := NAN, jit := NAN) -> Node3D:
	if is_nan(jit):
		jit = 1.0 + randf_range(-pd.scale_jitter, pd.scale_jitter)
	if is_nan(yaw):
		yaw = randf() * TAU if pd.random_yaw else 0.0
	var inst := PropLib.instance(pd, jit)
	if inst == null:
		return null
	_props_parent().add_child(inst, true)
	_set_owner_deep(inst)
	inst.owner = root
	inst.global_transform = Transform3D(_prop_basis(pd, normal, yaw, pd.scale * jit), p - Vector3.UP * pd.sink)
	PropLib.note_used(pd.resource_path)
	return inst


func _prop_basis(pd: PropData, normal: Vector3, yaw: float, sc: float) -> Basis:
	var b := Basis(Vector3.UP, yaw)
	if pd.align_to_floor and normal.y > 0.3:
		b = Basis(Quaternion(Vector3.UP, normal.normalized())) * b
	return b.scaled(Vector3.ONE * sc)


## A new see-through copy of the next prop to place.
func _roll_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	_ghost_pd = null
	if tool != "prop" or root == null:
		return
	var pd := _random_pick()
	if pd == null:
		return
	var g := PropLib.instance(pd)
	if g == null:
		return
	for gi in g.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).transparency = 0.5
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.add_child(g)
	_ghost = g
	_ghost_pd = pd
	_ghost_yaw = randf() * TAU if pd.random_yaw else 0.0
	_ghost_jit = 1.0 + randf_range(-pd.scale_jitter, pd.scale_jitter)
	_ghost.visible = _ghost_at != Vector3.INF
	_pose_ghost()


func _pose_ghost() -> void:
	if _ghost == null or _ghost_pd == null or _ghost_at == Vector3.INF:
		return
	var p := _ghost_at
	if snap:
		p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
	_ghost.global_transform = Transform3D(_prop_basis(_ghost_pd, _ghost_n, _ghost_yaw, _ghost_pd.scale * _ghost_jit), p - Vector3.UP * _ghost_pd.sink)
	_ghost.visible = true


func _add_prop(p: Vector3, pd: PropData, normal := Vector3.UP) -> Node3D:
	if snap:
		p = Vector3(snappedf(p.x, 0.5), p.y, snappedf(p.z, 0.5))
	var inst: Node3D
	if _ghost and _ghost_pd:
		inst = _place_prop(_ghost_pd, p, normal, _ghost_yaw, _ghost_jit)
		pd = _ghost_pd
	else:
		inst = _place_prop(pd, p, normal)
	if inst == null:
		status("%s couldn't be placed (its model is missing?)." % pd.display_name, true)
		return null
	_nav_stale = true
	_after_add(inst)
	_roll_ghost()
	return inst


## One dab of the scatter brush (add, or with Shift held: remove).
func _scatter(p: Vector3) -> void:
	_last_paint = p
	if _scatter_erase:
		for n in _props_parent().get_children():
			if n is Node3D and n.has_meta("vb_prop") and _hdist(n.global_position, p) <= brush:
				_scatter_nodes.append([n, n.get_parent()])
				n.get_parent().remove_child(n)
		_dirty = true
		return
	var props := _picked_props()
	if props.is_empty():
		return
	var count := clampi(int(round(brush * brush * scatter_density)), 1, 30)
	var placed: Array = []
	var gap := maxf(0.4, brush / sqrt(float(count)) * 0.6)
	for i in count * 3:
		if placed.size() >= count:
			break
		var a := randf() * TAU
		var r := brush * sqrt(randf())
		var q := p + Vector3(cos(a) * r, 0, sin(a) * r)
		var h := _ray_from(Vector3(q.x, p.y + 6.0, q.z), Vector3.DOWN)
		if h.is_empty() or (h.normal as Vector3).y < 0.6 or _is_prop_hit(h.collider):
			continue
		var at: Vector3 = h.position
		var ok := true
		for o in placed:
			if (o as Vector3).distance_to(at) < gap:
				ok = false
				break
		if not ok:
			continue
		var inst := _place_prop(props.pick_random(), at, h.normal)
		if inst:
			placed.append(at)
			_scatter_nodes.append(inst)
	_dirty = true


static func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Did the ray hit a placed prop (so we don't stack props on props)?
func _is_prop_hit(c) -> bool:
	var n: Node = c
	while n and n != root:
		if n.get_parent() and n.get_parent().name == "Props":
			return true
		n = n.get_parent()
	return false


func _end_scatter() -> void:
	var nodes := _scatter_nodes.duplicate()
	_scatter_nodes = []
	if nodes.is_empty():
		return
	if _scatter_erase:
		_undo.append(_unerase.bind(nodes))
		status("Removed %d props." % nodes.size())
	else:
		_undo.append(_unscatter.bind(nodes))
		status("Scattered %d props." % nodes.size())
	_nav_stale = true
	_rebuild_pick()
	_update_counts()


func _unscatter(nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n) and n.get_parent():
			n.get_parent().remove_child(n)
			n.queue_free()
	_rebuild_pick()


func _unerase(pairs: Array) -> void:
	for pr in pairs:
		if is_instance_valid(pr[0]) and is_instance_valid(pr[1]):
			(pr[1] as Node).add_child(pr[0])
			_set_owner_deep(pr[0])
	_rebuild_pick()


func _after_add(n: Node3D) -> void:
	_dirty = true
	_undo.append(func(): _remove(n))
	if not _is_spot(n):
		_rebuild_pick()
	_update_counts()


func _remove(n: Node) -> void:
	if not is_instance_valid(n):
		return
	if n == selected:
		_select(null)
	var parent := n.get_parent()
	if parent:
		parent.remove_child(n)
	if _spot_vis.has(n):
		(_spot_vis[n] as Node).queue_free()
		_spot_vis.erase(n)
	_dirty = true
	_rebuild_pick()
	_update_counts()


func _delete_selected() -> void:
	if selected == null:
		return
	var n := selected
	var parent := n.get_parent()
	var spot := _is_spot(n)
	_remove(n)
	if not spot:
		_nav_stale = true
	_undo.append(func():
		parent.add_child(n)
		_set_owner_deep(n)
		if spot:
			_make_spot_vis(n)
		_rebuild_pick()
		_update_counts())


func _set_owner_deep(n: Node) -> void:
	n.owner = root
	if n.scene_file_path != "":
		return
	for c in n.get_children():
		_set_owner_deep(c)


func _duplicate_selected() -> void:
	if selected == null:
		return
	var src := selected
	var copy := src.duplicate() as Node3D
	src.get_parent().add_child(copy, true)
	_set_owner_deep(copy)
	copy.global_position = src.global_position + Vector3(1.0, 0, 1.0)
	if _is_spot(copy):
		_make_spot_vis(copy)
	elif _is_block(copy):
		var cmi := copy as MeshInstance3D
		cmi.material_override = (src as MeshInstance3D).material_override.duplicate()
		_shape_block(cmi)
	_after_add(copy)
	_select(copy)


func _turn_selected(deg: float) -> void:
	if selected == null:
		return
	var n := selected
	var old := n.global_transform
	n.rotate_y(deg_to_rad(deg))
	_undo.append(_restore_xf.bind(n, old))
	_dirty = true
	if not _is_spot(n):
		_nav_stale = true
		_rebuild_pick()
	_show_inspector()


# ---------------------------------------------------------------- selection
func _select(n: Node3D) -> void:
	selected = n
	_update_sel_box()
	_show_inspector()


func _update_sel_box() -> void:
	if selected == null or not is_instance_valid(selected) or not selected.is_inside_tree():
		_sel_box.visible = false
		return
	var box := _local_box(selected)
	_sel_box.visible = true
	_sel_box.global_transform = selected.global_transform * Transform3D(Basis.from_scale(box.size * 1.04 + Vector3.ONE * 0.05), box.get_center())


## The box around a thing, in its own space (spots: the shape they stand for).
func _local_box(n: Node3D) -> AABB:
	var box := AABB(Vector3(-0.6, 0, -0.6), Vector3(1.2, 2.0, 1.2))
	if _is_spot(n):
		match _spot_type(n):
			"gate":
				box = AABB(Vector3(-2.4, 0, -0.5), Vector3(4.8, 4.5, 1.0))
			"killer":
				box = AABB(Vector3(-0.6, 0, -0.6), Vector3(1.2, 2.5, 1.2))
			"hook":
				box = AABB(Vector3(-0.4, 0, -0.8), Vector3(0.8, 2.8, 1.2))
			"pallet":
				box = AABB(Vector3(-1.25, 0, -0.6), Vector3(3.0, 2.5, 1.2))
			"window":
				box = AABB(Vector3(-1.1, 0, -0.3), Vector3(2.2, 2.6, 0.6))
			"locker":
				box = AABB(Vector3(-0.55, 0, -0.4), Vector3(1.1, 2.2, 0.8))
			"chest":
				box = AABB(Vector3(-0.6, 0, -0.4), Vector3(1.2, 0.75, 0.8))
			"totem":
				box = AABB(Vector3(-0.35, 0, -0.35), Vector3(0.7, 1.0, 0.7))
			"hatch":
				box = AABB(Vector3(-0.65, 0, -0.65), Vector3(1.3, 0.2, 1.3))
			"survivor":
				box = AABB(Vector3(-0.45, 0, -0.45), Vector3(0.9, 2.0, 0.9))
			"generator":
				box = AABB(Vector3(-0.75, 0, -0.5), Vector3(1.5, 1.3, 1.0))
	else:
		var b := Lib.measure(n, false)
		if b.size.length() > 0.01:
			box = b
	return box


## Everything under the mouse that can be selected, nearest first: [[distance, node], ...]
## Spots are hit through their whole shape (not just one point), blocks and props
## through their meshes; tiny far-away spots also count when the mouse is close on screen.
func _pick_candidates(screen: Vector2) -> Array:
	var ro := cam.project_ray_origin(screen)
	var rd := cam.project_ray_normal(screen)
	var found := {}
	# blocks and props: the meshes the ray goes through
	for e in _pick:
		var mi: MeshInstance3D = e[0]
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		var owner_n := _owner_of(mi)
		if owner_n == null:
			continue
		var xf := mi.global_transform
		if (xf * mi.get_aabb()).grow(0.05).intersects_ray(ro, rd) == null:
			continue
		var inv := xf.affine_inverse()
		var hit := _hit_local(e[1], inv * ro, (inv.basis * rd).normalized())
		if hit.is_empty():
			continue
		var d := ro.distance_to(xf * (hit.position as Vector3))
		if d < float(found.get(owner_n, INF)):
			found[owner_n] = d
	# spots: their shape's box, or near them on screen
	for t in SPOT_TYPES:
		for m in _spots(t):
			var n := m as Node3D
			var wb: AABB = n.global_transform * _local_box(n).grow(0.1)
			var hp = wb.intersects_ray(ro, rd)
			var d2 := INF
			if hp != null:
				d2 = ro.distance_to(hp)
			else:
				var top := n.global_position + Vector3.UP * minf(1.0, _local_box(n).size.y * 0.5)
				if not cam.is_position_behind(top) and cam.unproject_position(top).distance_to(screen) < 24.0:
					d2 = ro.distance_to(top) + 0.5
			if d2 < float(found.get(n, INF)):
				found[n] = d2
	var out := []
	for n in found:
		out.append([found[n], n])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## What a click picks: the nearest thing of this mode's kind; if there's none,
## the nearest of the other kind (and the editor switches mode for it). Clicking
## the same place again steps to the next thing behind.
func _pick_at(screen: Vector2, cycle := false) -> Node3D:
	var cands := _pick_candidates(screen)
	if cands.is_empty():
		return null
	var mine := cands.filter(func(c): return _selectable(c[1]))
	var list: Array = mine if not mine.is_empty() else cands
	var i := 0
	if cycle and selected:
		for k in list.size():
			if list[k][1] == selected:
				i = (k + 1) % list.size()
				break
	return list[i][1]


# ---------------------------------------------------------------- nav (a grid of walkable squares)
func _cell_key(ix: int, iz: int, y: float) -> Vector3i:
	return Vector3i(ix, iz, roundi(y))


func _chunk_of(k: Vector3i) -> Vector2i:
	return Vector2i(floori(float(k.x) / NAV_CHUNK), floori(float(k.y) / NAV_CHUNK))


func _cell_put(k: Vector3i, y: float) -> void:
	_cells[k] = y
	var c := _chunk_of(k)
	if not _chunk_cells.has(c):
		_chunk_cells[c] = {}
	(_chunk_cells[c] as Dictionary)[k] = true
	_dirty_chunks[c] = true


func _cell_drop(k: Vector3i) -> void:
	_cells.erase(k)
	var c := _chunk_of(k)
	if _chunk_cells.has(c):
		(_chunk_cells[c] as Dictionary).erase(k)
	_dirty_chunks[c] = true


func _set_cells(cells: Dictionary) -> void:
	_cells = {}
	_chunk_cells = {}
	for c in _chunk_vis:
		(_chunk_vis[c] as Node).queue_free()
	_chunk_vis = {}
	_dirty_chunks = {}
	for k in cells:
		_cell_put(k, float(cells[k]))
	_redraw_chunks()


## One dab of the pen at p.
func _paint(p: Vector3) -> void:
	_last_paint = p
	var r := brush
	var ix0 := floori((p.x - r) / NAV_CELL)
	var ix1 := floori((p.x + r) / NAV_CELL)
	var iz0 := floori((p.z - r) / NAV_CELL)
	var iz1 := floori((p.z + r) / NAV_CELL)
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var cx := (ix + 0.5) * NAV_CELL
			var cz := (iz + 0.5) * NAV_CELL
			if Vector2(cx - p.x, cz - p.z).length() > r:
				continue
			if tool == "nav_add":
				# the floor under this square
				var h := _ray_from(Vector3(cx, p.y + 1.2, cz), Vector3.DOWN)
				if h.is_empty():
					continue
				var hp: Vector3 = h.position
				if hp.y < p.y - 1.5 or (h.normal as Vector3).y < 0.55:
					continue          # a drop or a wall, not floor
				var k := _cell_key(ix, iz, hp.y)
				if _cells.has(k) and absf(float(_cells[k]) - hp.y) < 0.05:
					continue
				_stroke.append([k, _cells.get(k, null), hp.y])
				_cell_put(k, hp.y)
			else:
				for yb in range(roundi(p.y) - 2, roundi(p.y) + 3):
					var k2 := Vector3i(ix, iz, yb)
					if _cells.has(k2) and absf(float(_cells[k2]) - p.y) < 1.6:
						_stroke.append([k2, _cells[k2], null])
						_cell_drop(k2)
	if not _stroke.is_empty():
		_dirty = true
	_redraw_chunks()


func _undo_stroke(stroke: Array) -> void:
	for i in range(stroke.size() - 1, -1, -1):
		var e: Array = stroke[i]
		if e[1] == null:
			_cell_drop(e[0])
		else:
			_cell_put(e[0], float(e[1]))
	_redraw_chunks()
	_apply_cells_to_region()


## Draw the changed chunks of blue squares.
func _redraw_chunks() -> void:
	for c in _dirty_chunks:
		var mi: MeshInstance3D = _chunk_vis.get(c)
		var keys: Dictionary = _chunk_cells.get(c, {})
		if keys.is_empty():
			if mi:
				mi.queue_free()
				_chunk_vis.erase(c)
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var inset := NAV_CELL * 0.06
		for k: Vector3i in keys:
			var y := float(_cells[k]) + 0.06
			var x0 := k.x * NAV_CELL + inset
			var z0 := k.y * NAV_CELL + inset
			var x1 := (k.x + 1) * NAV_CELL - inset
			var z1 := (k.y + 1) * NAV_CELL - inset
			var a := Vector3(x0, y, z0)
			var b := Vector3(x1, y, z0)
			var cc := Vector3(x1, y, z1)
			var d := Vector3(x0, y, z1)
			for q in [a, b, cc, a, cc, d]:
				st.add_vertex(q)
		if mi == null:
			mi = MeshInstance3D.new()
			mi.material_override = _nav_mat
			_nav_vis.add_child(mi)
			_chunk_vis[c] = mi
		mi.mesh = st.commit()
	_dirty_chunks = {}
	_nav_vis.visible = _nav_shown()


## The navigation mesh the game uses, made from the squares. Squares next to each
## other share corners (when their heights are within a step), so bots can walk
## from one to the next, up stairs and ramps too.
func _mesh_from_cells() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.45
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.5
	nm.set_meta("vb_grid", NAV_CELL)
	var offs := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	# corner (grid point) -> [[y, cell key, corner slot], ...]
	var corners := {}
	for k: Vector3i in _cells:
		for slot in 4:
			var o: Vector2i = offs[slot]
			var ck := Vector2i(k.x + o.x, k.y + o.y)
			if not corners.has(ck):
				corners[ck] = []
			(corners[ck] as Array).append([float(_cells[k]), k, slot])
	var verts := PackedVector3Array()
	var idx := {}                         # [cell key, slot] -> vertex index
	for ck: Vector2i in corners:
		var list: Array = corners[ck]
		list.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		var group := []
		for i in list.size() + 1:
			var split: bool = i == list.size() or (not group.is_empty() and float(list[i][0]) - float(group[-1][0]) > 0.6)
			if split and not group.is_empty():
				var ysum := 0.0
				for g in group:
					ysum += float(g[0])
				verts.append(Vector3(ck.x * NAV_CELL, ysum / group.size(), ck.y * NAV_CELL))
				for g in group:
					idx[[g[1], g[2]]] = verts.size() - 1
				group = []
			if i < list.size():
				group.append(list[i])
	nm.vertices = verts
	for k: Vector3i in _cells:
		nm.add_polygon(PackedInt32Array([idx[[k, 0]], idx[[k, 1]], idx[[k, 2]], idx[[k, 3]]]))
	return nm


## Turn a navigation mesh (a bake, or one saved earlier) into squares.
func _cells_from_mesh(nm: NavigationMesh, xf: Transform3D) -> Dictionary:
	var out := {}
	var verts := nm.get_vertices()
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		if poly.size() < 3:
			continue
		var pts := []
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for vi in poly:
			var v: Vector3 = xf * verts[vi]
			pts.append(v)
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
		var poly2 := PackedVector2Array()
		for v: Vector3 in pts:
			poly2.append(Vector2(v.x, v.z))
		for ix in range(floori(lo.x / NAV_CELL), floori(hi.x / NAV_CELL) + 1):
			for iz in range(floori(lo.y / NAV_CELL), floori(hi.y / NAV_CELL) + 1):
				var c := Vector2((ix + 0.5) * NAV_CELL, (iz + 0.5) * NAV_CELL)
				if not Geometry2D.is_point_in_polygon(c, poly2):
					continue
				# height of the polygon at c (fan triangles)
				var y: float = (pts[0] as Vector3).y
				for j in range(1, pts.size() - 1):
					var a: Vector3 = pts[0]
					var b: Vector3 = pts[j]
					var d: Vector3 = pts[j + 1]
					if Geometry2D.point_is_inside_triangle(c, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(d.x, d.z)):
						var hit = Geometry3D.ray_intersects_triangle(Vector3(c.x, 1e5, c.y), Vector3.DOWN, a, b, d)
						if hit == null:
							hit = Geometry3D.ray_intersects_triangle(Vector3(c.x, 1e5, c.y), Vector3.DOWN, a, d, b)
						if hit != null:
							y = (hit as Vector3).y
						break
				out[_cell_key(ix, iz, y)] = y
	return out


## Open: read the region's mesh as squares.
func _cells_from_region() -> void:
	var reg := _region()
	if reg == null or reg.navigation_mesh == null:
		_set_cells({})
		return
	var nm := reg.navigation_mesh
	var cells := {}
	if nm.has_meta("vb_grid"):
		# made here: every polygon is one square
		var verts := nm.get_vertices()
		for i in nm.get_polygon_count():
			var poly := nm.get_polygon(i)
			var c := Vector3.ZERO
			for vi in poly:
				c += verts[vi]
			c /= maxf(1.0, poly.size())
			c = reg.global_transform * c
			cells[_cell_key(floori(c.x / NAV_CELL), floori(c.z / NAV_CELL), c.y)] = c.y
	else:
		cells = _cells_from_mesh(nm, reg.global_transform)
	_set_cells(cells)


## Put the squares into the region (the game reads it from there).
func _apply_cells_to_region() -> void:
	var reg := _region()
	if reg == null:
		return
	reg.global_transform = Transform3D.IDENTITY
	reg.navigation_mesh = _mesh_from_cells() if not _cells.is_empty() else null
	_dirty = true


## Write the region's mesh to <map>_nav.res (so the scene file stays small).
func _store_nav() -> void:
	var reg := _region()
	if reg == null or reg.navigation_mesh == null:
		return
	var nm := reg.navigation_mesh
	var path := _scene_path.get_basename() + "_nav.res"
	if nm.resource_path != path or _dirty:
		if ResourceSaver.save(nm, path, ResourceSaver.FLAG_COMPRESS) == OK:
			nm.take_over_path(path)
			EditorInterface.get_resource_filesystem().update_file(path)


func _ask_bake() -> void:
	if _cells.is_empty():
		bake_nav()
	else:
		WsUI.confirm(self, "Bake the walkable area again from the floors?\nIt starts over, so squares you added or erased by hand are replaced.", bake_nav)


func _ask_clear_nav() -> void:
	if not _cells.is_empty():
		WsUI.confirm(self, "Erase the whole walkable area? (Ctrl+Z brings it back.)", _clear_nav)


func _clear_nav() -> void:
	var stroke := []
	for k in _cells:
		stroke.append([k, _cells[k], null])
	for e in stroke:
		_cell_drop(e[0])
	_redraw_chunks()
	_undo.append(_undo_stroke.bind(stroke))
	_apply_cells_to_region()
	_update_counts()


func _rebuild_edit_vis() -> void:
	for v in _edit_vis.values():
		(v as Node).queue_free()
	_edit_vis.clear()
	if root == null:
		return
	var edits := root.get_node_or_null(NAV_EDITS)
	if edits == null:
		return
	var red := _flat(Color(1.0, 0.25, 0.2, 0.35))
	var green := _flat(Color(0.3, 1.0, 0.45, 0.35))
	for n in edits.get_children():
		if not (n is Node3D):
			continue
		var r := float(n.get_meta("vb_radius", 1.0))
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = 0.04
		cm.radial_segments = 20
		mi.mesh = cm
		mi.material_override = red if n is NavigationObstacle3D else green
		_overlay.add_child(mi)
		mi.global_position = (n as Node3D).global_position + Vector3.UP * (0.56 if n is NavigationObstacle3D else 0.1)
		mi.visible = _nav_shown()
		_edit_vis[n] = mi


func _update_brush_mesh() -> void:
	if _brush_vis == null:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = brush
	cm.bottom_radius = brush
	cm.height = 0.03
	cm.radial_segments = 32
	_brush_vis.mesh = cm
	var col := Color(0.3, 1, 0.45, 0.4) if tool == "nav_add" else (Color(1.0, 0.8, 0.3, 0.35) if tool == "scatter" else Color(1, 0.3, 0.25, 0.4))
	_brush_vis.material_override = _flat(col)


## Bake where bots can walk: the floors under Model, minus "can't go here"
## paint, plus "can walk here" paint. Saved next to the scene as <map>_nav.res.
func bake_nav() -> void:
	if root == null:
		return
	status("Baking the bots' walkable area… (big maps take a few seconds)")
	await get_tree().process_frame
	await get_tree().process_frame
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.45
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 46.0
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.region_min_size = 4.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_MESH_INSTANCES
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"vb_nav_source"
	var model := root.get_node("Model")
	var edits := root.get_node(NAV_EDITS)
	model.add_to_group(&"vb_nav_source")
	edits.add_to_group(&"vb_nav_source")
	var hidden := []
	for n in edits.get_children():
		if n is MeshInstance3D and not n.visible:
			n.visible = true
			hidden.append(n)
	var t0 := Time.get_ticks_msec()
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	for n in hidden:
		n.visible = false
	model.remove_from_group(&"vb_nav_source")
	edits.remove_from_group(&"vb_nav_source")
	if nm.get_polygon_count() == 0:
		status("Nothing walkable was found. Is there a floor under \"Model\"?", true)
		return
	var old := _cells.duplicate()
	_set_cells(_cells_from_mesh(nm, Transform3D.IDENTITY))
	var stroke := []
	for k in old:
		stroke.append([k, old[k], null])     # undo: these come back...
	for k in _cells:
		if not old.has(k):
			stroke.append([k, null, _cells[k]])   # ...and these go
	_undo.append(_undo_stroke.bind(stroke))
	_apply_cells_to_region()
	_nav_stale = false
	_update_counts()
	status("Baked in %.1f s: %d walkable squares. Touch up with N / E, then SAVE." % [(Time.get_ticks_msec() - t0) / 1000.0, _cells.size()])


# ---------------------------------------------------------------- undo
func undo() -> void:
	if _undo.is_empty():
		status("Nothing to undo.")
		return
	var step: Callable = _undo.pop_back()
	step.call()
	_dirty = true
	_select(null)
	_update_counts()
	status("Undone.")


# ---------------------------------------------------------------- checklist
func _update_counts() -> void:
	if _counts == null:
		return
	if root == null:
		_counts.text = "No map open."
		return
	var c := _spot_counts()
	var lines := []
	for t in ["survivor", "killer", "hook", "gate"]:
		var need: int = {"survivor": 4, "killer": 1, "hook": 4, "gate": 2}[t]
		var have: int = c[t]
		lines.append("%s %s: %d / %d" % ["✓" if have >= need else "✗", SPOT_INFO[t][0], have, need])
	match _gen_mode():
		"spots":
			lines.append("%s Generator spots: %d / 7" % ["✓" if int(c.generator) >= 7 else "✗", c.generator])
		"mixed":
			lines.append("✓ Generators: %d spots + random" % c.generator)
		_:
			lines.append("✓ Generators: random each match")
	for t in ["pallet", "window", "locker", "chest", "totem", "hatch"]:
		var want: int = {"pallet": 6, "window": 3, "locker": 3, "chest": 4, "totem": 6, "hatch": 2}[t]
		var have2: int = c[t]
		lines.append("%s %s: %d  (%d+ is good)" % ["✓" if have2 >= want else "·", SPOT_INFO[t][0] + "s", have2, want])
	var reg := _region()
	var baked := reg != null and reg.navigation_mesh != null and not _cells.is_empty()
	lines.append(("✓ Bots' area: %d squares" % _cells.size()) if baked else "✗ Bots' area not made yet (Bake)")
	if _nav_stale and baked:
		lines.append("   floors changed: touch up, or Bake again")
	lines.append("● unsaved changes" if _dirty else "  saved")
	_counts.text = "\n".join(lines)


# ---------------------------------------------------------------- inspector
func _show_inspector() -> void:
	if _insp == null:
		return
	WsUI.clear(_insp)
	if root == null:
		_insp.add_child(WsUI.header("LEVEL EDITOR"))
		_insp.add_child(WsUI.label("Pick a map at the top left, or press \"New map…\".\n\n" +
				"DECORATE (F1): block it out with blocks and props; light and sky.\n\n" +
				"GAMEPLAY (F2): survivor spawns, the killer spawn, hooks and exit gates, then pallets in gaps, windows in walls, lockers, chests, totems and hatch spots. Generators land at random each match (or at your spots, if you set that).\n\n" +
				"NAV MESH (F3): bake where the bots can walk, then paint squares on (1) or off (2).\n\n" +
				"Then SAVE and Test survivor / Test killer.", 13, WsUI.C_DIM))
		return
	if selected and is_instance_valid(selected):
		_inspect_selected()
	else:
		_inspect_map()


func _inspect_selected() -> void:
	var n := selected
	if _is_spot(n):
		var t := _spot_type(n)
		_insp.add_child(WsUI.header(SPOT_INFO[t][0].to_upper()))
		var items := []
		for k in SPOT_TYPES:
			items.append([SPOT_INFO[k][0], k])
		_insp.add_child(WsUI.row("Type", WsUI.options(items, t, _set_spot_type.bind(n)), 80))
		_insp.add_child(WsUI.label(SPOT_INFO[t][2], 12, WsUI.C_DIM))
	elif _is_block(n):
		_insp.add_child(WsUI.header("BLOCK"))
		_insp.add_child(WsUI.row("Shape", WsUI.options([["Box", "box"], ["Ramp", "ramp"], ["Pillar", "cylinder"]], n.get_meta("vb_shape", "box"), _set_block_shape.bind(n)), 80))
		var sz := _block_size(n)
		var sh := WsUI.hbox(3)
		for axis in 3:
			sh.add_child(WsUI.spin(sz[axis], 0.1, 500, 0.25, _set_block_size.bind(n, axis)))
		_insp.add_child(WsUI.row("Size (m)", sh, 80))
		var mat := (n as MeshInstance3D).material_override as StandardMaterial3D
		if mat:
			_insp.add_child(WsUI.row("Colour", WsUI.color_btn(mat.albedo_color, _setp.bind(mat, "albedo_color")), 80))
	else:
		_insp.add_child(WsUI.header("PROP"))
		_insp.add_child(WsUI.label(n.scene_file_path.get_file() if n.scene_file_path != "" else n.name, 12, WsUI.C_TEXT))
		_insp.add_child(WsUI.row("Scale", WsUI.spin(n.scale.x, 0.01, 100, 0.05, _set_prop_scale.bind(n)), 80))
	var ph := WsUI.hbox(3)
	for axis in 3:
		ph.add_child(WsUI.spin(n.global_position[axis], -100000, 100000, 0.25, _set_pos.bind(n, axis)))
	_insp.add_child(WsUI.row("Position", ph, 80))
	_insp.add_child(WsUI.row("Facing (°)", WsUI.spin(rad_to_deg(n.global_rotation.y), -360, 360, 15, _set_yaw.bind(n)), 80))
	var bh := HFlowContainer.new()
	bh.add_child(WsUI.button("Copy (Ctrl+D)", _duplicate_selected))
	bh.add_child(WsUI.button("Delete (Del)", _delete_selected))
	bh.add_child(WsUI.button("Look at it (F)", _look_at_selected))
	bh.add_child(WsUI.button("Done (Esc)", _select.bind(null)))
	_insp.add_child(bh)


func _set_pos(v: float, n: Node3D, axis: int) -> void:
	var old := n.global_transform
	var p := n.global_position
	p[axis] = v
	n.global_position = p
	_undo.append(_restore_xf.bind(n, old))
	_changed(n)


func _set_yaw(v: float, n: Node3D) -> void:
	var old := n.global_transform
	var r := n.global_rotation
	r.y = deg_to_rad(v)
	n.global_rotation = r
	_undo.append(_restore_xf.bind(n, old))
	_changed(n)


func _set_prop_scale(v: float, n: Node3D) -> void:
	var old := n.global_transform
	n.scale = Vector3.ONE * v
	_undo.append(_restore_xf.bind(n, old))
	_changed(n)


func _set_block_shape(v, n: Node3D) -> void:
	var old: String = n.get_meta("vb_shape", "box")
	n.set_meta("vb_shape", str(v))
	_shape_block(n)
	_undo.append(func():
		if is_instance_valid(n):
			n.set_meta("vb_shape", old)
			_shape_block(n))
	_changed(n)


func _set_block_size(v: float, n: Node3D, axis: int) -> void:
	var old := _block_size(n)
	var sz := old
	sz[axis] = maxf(0.05, v)
	n.set_meta("vb_size", sz)
	if axis == 1:
		n.position.y += (sz.y - old.y) * 0.5       # keep it standing on the floor
	_shape_block(n)
	_undo.append(func():
		if is_instance_valid(n):
			n.set_meta("vb_size", old)
			_shape_block(n))
	_changed(n)


func _changed(n: Node3D) -> void:
	_dirty = true
	if not _is_spot(n):
		_nav_stale = true
		_rebuild_pick()
	_update_counts()


# ---- map settings, light and sky
func _inspect_map() -> void:
	_insp.add_child(WsUI.header("MAP"))
	_insp.add_child(WsUI.label("Click something on the map to edit it.", 12, WsUI.C_DIM))
	_insp.add_child(WsUI.row("Name", WsUI.line(_md.display_name, _setp.bind(_md, "display_name")), 80))
	var desc := TextEdit.new()
	desc.text = _md.description
	desc.custom_minimum_size.y = WsUI.s(54)
	desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.text_changed.connect(func(): _setp(desc.text, _md, "description"))
	_insp.add_child(WsUI.row("Description", desc, 80))
	var pic := WsUI.hbox(4)
	var tr := TextureRect.new()
	tr.texture = _md.preview
	tr.custom_minimum_size = WsUI.v2(Vector2(120, 68))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.add_child(tr)
	pic.add_child(WsUI.button("Use this view\nas its picture", _snap_picture))
	_insp.add_child(WsUI.row("Picture", pic, 80))
	_insp.add_child(WsUI.label("LIGHT & SKY", 13, WsUI.C_GOLD))
	var sun := _sun()
	var env := _env()
	_insp.add_child(WsUI.row("Sun strength", WsUI.spin(sun.light_energy, 0, 8, 0.05, _setp.bind(sun, "light_energy")), 110))
	_insp.add_child(WsUI.row("Sun height (°)", WsUI.spin(-sun.rotation_degrees.x, 0, 90, 1, _set_sun_angle.bind(sun, 0)), 110))
	_insp.add_child(WsUI.row("Sun direction (°)", WsUI.spin(sun.rotation_degrees.y, -180, 180, 5, _set_sun_angle.bind(sun, 1)), 110))
	_insp.add_child(WsUI.row("Sun colour", WsUI.color_btn(sun.light_color, _setp.bind(sun, "light_color")), 110))
	_insp.add_child(WsUI.check("Sun shadows", sun.shadow_enabled, _setp.bind(sun, "shadow_enabled")))
	_insp.add_child(WsUI.row("Ambient light", WsUI.color_btn(env.ambient_light_color, _setp.bind(env, "ambient_light_color")), 110))
	_insp.add_child(WsUI.row("Ambient strength", WsUI.spin(env.ambient_light_energy, 0, 4, 0.05, _setp.bind(env, "ambient_light_energy")), 110))
	_insp.add_child(WsUI.check("Fog", env.fog_enabled, _setp.bind(env, "fog_enabled")))
	_insp.add_child(WsUI.row("Fog thickness", WsUI.spin(env.fog_density, 0, 0.3, 0.001, _setp.bind(env, "fog_density")), 110))
	_insp.add_child(WsUI.row("Fog colour", WsUI.color_btn(env.fog_light_color, _setp.bind(env, "fog_light_color")), 110))
	var sky_mat = env.sky.sky_material if env.sky else null
	if sky_mat is ProceduralSkyMaterial:
		var sm: ProceduralSkyMaterial = sky_mat
		_insp.add_child(WsUI.row("Sky", WsUI.color_btn(sm.sky_top_color, _setp.bind(sm, "sky_top_color")), 110))
		_insp.add_child(WsUI.row("Horizon", WsUI.color_btn(sm.sky_horizon_color, _set_horizon.bind(sm)), 110))
		_insp.add_child(WsUI.row("Ground", WsUI.color_btn(sm.ground_bottom_color, _setp.bind(sm, "ground_bottom_color")), 110))


func _restore_xf(n: Node3D, xf: Transform3D) -> void:
	if is_instance_valid(n):
		n.global_transform = xf


func _setp(v, obj: Object, prop: String) -> void:
	obj.set(prop, v)
	_dirty = true


func _set_sun_angle(v: float, sun: DirectionalLight3D, which: int) -> void:
	var r := sun.rotation_degrees
	if which == 0:
		r.x = -v
	else:
		r.y = v
	sun.rotation_degrees = r
	_dirty = true


func _set_horizon(c: Color, sm: ProceduralSkyMaterial) -> void:
	sm.sky_horizon_color = c
	sm.ground_horizon_color = c
	_dirty = true


func _sun() -> DirectionalLight3D:
	for n in root.find_children("*", "DirectionalLight3D", true, false):
		return n
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -140, 0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	_new_child(root, sun, "Sun")
	_dirty = true
	return sun


func _env() -> Environment:
	for n in root.find_children("*", "WorldEnvironment", true, false):
		var we: WorldEnvironment = n
		if we.environment == null:
			we.environment = Environment.new()
		return we.environment
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.14, 0.22)
	sky_mat.sky_horizon_color = Color(0.3, 0.3, 0.36)
	sky_mat.ground_bottom_color = Color(0.1, 0.1, 0.12)
	sky_mat.ground_horizon_color = Color(0.3, 0.3, 0.36)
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
	var we2 := WorldEnvironment.new()
	we2.environment = env
	_new_child(root, we2, "WorldEnvironment")
	_dirty = true
	return env


## Save what this view shows as the map's picture.
func _snap_picture() -> void:
	if root == null:
		return
	var was := [_overlay.visible]
	_overlay.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	_overlay.visible = was[0]
	if img == null or img.is_empty():
		return
	var w := 960
	img.resize(w, int(w * float(img.get_height()) / maxf(img.get_width(), 1.0)), Image.INTERPOLATE_LANCZOS)
	var path := _md_path.get_base_dir().path_join("%s_preview.png" % (_md.id if _md.id != "" else "map"))
	if img.save_png(ProjectSettings.globalize_path(path)) != OK:
		status("Couldn't save %s" % path, true)
		return
	var ok: bool = await Lib.wait_for_import(PackedStringArray([path]))
	if not ok:
		status("%s is still importing; try again in a moment." % path.get_file(), true)
		return
	_md.preview = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	_dirty = true
	_show_inspector()
	status("Took the map's picture. SAVE to keep it.")


# ---------------------------------------------------------------- little helpers
static func _flat(c: Color, on_top := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = on_top
	return m


static func _solid(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.5
	m.roughness = 0.6
	return m


static func _wire_box() -> ImmediateMesh:
	var m := ImmediateMesh.new()
	m.surface_begin(Mesh.PRIMITIVE_LINES)
	var c := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)]
	for e in [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		m.surface_add_vertex(c[e[0]] - Vector3(0.5, 0.5, 0.5))
		m.surface_add_vertex(c[e[1]] - Vector3(0.5, 0.5, 0.5))
	m.surface_end()
	return m


static func _grid_mesh(half: int) -> ImmediateMesh:
	var m := ImmediateMesh.new()
	m.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-half, half + 1, 2):
		m.surface_add_vertex(Vector3(i, 0.01, -half))
		m.surface_add_vertex(Vector3(i, 0.01, half))
		m.surface_add_vertex(Vector3(-half, 0.01, i))
		m.surface_add_vertex(Vector3(half, 0.01, i))
	m.surface_end()
	return m

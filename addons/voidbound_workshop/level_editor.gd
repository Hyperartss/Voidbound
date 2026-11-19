@tool
extends HSplitContainer
## Workshop LEVEL EDITOR: build a map without leaving the Workshop. Four modes:
##   DECORATE  block out with boxes, ramps and pillars (visible or invisible), drop in
##             prop models, light and sky
##   GAMEPLAY  spawns, hooks, exit gates, pallets, windows, lockers, chests, totems,
##             hatch spots, and how the generators are placed (at random by default)
##   NAV MESH  bake the bots' walkable area and add / erase squares of it with a pen
##   MAP MODEL the map's own model (no Blender needed): pick its parts, remove, move,
##             turn, resize, copy, break a merged mesh up (loose pieces, materials,
##             squares of the map), cut faces out of it (a wall, a floor, a box of
##             them) or delete them (holes), join parts, re-colour and re-texture
##             them, and choose how each is bumped into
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
	["model", "MAP MODEL", "The map's own model: remove, move, copy, break up, cut out faces, re-colour and re-texture its parts"],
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
	"model": [
		["select", "Pick parts", "V", "Click a part of the map's model to pick it; Ctrl / Shift-click picks more. W move, E turn, R resize (all picked parts together). Del removes, Ctrl+D copies. The panel on the right has split, look and bump-into."],
		["paint", "Paint a look", "1", "Click parts (or blocks) to give them the look you copied (pick a part, \"Copy look\" in the right panel)."],
		["cut", "Cut out faces", "2", "For a map that's all one mesh: click a wall, a floor or a piece to pick its triangles (orange), or drag a box. Shift adds, Ctrl takes away, G grows. Then cut them out as a part of their own, or delete them (a hole)."],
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
# MAP MODEL
var _parts_sel: Array = []      # picked parts of the map's model (selected = the last one)
var _sel_boxes: Array = []      # wire boxes around the other picked parts
var show_removed := false
var _ghosts := {}               # overlay copy -> removed part (shown red, clickable)
var _ghost_mat: StandardMaterial3D
var _look_clip: Material = null # "Copy look"
var _look_label: Label
var _parts_list: ItemList
var _parts_search: LineEdit
var _gz_others: Array = []      # [[node, transform at start]] moved along by the gizmo
var _mesh_files := {}           # Mesh -> res path it was saved to (copies / pieces)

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
	# MAP MODEL
	var mdl := WsUI.vbox(4)
	_sections["model"] = mdl
	lv.add_child(mdl)
	mdl.add_child(WsUI.check("Show removed parts (red)", show_removed, func(on):
		show_removed = on
		_refresh_ghosts()))
	mdl.add_child(WsUI.label("FIND A PART", 12, WsUI.C_GOLD))
	_parts_search = LineEdit.new()
	_parts_search.placeholder_text = "Part name…"
	_parts_search.clear_button_enabled = true
	_parts_search.text_changed.connect(func(_t): _fill_parts_list())
	mdl.add_child(_parts_search)
	_parts_list = ItemList.new()
	_parts_list.select_mode = ItemList.SELECT_MULTI
	_parts_list.custom_minimum_size.y = WsUI.s(200)
	_parts_list.multi_selected.connect(func(_i, _on): _on_parts_list())
	_parts_list.item_selected.connect(func(_i): _on_parts_list())
	mdl.add_child(_parts_list)
	mdl.add_child(WsUI.label("PAINT", 12, WsUI.C_GOLD))
	_look_label = WsUI.label("No look copied yet: pick a part or block, then \"Copy look\" on the right.", 11, WsUI.C_DIM)
	mdl.add_child(_look_label)
	mdl.add_child(WsUI.label("Holes, new walls, floors and ramps: use blocks (DECORATE, 1). Tick \"Invisible\" on a block for an invisible wall, or lay an invisible ramp over stairs so they walk smoothly.", 11, WsUI.C_DIM))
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
	# the box dragged out by Cut out faces
	_box_rect = Panel.new()
	var bst := StyleBoxFlat.new()
	bst.bg_color = Color(1.0, 0.6, 0.2, 0.12)
	bst.border_color = Color(1.0, 0.6, 0.2, 0.9)
	bst.set_border_width_all(1)
	_box_rect.add_theme_stylebox_override("panel", bst)
	_box_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box_rect.visible = false
	holder.add_child(_box_rect)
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
	_refresh_ghosts()
	_fill_parts_list()


## Can the select tool pick `n` in this mode?
func _selectable(n: Node) -> bool:
	match mode:
		"decorate":
			return not _is_spot(n)
		"gameplay":
			return _is_spot(n)
		"model":
			return _is_part(n)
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
	if t != "cut" and not _cut.is_empty():
		_cut_clear(false)
	_box_from = Vector2.INF
	if _box_rect:
		_box_rect.visible = false
	if mode == "model":
		_show_inspector()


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
	_clean_parts_dir()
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
	_cut_clear(false)
	_info_cache.clear()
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
	if tool == "cut":
		if _box_from != Vector2.INF and mm.position.distance_to(_box_from) >= DRAG_START_PX:
			var br := Rect2(_box_from, Vector2.ZERO).expand(mm.position)
			_box_rect.position = br.position
			_box_rect.size = br.size
			_box_rect.visible = true
		return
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
			if mode == "model" and (hit_node == null or _is_part(hit_node)):
				_pick_part(hit_node, Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_SHIFT))
				_show_hover(null)
				return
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
		"cut":
			_box_from = pos
			_box_rect.visible = false
		"paint":
			var pn := _pick_at(pos)
			if pn and (_is_part(pn) or _is_block(pn)):
				_paste_look([pn])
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
	if tool == "cut" and _box_from != Vector2.INF:
		var op := -1 if Input.is_key_pressed(KEY_CTRL) else (1 if Input.is_key_pressed(KEY_SHIFT) else 0)
		if _box_rect.visible:
			_box_rect.visible = false
			_cut_box(Rect2(_box_rect.position, _box_rect.size), op)
		else:
			_cut_click(_box_from, op)
		_box_from = Vector2.INF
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
		KEY_F1, KEY_F2, KEY_F3, KEY_F4:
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
			elif tool == "cut":
				_cut_grow()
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
			if tool == "cut":
				_cut_clear()
			else:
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
	_gz_others = []
	if mode == "model":
		for p in _parts_sel:
			if p != selected and is_instance_valid(p):
				_gz_others.append([p, (p as Node3D).global_transform])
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
	if not _gz_others.is_empty():
		var delta := n.global_transform * _gz_xf0.affine_inverse()
		for oth in _gz_others:
			(oth[0] as Node3D).global_transform = delta * (oth[1] as Transform3D)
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
		if _gz_others.is_empty():
			_undo.append(_restore_xf.bind(n, xf0))
		else:
			_undo.append(_restore_many.bind([[n, xf0]] + _gz_others))
	if _is_part(n):
		_make_editable(n)
		for oth in _gz_others:
			_make_editable(oth[0])
	_gz_others = []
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
	if tool == "cut":
		if not _cut.is_empty():
			_cut_out(true)
		return
	if mode == "model" and not _parts_sel.is_empty():
		_remove_parts()
		return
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
	if mode == "model" and not _parts_sel.is_empty():
		_copy_parts()
		return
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
	_parts_sel = [n] if (n and _is_part(n)) else []
	_update_sel_box()
	_show_inspector()
	_sync_parts_list()


func _update_sel_box() -> void:
	# the other picked parts get boxes of their own
	var k := 0
	for p in _parts_sel:
		if p == selected or not is_instance_valid(p) or not (p as Node3D).is_inside_tree():
			continue
		if k >= _sel_boxes.size():
			var b := MeshInstance3D.new()
			b.mesh = _wire_box()
			b.material_override = _flat(WsUI.C_GOLD.darkened(0.2), true)
			_overlay.add_child(b)
			_sel_boxes.append(b)
		var bx := _local_box(p)
		(_sel_boxes[k] as MeshInstance3D).global_transform = (p as Node3D).global_transform * Transform3D(Basis.from_scale(bx.size * 1.04 + Vector3.ONE * 0.05), bx.get_center())
		(_sel_boxes[k] as MeshInstance3D).visible = true
		k += 1
	for i in range(k, _sel_boxes.size()):
		(_sel_boxes[i] as MeshInstance3D).visible = false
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
		var owner_n: Node3D = mi if (mode == "model" and _is_part(mi)) else _owner_of(mi)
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
	# removed parts, through their red copies
	for g in _ghosts:
		var gm := g as MeshInstance3D
		var part = _ghosts[g]
		if not is_instance_valid(gm) or not is_instance_valid(part) or not _tri_cache.has(gm.mesh):
			continue
		var gx := gm.global_transform
		if (gx * gm.get_aabb()).grow(0.05).intersects_ray(ro, rd) == null:
			continue
		var ginv := gx.affine_inverse()
		var gh := _hit_local(_tri_cache[gm.mesh], ginv * ro, (ginv.basis * rd).normalized())
		if not gh.is_empty():
			var gd := ro.distance_to(gx * (gh.position as Vector3))
			if gd < float(found.get(part, INF)):
				found[part] = gd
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
	# From the same collision the game builds (removed parts, parts set to "walk
	# through", invisible walls and ramps, props' boxes all count as in the game),
	# on the finer grid that keeps doorways open, plus the NavEdits meshes.
	var nm := MapTools.new_navmesh()
	nm.agent_radius = nm.cell_size * 2.0       # the 0.5 m squares need the doorway's middle to stay walkable
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_BOTH
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"vb_nav_source"
	var model := root.get_node("Model") as Node3D
	var edits := root.get_node(NAV_EDITS)
	var col := MapTools.add_collision(model, false)
	col.add_to_group(&"vb_nav_source")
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
	col.get_parent().remove_child(col)
	col.free()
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
	if not _cut.is_empty():
		_cut_clear(false)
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
				"MAP MODEL (F4): change the map's own model: remove, move, copy, break up, cut out faces (holes too), join, re-colour or re-texture its parts.\n\n" +
				"GAMEPLAY (F2): survivor spawns, the killer spawn, hooks and exit gates, then pallets in gaps, windows in walls, lockers, chests, totems and hatch spots. Generators land at random each match (or at your spots, if you set that).\n\n" +
				"NAV MESH (F3): bake where the bots can walk, then paint squares on (1) or off (2).\n\n" +
				"Then SAVE and Test survivor / Test killer.", 13, WsUI.C_DIM))
		return
	if mode == "model" and tool == "cut":
		_inspect_cut()
		return
	if selected and is_instance_valid(selected):
		_inspect_selected()
	else:
		_inspect_map()


func _inspect_selected() -> void:
	var n := selected
	if _is_part(n):
		_inspect_parts()
		return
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
		_insp.add_child(WsUI.check("Invisible (an invisible wall, or a ramp over stairs)", n.has_meta("vb_invisible"), _set_block_invisible.bind(n)))
		_look_rows([n])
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


# ---------------------------------------------------------------- MAP MODEL
## A part of the map's own model (under "Model"; not a block, not a prop).
func _is_part(n: Node) -> bool:
	if not (n is MeshInstance3D) or root == null or _is_block(n) or n.has_meta("vb_prop"):
		return false
	var model := root.get_node_or_null("Model")
	if model == null or not model.is_ancestor_of(n):
		return false
	var q := n.get_parent()
	while q and q != model:
		if q.name == "Props" or q.has_meta("vb_prop"):
			return false
		q = q.get_parent()
	return true


## Every part of the map's model.
func _all_parts() -> Array:
	var model := root.get_node_or_null("Model") if root else null
	if model == null:
		return []
	return model.find_children("*", "MeshInstance3D", true, false).filter(func(n): return _is_part(n))


## Changes to the parts of an imported model are only saved when its children
## are editable (Godot's "Editable Children").
func _make_editable(n: Node) -> void:
	var q := n.get_parent()
	while q and q != root:
		if q.scene_file_path != "":
			root.set_editable_instance(q, true)
		q = q.get_parent()


func _pick_part(n: Node3D, add: bool) -> void:
	if not add:
		_parts_sel = []
	if n:
		if add and _parts_sel.has(n):
			_parts_sel.erase(n)
		elif not _parts_sel.has(n):
			_parts_sel.append(n)
	selected = _parts_sel.back() if not _parts_sel.is_empty() else null
	_update_sel_box()
	_show_inspector()
	_sync_parts_list()


func _part_changed() -> void:
	_dirty = true
	_nav_stale = true
	_rebuild_pick()
	_refresh_ghosts()
	_update_counts()
	_show_inspector()
	_fill_parts_list()


func _restore_many(list: Array) -> void:
	for e in list:
		_restore_xf(e[0], e[1])


# ---- the parts list (find a part by name)
func _fill_parts_list() -> void:
	if _parts_list == null:
		return
	_parts_list.clear()
	if root == null or mode != "model":
		return
	var q := _parts_search.text.strip_edges().to_lower() if _parts_search else ""
	var n_shown := 0
	for p in _all_parts():
		var nm := String(p.name)
		if q != "" and not nm.to_lower().contains(q):
			continue
		if n_shown >= 600:
			_parts_list.add_item("… more: type part of a name")
			_parts_list.set_item_disabled(_parts_list.item_count - 1, true)
			break
		var removed := (p as Node).has_meta("vb_removed")
		_parts_list.add_item(("✕ " if removed else "") + nm)
		_parts_list.set_item_metadata(_parts_list.item_count - 1, root.get_path_to(p))
		if removed:
			_parts_list.set_item_custom_fg_color(_parts_list.item_count - 1, WsUI.C_RED)
		n_shown += 1
	_sync_parts_list()


func _sync_parts_list() -> void:
	if _parts_list == null or root == null:
		return
	_parts_list.deselect_all()
	for i in _parts_list.item_count:
		var md = _parts_list.get_item_metadata(i)
		if md != null and _parts_sel.has(root.get_node_or_null(md)):
			_parts_list.select(i, false)


func _on_parts_list() -> void:
	_parts_sel = []
	for i in _parts_list.get_selected_items():
		var md = _parts_list.get_item_metadata(i)
		var n := root.get_node_or_null(md) if md != null else null
		if n:
			_parts_sel.append(n)
	selected = _parts_sel.back() if not _parts_sel.is_empty() else null
	_update_sel_box()
	_show_inspector()
	if _parts_sel.size() == 1:
		_look_at_part(selected)


func _look_at_part(n: Node3D) -> void:
	if n == null:
		return
	var box: AABB = n.global_transform * _local_box(n)
	var d := clampf(box.size.length() * 1.2, 3.0, 300.0)
	_apply_cam(box.get_center() + cam.global_basis.z * d)


# ---- removed parts, shown red
func _refresh_ghosts() -> void:
	for g in _ghosts:
		if is_instance_valid(g):
			(g as Node).queue_free()
	_ghosts.clear()
	if root == null or mode != "model" or not show_removed:
		return
	if _ghost_mat == null:
		_ghost_mat = _flat(Color(1.0, 0.25, 0.2, 0.35))
	for p in _all_parts():
		if not (p as Node).has_meta("vb_removed"):
			continue
		var g := MeshInstance3D.new()
		g.mesh = (p as MeshInstance3D).mesh
		g.material_override = _ghost_mat
		_overlay.add_child(g)
		g.global_transform = (p as Node3D).global_transform
		_ghosts[g] = p


# ---- the inspector for picked parts
func _inspect_parts() -> void:
	var list := _parts_sel.filter(func(p): return is_instance_valid(p))
	if list.is_empty():
		_inspect_map()
		return
	var tris := 0
	var removed := 0
	for p in list:
		tris += (p as MeshInstance3D).mesh.get_faces().size() / 3 if (p as MeshInstance3D).mesh else 0
		if (p as Node).has_meta("vb_removed"):
			removed += 1
	_insp.add_child(WsUI.header("MAP PART" if list.size() == 1 else "%d MAP PARTS" % list.size()))
	var names := PackedStringArray()
	for p in list.slice(0, 4):
		names.append(String(p.name))
	_insp.add_child(WsUI.label(", ".join(names) + ("…" if list.size() > 4 else "") + "\n%d triangles" % tris, 12, WsUI.C_TEXT))
	var bh := HFlowContainer.new()
	if removed > 0:
		bh.add_child(WsUI.button("Bring back", _bring_back, 0, "Put removed parts back"))
	if removed < list.size():
		bh.add_child(WsUI.button("Remove (Del)", _remove_parts, 0, "Take the part out of the map (it's hidden: no picture, no collision)"))
	bh.add_child(WsUI.button("Copy (Ctrl+D)", _copy_parts))
	bh.add_child(WsUI.button("Look at it", func(): _look_at_part(selected)))
	bh.add_child(WsUI.button("Done (Esc)", _select.bind(null)))
	_insp.add_child(bh)
	_insp.add_child(WsUI.label("W move · E turn · R resize: the gizmo moves every picked part together.", 11, WsUI.C_DIM))
	_insp.add_child(WsUI.label("BREAK IT UP", 13, WsUI.C_GOLD))
	_insp.add_child(WsUI.options([["Into its loose pieces", "pieces"], ["One part per material", "material"], ["Into squares of the map (a grid)", "area"]], break_how, func(v):
		break_how = str(v)
		_show_inspector()))
	if break_how == "area":
		_insp.add_child(WsUI.row("Square size (m)", WsUI.spin(break_grid, 2, 500, 1, func(v): break_grid = v), 120))
	var kb := HFlowContainer.new()
	kb.add_child(WsUI.button("Break it up", func(): _break_parts(break_how)))
	kb.add_child(WsUI.button("Cut out faces (2)", _set_tool.bind("cut"), 0, "Pick triangles by hand: a wall, a floor, a box of them"))
	if list.size() > 1:
		kb.add_child(WsUI.button("Join into one part", _join_parts, 0, "Merge the picked parts into one (fewer parts draw faster)"))
	_insp.add_child(kb)
	_insp.add_child(WsUI.label({"pieces": "Bits that don't touch become parts of their own (a door not welded to its wall, each fence, each lamp). Lots of tiny bits are grouped by where they are.",
			"material": "Every material becomes a part: all the glass, all the brick… Good for maps made of many materials.",
			"area": "Cuts it into squares of the map so you can hide or change one area. Each triangle goes to the square its middle is in (nothing gets sliced)."}.get(break_how, "") +
			"  All welded together (walls into floors)? Use Cut out faces.", 11, WsUI.C_DIM))
	if list.size() == 1:
		var n: Node3D = list[0]
		var ph := WsUI.hbox(3)
		for axis in 3:
			ph.add_child(WsUI.spin(n.global_position[axis], -100000, 100000, 0.05, _set_part_pos.bind(n, axis)))
		_insp.add_child(WsUI.row("Position", ph, 80))
	_insp.add_child(WsUI.label("BUMP INTO", 13, WsUI.C_GOLD))
	var cur := str((list[0] as Node).get_meta("vb_collision", ""))
	_insp.add_child(WsUI.options([["Its shape (default)", ""], ["A wrapped hull (fast, fills gaps)", "hull"], ["A box around it", "box"], ["Nothing: walk through it", "none"]], cur, _set_parts_collision))
	_insp.add_child(WsUI.label("\"Walk through\" for doors, curtains, leaves. Bake the bots' area again after (NAV MESH).", 11, WsUI.C_DIM))
	_look_rows(list)


func _set_part_pos(v: float, n: Node3D, axis: int) -> void:
	var old := n.global_transform
	var p := n.global_position
	p[axis] = v
	n.global_position = p
	_make_editable(n)
	_undo.append(_restore_xf.bind(n, old))
	_part_changed()


func _set_parts_collision(v) -> void:
	var ops := []
	for p in _parts_sel:
		if not is_instance_valid(p):
			continue
		ops.append([p, (p as Node).get_meta("vb_collision", "")])
		if str(v) == "":
			(p as Node).remove_meta("vb_collision")
		else:
			(p as Node).set_meta("vb_collision", str(v))
		_make_editable(p)
	_undo.append(func():
		for o in ops:
			if not is_instance_valid(o[0]):
				continue
			if str(o[1]) == "":
				(o[0] as Node).remove_meta("vb_collision")
			else:
				(o[0] as Node).set_meta("vb_collision", o[1]))
	_dirty = true
	_nav_stale = true
	_update_counts()
	status("Bump into: %s." % ({"": "its shape", "hull": "a wrapped hull", "box": "a box", "none": "nothing (walk through)"}.get(str(v), str(v))))


# ---- remove / bring back / copy
func _remove_parts() -> void:
	var ops := []
	for p in _parts_sel:
		if not is_instance_valid(p):
			continue
		var n := p as MeshInstance3D
		if n.has_meta("vb_added"):
			# made here (a copy or a piece): really delete it
			var parent := n.get_parent()
			ops.append(["readd", n, parent, n.get_index()])
			parent.remove_child(n)
		elif not n.has_meta("vb_removed"):
			ops.append(["unhide", n, n.visible])
			n.visible = false
			n.set_meta("vb_removed", true)
			_make_editable(n)
	if ops.is_empty():
		return
	_undo.append(_undo_remove.bind(ops))
	_parts_sel = []
	selected = null
	_part_changed()
	status("Removed %d part%s (Ctrl+Z puts them back; \"Show removed parts\" lets you click them again)." % [ops.size(), "" if ops.size() == 1 else "s"])


func _undo_remove(ops: Array) -> void:
	for o in ops:
		var n: MeshInstance3D = o[1]
		if not is_instance_valid(n):
			continue
		if o[0] == "readd":
			(o[2] as Node).add_child(n)
			(o[2] as Node).move_child(n, o[3])
			n.owner = root
		else:
			n.visible = o[2]
			n.remove_meta("vb_removed")
	_part_changed()


func _bring_back() -> void:
	var back := []
	for p in _parts_sel:
		if is_instance_valid(p) and (p as Node).has_meta("vb_removed"):
			(p as Node3D).visible = true
			(p as Node).remove_meta("vb_removed")
			back.append(p)
	if back.is_empty():
		return
	_undo.append(func():
		for p in back:
			if is_instance_valid(p):
				(p as Node3D).visible = false
				(p as Node).set_meta("vb_removed", true)
		_part_changed())
	_part_changed()
	status("Brought back %d part%s." % [back.size(), "" if back.size() == 1 else "s"])


func _copy_parts() -> void:
	var copies := []
	for p in _parts_sel:
		if not is_instance_valid(p):
			continue
		var src := p as MeshInstance3D
		var c := MeshInstance3D.new()
		c.name = String(src.name) + "_copy"
		c.mesh = _own_mesh(src.mesh, String(src.name))
		c.material_override = src.material_override
		for i in src.get_surface_override_material_count():
			c.set_surface_override_material(i, src.get_surface_override_material(i))
		c.set_meta("vb_added", true)
		if src.has_meta("vb_collision"):
			c.set_meta("vb_collision", src.get_meta("vb_collision"))
		if src.has_meta("vb_look"):
			c.set_meta("vb_look", true)
		src.get_parent().add_child(c, true)
		c.owner = root
		c.global_transform = src.global_transform.translated(Vector3(1.0, 0.0, 1.0))
		_make_editable(c)
		copies.append(c)
	if copies.is_empty():
		return
	_undo.append(func():
		for c in copies:
			_remove(c)
		_part_changed())
	_parts_sel = copies
	selected = copies.back()
	_part_changed()
	_update_sel_box()
	status("Copied %d part%s (placed 1 m along: move with the gizmo)." % [copies.size(), "" if copies.size() == 1 else "s"])


## A mesh saved as its own file next to the map (<map>_parts/), so copies and
## pieces don't put whole meshes inside the map file.
func _own_mesh(m: Mesh, base: String) -> Mesh:
	if m == null:
		return null
	if m.resource_path != "" and not m.resource_path.contains("::"):
		return m
	if _mesh_files.has(m):
		return load(_mesh_files[m])
	var dir := _scene_path.get_basename() + "_parts"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var stem := base.validate_filename().replace(" ", "_").to_lower()
	if stem == "":
		stem = "part"
	var path := dir.path_join(stem + ".res")
	var k := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s_%d.res" % [stem, k])
		k += 1
	var copy := m.duplicate()
	if ResourceSaver.save(copy, path, ResourceSaver.FLAG_COMPRESS) != OK:
		return m
	copy.take_over_path(path)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(path)
	_mesh_files[m] = path
	return copy


# ---- break a part up: loose pieces / one part per material / squares of the map
var break_how := "pieces"
var break_grid := 10.0
var _info_cache := {}           # Mesh -> mesh_info()


func _split_parts() -> void:
	await _break_parts("pieces")


func _break_parts(how: String) -> void:
	var made := []          # new parts
	var ops := []           # what happened to the old ones (for Ctrl+Z)
	var one := PackedStringArray()
	for p in _parts_sel.duplicate():
		if not is_instance_valid(p) or (p as MeshInstance3D).mesh == null:
			continue
		var src := p as MeshInstance3D
		status("Breaking up %s…" % src.name)
		await get_tree().process_frame
		var info := _info(src.mesh)
		var groups := break_groups(info, how, src.global_transform, break_grid)
		if groups.size() > 800:
			status("%s would make %d parts: too many. Use bigger squares, or cut out just what you need (Cut out faces, 2)." % [src.name, groups.size()], true)
			continue
		if groups.size() < 2:
			one.append(String(src.name))
			continue
		var surfs := _surfs_for(src, info)
		var parent := src.get_parent()
		var xf := src.transform
		ops.append(_retire(src))
		for g in groups:
			made.append(_new_part_like(src, parent, xf, "%s_%s" % [_base_name(src), g.name], info, surfs, g.tris, true))
	if made.is_empty():
		if not one.is_empty():
			status("%s: %s." % [", ".join(one), {"pieces": "all one welded piece (use Cut out faces, 2)", "material": "only one material", "area": "all in one square (use smaller squares)"}.get(how, "nothing to do")], true)
		return
	_undo.append(func():
		for c in made:
			_remove(c)
		_undo_remove(ops))
	_parts_sel = []
	selected = null
	_part_changed()
	status("Broke it up into %d parts: click the one you want to change.%s" % [made.size(), ("  (%s: nothing to break up.)" % ", ".join(one)) if not one.is_empty() else ""])


## How to break a mesh up: [{name, tris: PackedInt32Array}, ...]
##   pieces    triangles that touch stay together; lots of tiny bits are
##             grouped by where they are (8 m squares) instead of one part each
##   material  one group per surface (material)
##   area      squares of the map `grid` metres big (by each triangle's middle)
static func break_groups(info: Dictionary, how: String, xf: Transform3D, grid: float) -> Array:
	var n: int = info.count
	var buckets := {}
	var names := {}
	var cen: PackedVector3Array = info.center
	match how:
		"material":
			var ts: PackedInt32Array = info.tri_surf
			for t in n:
				_bucket(buckets, ts[t], t)
			for s in buckets:
				var e = info.surfs[s]
				var mat: Material = e[2] if e != null else null
				var mname := mat.resource_name.validate_filename().replace(" ", "_") if mat and mat.resource_name != "" else ""
				names[s] = mname if mname != "" else "mat%d" % s
		"area":
			var g := maxf(grid, 0.5)
			for t in n:
				var k := Vector3i(((xf * cen[t]) / g).floor())
				_bucket(buckets, k, t)
			for k in buckets:
				names[k] = "area_%d_%d_%d" % [k.x, k.y, k.z]
		_:
			var comp := pieces_of(info)
			var by := {}
			for t in n:
				_bucket(by, comp[t], t)
			var groups: Array = by.values()
			groups.sort_custom(func(a, b): return a.size() > b.size())
			var bits := {}
			for i in groups.size():
				var tris: PackedInt32Array = groups[i]
				if i < 400 and (tris.size() >= 24 or i < 8):
					buckets[i] = tris
					names[i] = "piece%d" % (i + 1)
				else:
					var k := Vector3i(((xf * cen[tris[0]]) / 8.0).floor())
					if not bits.has(k):
						bits[k] = PackedInt32Array()
					bits[k] = (bits[k] as PackedInt32Array) + tris
			var bi := 0
			for k in bits:
				bi += 1
				buckets["bits%d" % bi] = bits[k]
				names["bits%d" % bi] = "bits%d" % bi
	var out := []
	for k in buckets:
		out.append({"name": str(names[k]), "tris": buckets[k]})
	return out


static func _bucket(d: Dictionary, k, t: int) -> void:
	if not d.has(k):
		d[k] = PackedInt32Array()
	var a: PackedInt32Array = d[k]
	a.append(t)
	d[k] = a


## A part's name without the _rest / _cut / _pieceN endings cutting gave it.
func _base_name(n: Node) -> String:
	var re := RegEx.create_from_string("_(rest|cut|piece|bits|area|joined)[_0-9-]*$")
	var s := String(n.name)
	for i in 4:
		var t := re.sub(s, "")
		if t == s or t == "":
			break
		s = t
	return s


## Take a part out because new parts replace it: one made here leaves the scene,
## one of the imported model's own is hidden. Returns how to undo it (_undo_remove).
func _retire(n: MeshInstance3D) -> Array:
	if n == selected:
		selected = null
	_parts_sel.erase(n)
	if n.has_meta("vb_added"):
		var parent := n.get_parent()
		var op := ["readd", n, parent, n.get_index()]
		parent.remove_child(n)
		return op
	var op2 := ["unhide", n, n.visible]
	n.visible = false
	n.set_meta("vb_removed", true)
	_make_editable(n)
	return op2


## A new part made from some of `src`'s triangles, in the same place, with the
## same look and bump-into. `recenter` puts its origin in its middle (so the
## gizmo sits on it).
func _new_part_like(src: MeshInstance3D, parent: Node, xf: Transform3D, n_name: String, info: Dictionary, surfs: Array, tris: PackedInt32Array, recenter: bool) -> MeshInstance3D:
	var mid := Vector3.ZERO
	var m := piece_mesh(info, surfs, tris, recenter)
	if recenter:
		mid = m.get_meta("vb_mid", Vector3.ZERO)
		m.remove_meta("vb_mid")
	var c := MeshInstance3D.new()
	c.name = n_name.validate_node_name()
	c.mesh = _own_mesh(m, n_name)
	c.material_override = src.material_override
	c.cast_shadow = src.cast_shadow
	c.set_meta("vb_added", true)
	for k in ["vb_collision", "vb_look"]:
		if src.has_meta(k):
			c.set_meta(k, src.get_meta(k))
	parent.add_child(c, true)
	c.owner = root
	c.transform = xf * Transform3D(Basis.IDENTITY, mid)
	_make_editable(c)
	return c


## The mesh's surfaces with the materials the part really shows (its surface
## overrides included).
func _surfs_for(src: MeshInstance3D, info: Dictionary) -> Array:
	var out := []
	for s in (info.surfs as Array).size():
		var e = info.surfs[s]
		if e == null:
			out.append(null)
			continue
		var mat: Material = src.get_surface_override_material(s) if s < src.get_surface_override_material_count() else null
		out.append([e[0], e[1], mat if mat else e[2]])
	return out


func _info(m: Mesh) -> Dictionary:
	if not _info_cache.has(m):
		_info_cache[m] = mesh_info(m)
	return _info_cache[m]


## A mesh's triangles, numbered the way Mesh.get_faces() and TriangleMesh's
## face_index number them (surface by surface). Corners at the same spot get
## one id ("welded"), for finding what touches what.
static func mesh_info(m: Mesh) -> Dictionary:
	var surfs := []
	var tri_surf := PackedInt32Array()
	var tri_first := PackedInt32Array()
	var corner := PackedInt32Array()     # welded id of each corner, 3 per triangle
	var pos := PackedVector3Array()      # corner positions, 3 per triangle
	var center := PackedVector3Array()
	var normal := PackedVector3Array()
	var weld := {}
	# corners closer than this (relative to the mesh's size) are the same corner
	var q := 1.0 / maxf(m.get_aabb().size.length() * 0.00001, 0.000001)
	for s in m.get_surface_count():
		if m.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			surfs.append(null)
			continue
		var arr := m.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			idx = arr[Mesh.ARRAY_INDEX]
		else:
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var ids := PackedInt32Array()
		ids.resize(verts.size())
		for i in verts.size():
			var key := Vector3i((verts[i] * q).round())
			var w: int = weld.get(key, -1)
			if w < 0:
				w = weld.size()
				weld[key] = w
			ids[i] = w
		surfs.append([arr, idx, m.surface_get_material(s)])
		var nt := idx.size() / 3
		var base := tri_surf.size()
		tri_surf.resize(base + nt)
		tri_first.resize(base + nt)
		corner.resize((base + nt) * 3)
		pos.resize((base + nt) * 3)
		center.resize(base + nt)
		normal.resize(base + nt)
		for t in nt:
			var g := base + t
			var a := idx[t * 3]
			var b := idx[t * 3 + 1]
			var c := idx[t * 3 + 2]
			tri_surf[g] = s
			tri_first[g] = t * 3
			corner[g * 3] = ids[a]
			corner[g * 3 + 1] = ids[b]
			corner[g * 3 + 2] = ids[c]
			var pa := verts[a]
			var pb := verts[b]
			var pc := verts[c]
			pos[g * 3] = pa
			pos[g * 3 + 1] = pb
			pos[g * 3 + 2] = pc
			center[g] = (pa + pb + pc) / 3.0
			normal[g] = (pc - pa).cross(pb - pa).normalized()   # the side it's seen from
	return {"surfs": surfs, "tri_surf": tri_surf, "tri_first": tri_first, "corner": corner, "pos": pos,
			"center": center, "normal": normal, "count": tri_surf.size(), "welds": weld.size()}


## Each triangle's neighbours across its 3 edges (-1 = none), 3 per triangle.
static func neighbours(info: Dictionary) -> PackedInt32Array:
	if info.has("nb"):
		return info.nb
	var n: int = info.count
	var c: PackedInt32Array = info.corner
	var w: int = info.welds
	var nb := PackedInt32Array()
	nb.resize(n * 3)
	nb.fill(-1)
	var edges := {}
	for t in n:
		for e in 3:
			var a := c[t * 3 + e]
			var b := c[t * 3 + (e + 1) % 3]
			if a == b:
				continue
			var key := mini(a, b) * w + maxi(a, b)
			var o: int = edges.get(key, -1)
			if o < 0:
				edges[key] = t * 3 + e
			else:
				if nb[o] < 0:
					nb[o] = t
				nb[t * 3 + e] = o / 3
	info["nb"] = nb
	return nb


## Which loose piece each triangle is in (triangles sharing a corner are in the same one).
static func pieces_of(info: Dictionary) -> PackedInt32Array:
	if info.has("comp"):
		return info.comp
	var parent := PackedInt32Array()
	parent.resize(info.welds)
	for i in parent.size():
		parent[i] = i
	var c: PackedInt32Array = info.corner
	var n: int = info.count
	for t in n:
		var a := _uf_find(parent, c[t * 3])
		for j in [1, 2]:
			var b := _uf_find(parent, c[t * 3 + j])
			if a != b:
				parent[b] = a
	var comp := PackedInt32Array()
	comp.resize(n)
	for t in n:
		comp[t] = _uf_find(parent, c[t * 3])
	info["comp"] = comp
	return comp


## The flat area around triangle `start`: touching triangles facing within
## `max_deg` of it (one wall, one floor, one door panel).
static func flood(info: Dictionary, start: int, max_deg: float) -> PackedInt32Array:
	var nb := neighbours(info)
	var nrm: PackedVector3Array = info.normal
	var lim := cos(deg_to_rad(clampf(max_deg, 0.0, 180.0)))
	var seen := PackedByteArray()
	seen.resize(info.count)
	var out := PackedInt32Array([start])
	seen[start] = 1
	var n0 := nrm[start]
	var i := 0
	while i < out.size():
		var t := out[i]
		i += 1
		for e in 3:
			var o := nb[t * 3 + e]
			if o >= 0 and seen[o] == 0 and nrm[o].dot(n0) >= lim - 0.00001:
				seen[o] = 1
				out.append(o)
	return out


static func _uf_find(parent: PackedInt32Array, x: int) -> int:
	var r := x
	while parent[r] != r:
		r = parent[r]
	while parent[x] != r:
		var nx := parent[x]
		parent[x] = r
		x = nx
	return r


## A mesh of some of a mesh's triangles (their own vertices, same materials).
## `recenter`: moved so its middle is at 0 (stored as meta "vb_mid").
static func piece_mesh(info: Dictionary, surfs: Array, tris: PackedInt32Array, recenter := false) -> ArrayMesh:
	var by_surf := {}
	var ts: PackedInt32Array = info.tri_surf
	var tf: PackedInt32Array = info.tri_first
	for t in tris:
		_bucket(by_surf, ts[t], tf[t])
	var parts := []
	var box := AABB()
	var any := false
	for s in by_surf:
		var arr: Array = surfs[s][0]
		var idx: PackedInt32Array = surfs[s][1]
		var remap := {}
		var order := PackedInt32Array()
		var new_idx := PackedInt32Array()
		for first in (by_surf[s] as PackedInt32Array):
			for j in 3:
				var v := idx[first + j]
				var k: int = remap.get(v, -1)
				if k < 0:
					k = order.size()
					remap[v] = k
					order.append(v)
				new_idx.append(k)
		var na := []
		na.resize(Mesh.ARRAY_MAX)
		na[Mesh.ARRAY_VERTEX] = _pick_items(arr[Mesh.ARRAY_VERTEX], order, 1)
		if arr[Mesh.ARRAY_NORMAL] != null:
			na[Mesh.ARRAY_NORMAL] = _pick_items(arr[Mesh.ARRAY_NORMAL], order, 1)
		if arr[Mesh.ARRAY_TANGENT] != null:
			na[Mesh.ARRAY_TANGENT] = _pick_items(arr[Mesh.ARRAY_TANGENT], order, 4)
		if arr[Mesh.ARRAY_COLOR] != null:
			na[Mesh.ARRAY_COLOR] = _pick_items(arr[Mesh.ARRAY_COLOR], order, 1)
		if arr[Mesh.ARRAY_TEX_UV] != null:
			na[Mesh.ARRAY_TEX_UV] = _pick_items(arr[Mesh.ARRAY_TEX_UV], order, 1)
		if arr[Mesh.ARRAY_TEX_UV2] != null:
			na[Mesh.ARRAY_TEX_UV2] = _pick_items(arr[Mesh.ARRAY_TEX_UV2], order, 1)
		na[Mesh.ARRAY_INDEX] = new_idx
		for p in (na[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if any:
				box = box.expand(p)
			else:
				box = AABB(p, Vector3.ZERO)
				any = true
		parts.append([na, surfs[s][2]])
	var mid := box.get_center() if recenter else Vector3.ZERO
	var am := ArrayMesh.new()
	for e in parts:
		var na: Array = e[0]
		if recenter:
			var vv: PackedVector3Array = na[Mesh.ARRAY_VERTEX]
			for i in vv.size():
				vv[i] -= mid
			na[Mesh.ARRAY_VERTEX] = vv
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, na)
		am.surface_set_material(am.get_surface_count() - 1, e[1])
	if recenter:
		am.set_meta("vb_mid", mid)
	return am


## Items `order` of a packed array (`stride` values per vertex), same array type.
static func _pick_items(src, order: PackedInt32Array, stride: int):
	var out = src.duplicate()
	out.resize(order.size() * stride)
	for i in order.size():
		for k in stride:
			out[i * stride + k] = src[order[i] * stride + k]
	return out


# ---- join picked parts into one (fewer parts = faster to draw)
func _join_parts() -> void:
	var list := _parts_sel.filter(func(p): return is_instance_valid(p) and (p as MeshInstance3D).mesh != null and not (p as Node).has_meta("vb_removed"))
	if list.size() < 2:
		status("Pick 2 or more parts to join (Ctrl-click).", true)
		return
	var first := list[0] as MeshInstance3D
	var to_local := first.global_transform.affine_inverse()
	var buckets := {}      # material -> [chunks]; a chunk = one surface's arrays, moved into first's space
	var mats := {}
	for p in list:
		var mi := p as MeshInstance3D
		var xf: Transform3D = to_local * mi.global_transform
		var nbasis := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat := mi.get_active_material(s)
			var key = mat.get_instance_id() if mat else 0
			mats[key] = mat
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				v[i] = xf * v[i]
			arr[Mesh.ARRAY_VERTEX] = v
			if arr[Mesh.ARRAY_NORMAL] != null:
				var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in nn.size():
					nn[i] = (nbasis * nn[i]).normalized()
				arr[Mesh.ARRAY_NORMAL] = nn
			if arr[Mesh.ARRAY_TANGENT] != null:
				var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
				for i in tg.size() / 4:
					var d := (xf.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized()
					tg[i * 4] = d.x
					tg[i * 4 + 1] = d.y
					tg[i * 4 + 2] = d.z
				arr[Mesh.ARRAY_TANGENT] = tg
			if arr[Mesh.ARRAY_INDEX] == null or (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				var ii := PackedInt32Array()
				ii.resize(v.size())
				for i in v.size():
					ii[i] = i
				arr[Mesh.ARRAY_INDEX] = ii
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append(arr)
	var am := ArrayMesh.new()
	for key in buckets:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _merge_arrays(buckets[key]))
		am.surface_set_material(am.get_surface_count() - 1, mats[key])
	var c := MeshInstance3D.new()
	c.name = (_base_name(first) + "_joined").validate_node_name()
	c.mesh = _own_mesh(am, String(c.name))
	c.cast_shadow = first.cast_shadow
	c.set_meta("vb_added", true)
	var col = first.get_meta("vb_collision", "")
	if list.all(func(p): return str((p as Node).get_meta("vb_collision", "")) == str(col)) and str(col) != "":
		c.set_meta("vb_collision", col)
	var parent := first.get_parent()
	var fx := first.transform
	var ops := []
	for p in list:
		ops.append(_retire(p))
	parent.add_child(c, true)
	c.owner = root
	c.transform = fx
	_make_editable(c)
	_undo.append(func():
		_remove(c)
		_undo_remove(ops))
	_parts_sel = [c]
	selected = c
	_part_changed()
	_update_sel_box()
	status("Joined %d parts into %s (%d material%s)." % [list.size(), c.name, am.get_surface_count(), "" if am.get_surface_count() == 1 else "s"])


## One surface's arrays from several (missing channels filled in).
static func _merge_arrays(chunks: Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var has := {}
	for ch in chunks:
		for k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if ch[k] != null:
				has[k] = true
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tg := PackedFloat32Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for ch in chunks:
		var base := v.size()
		var cv: PackedVector3Array = ch[Mesh.ARRAY_VERTEX]
		var n := cv.size()
		v.append_array(cv)
		if has.has(Mesh.ARRAY_NORMAL):
			if ch[Mesh.ARRAY_NORMAL] != null:
				nrm.append_array(ch[Mesh.ARRAY_NORMAL])
			else:
				for i in n:
					nrm.append(Vector3.UP)
		if has.has(Mesh.ARRAY_TANGENT):
			if ch[Mesh.ARRAY_TANGENT] != null:
				tg.append_array(ch[Mesh.ARRAY_TANGENT])
			else:
				for i in n:
					tg.append_array(PackedFloat32Array([1, 0, 0, 1]))
		if has.has(Mesh.ARRAY_COLOR):
			if ch[Mesh.ARRAY_COLOR] != null:
				col.append_array(ch[Mesh.ARRAY_COLOR])
			else:
				for i in n:
					col.append(Color.WHITE)
		if has.has(Mesh.ARRAY_TEX_UV):
			if ch[Mesh.ARRAY_TEX_UV] != null:
				uv.append_array(ch[Mesh.ARRAY_TEX_UV])
			else:
				uv.resize(uv.size() + n)
		if has.has(Mesh.ARRAY_TEX_UV2):
			if ch[Mesh.ARRAY_TEX_UV2] != null:
				uv2.append_array(ch[Mesh.ARRAY_TEX_UV2])
			else:
				uv2.resize(uv2.size() + n)
		for i in (ch[Mesh.ARRAY_INDEX] as PackedInt32Array):
			idx.append(i + base)
	out[Mesh.ARRAY_VERTEX] = v
	if has.has(Mesh.ARRAY_NORMAL):
		out[Mesh.ARRAY_NORMAL] = nrm
	if has.has(Mesh.ARRAY_TANGENT):
		out[Mesh.ARRAY_TANGENT] = tg
	if has.has(Mesh.ARRAY_COLOR):
		out[Mesh.ARRAY_COLOR] = col
	if has.has(Mesh.ARRAY_TEX_UV):
		out[Mesh.ARRAY_TEX_UV] = uv
	if has.has(Mesh.ARRAY_TEX_UV2):
		out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_INDEX] = idx
	return out


# ---- CUT OUT FACES: pick triangles of a part (one wall, one floor, a box of
# them) and make them a part of their own, or delete them (a hole)
var _cut := {}                  # part -> PackedByteArray (1 = picked triangle)
var _cut_vis := {}              # part -> overlay mesh showing the picked triangles
var _cut_mat: StandardMaterial3D
var cut_how := "flat"
var cut_angle := 20.0
var cut_seen_only := true
var _box_from := Vector2.INF
var _box_rect: Panel


## The part and triangle under the mouse: [part, face index], or [].
func _face_at(screen: Vector2) -> Array:
	var ro := cam.project_ray_origin(screen)
	var rd := cam.project_ray_normal(screen)
	var best := INF
	var out := []
	for e in _pick:
		var mi: MeshInstance3D = e[0]
		if not is_instance_valid(mi) or not mi.is_visible_in_tree() or not _is_part(mi):
			continue
		var xf := mi.global_transform
		if (xf * mi.get_aabb()).grow(0.05).intersects_ray(ro, rd) == null:
			continue
		var inv := xf.affine_inverse()
		var r := _face_hit(e[1], inv * ro, (inv.basis * rd).normalized())
		if r.is_empty():
			continue
		var d := ro.distance_to(xf * (r.position as Vector3))
		if d < best:
			best = d
			out = [mi, int(r.face)]
	return out


func _face_hit(shape, from: Vector3, dir: Vector3) -> Dictionary:
	if shape is Object and (shape as Object).has_method("intersect_ray"):
		var r = shape.intersect_ray(from, dir)
		if r is Dictionary and (r as Dictionary).has("face_index"):
			return {"position": r.position, "face": r.face_index}
		return {}
	var faces: PackedVector3Array = shape
	var best := INF
	var out := {}
	for i in range(0, faces.size() - 2, 3):
		var p = Geometry3D.ray_intersects_triangle(from, dir, faces[i], faces[i + 1], faces[i + 2])
		if p != null and from.distance_squared_to(p) < best:
			best = from.distance_squared_to(p)
			out = {"position": p, "face": i / 3}
	return out


## op: 0 = pick just these, 1 = add, -1 = take away
func _cut_click(screen: Vector2, op: int) -> void:
	if op == 0:
		_cut.clear()
	var hit := _face_at(screen)
	if hit.is_empty():
		_cut_changed()
		return
	var part: MeshInstance3D = hit[0]
	var first: int = hit[1]
	if not _info_cache.has(part.mesh):
		status("Reading %s's triangles…" % part.name)
	var info := _info(part.mesh)
	if first < 0 or first >= info.count:
		return
	var tris := PackedInt32Array()
	match cut_how:
		"flat":
			tris = flood(info, first, cut_angle)
		"piece":
			var comp := pieces_of(info)
			for t in info.count:
				if comp[t] == comp[first]:
					tris.append(t)
		"material":
			var ts: PackedInt32Array = info.tri_surf
			for t in info.count:
				if ts[t] == ts[first]:
					tris.append(t)
		_:
			tris = PackedInt32Array([first])
	_cut_mark(part, tris, op >= 0)
	_cut_changed()


## Pick the triangles whose middles are inside a box on the screen.
func _cut_box(r: Rect2, op: int) -> void:
	if op == 0:
		_cut.clear()
	var cpos := cam.global_position
	var on_screen := []
	for e in _pick:
		var mi: MeshInstance3D = e[0]
		if is_instance_valid(mi) and mi.is_visible_in_tree() and _box_on_screen(mi.global_transform * mi.get_aabb(), r):
			on_screen.append(e)
	for e in on_screen:
		var mi: MeshInstance3D = e[0]
		if not _is_part(mi):
			continue
		var xf := mi.global_transform
		var nbasis := xf.basis.inverse().transposed()
		if not _info_cache.has(mi.mesh):
			status("Reading %s's triangles…" % mi.name)
		var info := _info(mi.mesh)
		var cen: PackedVector3Array = info.center
		var nrm: PackedVector3Array = info.normal
		var pos: PackedVector3Array = info.pos
		var tris := PackedInt32Array()
		for t in info.count:
			var w: Vector3 = xf * cen[t]
			if cut_seen_only and (nbasis * nrm[t]).dot(w - cpos) >= 0.0:
				continue       # facing away
			var at = _tri_in_box(xf * pos[t * 3], xf * pos[t * 3 + 1], xf * pos[t * 3 + 2], w, r)
			if at == null:
				continue
			if cut_seen_only and _hidden_behind(on_screen, cpos, at):
				continue
			tris.append(t)
		if not tris.is_empty():
			_cut_mark(mi, tris, op >= 0)
	_cut_changed()


## Does the triangle a-b-c (world, middle `mid`) show inside the screen box?
## A point of it inside the box (to check it can be seen), or null. Map walls
## are often a few huge triangles, so overlapping counts, not just the middle.
func _tri_in_box(a: Vector3, b: Vector3, c: Vector3, mid: Vector3, r: Rect2):
	if not cam.is_position_behind(mid) and r.has_point(cam.unproject_position(mid)):
		return mid
	if cam.is_position_behind(a) or cam.is_position_behind(b) or cam.is_position_behind(c):
		return null
	var w := [a, b, c]
	var sp := PackedVector2Array([cam.unproject_position(a), cam.unproject_position(b), cam.unproject_position(c)])
	if not Rect2(sp[0], Vector2.ZERO).expand(sp[1]).expand(sp[2]).intersects(r, true):
		return null
	for i in 3:
		if r.has_point(sp[i]):
			return (w[i] as Vector3).lerp(mid, 0.02)
	# the box's middle inside the triangle, or one of its edges crossing the box
	var rc := r.get_center()
	var q = rc if Geometry2D.point_is_inside_triangle(rc, sp[0], sp[1], sp[2]) else null
	if q == null:
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 3:
			for k in 4:
				var x = Geometry2D.segment_intersects_segment(sp[i], sp[(i + 1) % 3], corners[k], corners[(k + 1) % 4])
				if x != null:
					q = (x as Vector2).lerp(rc, 0.001)
					break
			if q != null:
				break
	if q == null:
		return null
	var hit = Plane(a, b, c).intersects_ray(cam.project_ray_origin(q), cam.project_ray_normal(q))
	return hit if hit != null else mid


## Is something of the map between the camera and `w`?
func _hidden_behind(list: Array, cpos: Vector3, w: Vector3) -> bool:
	var d := cpos.distance_to(w)
	var dir := (w - cpos) / maxf(d, 0.0001)
	var gap := maxf(0.02, d * 0.002)
	for e in list:
		var mi: MeshInstance3D = e[0]
		var xf := mi.global_transform
		if (xf * mi.get_aabb()).intersects_segment(cpos, w) == null:
			continue
		var inv := xf.affine_inverse()
		var h := _hit_local(e[1], inv * cpos, (inv.basis * dir).normalized())
		if not h.is_empty() and cpos.distance_to(xf * (h.position as Vector3)) < d - gap:
			return true
	return false


func _box_on_screen(b: AABB, r: Rect2) -> bool:
	var sr := Rect2()
	for i in 8:
		var p := b.get_endpoint(i)
		if cam.is_position_behind(p):
			return true
		var sp := cam.unproject_position(p)
		sr = Rect2(sp, Vector2.ZERO) if i == 0 else sr.expand(sp)
	return sr.intersects(r, true)


func _cut_mark(part: MeshInstance3D, tris: PackedInt32Array, on: bool) -> void:
	var info := _info(part.mesh)
	var sel: PackedByteArray = _cut.get(part, PackedByteArray())
	if sel.size() != info.count:
		sel = PackedByteArray()
		sel.resize(info.count)
	var v := 1 if on else 0
	for t in tris:
		sel[t] = v
	_cut[part] = sel


func _cut_count() -> int:
	var n := 0
	for p in _cut:
		n += (_cut[p] as PackedByteArray).count(1)
	return n


func _cut_clear(show := true) -> void:
	_cut.clear()
	_cut_changed(show)


## Redraw the picked triangles (orange) and the panel.
func _cut_changed(show := true) -> void:
	for p in _cut.keys():
		if not is_instance_valid(p) or (_cut[p] as PackedByteArray).count(1) == 0:
			_cut.erase(p)
	for p in _cut_vis.keys():
		if not _cut.has(p):
			if is_instance_valid(_cut_vis[p]):
				(_cut_vis[p] as Node).queue_free()
			_cut_vis.erase(p)
	if _cut_mat == null:
		_cut_mat = _flat(Color(1.0, 0.55, 0.1, 0.55))
	for p in _cut:
		var mi := p as MeshInstance3D
		var info := _info(mi.mesh)
		var sel: PackedByteArray = _cut[p]
		var pos: PackedVector3Array = info.pos
		var nrm: PackedVector3Array = info.normal
		var sc := mi.global_transform.basis.get_scale()
		var lift := 0.01 / maxf((absf(sc.x) + absf(sc.y) + absf(sc.z)) / 3.0, 0.0001)
		var verts := PackedVector3Array()
		for t in info.count:
			if sel[t] == 1:
				var up := nrm[t] * lift
				verts.append(pos[t * 3] + up)
				verts.append(pos[t * 3 + 1] + up)
				verts.append(pos[t * 3 + 2] + up)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var vis: MeshInstance3D = _cut_vis.get(p)
		if vis == null or not is_instance_valid(vis):
			vis = MeshInstance3D.new()
			vis.material_override = _cut_mat
			vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_overlay.add_child(vis)
			_cut_vis[p] = vis
		vis.mesh = am
		vis.global_transform = mi.global_transform
	if show:
		_show_inspector()


## Add the triangles touching the picked ones.
func _cut_grow() -> void:
	for p in _cut.keys():
		var info := _info((p as MeshInstance3D).mesh)
		var nb := neighbours(info)
		var sel: PackedByteArray = _cut[p]
		var add := PackedInt32Array()
		for t in info.count:
			if sel[t] == 1:
				for e in 3:
					var o := nb[t * 3 + e]
					if o >= 0 and sel[o] == 0:
						add.append(o)
		for t in add:
			sel[t] = 1
		_cut[p] = sel
	_cut_changed()


## Make the picked triangles a part of their own (or delete them: a hole).
func _cut_out(delete: bool) -> void:
	if _cut.is_empty():
		status("Pick some faces first: click a wall or floor, or drag a box.", true)
		return
	var made := []
	var cuts := []
	var ops := []
	var n_tris := 0
	for p in _cut.keys():
		if not is_instance_valid(p):
			continue
		var src := p as MeshInstance3D
		var info := _info(src.mesh)
		var sel: PackedByteArray = _cut[p]
		var inn := PackedInt32Array()
		var out := PackedInt32Array()
		for t in info.count:
			if sel[t] == 1:
				inn.append(t)
			else:
				out.append(t)
		if inn.is_empty():
			continue
		n_tris += inn.size()
		var surfs := _surfs_for(src, info)
		var parent := src.get_parent()
		var xf := src.transform
		var base := _base_name(src)
		ops.append(_retire(src))
		if not out.is_empty():
			made.append(_new_part_like(src, parent, xf, base + "_rest", info, surfs, out, false))
		if not delete:
			var c := _new_part_like(src, parent, xf, base + "_cut", info, surfs, inn, true)
			made.append(c)
			cuts.append(c)
	_cut.clear()
	_cut_changed(false)
	if ops.is_empty():
		return
	_undo.append(func():
		for c in made:
			_remove(c)
		_undo_remove(ops))
	_part_changed()
	if delete:
		status("Deleted %d triangles (a hole). Ctrl+Z puts them back. Bake the bots' area again after (NAV MESH)." % n_tris)
		return
	_set_tool("select")
	_parts_sel = cuts
	selected = cuts.back()
	_update_sel_box()
	_show_inspector()
	_sync_parts_list()
	status("Cut out %d triangles as %s: remove it, move it, copy it or change its look like any part." % [n_tris, ", ".join(cuts.map(func(c): return String(c.name)))])


func _inspect_cut() -> void:
	_insp.add_child(WsUI.header("CUT OUT FACES"))
	var n := _cut_count()
	_insp.add_child(WsUI.label(("%d triangle%s picked" % [n, "" if n == 1 else "s"]) if n > 0 else "Nothing picked yet.", 13, WsUI.C_TEXT))
	_insp.add_child(WsUI.label("A CLICK PICKS", 12, WsUI.C_GOLD))
	_insp.add_child(WsUI.options([["A flat area (one wall, one floor)", "flat"], ["A whole loose piece", "piece"], ["Everything with that material", "material"], ["One triangle", "one"]], cut_how, func(v):
		cut_how = str(v)
		_show_inspector()))
	if cut_how == "flat":
		var al := WsUI.label("Bend allowed: %d°" % cut_angle, 12, WsUI.C_DIM)
		_insp.add_child(al)
		var sl := WsUI.slider(cut_angle, 1, 90, 1, func(v):
			cut_angle = v
			al.text = "Bend allowed: %d°" % cut_angle)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_insp.add_child(sl)
		_insp.add_child(WsUI.label("Small = just that flat face. Bigger = round the curve of a pillar or an arch too.", 11, WsUI.C_DIM))
	_insp.add_child(WsUI.check("A box picks only what I can see", cut_seen_only, func(on): cut_seen_only = on))
	_insp.add_child(WsUI.label("Click: pick.  Drag: a box, everything inside it.\nShift adds to what's picked, Ctrl takes away.\nG grows it by the touching triangles · Esc clears.", 11, WsUI.C_DIM))
	var bh := HFlowContainer.new()
	bh.add_child(WsUI.button("Grow (G)", _cut_grow))
	bh.add_child(WsUI.button("Clear (Esc)", _cut_clear))
	_insp.add_child(bh)
	if n > 0:
		_insp.add_child(WsUI.button("Cut out as a new part", _cut_out.bind(false), 0, "The picked triangles become a part of their own (the rest stays as it is)"))
		_insp.add_child(WsUI.button("Delete them: make a hole (Del)", _cut_out.bind(true), 0, "Take the picked triangles out of the map"))
	_insp.add_child(WsUI.label("A cut-out part is like any other: Pick parts (V) to remove it, move it, copy it, give it a look or set what bumps into it (a door you can walk through).", 11, WsUI.C_DIM))


## Mesh files in <map>_parts/ that the saved map doesn't use (left over from
## undone or redone cuts). Run when a map is opened, so nothing in use is touched.
func _clean_parts_dir() -> void:
	if not _scene_path.ends_with(".tscn"):
		return
	var dir := _scene_path.get_basename() + "_parts"
	var da := DirAccess.open(dir)
	if da == null:
		return
	var text := FileAccess.get_file_as_string(_scene_path)
	if text == "":
		return
	var gone := []
	for f in da.get_files():
		if f.get_extension() == "res" and not text.contains(dir.path_join(f)):
			if da.remove(f) == OK:
				gone.append(dir.path_join(f))
	if not gone.is_empty() and Engine.is_editor_hint():
		var efs := EditorInterface.get_resource_filesystem()
		for p in gone:
			efs.update_file(p)


func _look_rows(nodes: Array) -> void:
	var list := nodes.filter(func(n): return is_instance_valid(n))
	if list.is_empty():
		return
	var n0 := list[0] as MeshInstance3D
	var m0 := n0.get_active_material(0) as BaseMaterial3D
	_insp.add_child(WsUI.label("LOOK", 13, WsUI.C_GOLD))
	var col: Color = m0.albedo_color if m0 else Color.WHITE
	_insp.add_child(WsUI.row("Colour", WsUI.color_btn(col, func(c): _change_look(list, func(m: StandardMaterial3D): m.albedo_color = c)), 80))
	var th := WsUI.hbox(3)
	var tex_name := m0.albedo_texture.resource_path.get_file() if (m0 and m0.albedo_texture) else "(none)"
	th.add_child(WsUI.expand(WsUI.label(tex_name, 11, WsUI.C_DIM)))
	th.add_child(WsUI.button("Texture…", _pick_texture.bind(list)))
	th.add_child(WsUI.button("✕", func(): _change_look(list, func(m: StandardMaterial3D): m.albedo_texture = null), 0, "No texture"))
	_insp.add_child(WsUI.row("Texture", th, 80))
	var rep: float = m0.uv1_scale.x if m0 else 1.0
	_insp.add_child(WsUI.row("Repeat", WsUI.spin(rep, 0.01, 200, 0.1, func(v): _change_look(list, func(m: StandardMaterial3D): m.uv1_scale = Vector3(v, v, v))), 80))
	_insp.add_child(WsUI.check("Fit to the world (for parts with bad or no UVs: texture by position)", m0 != null and m0.uv1_triplanar, func(on): _change_look(list, func(m: StandardMaterial3D):
		m.uv1_triplanar = on
		m.uv1_world_triplanar = on)))
	var lh := HFlowContainer.new()
	lh.add_child(WsUI.button("Copy look", _copy_look.bind(n0)))
	lh.add_child(WsUI.button("Paste look", _paste_look.bind(list), 0, "Give these the copied look"))
	lh.add_child(WsUI.button("Reset look", _reset_look.bind(list), 0, "Back to the model's own look"))
	_insp.add_child(lh)


## Change the look of nodes: each gets its own copy of its look material with
## `fn` applied (so Ctrl+Z puts the old one back).
func _change_look(nodes: Array, fn: Callable) -> void:
	var ops := []
	for n in nodes:
		if not is_instance_valid(n):
			continue
		var mi := n as MeshInstance3D
		ops.append([mi, mi.material_override, mi.has_meta("vb_look")])
		var base := mi.material_override if mi.material_override else mi.get_active_material(0)
		var m: StandardMaterial3D = (base.duplicate() as StandardMaterial3D) if base is StandardMaterial3D else _std_from(base)
		fn.call(m)
		mi.material_override = m
		if not _is_block(mi):
			mi.set_meta("vb_look", true)
			_make_editable(mi)
	_undo.append(_undo_look.bind(ops))
	_dirty = true


func _std_from(base: Material) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if base is BaseMaterial3D:
		var b := base as BaseMaterial3D
		m.albedo_color = b.albedo_color
		m.albedo_texture = b.albedo_texture
		m.normal_enabled = b.normal_enabled
		m.normal_texture = b.normal_texture
		m.roughness = b.roughness
		m.transparency = b.transparency
		m.cull_mode = b.cull_mode
	return m


func _undo_look(ops: Array) -> void:
	for o in ops:
		if not is_instance_valid(o[0]):
			continue
		(o[0] as MeshInstance3D).material_override = o[1]
		if o[2]:
			(o[0] as Node).set_meta("vb_look", true)
		elif (o[0] as Node).has_meta("vb_look"):
			(o[0] as Node).remove_meta("vb_look")
	_show_inspector()


func _copy_look(n: MeshInstance3D) -> void:
	var m := n.material_override if n.material_override else n.get_active_material(0)
	if m == null:
		status("That has no look to copy.", true)
		return
	_look_clip = m.duplicate()
	if _look_label:
		_look_label.text = "Copied the look of %s. Paint (1) and click parts or blocks, or \"Paste look\"." % n.name
	status("Copied the look of %s." % n.name)


func _paste_look(nodes: Array) -> void:
	if _look_clip == null:
		status("Copy a look first: pick a part or block, then \"Copy look\".", true)
		return
	var clip := _look_clip
	_change_look(nodes, func(m: StandardMaterial3D):
		var src := clip as BaseMaterial3D
		if src:
			for prop in ["albedo_color", "albedo_texture", "normal_enabled", "normal_texture", "roughness", "roughness_texture", "metallic", "metallic_texture", "uv1_scale", "uv1_triplanar", "uv1_world_triplanar", "transparency", "cull_mode"]:
				m.set(prop, src.get(prop)))
	_show_inspector()


func _reset_look(nodes: Array) -> void:
	var ops := []
	for n in nodes:
		if not is_instance_valid(n) or _is_block(n):
			continue
		var mi := n as MeshInstance3D
		ops.append([mi, mi.material_override, mi.has_meta("vb_look")])
		mi.material_override = null
		if mi.has_meta("vb_look"):
			mi.remove_meta("vb_look")
	if not ops.is_empty():
		_undo.append(_undo_look.bind(ops))
		_dirty = true
	_show_inspector()


func _pick_texture(nodes: Array) -> void:
	WsUI.pick_file(self, "image", func(path: String): _use_texture(path, nodes), "Choose a texture")


func _use_texture(path: String, nodes: Array) -> void:
	var res_path := ProjectSettings.localize_path(path)
	if not res_path.begins_with("res://"):
		# from outside the project: copy it next to the map
		var dir := _scene_path.get_basename() + "_parts/textures"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		res_path = dir.path_join(path.get_file())
		if not FileAccess.file_exists(res_path):
			DirAccess.copy_absolute(path, ProjectSettings.globalize_path(res_path))
		status("Importing %s…" % path.get_file())
		if not await Lib.wait_for_import(PackedStringArray([res_path])):
			status("%s didn't import." % path.get_file(), true)
			return
	var tex := load(res_path) as Texture2D
	if tex == null:
		status("Couldn't load %s as a texture." % res_path, true)
		return
	_change_look(nodes, func(m: StandardMaterial3D):
		m.albedo_texture = tex
		m.albedo_color = Color.WHITE)
	_show_inspector()
	status("Textured with %s. Use Repeat to tile it, or \"Fit to the world\" for parts with bad UVs." % res_path.get_file())


# ---- invisible blocks (invisible walls, ramps laid over stairs)
func _set_block_invisible(on: bool, n: MeshInstance3D) -> void:
	var was := n.has_meta("vb_invisible")
	var old_mat := n.material_override
	_apply_block_invisible(n, on)
	_undo.append(func():
		if is_instance_valid(n):
			if was:
				n.set_meta("vb_invisible", true)
			elif n.has_meta("vb_invisible"):
				n.remove_meta("vb_invisible")
			n.material_override = old_mat)
	_dirty = true
	_nav_stale = true
	_update_counts()


func _apply_block_invisible(n: MeshInstance3D, on: bool) -> void:
	var m := (n.material_override as StandardMaterial3D)
	m = m.duplicate() if m else StandardMaterial3D.new()
	if on:
		n.set_meta("vb_invisible", true)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.3          # see-through here; not drawn at all in the game
	else:
		if n.has_meta("vb_invisible"):
			n.remove_meta("vb_invisible")
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = 1.0
	n.material_override = m

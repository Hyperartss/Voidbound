@tool
extends EditorPlugin
## Voidbound Workshop: content tools inside the Godot editor.
##   * "Workshop" main screen (top bar, next to 2D / 3D / Script): CARDS and ANIMATIONS
##   * "Voidbound Map" dock: map spots, auto-place, navigation baking, test-play
##   * the map spots are drawn in the 3D view

const Screen := preload("res://addons/voidbound_workshop/workshop_screen.gd")
const MapDock := preload("res://addons/voidbound_workshop/map_dock.gd")
const MarkerGizmo := preload("res://addons/voidbound_workshop/marker_gizmo.gd")

var screen: Control
var dock: Control              # the scroll box that sits in the dock slot
var map_dock: Control
var gizmo: EditorNode3DGizmoPlugin


func _enter_tree() -> void:
	screen = Screen.new()
	screen.name = "VoidboundWorkshop"
	screen.set("plugin", self)
	EditorInterface.get_editor_main_screen().add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_make_visible(false)
	# The dock's buttons are taller than some screens. Inside a scroll box it can
	# shrink, so it never makes the editor taller than the window (which pushes
	# the bottom panel off screen).
	dock = ScrollContainer.new()
	dock.name = "Voidbound Map"
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock.custom_minimum_size = Vector2(0, 0)
	map_dock = MapDock.new()
	map_dock.set("plugin", self)
	map_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock.add_child(map_dock)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	gizmo = MarkerGizmo.new()
	add_node_3d_gizmo_plugin(gizmo)


func _exit_tree() -> void:
	if gizmo:
		remove_node_3d_gizmo_plugin(gizmo)
		gizmo = null
	if dock:
		remove_control_from_docks(dock)
		dock.queue_free()
		dock = null
		map_dock = null
	if screen:
		screen.queue_free()
		screen = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if screen:
		screen.visible = visible
		if visible and screen.has_method("on_opened"):
			screen.on_opened()


func _get_plugin_name() -> String:
	return "Workshop"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("Tools", "EditorIcons")

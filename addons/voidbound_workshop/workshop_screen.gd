@tool
extends VBoxContainer
## The "Workshop" main screen (editor top bar, next to 2D / 3D / Script).
## One tab per kind of thing, each with its own list, make and delete buttons:
##   CHARACTERS  model in -> survivor / killer out
##   SUITES      a character's looks (model, card art, colour, suit)
##   TONICS      perks: icon in -> tonic out
##   CHIPS       items: icon in -> chip out
##   ANIMATIONS  pose-and-key animation editor, imports, which clip plays when
##   MAPS        every map: details, checks, open in 3D, test, delete
##   LEVEL EDITOR  place spots, block out, paint the bots' walkable area, light, test
##   LIBRARY     decoration models, added over time, to place and scatter in levels
##   OBJECTS     the gameplay pieces' models and animations (generators, lockers ...)
##   CHAPTERS    the chapters themselves, and cleaning up old leftover files
## Everything is saved as ordinary project files in a chapter folder
## (res://chapters/<chapter>/...), the same as the hand-made ones.

const WsUI := preload("res://addons/voidbound_workshop/ws_ui.gd")
const Lib := preload("res://addons/voidbound_workshop/lib.gd")
const CardMaker := preload("res://addons/voidbound_workshop/card_maker.gd")
const AnimEditor := preload("res://addons/voidbound_workshop/anim_editor.gd")
const MapsTab := preload("res://addons/voidbound_workshop/maps_tab.gd")
const ChaptersTab := preload("res://addons/voidbound_workshop/chapters_tab.gd")
const LevelEditor := preload("res://addons/voidbound_workshop/level_editor.gd")
const LibraryTab := preload("res://addons/voidbound_workshop/library_tab.gd")
const ObjectsTab := preload("res://addons/voidbound_workshop/objects_tab.gd")

const TABS := [
	["characters", "CHARACTERS", "Survivors and killers: model in, character out."],
	["skins", "SUITES", "A character's looks: another model, card art or colour, with a suit."],
	["perks", "TONICS", "Perks, poured at the bar. Icon in, tonic out."],
	["items", "CHIPS", "Items survivors carry into a match. Icon in, chip out."],
	["anims", "ANIMATIONS", "Pose and key animations, import them from models, pick which plays when."],
	["maps", "MAPS", "Every map: details, picture and checks. EDIT LEVEL opens one in the level editor."],
	["level", "LEVEL EDITOR", "Place spawns, generator spots, hooks and gates, block out, paint where bots can walk, light it, test it."],
	["library", "LIBRARY", "Your decoration library: add models over time, sort and tag them, then place or scatter them in the level editor."],
	["objects", "OBJECTS", "Generators, hooks, gates, pallets, windows, lockers, chests, totems, the hatch: your models and their animations."],
	["chapters", "CHAPTERS", "The chapters everything lives in; new ones, old ones, and cleaning up leftovers."],
]

var plugin: EditorPlugin
## Default chapter for new things (the last one picked / opened).
var chapter_dir := ""
var editors := {}
var _tab := ""
var _tabs := {}
var _body: Control
var _hint: Label
var _status: Label


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", int(WsUI.s(6)))
	# tab bar: wraps onto a second line on narrow screens instead of cutting off
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", int(WsUI.s(4)))
	bar.add_theme_constant_override("v_separation", int(WsUI.s(4)))
	add_child(bar)
	var title := WsUI.label("WORKSHOP", 18, WsUI.C_GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.x = WsUI.s(120)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)
	var group := ButtonGroup.new()
	for t in TABS:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = WsUI.v2(Vector2(108, 34))
		b.tooltip_text = t[2]
		b.add_theme_font_size_override("font_size", WsUI.fs(14))
		b.pressed.connect(show_tab.bind(t[0]))
		bar.add_child(b)
		_tabs[t[0]] = b
	_hint = WsUI.label("", 12, WsUI.C_DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.clip_text = true
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_hint)
	_body = Control.new()
	_body.clip_contents = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	_status = WsUI.label("", 13, WsUI.C_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_status)
	var chs := Lib.chapters()
	if not chs.is_empty():
		chapter_dir = chs[0][0]
	show_tab("characters")


func show_tab(key: String) -> void:
	_tab = key
	for k in _tabs:
		_tabs[k].set_pressed_no_signal(k == key)
	for t in TABS:
		if t[0] == key:
			_hint.text = t[2]
	if not editors.has(key):
		var ed: Control
		match key:
			"anims":
				ed = AnimEditor.new()
			"maps":
				ed = MapsTab.new()
			"level":
				ed = LevelEditor.new()
			"chapters":
				ed = ChaptersTab.new()
			"library":
				ed = LibraryTab.new()
			"objects":
				ed = ObjectsTab.new()
			_:
				ed = CardMaker.new()
				ed.set("fixed_kind", key)
		ed.set("ws", self)
		ed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_body.add_child(ed)
		editors[key] = ed
	for k in editors:
		editors[k].visible = k == key
	if editors[key].has_method("on_shown"):
		editors[key].on_shown()


func status(text: String, bad := false) -> void:
	_status.text = text
	_status.tooltip_text = text
	_status.add_theme_color_override("font_color", WsUI.C_RED if bad else WsUI.C_DIM)
	if bad:
		push_warning("[Workshop] " + text)


## Called by the plugin when the screen is opened.
func on_opened() -> void:
	if editors.has(_tab) and editors[_tab].has_method("on_shown"):
		editors[_tab].on_shown()


func chapter_path(sub: String) -> String:
	return chapter_dir.path_join(sub)

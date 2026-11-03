@tool
class_name MapData
extends Resource
## A playable map. Put a MapData .tres anywhere in a chapter folder.
## The scene needs Marker3D nodes in these groups (see chapters/_template/README.md):
##   spot_survivor (4), spot_killer (1), spot_generator (7+), spot_hook (4+), spot_gate (2)
## and optionally a NavigationRegion3D with a baked navigation mesh (bots use it).

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var scene: PackedScene
@export var preview: Texture2D
@export var enabled := true

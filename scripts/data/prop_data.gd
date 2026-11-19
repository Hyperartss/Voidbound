@tool
class_name PropData
extends Resource
## One decoration in the prop library (res://library/props/<category>/<name>/).
## The Workshop's LIBRARY tab makes these when you add a model; the level
## editor places and scatters them. A placed prop is an ordinary copy of the
## model in the map scene, so maps don't need this file to play.

@export var id := ""
@export var display_name := ""
@export var category := "Misc"
## Words to find it by in the search box ("wood", "crate", "hospital" ...).
@export var tags := PackedStringArray()
## The model (as imported by Godot).
@export var scene: PackedScene
## Where it was copied from (just for reference).
@export var source_file := ""
## Size it's placed at (1 = as modelled).
@export var scale := 1.0
## How players and bots bump into it: "mesh" = its shape, fast: each part (or each
## loose piece of it) wrapped in a hull, except where that would fill a space a
## person could be in (an arch, a doorway, a shelter keep their exact shape;
## MapTools._hull_safe), "exact" = every part
## exactly, "box" = one box around it, "none" = walk through (grass, decals).
## Single parts can override this (Workshop LIBRARY > Edit parts).
@export_enum("mesh", "exact", "box", "none") var collision := "mesh"
## Turn each copy a random way when placing / scattering.
@export var random_yaw := true
## Make each copy up to this much bigger or smaller (0.15 = ±15%).
@export_range(0.0, 0.9, 0.05) var scale_jitter := 0.0
## Sink it this far into the floor (metres) so it doesn't float on slopes.
@export var sink := 0.0
## Tilt with the slope it's placed on (rocks, debris) instead of standing upright.
@export var align_to_floor := false
## Starred in the library.
@export var favorite := false
## A picture of it for the library (made when it's added).
@export var thumbnail: Texture2D
## Fingerprint of the original file, so the same model isn't added twice.
@export var source_md5 := ""
## Made by splitting a file of several models: the card of the file it came from.
@export var part_of := ""
## A file of several models that has been split into separate props: it stays
## on disk (its parts use its textures) but is hidden from the lists.
@export var pack_hidden := false

@tool
class_name KillerData
extends CharacterData
## A killer card (mirrors the Unity KillerData ScriptableObject).
## Every killer has the basic kit: M1 attack, E to pick up / hook / kick.
## A power script is optional; leave it empty while the power is W.I.P.

@export_group("Killer Stats")
@export var move_speed := 4.6
@export_range(0.5, 1.0, 0.01) var carry_speed_mult := 0.75
## Nudge where a carried survivor sits, in metres (x = right, y = up, z = back).
## The default spot is on top of the left shoulder, found from the model.
@export var carry_offset := Vector3.ZERO
## Tip the carried survivor head-down (positive) or head-up (negative), in degrees.
## 0 = lying level across the top of the shoulder.
@export_range(-45.0, 45.0, 1.0) var carry_tilt := 0.0
@export var terror_radius := 32.0
@export var attack_range := 2.5
## Full cone angle in degrees.
@export var attack_angle := 70.0
## Seconds before you can swing again after a hit.
@export var attack_cooldown := 2.7
@export var hook_range := 3.5
## First-person camera offset from the feet (Unity cameraPosition).
@export var camera_position := Vector3(0, 1.75, 0.1)
@export var field_of_view := 90.0
## Height the model is scaled to when no model is set (placeholder capsule).
@export var body_height := 2.3

@export_group("Power")
@export var power_name := "W.I.P"
@export_multiline var power_description := "W.I.P"
@export var power_cooldown := 0.0
## Script extending KillerPower (res://scripts/powers/killer_power.gd). Optional.
@export var power_script: Script


func _init() -> void:
	role = Role.KILLER

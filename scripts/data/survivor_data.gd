@tool
class_name SurvivorData
extends CharacterData
## A survivor card (mirrors the Unity SurvivorData ScriptableObject).

@export_group("Survivor Stats")
@export var walk_speed := 4.0
@export var sprint_speed := 6.0
@export var crouch_speed := 2.0
@export_range(0.3, 1.0, 0.01) var injured_speed_mult := 0.85
@export_range(0.5, 2.0, 0.01) var repair_speed_mult := 1.0
@export_range(0.5, 2.0, 0.01) var heal_speed_mult := 1.0
@export_range(0.5, 2.0, 0.01) var unhook_speed_mult := 1.0

@export_group("Audio")
@export var hurt_sound: AudioStream
@export var sacrifice_sound: AudioStream

@export_group("Ability (Q)")
@export var ability_name := ""
@export_multiline var ability_description := ""
@export var ability_cooldown := 30.0
## Script extending SurvivorAbility (res://scripts/powers/survivor_ability.gd). Optional.
@export var ability_script: Script


func _init() -> void:
	role = Role.SURVIVOR

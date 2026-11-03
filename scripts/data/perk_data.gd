@tool
class_name PerkData
extends Resource
## A perk card. Equip up to 4. Effects live in a PerkEffect script so a perk
## can do anything; most only override one or two hooks.

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var role: CharacterData.Role = CharacterData.Role.SURVIVOR
## Diamond-style icon (~256x256 with transparency).
@export var icon: Texture2D
## Character id this perk is "taught" by (shown on the card). Empty = general perk.
@export var owner_character := ""
## Script extending PerkEffect (res://scripts/powers/perk_effect.gd).
@export var effect_script: Script

@export_group("Store")
@export var bloodpoint_cost := 4000
@export var shard_cost := 0
@export var is_free := false


func can_equip(r: CharacterData.Role) -> bool:
	return role == CharacterData.Role.BOTH or role == r

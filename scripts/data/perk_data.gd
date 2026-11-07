@tool
class_name PerkData
extends Resource
## A perk card. Equip up to 4. Effects live in a PerkEffect script so a perk
## can do anything; most only override one or two hooks.

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var role: CharacterData.Role = CharacterData.Role.SURVIVOR
## The tonic's label art: drawn on the bottle's paper label (~256x256, transparent).
@export var icon: Texture2D
## Your own picture of the whole tonic (a bottle PNG, ~512x640, transparent
## background; start from res://templates/tonic_blank.png). Replaces the drawn bottle.
@export var art: Texture2D
## Colour of the drink in the bottle. Fully transparent = the chapter's colour.
@export var drink_color := Color(0, 0, 0, 0)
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

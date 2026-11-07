@tool
class_name ItemData
extends Resource
## A survivor item, shown as a token. Hold F in a match to use it.
## Mirrors the Unity ItemData (categories kept for sorting / art).

enum Category { MEDKIT, TOOLBOX, FLASHLIGHT, MAP, KEY, FLASHBANG }

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var category: Category = Category.MEDKIT
@export var icon: Texture2D
## Your own picture of the whole chip (a PNG, ~512x512, transparent background;
## start from res://templates/chip_blank.png). Replaces the drawn chip.
@export var art: Texture2D
## Colour of the token rim when there's no icon art.
@export var token_color := Color(0.8, 0.2, 0.2)
@export_range(0, 4) var rarity := 0
@export var max_charges := 20.0
## Script extending ItemEffect (res://scripts/powers/item_effect.gd).
@export var effect_script: Script

@export_group("Store")
@export var bloodpoint_cost := 3000
@export var shard_cost := 0
@export var is_free := false

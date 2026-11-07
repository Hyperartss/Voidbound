@tool
class_name SkinData
extends Resource
## A "Suite": cosmetic for one character: recolours the placeholder body, can swap the
## card art and/or the 3D model.

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
## The CharacterData.id this skin belongs to.
@export var character_id := ""
@export var is_default := false
## Suit shown on this suite's card ("" = the chapter's suit).
## One of ♠ ♥ ♣ ♦ ★ (the Workshop has a picker).
@export var suit := ""
@export var body_color := Color(0.6, 0.6, 0.65)
@export var card_art: Texture2D
## This suite's own whole card PNG (500x700). Replaces the drawn card.
@export var card_face: Texture2D
@export var model_scene: PackedScene

@export_group("Store")
@export var bloodpoint_cost := 6000
@export var shard_cost := 0
@export var is_free := false

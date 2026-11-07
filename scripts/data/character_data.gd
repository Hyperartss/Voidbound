@tool
class_name CharacterData
extends Resource
## Base for every playable card (killer or survivor). Mirrors the Unity
## CharacterData ScriptableObject. Create one with
## FileSystem > right-click > New Resource > KillerData / SurvivorData,
## inside a chapter folder (res://chapters/<chapter>/).

enum Role { KILLER, SURVIVOR, BOTH }

@export_group("Identity")
## Unique id used by saves and loadouts. Never change it after release.
@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var role: Role = Role.SURVIVOR

@export_group("Visuals")
## Full card face art (portrait in a frame, ~700x700 works best).
@export var card_art: Texture2D
## Your own whole card (a 500x700 PNG with the frame, name and all; start from
## res://templates/character_card_blank.png). Replaces the drawn card.
@export var card_face: Texture2D
## Optional smaller portrait used on HUD rosters (square, ~256x256;
## res://templates/portrait_blank.png).
@export var portrait: Texture2D
## Colour of the placeholder body and the card trim when no model is set.
@export var body_color := Color(0.6, 0.6, 0.65)
## Optional 3D model. Its root should be a Node3D with the feet at y=0, facing -Z.
## If set it replaces the placeholder capsule (collision stays a capsule).
@export var model_scene: PackedScene
## Animation per rig state ("idle", "move", "run", "crouch", "work", "swing" ...,
## see AnimClip.STATES): an AnimClip, or "model:<name>" to play an animation
## stored inside the model. States left out use the procedural animation.
## Pack characters and the Workshop's animation editor fill this in.
@export var animations: Dictionary = {}

@export_group("Store")
@export var bloodpoint_cost := 8000
@export var shard_cost := 0
@export var is_free := false


func is_killer() -> bool:
	return role == Role.KILLER

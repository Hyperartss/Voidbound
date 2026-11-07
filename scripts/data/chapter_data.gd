@tool
class_name ChapterData
extends Resource
## One chapter ("deck"). Put `chapter.tres` in res://chapters/<folder>/ and every
## KillerData / SurvivorData / PerkData / ItemData / SkinData / MapData .tres
## anywhere in that folder is picked up automatically by the Catalog.

@export var id := ""
@export var display_name := ""
@export var subtitle := ""
@export_multiline var description := ""
## Lower numbers are listed first in the lobby and store.
@export var order := 100
## Card-back / trim colour for everything in this deck.
@export var deck_color := Color(0.5, 0.1, 0.15)
## The deck box (a PNG, 512x640, transparent; start from
## res://templates/deck_box_blank.png). Shown on its cards and in the Workshop.
@export var icon: Texture2D
## Old: suits belong to suites (skins) now. Kept so older chapter files still load.
@export_storage var suit := ""
## Your own card frame for this chapter's character and suite cards: a PNG the size
## of a card (500x700) with a see-through window where the art shows. Start from
## res://templates/card_frame_blank.png. The card art fills the whole card behind it.
@export var card_frame: Texture2D
## Turn a chapter off without deleting it.
@export var enabled := true

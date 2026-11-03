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
## Suit shown on this deck's cards.
@export_enum("♠", "♥", "♣", "♦", "★") var suit := "♠"
## Turn a chapter off without deleting it.
@export var enabled := true

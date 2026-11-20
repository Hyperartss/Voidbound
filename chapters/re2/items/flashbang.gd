extends ItemEffect
## Flashbang. Press F / right mouse to throw one on the floor ahead of you; it
## bangs after a short fuse and blinds anyone near it or looking at it.
## Runs on the host (scripts/powers/item_effect.gd).


## Every tick while the use key is held. spend(amount) uses charges.
func use(delta: float) -> void:
	if not has_charges() or not Game.current_match or not Game.current_match.is_host:
		return
	if survivor == null or not survivor.free_moving():
		return
	spend(1.0)
	Game.current_match.throw_flashbang(survivor)


## Bots: return true to hold the use key.
func ai_wants_use(_ai) -> bool:
	return false

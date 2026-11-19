extends ItemEffect
## Flashbang. Runs on the host. Hold F / right mouse to use (scripts/powers/item_effect.gd).


## Every tick while the use key is held. spend(amount) uses charges.
func use(delta: float) -> void:
	pass


## Bots: return true to hold the use key.
func ai_wants_use(_ai) -> bool:
	return false

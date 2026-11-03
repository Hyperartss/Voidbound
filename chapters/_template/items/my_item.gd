extends ItemEffect
## TEMPLATE item. use() runs every tick while F / right mouse is held.
## spend() uses charges. on_repair() can speed up generator repairs.


func use(delta: float) -> void:
	spend(delta)


func ai_wants_use(_ai) -> bool:
	return false

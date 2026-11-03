extends ItemEffect
## Toolbox: "Repair generators faster with this toolbox."
## While repairing, spends one charge per second for +50% repair speed.


func on_repair(delta: float) -> float:
	if not has_charges():
		return 1.0
	spend(delta)
	return 1.5

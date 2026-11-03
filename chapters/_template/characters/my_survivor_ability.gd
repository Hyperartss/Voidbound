extends SurvivorAbility
## TEMPLATE survivor ability (Q, optional). Cooldown comes from
## SurvivorData.ability_cooldown. Runs on the host only.
## Useful things on `survivor`: status, health, is_injured(), add_speed_mod(id, mult, sec), healed().


func use() -> bool:
	if not is_ready() or survivor.status != Survivor.Status.ALIVE:
		return false
	survivor.add_speed_mod("my_ability", 1.5, 2.0)
	start_cooldown()
	return true


func ai_use(_ai, killer_dist: float, threatened: bool) -> void:
	if threatened and killer_dist < 5.0:
		survivor.want_ability = true

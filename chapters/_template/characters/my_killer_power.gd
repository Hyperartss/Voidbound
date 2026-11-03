extends KillerPower
## TEMPLATE killer power (optional). Q -> primary().
## Runs on the host only. Useful things on `killer`: global_position, forward(),
##   aim_dir(), carried, add_speed_mod(id, mult, seconds), hit_survivor(s),
##   stun(sec, reason), kdata (your KillerData).
## Match helpers on Game.current_match: survivors, generators, hooks, gates,
##   feed(text), flash(text, color), fx_burst(pos, color), has_los(a, b).


func on_setup() -> void:
	primary_cd = 5.0


func primary() -> void:
	if primary_cd > 0.0:
		return
	primary_cd = 20.0
	killer.add_speed_mod("my_power", 1.3, 3.0)   # e.g. a 3s speed boost


## Return false to ignore a stun ("blind", "wiggle" ...).
func accept_stun(_reason: String) -> bool:
	return true


## Tell the bot when to use it. target may be null.
func ai_use(_ai, target, dist: float, vis: bool) -> void:
	if target and vis and dist < 10.0 and primary_cd <= 0.0:
		killer.want_ability = true

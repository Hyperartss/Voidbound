class_name KillerPower
extends RefCounted
## Base class for killer powers. Q calls primary(), F calls secondary().
## Override what you need; see chapters/*/ for examples.

var killer          # Killer
var data: KillerData
var primary_cd := 0.0
var secondary_cd := 0.0


func setup(k, d: KillerData) -> void:
	killer = k
	data = d
	on_setup()


func on_setup() -> void:
	pass


func physics(delta: float) -> void:
	primary_cd = maxf(0.0, primary_cd - delta)
	secondary_cd = maxf(0.0, secondary_cd - delta)


func primary() -> void:
	pass


func secondary() -> void:
	pass


## Multiplier on the killer's movement speed.
func speed_mult() -> float:
	return 1.0


## Return false to ignore a stun ("pallet", "blind", "snare", "wiggle", "bulwark"...).
func accept_stun(_reason: String) -> bool:
	return true


## Called after a basic attack lands.
func on_hit(_survivor) -> void:
	pass


## Bot logic. `target` may be null. Set killer.want_ability / want_ability2.
func ai_use(_ai, _target, _dist: float, _visible: bool) -> void:
	pass


func primary_status() -> String:
	return "READY" if primary_cd <= 0.0 else "%ds" % int(ceil(primary_cd))


func secondary_status() -> String:
	return "READY" if secondary_cd <= 0.0 else "%ds" % int(ceil(secondary_cd))

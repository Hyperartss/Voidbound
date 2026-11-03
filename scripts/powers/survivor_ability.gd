class_name SurvivorAbility
extends RefCounted
## Base class for survivor abilities (Q). Cooldown comes from
## SurvivorData.ability_cooldown; call start_cooldown() when the ability fires.

var survivor        # Survivor
var data: SurvivorData
var cooldown := 0.0


func setup(s, d: SurvivorData) -> void:
	survivor = s
	data = d
	on_setup()


func on_setup() -> void:
	pass


func physics(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func is_ready() -> bool:
	return cooldown <= 0.0


## Q pressed. Return true if it did something.
func use() -> bool:
	return false


## true if Q also works while carried / downed (e.g. a knife escape).
func usable_while(_status: int) -> bool:
	return false


func start_cooldown() -> void:
	cooldown = data.ability_cooldown


func speed_mult() -> float:
	return 1.0


## Bot logic: set survivor.want_ability = true when it should fire.
func ai_use(_ai, _killer_dist: float, _threatened: bool) -> void:
	pass


func status_text() -> String:
	return "READY" if cooldown <= 0.0 else "%ds" % int(ceil(cooldown))

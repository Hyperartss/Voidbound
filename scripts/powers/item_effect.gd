class_name ItemEffect
extends RefCounted
## Base class for survivor items. Hold F (or right mouse) to use(). Charges
## come from ItemData.max_charges. Runs on the host only.

var survivor
var data: ItemData
var charges := 0.0


func setup(s, d: ItemData) -> void:
	survivor = s
	data = d
	charges = d.max_charges
	on_setup()


func on_setup() -> void:
	pass


func has_charges() -> bool:
	return charges > 0.0


func spend(amount: float) -> void:
	charges = maxf(0.0, charges - amount)


## Called every physics tick while the use key is held (and the survivor is standing).
func use(_delta: float) -> void:
	pass


## Called every tick (held or not).
func physics(_delta: float) -> void:
	pass


## Called every tick the owner repairs a generator. Return a speed multiplier.
func on_repair(_delta: float) -> float:
	return 1.0


## Bot logic: return true to hold the use key this tick.
func ai_wants_use(_ai) -> bool:
	return false


func status_text() -> String:
	return "%d" % int(ceil(charges))

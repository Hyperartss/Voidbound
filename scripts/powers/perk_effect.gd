class_name PerkEffect
extends RefCounted
## Base class for perk scripts. Override only the hooks you need.
## Perk effects run on the host (server) only; clients just show the cards.
##
## `owner` is the Survivor or Killer that equipped the perk.
## Multipliers stack multiplicatively with everything else.
## Events you can react to in on_event():
##   survivor: "hit", "downed", "picked_up", "hooked", "unhooked", "rescued_someone",
##             "healed_someone", "gen_done", "escaped"
##   killer:   "hit", "downed", "hooked", "kick", "stunned", "gen_done"

var owner        # Survivor or Killer
var data: PerkData
var cooldown := 0.0


func setup(o, d: PerkData) -> void:
	owner = o
	data = d
	on_equip()


func on_equip() -> void:
	pass


func physics(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func on_event(_event: String, _args := {}) -> void:
	pass


# --- multipliers on the owner ---
func speed_mult() -> float:
	return 1.0


func repair_mult() -> float:
	return 1.0


func heal_mult() -> float:
	return 1.0


## Killer timed actions: "pickup", "hook", "kick".
func action_speed_mult(_kind: String) -> float:
	return 1.0


## Multiplier on stun durations the owner receives.
func stun_mult() -> float:
	return 1.0


## Volume of the owner's pain grunts while injured (1 = normal, 0 = silent).
func grunt_volume() -> float:
	return 1.0


## Short status shown under the perk on the HUD ("12s", "READY", "").
func hud_text() -> String:
	return "%ds" % int(ceil(cooldown)) if cooldown > 0.0 else ""

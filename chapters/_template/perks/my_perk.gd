extends PerkEffect
## TEMPLATE perk. Override only what you need (see scripts/powers/perk_effect.gd:
## speed_mult, repair_mult, heal_mult, action_speed_mult, stun_mult,
## grunt_volume, on_event, hud_text). Leave effect_script empty for a W.I.P card.


func on_event(event: String, _args := {}) -> void:
	if event == "hit" and cooldown <= 0.0:
		owner.add_speed_mod("my_perk", 1.2, 4.0)
		cooldown = 30.0

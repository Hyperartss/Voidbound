extends PerkEffect
## Sprint Burst: "Break into a sprint when injured." (Tier III: 4 seconds)
## Getting injured gives +50% speed for 4s. 40s cooldown.

const DURATION := 4.0
const COOLDOWN := 40.0


func on_event(event: String, _args := {}) -> void:
	if event == "hit" and cooldown <= 0.0 and owner.is_injured():
		owner.add_speed_mod("sprint_burst", 1.5, DURATION)
		cooldown = COOLDOWN

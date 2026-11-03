extends ItemEffect
## Med-Kit: "A basic medkit for healing yourself or others."
## Hold to heal yourself (one charge per second). Healing someone else with a
## Med-Kit in hand is 50% faster and uses charges too.


func use(delta: float) -> void:
	var s = survivor
	if not s.is_injured():
		return
	spend(delta)
	s.heal_progress += delta / Game.HEAL_TIME * s.heal_rate()
	s.action_kind = "selfheal"
	s.action_progress = s.heal_progress
	if s.heal_progress >= 1.0:
		s.healed()


func heal_other_mult(delta: float) -> float:
	if not has_charges():
		return 1.0
	spend(delta)
	return 1.5


func ai_wants_use(_ai) -> bool:
	return survivor.is_injured() and not _ai.threatened

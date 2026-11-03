extends ItemEffect
## Flashlight: "Blind the killer with a bright beam."
## Hold to shine it where you look. Keep it on the killer's face for 1.5s
## (within 9m) to blind them for 2.5s; a blinded killer drops whoever they carry.

const RANGE := 9.0
const CONE := 0.94      # cos of the beam half-angle
const BLIND_AFTER := 1.5
var _on_face := 0.0
var beam_on := false


func use(delta: float) -> void:
	beam_on = true
	spend(delta)
	var k = Game.current_match.killer
	if k == null:
		return
	var s = survivor
	var eye: Vector3 = s.global_position + Vector3.UP * 1.5
	var face: Vector3 = k.global_position + Vector3.UP * (k.body_height * 0.85)
	var to: Vector3 = face - eye
	var d := to.length()
	var look: Vector3 = s.aim_dir() if s.has_method("aim_dir") else s.forward()
	var lit: bool = d < RANGE and look.normalized().dot(to / d) > CONE \
			and k.forward().dot(-to / d) > 0.3 and Game.current_match.has_los(eye, face)
	_on_face = (_on_face + delta) if lit else maxf(0.0, _on_face - delta * 2.0)
	if _on_face >= BLIND_AFTER:
		_on_face = 0.0
		k.stun(2.5, "blind")
		Game.current_match.feed("%s blinded %s!" % [s.display_name, k.display_name])


func physics(_delta: float) -> void:
	if not survivor.want_item:
		beam_on = false
		_on_face = 0.0


func ai_wants_use(ai) -> bool:
	var k = Game.current_match.killer
	return k and k.carried != null and Game.hdist(k.global_position, survivor.global_position) < 7.0

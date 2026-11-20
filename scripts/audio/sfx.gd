class_name Sfx
extends RefCounted
## Tiny synthesized UI sounds (no audio files needed): heartbeat for the
## terror radius, a rumble when a generator finishes, a thud on hits.

static var _cache := {}


static func get_stream(kind: String) -> AudioStream:
	if _cache.has(kind):
		return _cache[kind]
	var s: AudioStreamWAV = null
	match kind:
		"heartbeat":
			s = _make(0.5, func(t: float) -> float:
				var a := _thump(t, 0.0) + 0.7 * _thump(t, 0.17)
				return a)
		"gen":
			s = _make(1.6, func(t: float) -> float:
				var env := minf(1.0, t * 6.0) * exp(-t * 1.6)
				return env * (sin(TAU * 55.0 * t) * 0.6 + sin(TAU * 110.0 * t + sin(TAU * 7.0 * t)) * 0.3))
		"pallet":
			s = _make(0.5, func(t: float) -> float:
				return exp(-t * 9.0) * (sin(TAU * 70.0 * t) * 0.7 + (randf() * 2.0 - 1.0) * 0.5))
		"break":
			s = _make(0.6, func(t: float) -> float:
				var crack := exp(-fmod(t, 0.12) * 40.0) * (randf() * 2.0 - 1.0)
				return crack * exp(-t * 3.0) * 0.9)
		"vault":
			s = _make(0.3, func(t: float) -> float:
				return sin(PI * t / 0.3) * (randf() * 2.0 - 1.0) * 0.35)
		"hit":
			s = _make(0.25, func(t: float) -> float:
				return exp(-t * 18.0) * (randf() * 2.0 - 1.0) * 0.8)
		"bang":
			s = _make(1.2, func(t: float) -> float:
				var crack := exp(-t * 60.0) * (randf() * 2.0 - 1.0) * 0.9
				var boom := exp(-t * 4.5) * sin(TAU * 62.0 * t) * 0.8
				var ring := exp(-t * 3.0) * sin(TAU * 3100.0 * t) * 0.18
				return crack + boom + ring)
	_cache[kind] = s
	return s


## Build every sound up front, at start-up: synthesising one mid-match (a
## generator finishing, a pallet breaking) dropped a frame the first time.
static func prewarm() -> void:
	for k in ["heartbeat", "gen", "pallet", "break", "vault", "hit", "bang"]:
		get_stream(k)


static func _thump(t: float, at: float) -> float:
	var x := t - at
	if x < 0.0:
		return 0.0
	return exp(-x * 22.0) * sin(TAU * 48.0 * x) * 0.9


static func _make(length: float, f: Callable) -> AudioStreamWAV:
	var rate := 22050
	var n := int(length * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := clampf(f.call(float(i) / rate), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

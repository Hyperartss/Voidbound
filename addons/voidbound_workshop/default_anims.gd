@tool
extends RefCounted
## Builds a "default" clip for every game state from the game's built-in
## (procedural) motion, with hand shapes, so there's a starting point to edit
## instead of a blank timeline. Saved as res://chapters/base/anims/default_<state>.tres.
## They're not used in game until you assign them to a character (USE IN GAME).

const Lib := preload("res://addons/voidbound_workshop/lib.gd")

const DIR := "res://chapters/base/anims"
const FPS := 30.0

## pose: procedural pose · speed: m/s it's made for · kind: cycle / static / breathe / work / swing
## hands: [left, right] hand shapes
const SPECS := {
	"idle": {"pose": "idle", "speed": 0.0, "kind": "breathe", "hands": ["relaxed", "relaxed"]},
	"move": {"pose": "move", "speed": 2.3, "kind": "cycle", "hands": ["relaxed", "relaxed"]},
	"run": {"pose": "move", "speed": 4.5, "kind": "cycle", "hands": ["grip", "grip"]},
	"crouch": {"pose": "crouch", "speed": 0.0, "kind": "breathe", "hands": ["relaxed", "relaxed"]},
	"crouch_move": {"pose": "crouch", "speed": 1.1, "kind": "cycle", "hands": ["relaxed", "relaxed"]},
	"work": {"pose": "work", "speed": 0.0, "kind": "work", "hands": ["grip", "grip"]},
	"downed": {"pose": "downed", "speed": 0.5, "kind": "cycle", "hands": ["claw", "claw"]},
	"carried": {"pose": "carried", "speed": 0.0, "kind": "breathe", "hands": ["open", "open"]},
	"hooked": {"pose": "hooked", "speed": 0.0, "kind": "breathe", "hands": ["grip", "grip"]},
	"carry": {"pose": "carry", "speed": 3.0, "kind": "cycle", "hands": ["grip", "relaxed"]},
	"swing": {"pose": "idle", "speed": 0.0, "kind": "swing", "hands": ["relaxed", "fist"]},
	"stunned": {"pose": "stunned", "speed": 0.0, "kind": "breathe", "hands": ["claw", "claw"]},
}


static func path_of(state: String) -> String:
	return DIR.path_join("default_%s.tres" % state)


static func missing() -> bool:
	for st in SPECS:
		if not FileAccess.file_exists(path_of(st)):
			return true
	return false


## Write the default clips. overwrite = false keeps ones that already exist
## (so your edits survive). Returns how many were written.
static func make_all(overwrite := false) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var n := 0
	for st in SPECS:
		var p := path_of(st)
		if FileAccess.file_exists(p) and not overwrite:
			continue
		var c := build(st)
		var real: AnimClip = c
		if FileAccess.file_exists(p):
			var old = load(p)
			if old is AnimClip:
				(old as AnimClip).from_dict(c.to_dict())
				real = old
		if Lib.save(real, p) == OK:
			n += 1
	return n


static func build(state: String) -> AnimClip:
	var spec: Dictionary = SPECS[state]
	var c := AnimClip.new()
	c.id = "default_" + state
	c.display_name = "Default " + state.replace("_", " ")
	var p: String = spec.pose
	var speed: float = spec.speed
	var hands: Array = spec.hands
	var stride := clampf(speed / 4.0, 0.0, 1.6)
	match str(spec.kind):
		"cycle":
			# one full walk cycle, matched to the speed it was made for
			var rate: float = (4.0 + speed * 1.9) * (0.6 if p == "downed" else 1.0)
			c.length = maxf(snappedf(TAU / rate, 1.0 / FPS), 2.0 / FPS)
			c.loop = true
			c.speed_ref = speed
			var n := 8
			for i in n:
				var tt := c.length * i / n
				var a := CharacterRig.procedural_angles(p, TAU * i / n, stride)
				c.set_key(snappedf(tt, 1.0 / FPS), _pose(a, hands), "smooth")
		"work":
			# hands working back and forth (the procedural one follows the clock)
			c.length = 0.8
			c.loop = true
			var n2 := 6
			for i in n2:
				var tt2 := c.length * i / n2
				var a2 := CharacterRig.procedural_angles(p, 0.0, 0.0, 0.0, 0.0)
				a2.l_arm_fwd = 60.0 + sin(TAU * i / n2) * 10.0
				a2.r_arm_fwd = 60.0 + cos(TAU * i / n2) * 10.0
				c.set_key(snappedf(tt2, 1.0 / FPS), _pose(a2, hands), "smooth")
		"swing":
			# the killer's attack: wind-up and strike, played once
			c.length = 0.45
			c.loop = false
			var n3 := 6
			for i in n3:
				var sw := 0.45 * (1.0 - float(i) / (n3 - 1))
				var a3 := CharacterRig.procedural_angles(p, 0.0, 0.0, sw)
				c.set_key(snappedf(0.45 * i / (n3 - 1), 1.0 / FPS), _pose(a3, hands), "ease")
		_:
			# a held pose that breathes a little
			c.length = 2.0
			c.loop = true
			var a4 := CharacterRig.procedural_angles(p, 0.0, 0.0)
			c.set_key(0.0, _pose(a4, hands), "smooth")
			var b := a4.duplicate()
			b.lean = float(b.lean) + 1.5
			b.l_arm_down = float(b.l_arm_down) - 2.0
			b.r_arm_down = float(b.r_arm_down) - 2.0
			b.drop = float(b.drop) + 0.004
			c.set_key(1.0, _pose(b, hands), "smooth")
	return c


static func _pose(a: Dictionary, hands: Array) -> Dictionary:
	var p := CharacterRig.angles_to_pose(a, 1.8)
	p.merge(AnimClip.hand_pose(str(hands[0]), "l"), true)
	p.merge(AnimClip.hand_pose(str(hands[1]), "r"), true)
	return p

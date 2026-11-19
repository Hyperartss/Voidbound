@tool
class_name ObjectStyle
extends Resource
## How one kind of gameplay object looks: its model, where the model sits, and
## its animations. Made in the Workshop's OBJECTS tab and saved as
## res://library/objects/<kind>.tres. No file = the built-in look.
##
## Only the look changes. Where players bump into it, where they stand to use
## it and how long things take stay the game's own (the tab shows those shapes
## so the model can be lined up with them).
##
## anims: slot -> {
##   "clip":   name of an animation in the model's own AnimationPlayer ("" = keys made here)
##   "length": seconds
##   "tracks": [{"node": path from the model's root ("." = the root),
##               "keys": [[time, position, rotation (degrees), scale], ...]}]
## }
## A slot is one of three sorts (see KINDS):
##   amount  the game says how far along it is (a door 0 = shut .. 1 = open)
##   loop    plays over and over while something is going on (a generator being repaired)
##   hold    plays once to the end and stays there while something is so (a finished
##           generator), and back to the start when it stops

const DIR := "res://library/objects"

## kind -> name, what it is, its animation slots [slot, sort, when it plays]
const KINDS := {
	"generator": {"name": "Generator", "about": "Survivors repair it; five power the exit gates.",
		"anims": [["repairing", "loop", "while someone is repairing it"],
			["done", "hold", "once it's repaired"],
			["kicked", "hold", "while it's blocked after the killer kicked it"]]},
	"hook": {"name": "Hook", "about": "The killer hangs carried survivors on it.",
		"anims": [["occupied", "loop", "while a survivor hangs on it"]]},
	"exit_gate": {"name": "Exit gate", "about": "Powered once the generators are done; hold the switch to open it.",
		"anims": [["open", "amount", "the door opening (0 shut, 1 open)"],
			["powered", "hold", "once the gates have power"]]},
	"pallet": {"name": "Pallet", "about": "Thrown down in a gap; stuns the killer, who has to break it.",
		"anims": [["fall", "amount", "falling over (0 standing, 1 down)"]]},
	"window": {"name": "Window", "about": "Vaulted by survivors, climbed through slowly by the killer.", "anims": []},
	"locker": {"name": "Locker", "about": "Survivors hide inside; the killer can pull them out.",
		"anims": [["door", "amount", "the door (0 shut, 1 open)"]]},
	"chest": {"name": "Chest", "about": "Searched once for a random chip.",
		"anims": [["lid", "amount", "the lid (0 shut, 1 open)"]]},
	"totem": {"name": "Totem", "about": "Survivors cleanse it; killer tonics hear about it.",
		"anims": [["lit", "loop", "while it's still lit"]]},
	"hatch": {"name": "Hatch", "about": "Opens for the last survivor; the killer can slam it shut.",
		"anims": [["open", "amount", "the lid (0 shut, 1 open)"]]},
}

## The game's own solid shapes for each kind, in its frame (faces -Z):
## [size, centre]. Shown in the OBJECTS tab, never changed by a style.
const SOLIDS := {
	"generator": [[Vector3(1.35, 1.2, 1.0), Vector3(0, 0.6, 0)]],
	"hook": [[Vector3(0.5, 3.4, 0.5), Vector3(0, 1.7, 0)]],
	"exit_gate": [[Vector3(0.5, 3.6, 0.6), Vector3(-1.75, 1.8, 0)], [Vector3(0.5, 3.6, 0.6), Vector3(1.75, 1.8, 0)],
		[Vector3(4.0, 0.6, 0.6), Vector3(0, 3.3, 0)], [Vector3(3.0, 3.0, 0.25), Vector3(0, 1.5, 0)],
		[Vector3(0.3, 3.6, 3.0), Vector3(-1.75, 1.8, 1.8)], [Vector3(0.3, 3.6, 3.0), Vector3(1.75, 1.8, 1.8)]],
	"pallet": [[Vector3(2.3, 1.1, 0.3), Vector3(0, 0.55, 0)]],
	"window": [[Vector3(1.7, 0.95, 0.35), Vector3(0, 0.475, 0)], [Vector3(0.2, 2.5, 0.38), Vector3(-0.95, 1.25, 0)],
		[Vector3(0.2, 2.5, 0.38), Vector3(0.95, 1.25, 0)], [Vector3(2.1, 0.25, 0.38), Vector3(0, 2.45, 0)]],
	"locker": [[Vector3(1.0, 2.1, 0.7), Vector3(0, 1.05, 0)]],
	"chest": [[Vector3(1.1, 0.64, 0.65), Vector3(0, 0.32, 0)]],
	"totem": [],
	"hatch": [],
}

@export var kind := ""
## The model (null = the built-in look).
@export var model: PackedScene
## Where the model sits in the object's frame (it faces -Z, like the map marker's arrow).
@export var model_offset := Vector3.ZERO
@export var model_rotation := Vector3.ZERO      # degrees
@export var model_scale := Vector3.ONE
## Hide the built-in look when there's a model (lights and indicator bulbs stay).
@export var hide_builtin := true
@export var anims := {}

static var _cache := {}


static func path_for(k: String) -> String:
	return DIR.path_join(k + ".tres")


## The saved style for `k`, or null (built-in look). Cached for the match.
static func for_kind(k: String) -> ObjectStyle:
	if _cache.has(k):
		return _cache[k]
	var st: ObjectStyle = null
	var p := path_for(k)
	if ResourceLoader.exists(p):
		st = load(p) as ObjectStyle
	_cache[k] = st
	return st


static func forget_cache() -> void:
	_cache.clear()


static func slot_sort(k: String, slot: String) -> String:
	for a in KINDS.get(k, {}).get("anims", []):
		if a[0] == slot:
			return a[1]
	return "amount"


func model_transform() -> Transform3D:
	var b := Basis.from_euler(model_rotation * (PI / 180.0)).scaled_local(model_scale)
	return Transform3D(b, model_offset)


func anim(slot: String) -> Dictionary:
	return anims.get(slot, {})


func length_of(slot: String) -> float:
	return maxf(0.05, float(anim(slot).get("length", 1.0)))


## Pose of one track at time t: [position, rotation (degrees), scale], or [] without keys.
static func sample_track(keys: Array, t: float) -> Array:
	if keys.is_empty():
		return []
	if t <= float(keys[0][0]) or keys.size() == 1:
		return [keys[0][1], keys[0][2], keys[0][3]]
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= float(b[0]):
			var a: Array = keys[i - 1]
			var span := maxf(0.0001, float(b[0]) - float(a[0]))
			var w := smoothstep(0.0, 1.0, (t - float(a[0])) / span)
			return [(a[1] as Vector3).lerp(b[1], w), _lerp_deg(a[2], b[2], w), (a[3] as Vector3).lerp(b[3], w)]
	var last: Array = keys[keys.size() - 1]
	return [last[1], last[2], last[3]]


static func _lerp_deg(a: Vector3, b: Vector3, w: float) -> Vector3:
	return Vector3(lerpf(a.x, b.x, w), lerpf(a.y, b.y, w), lerpf(a.z, b.z, w))


static func pose_xf(pose: Array) -> Transform3D:
	return Transform3D(Basis.from_euler((pose[1] as Vector3) * (PI / 180.0)).scaled_local(pose[2]), pose[0])

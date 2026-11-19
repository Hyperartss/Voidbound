@tool
class_name ObjectLook
extends Node3D
## Puts an ObjectStyle's model on a gameplay object and plays its animations.
## The object tells it how things stand each frame (set_amount / set_on); this
## only moves the picture, never the rules or the collision.
## Also used by the Workshop's OBJECTS tab to preview a style.

var style: ObjectStyle
var model: Node3D
var _player: AnimationPlayer
var _rest := {}          # node -> its Transform3D as modelled
var _nodes := {}         # node path -> Node3D (cached)
var _amount := {}        # slot -> 0..1   (amount slots)
var _on := {}            # slot -> bool   (loop / hold slots)
var _t := {}             # slot -> seconds (loop / hold slots)
var _clip_playing := ""


## Give `owner` the style saved for `kind`, hiding its built-in look (`builtin`:
## the nodes to hide). Returns null when there's no style (or no model in it).
static func attach(owner: Node3D, kind: String, builtin: Array) -> ObjectLook:
	var st := ObjectStyle.for_kind(kind)
	if st == null or st.model == null:
		return null
	var look := ObjectLook.new()
	look.name = "Look"
	owner.add_child(look)
	look.use(st)
	if st.hide_builtin:
		for n in builtin:
			if is_instance_valid(n) and n is Node3D:
				(n as Node3D).visible = false
	return look


## (Re)build from a style.
func use(st: ObjectStyle) -> void:
	style = st
	if model:
		model.queue_free()
		model = null
	_rest.clear()
	_nodes.clear()
	_player = null
	_clip_playing = ""
	if st == null or st.model == null:
		return
	model = st.model.instantiate() as Node3D
	if model == null:
		return
	add_child(model)
	model.transform = st.model_transform()
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_player = aps[0]
	_record_rest(model)


func _record_rest(n: Node) -> void:
	if n is Node3D:
		_rest[n] = (n as Node3D).transform
	for c in n.get_children():
		_record_rest(c)


func part(path: String) -> Node3D:
	if model == null:
		return null
	if _nodes.has(path):
		return _nodes[path]
	var n: Node3D = model if path == "." or path == "" else model.get_node_or_null(NodePath(path)) as Node3D
	_nodes[path] = n
	return n


## The model's own animations (from its AnimationPlayer).
func model_clips() -> PackedStringArray:
	var out := PackedStringArray()
	if _player:
		for a in _player.get_animation_list():
			if a != "RESET":
				out.append(a)
	return out


func set_amount(slot: String, v: float) -> void:
	_amount[slot] = clampf(v, 0.0, 1.0)


func set_on(slot: String, on: bool) -> void:
	_on[slot] = on


func _process(delta: float) -> void:
	if style == null or model == null:
		return
	for slot in style.anims:
		var sort := ObjectStyle.slot_sort(style.kind, slot)
		var length := style.length_of(slot)
		var t := 0.0
		match sort:
			"amount":
				if not _amount.has(slot):
					continue
				t = float(_amount[slot]) * length
			"loop":
				if not _on.get(slot, false):
					if _t.get(slot, 0.0) != 0.0:
						_t[slot] = 0.0
						show_pose(slot, 0.0)
					continue
				t = fmod(float(_t.get(slot, 0.0)) + delta, length)
				_t[slot] = t
			"hold":
				var goal := length if _on.get(slot, false) else 0.0
				var cur := float(_t.get(slot, 0.0))
				if is_equal_approx(cur, goal) and _t.has(slot):
					continue
				t = move_toward(cur, goal, delta)
				_t[slot] = t
		show_pose(slot, t)


## Put the model in `slot`'s pose at time t (the Workshop scrubs with this too).
func show_pose(slot: String, t: float) -> void:
	if style == null or model == null:
		return
	var a := style.anim(slot)
	if a.is_empty():
		return
	var clip := str(a.get("clip", ""))
	if clip != "":
		if _player and _player.has_animation(clip):
			if _clip_playing != clip:
				_clip_playing = clip
				_player.play(clip)
			_player.speed_scale = 0.0
			var anim_len := _player.get_animation(clip).length
			_player.seek(clampf(t / style.length_of(slot), 0.0, 1.0) * anim_len, true)
		return
	for tr in a.get("tracks", []):
		var n := part(str(tr.get("node", ".")))
		if n == null:
			continue
		var pose := ObjectStyle.sample_track(tr.get("keys", []), t)
		if pose.is_empty():
			continue
		n.transform = ObjectStyle.pose_xf(pose)


## Back to how it was modelled.
func reset_pose() -> void:
	for n in _rest:
		if is_instance_valid(n):
			n.transform = _rest[n]
	if model and style:
		model.transform = style.model_transform()
	_t.clear()

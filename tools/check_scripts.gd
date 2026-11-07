extends SceneTree
## Loads every script so parse errors show up with file + line.
func _init():
	var n := 0
	for f in _walk("res://"):
		var s = load(f)
		n += 1
		if s == null or (s is GDScript and not s.can_instantiate() and not f.contains("/tools/")):
			print("PROBLEM ", f)
	print("checked ", n)
	quit()
func _walk(d: String) -> Array:
	var out := []
	if d.begins_with("res://.godot") or d.begins_with("res://refrence") or d.begins_with("res://assets") or d.begins_with("res://addons"):
		return out
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gd"):
			out.append(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		out.append_array(_walk(d.path_join(sub)))
	return out

extends Node
## Autoload "Catalog". Finds every chapter in res://chapters/<folder>/chapter.tres
## and every card resource inside those folders. Folders starting with "_"
## (like _template) are ignored.

const ROOT := "res://chapters"

var chapters: Array = []        # ChapterData, sorted by order
var killers: Array = []         # KillerData
var survivors: Array = []       # SurvivorData
var perks: Array = []           # PerkData
var items: Array = []           # ItemData
var skins: Array = []           # SkinData
var map_list: Array = []        # MapData
var _by_id := {}                # "kind:id" -> resource
var _chapter_of := {}           # resource -> ChapterData


func _ready() -> void:
	reload()


func reload() -> void:
	chapters.clear()
	killers.clear()
	survivors.clear()
	perks.clear()
	items.clear()
	skins.clear()
	map_list.clear()
	_by_id.clear()
	_chapter_of.clear()
	for sub in DirAccess.get_directories_at(ROOT):
		if sub.begins_with("_") or sub.begins_with("."):
			continue
		_load_chapter(ROOT + "/" + sub)
	chapters.sort_custom(func(a, b): return a.order < b.order)
	for list in [killers, survivors, perks, items, skins, map_list]:
		list.sort_custom(func(a, b): return _sort_key(a) < _sort_key(b))
	print("[Catalog] %d chapters · %d killers · %d survivors · %d perks · %d items · %d skins · %d maps" % [
		chapters.size(), killers.size(), survivors.size(), perks.size(), items.size(), skins.size(), map_list.size()])


func _sort_key(r: Resource) -> String:
	var ch: ChapterData = _chapter_of.get(r)
	return "%04d_%s" % [ch.order if ch else 9999, r.display_name]


func _load_chapter(path: String) -> void:
	var ch_path := path + "/chapter.tres"
	if not ResourceLoader.exists(ch_path):
		push_warning("[Catalog] %s has no chapter.tres, skipped" % path)
		return
	var ch = load(ch_path)
	if not (ch is ChapterData) or not ch.enabled:
		return
	chapters.append(ch)
	for f in _list_resources(path):
		if f.get_file() == "chapter.tres":
			continue
		var r = load(f)
		if r == null:
			continue
		var kind := kind_of(r)
		if kind == "":
			continue
		if r.id == "":
			push_warning("[Catalog] %s has no id, skipped" % f)
			continue
		if _by_id.has(kind + ":" + r.id):
			push_warning("[Catalog] duplicate %s id '%s' in %s" % [kind, r.id, f])
			continue
		_by_id[kind + ":" + r.id] = r
		_chapter_of[r] = ch
		match kind:
			"killer":
				killers.append(r)
			"survivor":
				survivors.append(r)
			"perk":
				perks.append(r)
			"item":
				items.append(r)
			"skin":
				skins.append(r)
			"map":
				map_list.append(r)


func _list_resources(path: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(path):
		# exported builds rename text resources to *.tres.remap
		var name := f.trim_suffix(".remap")
		if name.ends_with(".tres") or name.ends_with(".res"):
			if not out.has(path + "/" + name):
				out.append(path + "/" + name)
	for d in DirAccess.get_directories_at(path):
		out.append_array(_list_resources(path + "/" + d))
	return out


static func kind_of(r) -> String:
	if r is KillerData:
		return "killer"
	if r is SurvivorData:
		return "survivor"
	if r is PerkData:
		return "perk"
	if r is ItemData:
		return "item"
	if r is SkinData:
		return "skin"
	if r is MapData:
		return "map" if r.enabled and r.scene else ""
	return ""


# ---------------------------------------------------------------- lookups
func get_res(kind: String, id: String) -> Resource:
	return _by_id.get(kind + ":" + id)


func character(id: String) -> CharacterData:
	var r = get_res("killer", id)
	return r if r else get_res("survivor", id)


func chapter_of(r: Resource) -> ChapterData:
	return _chapter_of.get(r)


func characters(role: int) -> Array:
	return killers if role == CharacterData.Role.KILLER else survivors


func perks_for(role: int) -> Array:
	return perks.filter(func(p): return p.can_equip(role))


func skins_for(character_id: String) -> Array:
	return skins.filter(func(s): return s.character_id == character_id)


func default_skin(character_id: String) -> SkinData:
	for s in skins_for(character_id):
		if s.is_default:
			return s
	return null


func maps() -> Array:
	return map_list


func map(id: String) -> MapData:
	return get_res("map", id)

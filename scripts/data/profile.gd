extends Node
## Autoload "Profile": currencies, owned cards and both loadouts, saved to
## user://voidbound_profile.json. Same shape as the Unity PlayerInventory +
## PlayerLoadout so the two stay easy to compare.

signal changed

const PATH := "user://voidbound_profile.json"
const PERK_SLOTS := 4

var bloodpoints := 30000
var shards := 500
var owned := {"killer": [], "survivor": [], "perk": [], "item": [], "skin": []}
var loadouts := {
	"killer": {"character": "", "skin": "", "item": "", "perks": ["", "", "", ""]},
	"survivor": {"character": "", "skin": "", "item": "", "perks": ["", "", "", ""]},
}
var stats := {"matches": 0, "escapes": 0, "kills": 0, "bets_won": 0, "bets_lost": 0}
var player_name := ""
var last_ip := "127.0.0.1"


func _ready() -> void:
	load_profile()
	validate()
	if player_name != "":
		Game.player_name = player_name


# ---------------------------------------------------------------- ownership
func owns(r: Resource) -> bool:
	if r == null:
		return false
	if r.is_free:
		return true
	return owned.get(Catalog.kind_of(r), []).has(r.id)


func can_afford(r: Resource) -> bool:
	return bloodpoints >= r.bloodpoint_cost and shards >= r.shard_cost


## Buy at list price, or pass a (discounted) price.
func buy(r: Resource, bp := -1, sh := -1) -> bool:
	if bp < 0:
		bp = r.bloodpoint_cost
	if sh < 0:
		sh = r.shard_cost
	if owns(r) or bloodpoints < bp or shards < sh:
		return false
	bloodpoints -= bp
	shards -= sh
	owned[Catalog.kind_of(r)].append(r.id)
	save()
	changed.emit()
	return true


func add_currency(bp: int, sh := 0) -> void:
	bloodpoints = maxi(0, bloodpoints + bp)
	shards = maxi(0, shards + sh)
	save()
	changed.emit()


# ---------------------------------------------------------------- loadouts
func role_key(role: int) -> String:
	return "killer" if role == CharacterData.Role.KILLER else "survivor"


func loadout(role: int) -> Dictionary:
	return loadouts[role_key(role)]


func equip_character(role: int, id: String) -> void:
	var lo := loadout(role)
	if lo.character != id:
		lo.character = id
		var sk := Catalog.default_skin(id)
		lo.skin = sk.id if sk else ""
	_commit()


func equip_skin(role: int, id: String) -> void:
	loadout(role).skin = id
	_commit()


func equip_item(role: int, id: String) -> void:
	loadout(role).item = id
	_commit()


func equip_perk(role: int, slot: int, id: String) -> void:
	var p: Array = loadout(role).perks
	# a perk can only be in one slot
	for i in p.size():
		if p[i] == id:
			p[i] = ""
	if slot >= 0 and slot < p.size():
		p[slot] = id
	_commit()


func toggle_perk(role: int, id: String) -> void:
	var p: Array = loadout(role).perks
	if p.has(id):
		p[p.find(id)] = ""
	elif p.has(""):
		p[p.find("")] = id
	_commit()


func _commit() -> void:
	save()
	changed.emit()


## Resolve a loadout into resources the match can use.
func resolved(role: int) -> Dictionary:
	var lo := loadout(role)
	var perks := []
	for id in lo.perks:
		var p = Catalog.get_res("perk", id)
		if p:
			perks.append(p)
	return {
		"character": Catalog.character(lo.character),
		"skin": Catalog.get_res("skin", lo.skin),
		"item": Catalog.get_res("item", lo.item) if role == CharacterData.Role.SURVIVOR else null,
		"perks": perks,
	}


## Drop anything no longer owned / no longer in the catalog (e.g. a removed chapter).
func validate() -> void:
	for role in [CharacterData.Role.KILLER, CharacterData.Role.SURVIVOR]:
		var lo := loadout(role)
		var ch = Catalog.character(lo.character)
		if ch == null or not owns(ch) or ch.role != role:
			lo.character = ""
			for c in Catalog.characters(role):
				if owns(c):
					lo.character = c.id
					break
			lo.skin = ""
		var sk = Catalog.get_res("skin", lo.skin)
		if sk == null or not owns(sk) or sk.character_id != lo.character:
			var d := Catalog.default_skin(lo.character)
			lo.skin = d.id if d else ""
		var it = Catalog.get_res("item", lo.item)
		if it == null or not owns(it):
			lo.item = ""
		var ps: Array = lo.perks
		ps.resize(PERK_SLOTS)
		for i in PERK_SLOTS:
			var p = Catalog.get_res("perk", str(ps[i]) if ps[i] != null else "")
			if p == null or not owns(p) or not p.can_equip(role):
				ps[i] = ""
	save()


# ---------------------------------------------------------------- persistence
func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"bloodpoints": bloodpoints, "shards": shards, "owned": owned,
		"loadouts": loadouts, "stats": stats, "name": player_name, "last_ip": last_ip,
	}, "\t"))


func load_profile() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	bloodpoints = int(data.get("bloodpoints", bloodpoints))
	shards = int(data.get("shards", shards))
	var o: Dictionary = data.get("owned", {})
	for k in owned:
		owned[k] = Array(o.get(k, []))
	var l: Dictionary = data.get("loadouts", {})
	for k in loadouts:
		if l.has(k):
			for field in loadouts[k]:
				if l[k].has(field):
					loadouts[k][field] = l[k][field]
	player_name = str(data.get("name", ""))
	last_ip = str(data.get("last_ip", last_ip))
	var st: Dictionary = data.get("stats", {})
	for k in stats:
		stats[k] = int(st.get(k, stats[k]))


func reset() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	bloodpoints = 30000
	shards = 500
	for k in owned:
		owned[k] = []
	for k in loadouts:
		loadouts[k] = {"character": "", "skin": "", "item": "", "perks": ["", "", "", ""]}
	validate()
	changed.emit()

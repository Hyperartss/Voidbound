extends Node
## Global rules, tuning and helpers (autoload "Game").
## Numbers come from the Unity project (GeneratorController, HookController,
## ExitGate, SurvivorController, KillerController) so the match plays the
## way it was designed there.

enum Role { KILLER, SURVIVOR, SPECTATE }

# physics layers
const L_WORLD := 1
const L_SURVIVOR := 2
const L_KILLER := 4

const N_WATCHERS := "The Watchers"

# --- round / Outcome Memories clock ---
const PREP_TIME := 5.0              # killer is frozen while survivors scatter
const ROUND_TIME := 420.0           # 7:00 on the clock
const GATES_FORCED_AT := 80.0       # at 1:20 left the gates get power no matter what
const GEN_TIME_BONUS := 20.0        # each finished generator takes 20s off the clock
const COLLAPSE_ESCAPE_TIME := 1.0   # seconds standing in an open gate to escape

# --- generators (GeneratorController.cs) ---
const GENS_ON_MAP := 7
const GENS_REQUIRED := 5            # GameManager.generatorsNeededToEscape
const GEN_REPAIR_TIME := 80.0       # seconds for one survivor
const GEN_COOP_BONUS := 0.15        # +15% per extra survivor on the same generator
const GEN_REGRESS := 0.25           # % lost per second while nobody repairs it
const GEN_KICK := 10.0              # % lost on a killer kick
const GEN_KICK_BLOCK := 15.0        # seconds it can't be repaired after a kick

# --- hooks (HookController.cs) ---
const HOOK_STAGE1_TIME := 60.0      # first hook: 60s before the struggle stage
const HOOK_SACRIFICE_RATE := 4.0    # % per second in the struggle stage (25s)
const HOOK_STRUGGLE_CHANCE := 4.0   # % chance per Space press to pull yourself off (struggle stage)
const UNHOOK_TIME := 2.5

# --- exit gates (ExitGate.cs) ---
const GATE_OPEN_TIME := 20.0
const GATE_RAISE := 4.0

# --- survivors (SurvivorController.cs) ---
const HEAL_TIME := 16.0
const RECOVER_TIME := 16.0          # picking a downed teammate up
const BLEEDOUT_TIME := 240.0
const CRAWL_SPEED := 0.7
const WIGGLE_TIME := 16.0           # bots; players alternate A / D
const WIGGLE_PER_PRESS := 0.035
const HIT_BOOST := 1.5              # speed burst after being hit
const HIT_BOOST_TIME := 2.0

# --- killer (KillerController.cs) ---
const ATTACK_WINDUP := 0.2
const ATTACK_SWING := 0.25
const ATTACK_LUNGE_MULT := 1.35
const ATTACK_MISS_COOLDOWN := 1.4
const ATTACK_RECOVER_SPEED := 0.5   # speed while recovering from a swing
const PICKUP_TIME := 1.2
const HOOK_TIME := 1.0
const KICK_TIME := 1.8
const WIGGLE_STUN := 3.0
const KILLER_SIGHT := 30.0          # how far bots can spot a survivor

# --- map objects (DBD) ---
const PALLET_DROP_TIME := 0.15      # hold E in a pallet's gap to throw it down
const PALLET_STUN := 2.0            # a killer under a falling pallet is stunned this long
const PALLET_BREAK_TIME := 2.6      # killer: smash a dropped pallet
const VAULT_FAST := 0.5             # survivor vaulting while sprinting (loud)
const VAULT_SLOW := 0.95            # survivor vaulting from a walk
const KILLER_VAULT_TIME := 1.7      # killers can climb through windows, slowly (not pallets)
const LOCKER_ENTER_TIME := 0.8
const LOCKER_EXIT_TIME := 0.6
const LOCKER_SEARCH_TIME := 1.2     # killer: open a locker (grabs whoever is inside)
const CHEST_TIME := 8.0             # survivor: search a chest for a chip
const TOTEM_TIME := 14.0            # survivor: cleanse a totem
const HATCH_JUMP_TIME := 1.0
const HATCH_CLOSE_TIME := 2.0       # killer: slam the hatch (the exit gates get power)
const CHESTS_ON_MAP := 3            # each match picks this many of the chest spots
const TOTEMS_ON_MAP := 5            # ... and this many totem spots, and 1 hatch spot
const GEN_SPACING := 16.0           # random generators try to stay this far apart

# --- chase / bloodlust ---
# Survivors outrun the killer (even injured), so a long chase slowly tips
# toward the killer: every BLOODLUST_TIER_TIME of unbroken chase adds a tier.
# Landing a hit, getting stunned, picking someone up or losing the chase resets it.
const CHASE_RANGE := 24.0           # a survivor this close and in view starts / keeps a chase
const CHASE_LOSE_TIME := 4.0        # chase ends after this long without seeing anyone
const BLOODLUST_TIER_TIME := 10.0   # seconds of chase per tier
const BLOODLUST_STEP := 0.05        # +5% killer speed per tier
const BLOODLUST_MAX_TIER := 3

# --- bloodpoints ---
const BP_BASE := 1500
const BP_PER_REPAIR := 6000         # per whole generator's worth of repair
const BP_RESCUE := 1500
const BP_HEAL := 700
const BP_ESCAPE := 4000
const BP_GATE := 1000
const BP_HIT := 400
const BP_HOOK := 1500
const BP_KILL := 2500
const BP_CHEST := 750
const BP_TOTEM := 1000
const BP_PALLET_STUN := 1000
const BP_BREAK := 300

var current_match = null
## Debug: force which killer the bots use (--killer=<id>).
var force_killer := ""
var mouse_sensitivity := 0.0025
## Text name shown to other players.
var player_name := "Player"


func _ready() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_C)
	_key("crouch", KEY_CTRL)
	_key("interact", KEY_E)
	_key("struggle", KEY_SPACE)
	_key("ability", KEY_Q)
	_key("item", KEY_F)
	_key("pause", KEY_ESCAPE)
	_key("scoreboard", KEY_TAB)
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("item", MOUSE_BUTTON_RIGHT)
	var n := OS.get_environment("USER")
	if n == "":
		n = OS.get_environment("USERNAME")
	if n != "":
		player_name = n.capitalize()


func _key(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


static func hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func make_mat(color: Color, emission := 0.0, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


static func label3d(text: String, size: int, color: Color, outline := 8) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = outline
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	return l


static func aura_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.albedo_color = Color(color.r, color.g, color.b, 0.55)
	m.render_priority = 10
	return m


static func format_time(t: float) -> String:
	var s := int(ceil(maxf(t, 0.0)))
	return "%d:%02d" % [s / 60, s % 60]

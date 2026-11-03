# Making a new chapter

A chapter is one folder in `res://chapters/`. The game finds it by itself: the lobby, the bar,
the bots and the matches all pick up its cards and maps. You never edit engine code.

This `_template` folder is ignored (folders starting with `_` are skipped). Copy it to start.

## 1. Copy the template
Duplicate `_template` in Godot's FileSystem dock, e.g. to `chapters/silenthill/`.
The `.tres` files point at scripts inside `_template`: open each one and re-pick the script, or
search-replace `res://chapters/_template/` with your folder.

## 2. `chapter.tres`
`id` (unique, never change it later), `display_name`, `order` (Bases 0, RE2 10, Ultrakill 20),
`deck_color` and `suit` (card trim / corner).

## 3. Cards
Right-click → **New Resource** and pick a type. Put it anywhere in your chapter folder.

| Type | Fields (same as the Unity ScriptableObjects) |
|---|---|
| **KillerData** | id, display_name, description, card_art (700×700), portrait, model_scene, move_speed, carry_speed_mult, terror_radius, attack_range, attack_angle, attack_cooldown, hook_range, camera_position, field_of_view, power_name/description, *power_script* (optional) |
| **SurvivorData** | id, display_name, description, card_art, portrait, model_scene, walk/sprint/crouch_speed, injured_speed_mult, repair/heal/unhook_speed_mult, hurt_sound, sacrifice_sound, *ability_script* (optional) |
| **PerkData** | id, display_name, description, role (KILLER / SURVIVOR / BOTH), icon (256×256), owner_character, *effect_script* (leave empty = W.I.P card) |
| **ItemData** | id, display_name, description, category, icon or token_color, max_charges, *effect_script* |
| **SkinData** | id, character_id, card_art and/or model_scene. Give every character one skin with **is_default** on. |
| **MapData** | id, display_name, scene (see Maps) |

Store fields on every card: `bloodpoint_cost`, `shard_cost`, `is_free`.

## 4. Scripts (all optional)
Each extends a base class in `scripts/powers/` that documents its hooks. They run on the host.
- `KillerPower`: `primary()` (Q), `speed_mult()`, `accept_stun()`, `on_hit()`, `ai_use()`
- `SurvivorAbility`: `use()` (Q), `speed_mult()`, `ai_use()`
- `PerkEffect`: `speed_mult()`, `repair_mult()`, `heal_mult()`, `action_speed_mult()`, `stun_mult()`, `grunt_volume()`, `on_event()`
- `ItemEffect`: `use(delta)` while held, `on_repair(delta)`, `ai_wants_use()`

## 5. Models
Drop an `.fbx` / `.glb` in your chapter and set it as `model_scene`. Feet at y = 0, facing +Z (Unity /
Mixamo default), about the right height (Hunk is 1.8 m, Mr. X 2.6 m). Humanoid skeletons with the
usual bone names ("Left arm", "LeftUpLeg", "mixamorig:…") are animated automatically.

## 6. Maps
1. Import your map model into the chapter folder.
2. New scene (root `Node3D`) with these children:
   - `Model` – your map model (collision is made from its meshes at runtime)
   - `Navigation` – a **NavigationRegion3D**; give it a new NavigationMesh (agent radius 0.45,
     height 1.8, max climb 0.5, cell size/height 0.25) and press **Bake NavigationMesh**
   - `Markers` – `Marker3D` nodes in these groups (Node → Groups):

| Group | How many |
|---|---|
| `spot_survivor` | 4 survivor spawns |
| `spot_killer` | 1 killer spawn |
| `spot_generator` | 7+ (7 are used) |
| `spot_hook` | 4+ |
| `spot_gate` | 2 exit gates (the doorway faces the marker's −Z, the way out is behind it) |

   Shortcut: place just one generator / hook / gate, add empty extra markers, then run
   `godot --headless -s tools/place_spots.gd -- res://chapters/<yours>/maps/<map>.tscn`
   to spread the rest over reachable floor.
3. Add a **MapData** resource pointing at the scene. It shows up in the host's map list.

## 7. Test
```
godot --headless --fixed-fps 60 -- --autotest --map=my_map --killer=my_killer
```
runs a full bot match and prints the feed and the result.

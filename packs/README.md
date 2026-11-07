# Content packs

A content pack is a deck of your own stuff — characters, skins, perks, items, animations and maps —
made in the game's **Workshop** (the WORKSHOP button in the casino's top bar, or run the game with
`-- --workshop`). Each pack is one folder here:

```
packs/<id>/pack.json     deck info + every card and map (plain JSON, safe to edit by hand)
packs/<id>/models/       character / skin models (.glb .gltf .fbx)
packs/<id>/art/          card art, portraits, perk and item icons
packs/<id>/audio/        sounds (.wav .ogg .mp3)
packs/<id>/anims/        animation clips, one .json per clip
packs/<id>/maps/         map models, props, baked navigation (*_nav.res), map pictures
packs/<id>/scripts/      optional .gd effects for perks, items, powers and abilities
```

The game loads every pack when it starts (and the Workshop reloads them whenever you save), so the
cards show up in LOADOUT and THE BAR, bots use them, and pack maps appear in the host's map list —
exactly like the built-in chapters. Nothing in `chapters/` or `scripts/` is touched.

## Where packs live

| Running | Folder |
|---|---|
| From the Godot editor | `<project>/packs/` (this folder — commit it with GitHub Desktop) |
| An exported build | `packs/` next to the game's .exe / binary |
| Either | `user://packs/` (your Godot user folder) |

The `.gdignore` file stops the Godot editor importing pack files; the game reads them itself
at runtime. **When you export the game, copy this `packs` folder next to the exported binary.**

## Playing online with packs

Everyone at the table needs the same packs. When a friend joins, the table feed says if they're
missing a pack (or have a different version). The host can't start on a pack map someone doesn't
have; a pack character someone doesn't have shows up as a stand-in on their screen. Zip the pack
folder and send it to them — they drop it into their `packs/` folder.

Pack scripts are real code that runs on the host, so only install packs from people you trust.

## What needs code

Everything except behaviour: a card works in every menu, a character moves, gets hooked, repairs and
animates without a line of code. Abilities, killer powers, perk effects and item effects need a small
script. Attach one in the Workshop (or set `effect_script` / `power_script` / `ability_script` in
pack.json). The base classes, with every hook documented, are in `scripts/powers/`:

- `PerkEffect` — `speed_mult()`, `repair_mult()`, `heal_mult()`, `action_speed_mult()`, `stun_mult()`, `on_event()` …
- `ItemEffect` — `use(delta)` while held, `on_repair(delta)`, `ai_wants_use()`
- `KillerPower` — `primary()` (Q), `secondary()` (F), `speed_mult()`, `accept_stun()`, `on_hit()`, `ai_use()`
- `SurvivorAbility` — `use()` (Q), `speed_mult()`, `ai_use()`

Example perk script (`packs/<id>/scripts/adrenaline.gd`):

```gdscript
extends PerkEffect

func on_event(event: String, _args := {}) -> void:
	if event == "hit" and cooldown <= 0.0:
		owner.add_speed_mod("adrenaline", 1.5, 3.0)
		cooldown = 40.0
```

## pack.json at a glance

Card entries use the same field names as the built-in resources (`KillerData`, `SurvivorData`,
`PerkData`, `ItemData`, `SkinData`), so anything you can set on a chapter card you can set here.
File fields hold paths relative to the pack folder (or `res://` paths of project assets).
Extra fields: `role` (`"survivor"` / `"killer"`, perks also `"both"`), `model_height`, `model_yaw`
(which way the model faces), `model_fit` (auto scale + feet on floor), `model_scale`, and
`animations` (`{"idle": "clip_id", "move": "model:Walk", ...}`).

`overrides.animations` gives clips to characters that aren't in the pack (Hunk, Mr. X …):
`{"hunk": {"run": "hunk_run"}}`.

Maps: `model` (+ `model_xf`: pos / yaw / scale), `blocks` (box, ramp, stairs, cylinder), `props`,
`markers` (`survivor`, `killer`, `generator`, `hook`, `gate` with `pos` and `yaw`), `env` (sky, fog,
sun) and `nav` (baked navigation; without it bots bake one when the match loads).

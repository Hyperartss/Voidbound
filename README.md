# Voidbound

Asymmetric 1 v 4 horror for you and your friends — Outcome Memories × Dead by Daylight, in Godot 4.7.
The menu is a casino: characters, perks and items are cards and chips, the store is the bar, and
the Unknown Watchers stand around the tables taking bets on every match.

Everything in the game is the content from the Unity project (`refrence/`): Hunk, Mr. X, V1, Filth,
the RE2 perks, Iron Will, Sprint Burst, the Med-Kit / Toolbox / Flashlight, Station Square, the RPD,
the Casino lobby, the generator, hook and exit-door models and Hunk's sounds.

## Playing

Open the project in Godot 4.7 and press Play (F5). The first import takes a minute (big maps).

**PLAY** (the entrance): type your name, then
- **HOST GAME** – opens a table on UDP port 7777. Friends click **JOIN GAME** with your IP.
- **PRACTICE ALONE** – the same table offline; every empty seat is a bot.
- At the table click a seat (KILLER or SURVIVOR 1–4) to sit there, or **WATCH ONLY**.
  Friends press **READY**, then the host turns the **map roulette**. Every player gets 5 chips
  to put on a map — chips are the vote and cost nothing, and only maps with chips on them can
  come up. The camera flies down to the lobby's own roulette table and the wheel really turns
  (its numbered face is lifted out of the room mesh for the spin) with the ball running the other
  way round the rim, before the map it settled on is announced and played. Empty seats are bots.
- **The Watchers' book**: bet bloodpoints on the killer or the survivors before the match.

**LOADOUT** (the card tables): pick your character, item token and up to 4 perk cards, for the
killer and survivor side separately. **THE BAR**: buy cards with bloodpoints.

Online over the internet the host has to forward UDP 7777, or everyone joins the same LAN /
VPN (Tailscale, ZeroTier, Radmin VPN …) and uses that IP.

### The match

| | Survivor | Killer |
|---|---|---|
| Move | WASD (camera-relative, third person) | WASD + mouse (first person) |
| Sprint / Crouch | Shift / C or Ctrl | – |
| Interact (hold) | **E** repair, heal, help up, unhook, open gate | **E** pick up, hook, damage generator |
| Attack | – | Left mouse |
| Item (hold) | F or right mouse | – |
| Hooked (struggle stage) | tap Space | – |
| Carried | alternate A / D to wiggle | – |
| Pause / leave | Esc | Esc |
| Watching | Tab / click to switch player | |

Rules (taken from the Unity scripts): generators take 80 s alone (+15 % per extra repairer, shared),
regress 0.25 %/s while idle, a kick costs 10 % and blocks them for 15 s. First hook: 60 s, then the
struggle stage fills at 4 %/s (Space = 4 % chance to pull free); the third hook sacrifices.
Unhook 2.5 s, heal 16 s. **5 generators power the exit gates** (20 s to open at the switch).
The **Outcome Memories clock** runs from 7:00, each generator takes 20 s off, at **1:20** the gates
get power no matter what, and at **0:00** the Void takes everyone still inside.

## Networking in one paragraph

The host runs every rule. Each player moves their own character locally (no input lag) and sends
position + inputs to the host 60 times a second; the host trusts that position while the character
is free and takes over when the rules pin it (carried, hooked, downed by the rules, teleports).
The host sends snapshots 20×/s and reliable events (feed, sounds, results). If a player leaves,
a bot takes their character. Code: `scripts/net/net.gd` (lobby + pipes), `scripts/match.gd`
(snapshots / input), `scripts/actors/actor.gd` (who moves what).

## Project layout

```
assets/          converted models (glb) and the casino glTF  ← generated from refrence/, don't edit
chapters/        all content; one folder per chapter (see chapters/_template/README.md)
  base/          Bases: Med-Kit, Toolbox, Flashlight, Iron Will, Sprint Burst, Station Square
  re2/           RE2 Deck: Hunk, Mr. X, Grim Reaper, Leader of Alpha, Ultimate Weapon, RPD (WIP)
  ultrakill/     Ultrakill Deck: V1 (killer, WIP), Filth (survivor, WIP)
scripts/
  game.gd        rules and tuning (all numbers in one place)
  net/net.gd     host / join, seats, bets, match traffic
  match.gd       one round: phases, clock, gates, results, snapshots
  actors/        actor.gd, survivor.gd, killer.gd, character_rig.gd (procedural animation)
  brains/        player_brain.gd (controls + camera), survivor_ai.gd, killer_ai.gd, spectator_cam.gd
  objectives/    generator.gd, hook.gd, exit_gate.gd
  lobby/         casino_lobby.gd (the three stations), card_ui.gd (cards & chips),
                 lobby_wheel.gd (spins the room's own roulette wheel)
  powers/        base classes for perks, items, killer powers, survivor abilities
  content/       anim_clip.gd (animation clips for the rig)
addons/voidbound_workshop/   the editor Workshop (cards, animations, map dock)
tools/           build_nav.gd, place_spots.gd, check_scripts.gd (map + script helpers)
refrence/        the original Unity project (ignored by Godot; the casino reads its textures)
```

**WIP content is left WIP**: the RE2 perks have no effect yet, Mr. X / V1 have the basic killer kit
(power "WIP"), V1 and Filth use a stand-in mannequin until they get models. Add effects by giving the
card an `effect_script` / `power_script` (see the template).

The Unity animation clips were not in the repo, so characters are animated procedurally
(`character_rig.gd`: walk, crouch, repair, hooked, downed, carried, swing). Any humanoid model with
standard bone names works. Any state can be replaced by a clip from the editor Workshop's animation editor
or by an animation stored inside the model.

## Test commands

```
godot --headless --fixed-fps 60 -- --autotest [--map=rpd] [--killer=mrx]   # full bot match
godot --headless -- --smoke=survivor                                       # 20 s solo match
godot --headless -- --nettest-host        &  godot --headless -- --nettest-client=127.0.0.1
```

## Adding content

### The Workshop (inside the Godot editor)
Names used in the game: chapters (the folders, once "decks"), **characters**, **suites** (skins, with a
suit ♠ ♥ ♣ ♦ ★), **tonics** (perks, poured at the bar) and **chips** (items). The code keeps its old
class names (SkinData, PerkData, ItemData).

The `addons/voidbound_workshop` plugin adds a **Workshop** screen to the editor's top bar (next to
2D / 3D / Script) and a **Voidbound Map** dock to the 3D view. Everything it makes is ordinary project
files in a chapter folder, exactly like the hand-made ones. Tabs:

- **CHARACTERS** — *model in, character out*: pick a .glb / .gltf / .fbx / .blend / .obj / .dae; it's copied into the chapter,
  imported, fitted to the height and shown on the game's rig. All the Unity stats, sounds, prices.
  Abilities / powers: **New…** writes a script with every hook ready. **TEST IN A MATCH**.
- **SUITES** — a character's looks: another model, card art or colour, and its suit.
- **TONICS** — *icon in, tonic out*; **New…** writes the effect script.
- **CHIPS** — *icon in, chip out*; charges, colour, effect script.
- **ANIMATIONS** — pose joints and key them on a timeline, import animations from model files,
  choose which clip plays for each state (works on Hunk and Mr. X too).
- **OBJECTS** — the gameplay pieces (generator, hook, exit gate, pallet, window, locker, chest,
  totem, hatch): swap in your own model (a file or a LIBRARY prop), place / turn / size it over the
  game's solid shapes, and animate it for each thing that happens to it (pallet falling, locker door,
  generator running …) by keying parts on a timeline, or use an animation already in the model.
  Saved in `res://library/objects/<kind>.tres`; no file = the built-in look. Collision and timings
  stay the game's own.
- **MAPS** — every map: name, description, picture, spot checks, open in 3D, test, delete.
  Building happens in the 3D view with the **Voidbound Map** dock (spots, auto-place, navigation).
- **CHAPTERS** — rename, reorder, colour, suit, on/off, new, delete, and **Clean up leftover files**
  (the stubs listed in `OBSOLETE_FILES.txt`).

Every list shows all chapters, built-in ones included, and every entry has a ✕ to delete it. Deleting
moves files to the system trash and offers to take along the files only that card used. The editor
won't let you delete the last killer, survivor or map.

The test buttons run the main scene with `-- --test-map=<id> --seat=0|1` or `-- --as=<character id>`.

### Chapters (in the Godot editor)
See `chapters/_template/README.md`. Copy the folder, rename, add cards and maps — no engine code.

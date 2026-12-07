# Bus Party

A traffic-blocking bus puzzle for mobile, built in **Godot 4.7** (GL Compatibility renderer).
Clone of the casual hit *Bus Fever Party!* (`gridplus.busjam.carpuzzle`).

Tap a jammed bus to send it out of the traffic and into a parking bay. Passengers of the
matching colour board it from the oval track; when the bus is full it drives away. Clear the
whole queue to finish the level.

<p align="center">
  <img src="assets/app_icons/web/icon_512x512.png" width="120" alt="Bus Party icon">
</p>

---

## Running it

```sh
# Home screen
godot --path .

# Straight into gameplay (level 1)
godot --path . scenes/level1.tscn

# Validate every shipped level resource
godot --headless --path . scenes/validator.tscn
```

* **Main scene:** `res://scenes/main.tscn` → `scripts/main.gd` (home screen)
* **Gameplay scene:** `res://scenes/level1.tscn` → `scripts/gameplay/car_jam_level.gd`
  (the scene is built in code)

The viewport is authored at **390 × 844** (portrait phone) with `canvas_items` stretch and
`expand` aspect, so it fills any phone from compact to tablet.

---

## How it is put together

The UI is **100 % built at runtime in GDScript** — there is no `.tscn` UI and no `Theme`
resource. Every label gets its own `add_theme_*_override` calls.

### Autoloads

| Autoload | File | Responsibility |
|---|---|---|
| `SaveManager` | `scripts/autoload/save_manager.gd` | Coins, boosters, level progress, stars → `user://save.cfg` |
| `SettingsManager` | `scripts/autoload/settings_manager.gd` | Sound / Music / Haptics flags + the SFX player pool and music bus |
| `GameController` | `scripts/autoload/game_controller.gd` | Scene transitions, level progression, haptics |
| `TransitionManager` | `scripts/autoload/transition_manager.gd` | Curtain-wipe scene transitions (bus-on-a-highway diorama) |

### The three gameplay layers

| Layer | Files | Responsibility |
|---|---|---|
| **View / orchestration** | `scripts/gameplay/car_jam_level.gd` | Owns the scene tree, HUD, passenger spline simulation, 3D stage sync |
| **Rules** | `scripts/gameplay/car_jam_controller.gd` | Authoritative grid, parking bays, passenger queue, boarding, win/lose state |
| **Passenger system** | `scripts/universal/` | Level-independent demand, wave plan, solvability validation, runtime passenger FSM |

`scripts/universal/` is deliberately free of scene-tree references — every class is
`RefCounted` or `Resource`, so it unit-tests headless and could be reused by a 2D or CLI
solver. See `scripts/universal/README.md`.

The bus puzzle itself is **grid based** (`scripts/gameplay/board_model.gd`, swept-corridor
escape checks) while the passengers ride a **spline** (`scripts/gameplay/track_shape_definition.gd`,
one of six per-level track shapes).

### Supporting systems

| File | Purpose |
|---|---|
| `scripts/gameplay/bus_motion_plan.gd` | Bakes the Bezier route a bus takes from the board into its bay |
| `scripts/gameplay/bus_visual_3d.gd` | Bakes the coach/car meshes (body, wheels, roof arrow, windows, mirrors) |
| `scripts/gameplay/car_jam_stage_3d.gd` | 3D stage: orthographic camera, lighting, bus + passenger rendering |
| `scripts/gameplay/level_factory.gd` | The source of truth for every level layout |
| `scripts/gameplay/level_validator.gd` | Bounds, overlap, capacity-vs-demand validation |
| `scripts/gameplay/puzzle_solver.gd` | BFS solver; proves a level is solvable and derives `ideal_moves` |
| `scripts/ui/style_helpers.gd` | Clay style tokens + Fredoka typography helpers |

---

## Levels

Levels live in `levels/level_00N.tres` as `CarJamLevelData` resources. The real definitions are
literal tables inside `scripts/gameplay/level_factory.gd`; `tools/regenerate_level_tres.gd`
validates each one, proves it solvable with the BFS solver, re-derives `ideal_moves` from the
solution length and writes the `.tres` back.

| Level | Board | Buses | Passengers | Colours | Ideal moves |
|---|---|---|---|---|---|
| 1 — First Departure | 5 × 5 | 7 | 280 | red, blue, yellow | 7 |
| 2 — Downtown Rush | 6 × 6 | 12 | 480 | + green | 12 |
| 3 — Crossroad Jam | 6 × 6 | 14 | 560 | + orange | 14 |
| 4 — Highway Roundabout | 6 × 6 | 16 | 640 | + purple | 16 |
| 5 — Grand Terminal | 6 × 6 | 18 | 720 | + pink | 18 |
| 6 — Full Spectrum | 6 × 6 | 18 | 720 | + brown (all 8) | 18 |

Every level is exactly solvable: for each colour the total bus capacity equals the total
passenger demand of that colour. Parking bay 0 is the **VIP bay** (locked, unlocked only by the
VIP booster, which is disabled on level 1); `plus_slot_ids` bays are the green “+” bays that
start locked and can be bought with coins mid-level.

---

## Gameplay

* **Tap** a bus → it checks whether its whole footprint can sweep out of the board. If not, the
  bus shakes, the blocker flashes, and you get a haptic.
* Buses that reach their bay **park at the bay angle**; passengers whose colour matches peel off
  the oval, walk down the apron and board.
* **Three boosters**, one use each per level: **VIP** (fly a stuck bus straight to the VIP bay),
  **Arrange** (swap two buses) and **Jumble** (shuffle the board).
* **Star rating** comes from the move count: 3 stars at or under `ideal_moves`, 2 stars at or
  under 1.5 × `ideal_moves`, otherwise 1.
* You fail with *Out of Space* when every bay is taken by a docked bus and no passenger
  currently on the oval can fill them.

---

## Tests

```sh
bash tests/run_all.sh
```

Each test is a headless `SceneTree` script under `tests/`. The runner wraps every invocation in
a timeout and treats printed `[FAIL]` lines as failures, so a broken assertion can no longer
hang the whole suite. Logs land in a unique temporary `busparty_test_logs.*` directory (or `TEST_LOG_DIR`).

```sh
# A single test
godot --headless --path . --script res://tests/test_boarding.gd
```

> The runner assigns each headless test a fresh temporary save using
> `BUSPARTY_TEST_SAVE_PATH`, without using the real player save or workspace fallback.
> Run selected tests with `bash tests/run_all.sh test_all_levels.gd test_boarding.gd`.

---

## Deploying to a phone

`scripts/deploy_android.sh` exports the release APK, installs it over ADB and relaunches the
app. `--if-changed` skips the whole cycle when the project's content hash is identical to what
was last deployed. `tools/watch_android_deploy.py` runs the same thing as a background watcher.

```sh
scripts/deploy_android.sh --if-changed
godot --path . --script res://tools/regenerate_level_tres.gd   # regenerate level data
```

`AGENTS.md` documents the workspace rule: after any change to `scripts/`, `scenes/`, `levels/`,
`data/`, `assets/`, `project.godot` or `export_presets.cfg`, the connected device is
redeployed automatically.

---

## Export presets

`export_presets.cfg` holds four presets — **Android**, **Web**, **macOS** and **iOS**. It is
intended to be tracked; release signing credentials must remain outside the repository.

---

## Maintenance notes

- Keep pure game rules in the existing controller/model/solver modules, and reusable UI in `scripts/ui/`. Avoid a wholesale rewrite of the coupled animation and passenger orchestration in `car_jam_level.gd`.
- `scratch/` contains historical experiments, not shipped code. Its `.gdignore` excludes old scripts, including the historical plaza experiment, from Godot imports.
- Review staged and unstaged asset cleanup separately; never reset or clean a working tree containing uncommitted art or code.

## Credits

Art, fonts and the level design in this repository were produced for this project. The
reference recording that the passenger system was reverse-engineered from is documented in
`docs/REFERENCE_PASSENGER_LOGIC.md`.

## Third-party car model credit

- [2022 Porche 911 GT3 RSR](https://sketchfab.com/3d-models/2022-porche-911-gt3-rsr-6370209fd29e4752b53fea3dcceeea13) by [No Limits](https://sketchfab.com/nolimitsofficial), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Modified for gameplay: normalized scale and origin, simplified mesh, game colour materials and animated wheel pivots. No endorsement is implied.

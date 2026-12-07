# Repair Prompts — Bus Party

Curated, scoped repair tasks for an AI agentic coding tool. Each prompt is self-contained, has a
single goal, and includes a clear success criterion.

> **Status: the architecture cleanup is DONE.** The dead `scripts/core/` pipeline, the abandoned
> `platform_*` freeform-geometry branch, the stale `resources/` level registry, the pre-3D sprite
> art sets and the broken tooling have all been removed, and the four tests that depended on them
> were rewritten against the live `CarJam*` architecture. The prompts below are what is **still
> open**, and they are all real product defects rather than stale expectations.

---

## Context block (paste this once at the start of any session)

```
Project: Bus Party — Godot 4.7 puzzle game (clone of Bus Fever Party).
Layout:
  scripts/gameplay/      THE LIVE GAME. car_jam_level.gd is the view/orchestration
                         layer, car_jam_controller.gd is the authoritative rules layer.
                         board_model.gd is the grid, track_shape_definition.gd the
                         passenger spline.
  scripts/universal/     Level-independent passenger system (demand, wave plan,
                         solvability validator, runtime FSM). No scene-tree refs.
  scripts/ui/            Clay UI kit, popups, home/loading/transition screens.
  scripts/autoload/      SaveManager, SettingsManager, GameController, TransitionManager.
  data/                  Resource classes: CarJamLevelData, CarJamVehicleData,
                         PassengerGroupData.
  levels/level_00N.tres  The six shipped levels (generated from level_factory.gd).
  tests/                 ~110 headless SceneTree scripts, run by tests/run_all.sh.

The UI is built entirely at runtime in GDScript — there is no .tscn UI and no Theme
resource. Don't look for scene files to edit.

To run one test:
    godot --headless --path . --script res://tests/test_boarding.gd
To run the whole suite (it times out each test and treats [FAIL] as a failure):
    bash tests/run_all.sh
Current suite state: 42 / 97 pass, 34 fail, 21 time out.
```

---

## R-01: Fix the 16 overlapping bus touch areas

**Goal**: Two buses on the board can have overlapping tap targets, so a tap near the seam picks
the wrong bus.

**File**: `tests/test_hitbox_overlaps.gd`, `tests/test_audit_hitboxes.gd`

**Current**: the test prints `Local (0.0, 31.5792) -> Global (...): hits=[1, 3] [FAIL]` — eight
overlapping pairs on Level 1 and eight on Level 2, minimum clearance 30.28 px.

**Success criteria**:
- Find where the tap polygon comes from: `scripts/gameplay/vehicle_view.gd` builds the collision
  shape, and `scripts/gameplay/car_jam_level.gd` computes the footprint centre offset with
  `_calc_footprint_center_offset()`.
- The hull must shrink to the drawn body, not overlap a neighbour that is one cell away.
- `tests/test_hitbox_overlaps.gd` must exit 0, and tapping near a seam must select the bus the
  player aimed at.

---

## R-02: Stop the oval from slowing down when it is densely packed

**Goal**: The passenger oval slows to a crawl and the feeder stops moving when the oval is full.

**File**: `tests/test_circulation_continuous_qa.gd`

**Current**:
```
[FAIL] Test B: Dense oval slowed or froze! Speed=43.36 px/s, MinGap=13.26 px
[FAIL] Test C: Oval stalled or feeder leaked! OvalDist=72.39, FeederMoved=0.00
[FAIL] Test D: Boarding credit or feeder merge failed! SawCredit=true, Merged=false
```
The nominal lap speed is ~96 px/s (495 px lap / 5.17 s), so 43 px/s is less than half.

**Success criteria**:
- The speed drop comes from the row-spacing / boarding pressure logic in
  `car_jam_level.gd:_tick_passenger_simulation` and the row advance in
  `_advance_feeder_queue_batch`.
- The oval must keep circulating at close to its nominal speed when it is full, and the feeder
  must keep releasing rows into the freed slots.
- All four sub-tests must pass.

---

## R-03: Make the track's top straight wide enough for its four lanes

**Goal**: The lanes on the top straight run past the track's outer border.

**File**: `tests/test_upper_track_qa.gd`

**Current**:
```
[FAIL] Top Straight Lane 0 head (y=-255.32) extends beyond border (y=-211.00)!
[FAIL] Top Straight Lane 1 head (y=-262.84) ...
```
All four lane heads are ~40-67 px past the border.

**Success criteria**:
- The straight's length and the oval's outer radius must be derived from the same constants in
  `scripts/gameplay/track_shape_definition.gd`; today the straight is placed without checking the
  lane count times the lane spacing.
- Every lane head must sit inside the border with the normal margin.
- `tests/test_upper_track_qa.gd` must exit 0.

---

## R-04: Make the solver use the level's authoritative parking slots

**Goal**: The solver plans against a different set of bays than the level actually unlocks.

**File**: `tests/test_universal_solver_qa.gd`

**Current**:
```
[FAIL] Level 1 used authoritative unlocked slots [1, 2, 3, 4, 5, 6]
[FAIL] Level 2 used authoritative unlocked slots [1, 2, 3, 4] (got [1, 2, 3, 4, 5])
[FAIL] Parking is full with 6 parked buses
```

**Success criteria**:
- `scripts/universal/solvability_validator.gd` and `scripts/gameplay/puzzle_solver.gd` must take
  the level's `unlocked_slot_ids` (plus `plus_slot_ids` once unlocked) instead of assuming a slot
  count. `scripts/universal/level_integration.gd` is the bridge that already knows the level.
- The solver must agree with `CarJamLevelValidator` about how many buses fit.
- `tests/test_universal_solver_qa.gd` and `tests/test_universal_deadlock_qa.gd` must exit 0.

---

## R-05: Decide what `oval_capacity` means and make it consistent

**Goal**: `CarJamLevelData.oval_capacity` is 80 in every level, but the oval really holds
`total_loop_slots * 4` passengers (136 on Level 1, 152 on Level 2).

**Files**: `data/level_data.gd`, `scripts/gameplay/car_jam_controller.gd:1234`,
`scripts/gameplay/level_factory.gd`

**Why it matters**: the jam check computes
`credits = max(oval_capacity - circulating_count, 0)` to decide whether a waiting feeder row
could still merge. With 80 against a real 136, the credits are always zero, so a jam can be
declared while a feeder row of the right colour is still waiting.

**Success criteria**:
- Decide whether the field means "passengers the oval can hold" (then it must equal
  `total_loop_slots * NUM_LANES`) or "spare seats beyond the authored load" (then it should be
  renamed to say so).
- Make the level factory, the resource default and the level data agree.
- Add a test that a level with a full oval and a matching feeder row waiting is NOT declared a
  jam.

---

## R-06: Fix the 21 tests that hang instead of failing

**Goal**: A failed `assert()` aborts the test function before it reaches `quit()`, so the
`SceneTree` main loop spins forever. `tests/run_all.sh` now enforces a per-test timeout and
reports these as TIMEOUT, but each one is still a real failure hiding behind a hang.

**Files** (all currently timing out):
`test_all_geometric_tracks_qa`, `test_all_user_fixes_qa`, `test_clean_arrow_check`,
`test_clean_arrow_gameplay`, `test_dispatch_smoothness_and_arrows_qa`,
`test_four_deliverables_qa`, `test_ingame_settings_qa`, `test_jumble_visual_integration`,
`test_level1_four_bugs_qa`, `test_level5_and_spacing_qa`, `test_loading_screen_qa`,
`test_mobile_ui_popups_qa`, `test_new_screens_verification`, `test_pause_resume_cycle_qa`,
`test_plus_bay_unlock`, `test_ui_revisions_qa`, `test_unlock_dialog_visual_qa`,
`test_vip_fly_to_slot`, `test_vip_level1_lock_qa`, `test_vip_overlay_lifecycle`,
`test_visual_fixes_qa`

**Success criteria**:
- Replace the bare `assert(...)` calls with a counting helper that records the failure and lets
  the test continue to its `quit(n)`, so the test reports WHAT failed instead of hanging.
- The same treatment belongs in the 34 tests that currently fail — many of them use
  `assert()` too and only "fail" because the assert aborts before `quit(1)`.
- After this, `bash tests/run_all.sh` should report zero TIMEOUTs, and the failure count should
  be the true number of broken assertions.

---

## R-07: Retire the pre-3D art verification tests

**Goal**: Several tests verify the old 2D sprite art (`assets/buses/`,
`assets/sprites/premium_buses/`, `assets/sprites/passengers/`, `assets/ui/icons/`,
`assets/ui/logo/`, `assets/ui/coins/`), which the game no longer ships — it renders the 3D GLB
coach and the 3D passengers now.

**Files**: `tests/test_bus_size_inconsistencies_qa.gd`,
`tests/test_passenger_art_verification.gd`, `tests/test_dispatch_smoothness_and_arrows_qa`,
`tests/test_clean_tex_load.gd`, `tests/test_mobile_ui_popups_qa.gd`,
`tests/test_qa_title_logo.gd`, `tests/qa_verify_bus_party.gd`

**Success criteria**:
- Either delete the art and the tests that only inspect it, or re-point the tests at the art the
  game actually renders (`assets/models/*.glb`, `assets/ui/supplied/`, `assets/ui/premium_3d/`).
- `tests/test_passenger_art_verification.gd` and `tests/test_qa_title_logo.gd` currently fail
  (2 and 4 failures) because the art they expect no longer exists.

---

## R-08: Move the duplicate repository and the photo workspace out of the game folder

**Goal**: Two directories sit alongside the project and are not part of it.

**Items**:
- `~/Documents/bus game copy minimax` — an exact clone of this repository at the same commit.
  Everything in it exists here. Delete it, or keep exactly one working copy.
- `.railwork/` (118 MB) — a photo-retouching workspace (`retouch.py` removes chalky paint from
  railings). It has nothing to do with the game. It is now git-ignored, but it still lives in the
  game folder; move it somewhere sensible or delete it.
- `scratch/` (438 MB) — already untracked and git-ignored, so it no longer shows up in
  `git status`. It is safe to delete, but it still holds the reference recordings the passenger
  system was reverse-engineered from (`scratch/user_video/`, `scratch/ref_frames/`), so keep those
  two directories if the provenance matters.

**Success criteria**:
- The game folder contains only the game.

# REA campaign migration — 20 shipped levels

## Evidence
Source: supplied Bus Fever Party! v1.3.5 APK, extracted PassengerCount, FixQueueConfigA/B, ConveyorBelt prefab and vehicle/passenger model configuration. All imported fixed sequences in data/rea_level_reference.json were checked against independently calculated SHA-256 prefixes from the extracted sequences. Level 9 uses B (exact total); other levels use A. Runtime A/B selection is unknown.

## Implemented
- Authored level resources 1–20 with exact configured totals (4,674 passengers). 530 vehicles: 25 x 4, 119 x 6, 386 x 10 seats. Every color's demand equals its vehicle-seat capacity.
- Deterministic resource generator scripts/generate_rea_levels.py. Reconstructed 2-cell footprints and up-facing column layout; not the original vehicle coordinates or escape directions. Original levels backed up before first rewrite in /tmp/rea_levels_before_gylipjv6.
- Four regular parking positions, three locked plus positions and VIP. Existing plus-bay unlock mechanism retained, not original ad behavior.
- One logical passenger per conveyor slot, existing single/double/triple junction schedulers, per-slot boarding rollback hold. Numbered prefab proxies 1–20 used explicitly, NOT confirmed original level-to-prefab mapping. Existing track shapes retained; procedural 3D track dimensions calibrated against proxy bounds, fitted to gameplay frame. Level 1 retains existing GLB road.
- Passenger width calibrated using original width 0.1516 and original parking pitch 0.442 to local bay pitch 1.46. Uniform scale preserves existing asset proportions; exact height/depth not matched. 4/6/10-seat vehicle dimensions calibrated relative to existing fitted large-bus envelope, retaining conservative collision footprint.
- Fixed source sequence left then right, with deterministic balancing where source total differs from PassengerCount. Existing feeder split/schedule can change visible admission ordering; this is not original runtime queue assignment. See docs/rea_level_reconstruction.json for counts and deltas. All source ordering retained where possible; appended/removed passengers are reconstructed.
- Runtime JSON included in export presets. Legacy factory loads migrated resources rather than producing old 40-seat layouts. Legacy randomization search retains its old fixed capacity model and is bypassed for reconstructed campaign.

## Final validation
Godot 4.7.2 direct script checks; scratch/test_rea_all_levels.gd passed 20/20; scratch/test_rea_runtime_play.gd passed all 20 levels, 4,674 boarded, 530 dispatches, zero gameplay failures. No source claim of exact original layouts, road width, animation keyframes, visual parity or original difficulty. Physical-device rendered QA and FPS benchmarking still required. Exact source level vehicle positions, types, board dimensions and conveyor assignment are blocked by undecoded level bundles. No git commit/push made.

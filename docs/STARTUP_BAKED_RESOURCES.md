# Startup baked resources

The loading screen now restores version-1 resources from `assets/prebaked/` using threaded ResourceLoader requests. These are generated from the existing mesh and material builders, not replacements for the approved art. Only the current level's track/garden cache is requested at startup. Missing caches retain the procedural fallback.

Regenerate the caches after editing vehicle/passenger mesh builders, road geometry, curb calibration, garden geometry, or the imported source models. From the project root:

```sh
godot --headless --path . --script res://scratch/bake_startup_resources.gd
godot --headless --path . --script res://scratch/test_startup_bake_restore.gd
```

Keep the generated .res files with the project. They are included by the existing all-resources export presets. The bake script currently produces Level 1–5 track caches; extend its level range when expanding the playable campaign. Regenerate before releasing geometry changes. No player save data is stored in these caches.

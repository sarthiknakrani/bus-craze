# Workspace Rules

## Auto-Update Connected Physical Android Device
- Whenever changes are made to game runtime files (`scripts/`, `scenes/`, `levels/`, `data/`, `assets/`, `project.godot`, or `export_presets.cfg`) and a physical Android device is connected over ADB (`~/Library/Android/sdk/platform-tools/adb devices`), keep the connected device automatically updated by ensuring [deploy_android.sh](scripts/deploy_android.sh) (`--if-changed`) runs or the background watcher ([watch_android_deploy.py](tools/watch_android_deploy.py)) builds, installs (`adb install -r`), and relaunches the app (`org.godotengine.busparty`).
- Never skip updating the physical device after gameplay/UI/level edits when a physical device is connected unless the user explicitly asks not to deploy.

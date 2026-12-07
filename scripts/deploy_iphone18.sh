#!/bin/bash
set -e

# Default to iPhone Air: D2AB00FB-EA40-4523-A22C-A426DDC30AD1
SIM_ID="${1:-D2AB00FB-EA40-4523-A22C-A426DDC30AD1}"
APP_BUNDLE_ID="org.godotengine.busparty"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# The iOS export preset writes build/ios/BusParty.zip, which expands into the
# BusParty.xcodeproj / BusParty.xcframework / BusParty/ trio. These used to be
# called BusFeverParty* before the rebrand - keep the names in sync with
# export_presets.cfg.
APP_NAME="BusParty"
EXPORT_ZIP="$PROJECT_DIR/build/ios/${APP_NAME}.zip"
XCODEPROJ="$PROJECT_DIR/build/ios/${APP_NAME}.xcodeproj"
XCFRAMEWORK="$PROJECT_DIR/build/ios/${APP_NAME}.xcframework"
APP_SOURCE_DIR="$PROJECT_DIR/build/ios/${APP_NAME}"

echo "=== Exporting Godot project ==="
/Applications/Godot.app/Contents/MacOS/Godot --headless --export-debug "iOS" "$EXPORT_ZIP"

echo "=== Applying Simulator Patches ==="
cp "$PROJECT_DIR/build/libgodot_sim_arm64.a" "$XCFRAMEWORK/ios-arm64_x86_64-simulator/libgodot.a"
sed -i '' 's/TARGETED_DEVICE_FAMILY = "2";/TARGETED_DEVICE_FAMILY = "1,2";/g' "$XCODEPROJ/project.pbxproj"
sed -i '' 's/IPHONEOS_DEPLOYMENT_TARGET = 13.0;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/g' "$XCODEPROJ/project.pbxproj"

if ! grep -q "MTLIOErrorDomain" "$APP_SOURCE_DIR/dummy.cpp"; then
  cat << 'EOF' >> "$APP_SOURCE_DIR/dummy.cpp"
extern "C" {
    __attribute__((weak)) void* MTLIOErrorDomain = (void*)0x1;
    __attribute__((weak)) void* MTLTensorDomain = (void*)0x1;
}
EOF
fi

xattr -cr "$PROJECT_DIR/build" 2>/dev/null || true

echo "=== Building Xcode project for iPhone 18 Pro Simulator ==="
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project "$XCODEPROJ" \
  -scheme "$APP_NAME" \
  -destination "id=$SIM_ID" \
  -configuration Debug \
  -derivedDataPath "$PROJECT_DIR/build/derived_data" \
  build

APP_PATH="$PROJECT_DIR/build/derived_data/Build/Products/Debug-iphonesimulator/${APP_NAME}.app"

echo "=== Ensuring Simulator is Booted ==="
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun simctl boot "$SIM_ID" 2>/dev/null || true
open -a Simulator 2>/dev/null || true

echo "=== Installing on Simulator ==="
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun simctl install "$SIM_ID" "$APP_PATH"

echo "=== Relaunching Bus Party on iPhone 18 Pro ==="
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun simctl terminate "$SIM_ID" "$APP_BUNDLE_ID" 2>/dev/null || true
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun simctl launch "$SIM_ID" "$APP_BUNDLE_ID"

echo "=== Done! Bus Party is running on iPhone 18 Pro ==="

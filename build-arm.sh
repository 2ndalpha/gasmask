#!/bin/bash
set -eu

# Builds a native Apple silicon (arm64) release of Gas Mask.
# The app ends up in build/Build/Products/Release.

PROJECT="Gas Mask.xcodeproj"
SCHEME="Gas Mask"
CONFIGURATION="Release"
DERIVED_DATA="build"
APP_NAME="Gas Mask.app"
APP_PATH="$DERIVED_DATA/Build/Products/$CONFIGURATION/$APP_NAME"

xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration "$CONFIGURATION" \
	-derivedDataPath "$DERIVED_DATA" \
	ARCHS="arm64" ONLY_ACTIVE_ARCH=NO \
	CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO

echo "Built $APP_PATH"
lipo -archs "$APP_PATH/Contents/MacOS/Gas Mask"

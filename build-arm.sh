#!/bin/bash
set -eu

# Builds a native Apple silicon (arm64) release of Gas Mask.
# The app ends up in build/Build/Products/Release.

PROJECT="Gas Mask.xcodeproj"
SCHEME="Gas Mask"
CONFIGURATION="Release"
DERIVED_DATA="build"
APP_NAME="Gas Mask.app"
# Signs the bundle locally with no certificate, so macOS sees a sealed app.
AD_HOC_IDENTITY="-"
APP_PATH="$DERIVED_DATA/Build/Products/$CONFIGURATION/$APP_NAME"

xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration "$CONFIGURATION" \
	-derivedDataPath "$DERIVED_DATA" \
	ARCHS="arm64" ONLY_ACTIVE_ARCH=NO \
	CODE_SIGN_IDENTITY="$AD_HOC_IDENTITY" CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO

codesign --verify --deep --strict "$APP_PATH"

echo "Built $APP_PATH"
lipo -archs "$APP_PATH/Contents/MacOS/Gas Mask"

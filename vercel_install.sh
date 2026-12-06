#!/usr/bin/env bash
# Vercel has no Flutter preinstalled: fetch the same version used locally.
set -e
FLUTTER_VERSION=3.47.9
if [ ! -x flutter/bin/flutter ]; then
  git clone https://github.com/flutter/flutter.git -b "$FLUTTER_VERSION" --depth 1 flutter
fi
flutter/bin/flutter config --enable-web --no-analytics
flutter/bin/flutter pub get

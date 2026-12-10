#!/bin/sh
set -eu
cd "$(dirname "$0")"
flutter pub get
flutter build ios --release "$@"

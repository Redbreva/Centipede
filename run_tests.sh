#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Centipede/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${CENTIPEDE_BUILD_DIR:-$HOME/Developer/Builds/Centipede}/.build" "$@"

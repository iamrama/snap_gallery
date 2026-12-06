#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
dart run pigeon --input pigeons/messages.dart
dart format lib/src/platform/messages.g.dart

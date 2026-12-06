$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
flutter pub get
dart run pigeon --input pigeons/messages.dart
dart format lib/src/platform/messages.g.dart

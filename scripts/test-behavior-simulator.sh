#!/bin/bash
# 行動テストを、iOSシミュレーターでFirebase Emulator Suiteに向けて流す（ADR-0081）
#
#   scripts/test-behavior-simulator.sh [<Suite名など -only-testing に渡す名前>]
#
# 専用のxcodeproj（hometeEmulator.xcodeproj）のホストアプリの中で、AgentToolsPackageの行動テストと同じソースを動かす。
# FirebaseAuthはサインインをKeychainに保存するので、ホストアプリのないテスト（swift test・SwiftPMのテスト）では動かない。
# 向き先（HOMETE_BACKEND=emulator とエミュレーターのホスト）はテストプラン（hometeEmulatorTests.xctestplan）で渡す。
#
# シミュレーターは、xqで借りたもの（XQ_SIM_UDID）を使う。無ければ SIMULATOR（名前、既定は iPhone 17）を使う。
# エミュレーターは先に `make emulator-start` で起動しておく。DerivedDataはworktreeごとに Build/EmulatorDerivedData に置く。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$REPO_ROOT"

if ! curl -fsS -o /dev/null --max-time 3 "http://127.0.0.1:8080/"; then
    echo "error: Firestoreのエミュレーター（127.0.0.1:8080）に届かない。先に make emulator-start で起動する" >&2
    exit 1
fi

if [[ -n "${XQ_SIM_UDID:-}" ]]; then
    destination="platform=iOS Simulator,id=$XQ_SIM_UDID"
else
    destination="platform=iOS Simulator,name=${SIMULATOR:-iPhone 17}"
fi

only_testing=()
if [[ -n "${1:-}" ]]; then
    only_testing=(-only-testing:"hometeEmulatorTests/$1")
fi

xcodebuild test \
    -project hometeEmulator.xcodeproj \
    -scheme hometeEmulatorTests \
    -destination "$destination" \
    -derivedDataPath "$REPO_ROOT/Build/EmulatorDerivedData" \
    -skipPackagePluginValidation \
    -collect-test-diagnostics never \
    "${only_testing[@]+"${only_testing[@]}"}"

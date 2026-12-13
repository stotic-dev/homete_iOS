#!/usr/bin/env python3
"""アプリ・VRTのxcodeprojのPackage.resolvedを、参照しているローカルパッケージの解決結果にそろえる。

xcodeprojでビルドすると、使われるのはルート（xcodeproj）のPackage.resolvedだけで、
InfraPackage・LocalPackage側のPackage.resolvedは読まれない。dependabotはパッケージ側しか更新しないので、
そのままではリリースされるアプリのライブラリが古い版に固定されたままになる。

xcodeproj側にあるパッケージの版・revisionだけをパッケージ側の値で上書きする。
LocalPackageだけが更新されたときもアプリに届くよう、先にInfraPackage側をLocalPackageの値にそろえる。
パッケージの追加・削除はXcodeで解決し直す必要があるため扱わない。

あわせて、Linux（CLI・行動テストのCI）で使うPackage.linux.resolvedを、InfraPackageのPackage.resolvedから
Linuxで使うピンだけを抜き出して作る（doc/adr/0080）。macOSで解決したPackage.resolvedをLinuxで使うと、
使わないFirebaseなどのピンまで取ってくるため。

使い方:
  scripts/sync-package-resolved.py [--root <dir>] [--check]
  --root   リポジトリのルート（既定はカレントディレクトリ）
  --check  書き換えず、ずれていれば終了コード1で終わる（CI用）
"""

import argparse
import json
import os
import sys

# (そろえるPackage.resolved, 版の取り元にするパッケージのPackage.resolved)。上から順にそろえる
# InfraPackageはUIPackageと共通の依存（Prefireなど）を直接宣言していないので、共通の依存はUIPackageの値が正。
# InfraPackageはUIPackage・LocalPackageに依存しているので、アプリが使うパッケージを全部含む
TARGETS = [
    ("InfraPackage/Package.resolved", "UIPackage/Package.resolved"),
    ("homete.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved", "InfraPackage/Package.resolved"),
    ("hometeVRT.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved", "UIPackage/Package.resolved"),
    # エミュレーター版の行動テスト（ADR-0081）。InfraPackage・AgentToolsPackage・LocalPackageを参照する
    ("hometeEmulator.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved", "InfraPackage/Package.resolved"),
]

# Linuxで使うパッケージ（identity）。InfraPackageのマニフェストがLinuxで書く依存と合わせる
LINUX_PIN_IDENTITIES = ["grdb.swift"]
# (作るLinux用のPackage.resolved, ピンの取り元)。CIはこれをPackage.resolvedへ置いてから解決する
LINUX_TARGETS = [
    ("AgentToolsPackage/Package.linux.resolved", "InfraPackage/Package.resolved"),
    ("InfraPackage/Package.linux.resolved", "InfraPackage/Package.resolved"),
]


def load(path):
    with open(path, encoding="utf-8") as file:
        return json.load(file)


def dump(path, data):
    # Xcode・SwiftPMが書く書式（2スペースのインデント、"key" : value）に合わせる
    with open(path, "w", encoding="utf-8") as file:
        file.write(json.dumps(data, indent=2, separators=(",", " : "), ensure_ascii=False) + "\n")


def sync(root_path, source_path):
    """ルート側をそろえた内容と、ずれていたパッケージの一覧を返す。"""
    root = load(root_path)
    source_states = {pin["identity"]: pin["state"] for pin in load(source_path)["pins"]}
    changes = []
    for pin in root["pins"]:
        source_state = source_states.get(pin["identity"])
        if source_state is None or source_state == pin["state"]:
            continue
        changes.append((pin["identity"], describe(pin["state"]), describe(source_state)))
        pin["state"] = source_state
    return root, changes


def extract_linux_pins(source_path):
    """取り元からLinuxで使うピンだけを抜き出した内容を返す。

    originHashは書かない。マニフェストの依存から計算される値で、Linuxのマニフェストとは合わないため。
    """
    pins = {pin["identity"]: pin for pin in load(source_path)["pins"]}
    missing = [identity for identity in LINUX_PIN_IDENTITIES if identity not in pins]
    if missing:
        raise SystemExit(f"{source_path} に {', '.join(missing)} のピンがありません")
    return {"pins": [pins[identity] for identity in LINUX_PIN_IDENTITIES], "version": 3}


def describe(state):
    return state.get("version") or state.get("branch") or state["revision"][:8]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=".")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    out_of_sync = False
    for root_path, source_path in TARGETS:
        root_path = os.path.join(args.root, root_path)
        source_path = os.path.join(args.root, source_path)
        synced, changes = sync(root_path, source_path)
        if not changes:
            continue
        out_of_sync = True
        for identity, current, expected in changes:
            print(f"{root_path}: {identity} {current} -> {expected}（{source_path}）")
        if not args.check:
            dump(root_path, synced)

    for linux_path, source_path in LINUX_TARGETS:
        linux_path = os.path.join(args.root, linux_path)
        source_path = os.path.join(args.root, source_path)
        expected = extract_linux_pins(source_path)
        if os.path.exists(linux_path) and load(linux_path) == expected:
            continue
        out_of_sync = True
        print(f"{linux_path}: {source_path} のLinuxで使うピン（{', '.join(LINUX_PIN_IDENTITIES)}）とずれている")
        if not args.check:
            dump(linux_path, expected)

    if args.check and out_of_sync:
        print("scripts/sync-package-resolved.py を流してそろえてください")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

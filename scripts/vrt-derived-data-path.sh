#!/bin/bash
# ローカルVRT（scripts/run-affected-snapshots.sh）が使うDerivedDataのパスを出力する。
#
# worktreeごとに別のDerivedDataを使う。共有すると、複数のworktreeで同時に流したときに
# 互いのビルド成果物を消し合い、他のブランチでビルドした成果物でテストしてしまう（doc/adr/0073）。
# 名前はworktreeのディレクトリ名と、ルートの絶対パスのハッシュから作る（同じディレクトリ名の別の場所と区別するため）。
#
# 使い方: scripts/vrt-derived-data-path.sh [<worktreeのルート>]（省略時はこのスクリプトのあるworktree）

set -euo pipefail

root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
root="$(cd "$root" && pwd -P)"
name="$(basename "$root" | tr -c 'A-Za-z0-9._-\n' '-')"
hash="$(printf '%s' "$root" | shasum -a 256 | cut -c1-8)"
echo "$HOME/Library/Developer/Xcode/DerivedData/hometeVRT-affected-$name-$hash"

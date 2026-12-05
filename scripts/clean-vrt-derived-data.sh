#!/bin/bash
# ローカルVRTがworktreeごとに作るDerivedData（scripts/vrt-derived-data-path.sh）を消す（doc/adr/0075）。
#
# 使い方:
#   scripts/clean-vrt-derived-data.sh <worktreeのルート>   そのworktreeのDerivedDataを消す（wt removeのpre-removeフック）
#   scripts/clean-vrt-derived-data.sh --stale              worktreeがもう無いDerivedDataをまとめて消す（make clean-vrt-derived-data）
#
# worktreeを消すときのフックから呼ぶので、消せなくても失敗にしない（pre-removeが失敗するとworktreeを消せなくなる）。
# Compilation Cache（CompilationCache.noindex）は全worktreeで共有しているので消さない。

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DERIVED_DATA_ROOT="$HOME/Library/Developer/Xcode/DerivedData"

remove() {
    echo "ローカルVRTのDerivedDataを消します: $1"
    rm -rf "$1" || echo "消せませんでした: $1" >&2
}

case "${1:-}" in
"")
    echo "使い方: $0 <worktreeのルート> | --stale" >&2
    exit 1
    ;;
--stale)
    for dir in "$DERIVED_DATA_ROOT"/hometeVRT-affected-*; do
        [ -d "$dir" ] || continue
        marker="$dir/.worktree-path"
        # 目印が無いのは、ビルドの途中で止めたなどでどのworktreeのものか分からないもの。使っている最中かもしれないので残す
        [ -f "$marker" ] || continue
        worktree="$(cat "$marker")"
        [ -d "$worktree" ] || remove "$dir"
    done
    ;;
*)
    dir="$("$SCRIPT_DIR/vrt-derived-data-path.sh" "$1" 2>/dev/null)" || exit 0
    [ -d "$dir" ] && remove "$dir"
    ;;
esac
exit 0

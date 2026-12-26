#!/bin/bash
# Firebase Emulator Suite（Auth・Firestore・Functions・Storage）を、エミュレーター版の行動テスト・CLIのために起動・停止する（ADR-0081）
#
#   scripts/firebase-emulator.sh start   # バックグラウンドで起動し、使えるようになるまで待つ
#   scripts/firebase-emulator.sh stop    # startで起動したものだけを止める
#   scripts/firebase-emulator.sh status
#
# 設定（firebase.json・ルール・Functions）はhomete_backendのものを使う。場所は HOMETE_BACKEND_DIR（既定はこのリポジトリの隣の
# ../homete_backend）。homete_backendのファイルは書き換えない。FunctionsはビルドしたJS（functions/lib）を読むので、
# homete_backendで先に `npm run build` を済ませておく。ログとPIDはこのworktreeの Build/firebase-emulator/ に置く。
# プロジェクトIDは demo-homete（本物のプロジェクトにつながらない）。Googleの認証情報は見せずに起動する。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
BACKEND_DIR="${HOMETE_BACKEND_DIR:-$REPO_ROOT/../homete_backend}"
STATE_DIR="$REPO_ROOT/Build/firebase-emulator"
PID_FILE="$STATE_DIR/emulator.pid"
LOG_FILE="$STATE_DIR/emulator.log"
PROJECT_ID="demo-homete"
# homete_backendのfirebase.jsonのポート（Auth・Firestore・Functions・Storage）
PORTS=(9099 8080 5001 9199)
READY_TIMEOUT_SECONDS=180

running_pid() {
    [[ -f "${PID_FILE}" ]] || return 1
    local pid
    pid="$(cat "${PID_FILE}")"
    kill -0 "${pid}" 2>/dev/null || return 1
    echo "${pid}"
}

busy_ports() {
    local port
    for port in "${PORTS[@]}"; do
        if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
            echo "$port"
        fi
    done
}

start() {
    if pid="$(running_pid)"; then
        echo "エミュレーターは起動済み（PID ${pid}）。ログ: ${LOG_FILE}"
        return 0
    fi
    local config="$BACKEND_DIR/firebase/firebase.json"
    if [[ ! -f "${config}" ]]; then
        echo "error: homete_backendの firebase.json が見つからない: ${config}" >&2
        echo "       HOMETE_BACKEND_DIR にhomete_backendのチェックアウトを渡す（例: make emulator-start HOMETE_BACKEND_DIR=~/work/homete_backend）" >&2
        exit 1
    fi
    local functions_dir="$BACKEND_DIR/firebase/functions"
    if [[ ! -f "$functions_dir/lib/index.js" ]]; then
        echo "error: Functionsがビルドされていない: $functions_dir/lib/index.js が無い" >&2
        echo "       homete_backendの firebase/functions で npm ci && npm run build を済ませておく" >&2
        exit 1
    fi
    if [[ -n "$(find "$functions_dir/src" -name '*.ts' -newer "$functions_dir/lib/index.js" -print -quit)" ]]; then
        echo "warning: Functionsのソースがビルドより新しい。homete_backendの firebase/functions で npm run build し直さないと、古い関数で動く" >&2
    fi
    local busy
    busy="$(busy_ports | tr '\n' ' ')"
    if [[ -n "${busy}" ]]; then
        echo "error: エミュレーターのポート（${busy% }）がほかのプロセスに使われている。ほかのエミュレーターを止めてから起動する" >&2
        exit 1
    fi

    mkdir -p "$STATE_DIR"
    : > "${LOG_FILE}"
    # Googleの認証情報を見せずに起動する。見えると、Functionsがエミュレートしていないサービスへ
    # 本番のGoogle APIを叩きに行く（ADR-0081）。探しに行く場所はそれぞれ空にする:
    # - GOOGLE_APPLICATION_CREDENTIALS・FIREBASE_TOKEN は外す
    # - gcloudのADC（~/.config/gcloud/application_default_credentials.json）は、google-auth-libraryが CLOUDSDK_CONFIG を見ずに
    #   $HOME/.config/gcloud を探すので、HOME ごと空のフォルダにする。firebase-toolsのログイン情報
    #   （~/.config/configstore/firebase-tools.json）も同じく隠れる
    # - GCEのメタデータサーバー（169.254.169.254）は、認証情報が無いときの最後の探し先。Macからは届かず、トリガーが
    #   60秒のタイムアウトまで止まるので、何も待ち受けていないローカルのポートに向けてすぐ失敗させる
    # ダウンロード済みのエミュレーター（~/.cache/firebase/emulators）は FIREBASE_EMULATORS_PATH で本来の場所を渡す
    local isolated_home="$STATE_DIR/no-credentials-home"
    rm -rf "${isolated_home}"
    mkdir -p "$isolated_home/.config/gcloud"
    local emulators_path="${FIREBASE_EMULATORS_PATH:-$HOME/.cache/firebase/emulators}"
    # firestore-debug.log などはカレントディレクトリに書かれるので、homete_backendではなくここで起動する
    (
        cd "$STATE_DIR"
        nohup env -u GOOGLE_APPLICATION_CREDENTIALS -u FIREBASE_TOKEN \
            HOME="${isolated_home}" \
            XDG_CONFIG_HOME="$isolated_home/.config" \
            CLOUDSDK_CONFIG="$isolated_home/.config/gcloud" \
            FIREBASE_EMULATORS_PATH="${emulators_path}" \
            METADATA_SERVER_DETECTION=none \
            GCE_METADATA_IP=127.0.0.1:9 \
            GCE_METADATA_HOST=127.0.0.1:9 \
            firebase emulators:start --only auth,firestore,functions,storage --project "${PROJECT_ID}" --config "${config}" \
            >> "${LOG_FILE}" 2>&1 &
        echo $! > "${PID_FILE}"
    )
    echo "エミュレーターを起動している（PID $(cat "${PID_FILE}")、ログ: ${LOG_FILE}）"

    local waited=0
    until grep -q "All emulators ready" "${LOG_FILE}"; do
        if ! running_pid >/dev/null; then
            echo "error: エミュレーターが起動中に終了した。ログ: ${LOG_FILE}" >&2
            tail -20 "${LOG_FILE}" >&2
            rm -f "${PID_FILE}"
            exit 1
        fi
        if (( waited >= READY_TIMEOUT_SECONDS )); then
            echo "error: ${READY_TIMEOUT_SECONDS}秒待ってもエミュレーターが使えるようにならない。ログ: ${LOG_FILE}" >&2
            stop
            exit 1
        fi
        sleep 2
        waited=$((waited + 2))
    done
    if grep -q "Application Default Credentials detected" "${LOG_FILE}"; then
        echo "error: エミュレーターがGoogleの認証情報を見つけた。本番のGoogle APIへ通信しないよう、止める。ログ: ${LOG_FILE}" >&2
        stop
        exit 1
    fi
    echo "エミュレーターを使えるようになった（Auth 9099・Firestore 8080・Functions 5001・Storage 9199、プロジェクト ${PROJECT_ID}）"
}

stop() {
    local pid
    if ! pid="$(running_pid)"; then
        echo "startで起動したエミュレーターは動いていない"
        rm -f "${PID_FILE}"
        return 0
    fi
    # SIGINTなら、firebaseがJava（Firestore）・Node（Functions）の子プロセスも止める
    kill -INT "${pid}"
    local waited=0
    while kill -0 "${pid}" 2>/dev/null; do
        if (( waited >= 30 )); then
            echo "warning: 30秒待っても止まらないので、SIGTERMを送る" >&2
            kill -TERM "${pid}" 2>/dev/null || true
            break
        fi
        sleep 1
        waited=$((waited + 1))
    done
    rm -f "${PID_FILE}"
    echo "エミュレーターを止めた"
}

status() {
    if pid="$(running_pid)"; then
        echo "起動中（PID ${pid}、ログ: ${LOG_FILE}）"
    else
        echo "startで起動したエミュレーターは動いていない"
    fi
}

case "${1:-}" in
    start) start ;;
    stop) stop ;;
    status) status ;;
    *)
        echo "usage: $0 start|stop|status" >&2
        exit 2
        ;;
esac

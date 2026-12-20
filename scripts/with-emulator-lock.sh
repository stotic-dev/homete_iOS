#!/bin/bash
# Firebase Emulator Suiteに向けるテストを、Mac全体で1本ずつ流す（ADR-0081）
#
#   scripts/with-emulator-lock.sh <実行するコマンド...>
#
# エミュレーターはポートが決まっていて、Macに1つしか起動できない。行動テストのエミュレーター版はシナリオのたびに
# エミュレーターの中身を全部消すので、ほかのテストと同時に流すと、相手が入れたデータを途中で消してしまう。
# そのため、エミュレーターに向けるテスト（make test-emulator-clients・test-behavior BACKEND=emulator・
# test-behavior-simulator）はどれもこのロックを取ってから流す。worktreeが違っても同じロックを取るよう、/tmpに置く。
#
# ロックはflock（perl）で取る。持っているプロセスが終われば、異常終了でもカーネルが外すので、古いロックは残らない。
# PIDで生死を確かめる方法は、サンドボックスの中から他人のプロセスが見えず、生きているロックを古いと取り違えるので使わない。
set -euo pipefail

if [[ $# -eq 0 ]]; then
    echo "usage: $0 <command...>" >&2
    exit 64
fi

LOCK_FILE="${HOMETE_EMULATOR_LOCK_FILE:-/tmp/homete-firebase-emulator-tests.lock}"

exec /usr/bin/perl -MFcntl=:flock,SEEK_SET -e '
    my ($file, @command) = @ARGV;
    open(my $lock, "+>>", $file) or die "error: エミュレーターのテストのロックを開けない: $file: $!\n";
    unless (flock($lock, LOCK_EX | LOCK_NB)) {
        seek($lock, 0, SEEK_SET);
        my $holder = <$lock> // "";
        chomp $holder;
        print STDERR "別のエミュレーターのテストが流れている（$holder）。終わるまで待つ: $file\n";
        flock($lock, LOCK_EX) or die "error: ロックを取れない: $!\n";
    }
    # 待っている人に、誰が持っているかを見せる
    truncate($lock, 0);
    my $previous = select($lock);
    $| = 1;
    select($previous);
    print $lock "PID $$ / $ENV{PWD}\n";

    # execすると、開いたファイルがclose-on-execで閉じてロックが外れるので、子プロセスとして流して終わるまで持つ
    my $status = system { $command[0] } @command;
    exit 127 if $status == -1;
    exit 128 + ($status & 127) if $status & 127;
    exit $status >> 8;
' "$LOCK_FILE" "$@"

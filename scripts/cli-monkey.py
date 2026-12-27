#!/usr/bin/env python3
"""homete-cli をランダムに操作して、クラッシュ・ハング・不整合を探すモンキーテスト。

各ステップで `ls` の availableActions から1つを選んで `do` し、次を検出する。

- crash: プロセスの異常終了（fatalError・preconditionを含む）
- hang: 1つのコマンドの応答がタイムアウトした
- notAvailable: 並んでいた操作が actionNotAvailable・unknownAction で返った
- invalidArguments: 妥当なつもりの引数で invalidArguments が返った（引数の推測の誤りもありうる）
- unexpectedError: 上記以外の ok:false、または読めない出力
- deadEnd: 操作が1つも並ばない
- unsettled: `do` が返したスナップショットと、直後の `ls` が食い違う
- internalError: このスクリプト自身の想定外の例外（そのシナリオ・シードの手順を残し、ほかの結果は失わない）

同じシナリオ・シードを渡せば同じ手順を再現する。見つけた手順は --replay で流し直せる。

    make cli-monkey SEEDS=5 STEPS=200                 # 全シナリオ（結果は Build/cli-monkey/report.json）
    make cli-monkey SCENARIOS="today board" START_SEED=3
    make cli-monkey-replay INDEX=0                    # report.json の issues[0] の最小の手順を流し直す
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import random
import re
import select
import subprocess
import sys
import time
import traceback
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLI = ROOT / "AgentToolsPackage/.build/debug/homete-cli"
# 動かすCLIのコマンド。検出の仕組みを模擬のCLIで確かめるときは HOMETE_CLI_MONKEY_COMMAND で差し替える
CLI_COMMAND = os.environ.get("HOMETE_CLI_MONKEY_COMMAND", str(CLI)).split()
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
TIME_RE = re.compile(r"^\d{2}:\d{2}$")
TOKEN = r"[A-Za-z0-9_\-]+"
INVALID_VALUES = ["", "zzz-invalid", "-1", "99999", "1.5", "2026-13-40", "　"]
FREE_TEXTS = ["洗濯", "ありがとう", "a", "テスト" * 30, "🧹掃除", " 前後に空白 ", "改\n行"]


class CLIProcess:
    def __init__(self, scenario: str, backend: str, timeout: float):
        self.timeout = timeout
        self.proc = subprocess.Popen(
            [*CLI_COMMAND, "--scenario", scenario, "--backend", backend],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        os.set_blocking(self.proc.stderr.fileno(), False)
        # 標準出力は、行の途中で止まっても期限で打ち切れるよう、非ブロッキングでバイト列のまま読んで行に区切る
        self.stdout_fd = self.proc.stdout.fileno()
        os.set_blocking(self.stdout_fd, False)
        self.stdout_buffer = b""
        self.stderr_chunks: list[str] = []

    def drain_stderr(self) -> None:
        try:
            while True:
                chunk = self.proc.stderr.read()
                if not chunk:
                    break
                self.stderr_chunks.append(chunk)
        except (BlockingIOError, TypeError, ValueError):
            pass

    @property
    def stderr_tail(self) -> str:
        self.drain_stderr()
        return "".join(self.stderr_chunks)[-3000:]

    def send(self, line: str) -> tuple[str, str]:
        """(kind, payload)。kind は ok / crash / hang"""
        if self.proc.poll() is not None:
            return "crash", f"exit {self.proc.returncode}"
        try:
            self.proc.stdin.write(line + "\n")
            self.proc.stdin.flush()
        except BrokenPipeError:
            self.proc.wait(timeout=5)
            return "crash", f"exit {self.proc.returncode}"
        deadline = time.monotonic() + self.timeout
        while b"\n" not in self.stdout_buffer:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                partial = self.stdout_buffer.decode("utf-8", "replace")[:300]
                return "hang", f"no complete line within {self.timeout}s" + (f" (partial: {partial})" if partial else "")
            ready, _, _ = select.select([self.stdout_fd], [], [], min(remaining, 0.5))
            self.drain_stderr()
            if ready:
                try:
                    chunk = os.read(self.stdout_fd, 65536)
                except BlockingIOError:
                    continue
                if chunk == b"":
                    try:
                        self.proc.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        pass
                    return "crash", f"exit {self.proc.returncode}"
                self.stdout_buffer += chunk
            elif self.proc.poll() is not None:
                return "crash", f"exit {self.proc.returncode}"
        line_bytes, self.stdout_buffer = self.stdout_buffer.split(b"\n", 1)
        return "ok", line_bytes.decode("utf-8", "replace") + "\n"

    def close(self) -> None:
        if self.proc.poll() is None:
            try:
                self.proc.stdin.write("quit\n")
                self.proc.stdin.flush()
                self.proc.wait(timeout=3)
            except Exception:
                self.proc.kill()
        self.drain_stderr()


# MARK: - 引数の値を選ぶ


def walk(node, path=()):
    """スナップショットの (キーの列, 値) を全部たどる"""
    yield path, node
    if isinstance(node, dict):
        for k, v in node.items():
            yield from walk(v, path + (k,))
    elif isinstance(node, list):
        for v in node:
            yield from walk(v, path)


def strings_under(snapshot: dict, key_pred) -> list[str]:
    values: list[str] = []
    for path, value in walk(snapshot):
        if path and key_pred(path[-1]) and isinstance(value, (str, int)) and not isinstance(value, bool):
            values.append(str(value))
        if path and key_pred(path[-1]) and isinstance(value, list):
            values += [str(v) for v in value if isinstance(v, (str, int)) and not isinstance(v, bool)]
    return values


def enumerated_in_summary(summary: str, arg: str) -> list[str]:
    """summary の `arg: a・b・c` を読む"""
    found: list[str] = []
    for m in re.finditer(rf"`?{arg}`?\s*[:：]\s*((?:`?{TOKEN}`?\s*[・/、,]\s*)+`?{TOKEN}`?)", summary):
        found += re.findall(TOKEN, m.group(1))
    return found


def range_in_summary(summary: str, arg: str) -> tuple[int, int] | None:
    m = re.search(rf"{arg}[^0-9]{{0,8}}(\d+)\s*[〜~\-]\s*(\d+)", summary)
    if m:
        return int(m.group(1)), int(m.group(2))
    m = re.search(r"(\d+)\s*[〜~]\s*(\d+)", summary)
    if m:
        return int(m.group(1)), int(m.group(2))
    return None


def all_dicts(snapshot: dict):
    for _, value in walk(snapshot):
        if isinstance(value, dict):
            yield value


def candidates(arg: str, action: dict, args_so_far: dict, snapshot: dict) -> list[str]:
    summary = action.get("summary", "")
    enumerated = enumerated_in_summary(summary, arg)
    if enumerated:
        return enumerated
    if arg == "action":
        target = args_so_far.get("id")
        values: list[str] = []
        for d in all_dicts(snapshot):
            if target is not None and d.get("id") == target and isinstance(d.get("menuActions"), list):
                values += d["menuActions"]
            for k, v in d.items():
                if k.endswith("MenuActions") and isinstance(v, dict) and target in v:
                    values += v[target]
        if not values:
            values = strings_under(snapshot, lambda k: k == "bulkActions")
        if not values:
            values = strings_under(snapshot, lambda k: k.endswith("Actions") and k != "availableActions")
        return values
    if arg == "id" and "action" in action.get("arguments", []):
        values = [d["id"] for d in all_dicts(snapshot) if isinstance(d.get("menuActions"), list) and "id" in d]
        for d in all_dicts(snapshot):
            for k, v in d.items():
                if k.endswith("MenuActions") and isinstance(v, dict):
                    values += list(v.keys())
        if values:
            return values
    if arg in ("id", "ids", "item"):
        values = strings_under(snapshot, lambda k: k == "id" or k.endswith("Id") or k.endswith("Ids") or k == "ids")
        for d in all_dicts(snapshot):
            for k, v in d.items():
                if k.endswith("MenuActions") and isinstance(v, dict):
                    values += list(v.keys())
        return values
    if arg == "userId":
        return strings_under(snapshot, lambda k: k in ("userId", "selectableMemberIds", "memberIds") or k.endswith("UserId"))
    if arg in ("date", "day"):
        values = [v for v in strings_under(snapshot, lambda k: True) if DATE_RE.match(v)]
        # 選べる範囲を出している画面では、範囲の中の日だけを選ぶ（yyyy-MM-dd は文字列の順で比べられる）
        for d in all_dicts(snapshot):
            for k, v in d.items():
                if k.endswith("DateRange") and isinstance(v, dict) and "start" in v and "end" in v:
                    values = [x for x in values if v["start"] <= x <= v["end"]] or [v["start"], v["end"]]
        return values or ["2026-01-01", "2026-01-02", "2025-12-31"]
    if arg == "time":
        values = [v for v in strings_under(snapshot, lambda k: True) if TIME_RE.match(v)]
        return values + ["09:00", "21:30"]
    if arg in ("isEnabled", "completed"):
        return ["true", "false"]
    if arg in ("point", "count", "scale", "x", "y"):
        rng = range_in_summary(summary, arg)
        lo, hi = rng if rng else ((1, 100) if arg == "point" else (1, 3))
        if arg == "scale":
            return ["1", "1.5", "2", "0.5"]
        if arg in ("x", "y"):
            return ["0", "0.5", "10", "100"]
        return [str(v) for v in sorted({lo, hi, (lo + hi) // 2})]
    if arg in ("title", "name", "body", "message", "text"):
        existing = strings_under(snapshot, lambda k: k in ("title", "name", "userName"))
        return FREE_TEXTS + existing[:3]
    if arg in ("tab", "source", "type", "kind", "trigger", "category", "effort", "result"):
        values = strings_under(snapshot, lambda k: k.lower().endswith(arg.lower()))
        return values or ["success", "failure", "cancel", "true", "false"]
    return strings_under(snapshot, lambda k: k == arg) or ["x"]


@dataclass
class Choice:
    request: dict
    deliberately_invalid: bool


def choose(rng: random.Random, snapshot: dict, invalid_rate: float) -> Choice:
    action = rng.choice(snapshot["availableActions"])
    arguments: dict[str, str] = {}
    invalid = False
    for arg in action.get("arguments", []):
        if rng.random() < invalid_rate:
            arguments[arg] = rng.choice(INVALID_VALUES)
            invalid = True
            continue
        values = candidates(arg, action, arguments, snapshot)
        if not values:
            arguments[arg] = rng.choice(INVALID_VALUES)
            invalid = True
            continue
        arguments[arg] = rng.choice(sorted(set(values)))
    request = {"action": action["name"]}
    if arguments:
        request["arguments"] = arguments
    return Choice(request, invalid)


# MARK: - 1回の実行


@dataclass
class Issue:
    kind: str
    scenario: str
    seed: int
    step: int
    screen: str
    steps: list[str]
    detail: str
    stderr: str = ""

    def signature(self) -> str:
        if self.kind == "internalError":
            detail = self.detail.strip().splitlines()[-1] if self.detail.strip() else ""
        elif self.kind in ("invalidArguments", "notAvailable", "unsettled"):
            detail = self.detail.split(" ")[0].split(":")[0]
        elif self.kind == "deadEnd":
            detail = ""
        else:
            detail = re.sub(r"\d+", "N", self.detail)[:160]
        return f"{self.kind}|{self.screen}|{detail}"


@dataclass
class RunResult:
    scenario: str
    seed: int
    steps_done: int = 0
    issues: list[Issue] = field(default_factory=list)
    screens: set[str] = field(default_factory=set)
    actions: set[str] = field(default_factory=set)


def hinted_retry(request: dict, message: str, rng: random.Random) -> dict | None:
    """invalidArguments のメッセージの末尾の（a・b）から選び直す。挙げた値が無ければ None"""
    m = re.search(r"（([^（）]*)）\s*$", message)
    numeric = re.search(r"(\d+)〜(\d+) の整数", message)
    listed = re.search(r"\[(\"[^\]]*)\]", message)
    single = re.search(r"([A-Za-z0-9_\-:.]+) を指定する", message)
    if numeric:
        hint = [str(rng.randint(int(numeric.group(1)), int(numeric.group(2))))]
    elif listed:
        hint = json.loads("[" + listed.group(1) + "]")
    elif single:
        hint = [single.group(1)]
    elif m:
        if not m.group(1).strip():
            return None
        hint = [v for v in re.split(r"[・、,]\s*", m.group(1)) if re.fullmatch(r"[A-Za-z0-9_\-:.]+", v)]
    else:
        runs = re.findall(r"[A-Za-z0-9_\-:.]+(?:・[A-Za-z0-9_\-:.]+)+", message)
        hint = runs[-1].split("・") if runs else []
    names = re.findall(r"^(\w+) ", message)
    if not hint or not names or names[0] not in request.get("arguments", {}):
        return None
    retry = json.loads(json.dumps(request))
    if names[0] == "ids":
        # 並べ替えは全部のIDを1回ずつ並べる
        shuffled = list(hint)
        rng.shuffle(shuffled)
        retry["arguments"]["ids"] = ",".join(shuffled)
    else:
        retry["arguments"][names[0]] = rng.choice(hint)
    return retry


def parse(line: str):
    try:
        return json.loads(line)
    except json.JSONDecodeError:
        return None


def decode(line: str) -> dict | None:
    """CLIの1行の応答を読む。形が崩れていれば None（ok なら snapshot、ok:false なら error がオブジェクトであること）"""
    response = parse(line)
    if not isinstance(response, dict) or not isinstance(response.get("ok"), bool):
        return None
    if response["ok"]:
        snapshot = response.get("snapshot")
        if not isinstance(snapshot, dict) or not isinstance(snapshot.get("availableActions"), list):
            return None
    elif not isinstance(response.get("error"), dict):
        return None
    return response


def normalized(snapshot: dict) -> str:
    return json.dumps(snapshot, sort_keys=True, ensure_ascii=False)


def run_one(scenario: str, seed: int, steps: int, backend: str, timeout: float, invalid_rate: float,
            fixed_steps: list[str] | None = None) -> RunResult:
    """fixed_steps を渡すと、乱数ではなくその手順を流す（再現・縮小用）"""
    rng = random.Random(f"{scenario}:{seed}")
    result = RunResult(scenario, seed)
    cli = CLIProcess(scenario, backend, timeout)
    history: list[str] = []

    def issue(kind: str, step: int, screen: str, detail: str):
        result.issues.append(Issue(kind, scenario, seed, step, screen, list(history), detail, cli.stderr_tail))

    def settled(step: int, screen: str, action: str) -> bool:
        """直後の ls が do の返したスナップショットと同じか確かめる。続けられないときは False"""
        nonlocal snapshot
        kind, out = cli.send("ls")
        if kind != "ok":
            issue(kind, step, screen, f"ls after {action}: {out}")
            return False
        again = decode(out)
        if again is None or not again["ok"]:
            issue("unexpectedError", step, screen, f"ls after {action}: {out.strip()[:300]}")
            return False
        if normalized(again["snapshot"]) != normalized(snapshot):
            issue("unsettled", step, screen, f"{action}: do と直後の ls が違う ({diff(snapshot, again['snapshot'])})")
            snapshot = again["snapshot"]
        return True

    try:
        kind, out = cli.send("ls")
        if kind != "ok":
            issue(kind, 0, "-", f"initial ls: {out}")
            return result
        response = decode(out)
        if response is None or not response["ok"]:
            issue("unexpectedError", 0, "-", f"initial ls: {out.strip()[:300]}")
            return result
        snapshot = response["snapshot"]
        total = len(fixed_steps) if fixed_steps is not None else steps
        for step in range(1, total + 1):
            screen = snapshot.get("currentScreen", "?")
            result.screens.add(screen)
            if fixed_steps is None:
                if not snapshot.get("availableActions"):
                    issue("deadEnd", step - 1, screen, f"no actions on {screen}")
                    break
                choice = choose(rng, snapshot, invalid_rate)
                line = "do " + json.dumps(choice.request, ensure_ascii=False)
                deliberately_invalid = choice.deliberately_invalid
            else:
                line = fixed_steps[step - 1]
                deliberately_invalid = False
            history.append(line)
            request = json.loads(line[3:])
            result.actions.add(f"{screen}:{request['action']}")
            # 縮小・再現で手順を削ると、前提の操作が無くなって並んでいない操作を押すことがある。その拒否は正常なので数えない
            listed = request["action"] in {a["name"] for a in snapshot.get("availableActions", [])}
            kind, out = cli.send(line)
            result.steps_done = step
            if kind != "ok":
                issue(kind, step, screen, f"{request['action']}: {out}")
                break
            response = decode(out)
            if response is None:
                issue("unexpectedError", step, screen, f"undecodable: {out.strip()[:300]}")
                break
            if not response["ok"]:
                code = str(response["error"].get("code", "?"))
                message = str(response["error"].get("message", ""))
                if code in ("actionNotAvailable", "unknownAction"):
                    if listed:
                        issue("notAvailable", step, screen, f"{request['action']}: {code} {message}")
                elif code == "invalidArguments" and deliberately_invalid:
                    pass
                elif code == "invalidArguments" and fixed_steps is not None:
                    issue("invalidArguments", step, screen, f"{request['action']} {request.get('arguments')}: {message}")
                elif code == "invalidArguments":
                    retry = hinted_retry(request, message, rng)
                    if retry is None:
                        issue("invalidArguments", step, screen,
                              f"{request['action']} {request.get('arguments')}: {message}")
                    else:
                        # 推測した値が外れただけなら、エラーが挙げた値で押し直す
                        line = "do " + json.dumps(retry, ensure_ascii=False)
                        history[-1] = line
                        kind, out = cli.send(line)
                        if kind != "ok":
                            issue(kind, step, screen, f"{retry['action']}: {out}")
                            break
                        response = decode(out)
                        if response is None:
                            issue("unexpectedError", step, screen, f"undecodable: {out.strip()[:300]}")
                            break
                        if response["ok"]:
                            snapshot = response["snapshot"]
                            if not settled(step, screen, retry["action"]):
                                break
                            continue
                        issue("invalidArguments", step, screen,
                              f"{retry['action']} {retry.get('arguments')}（エラーが挙げた値）: "
                              f"{response['error'].get('message', '')}")
                else:
                    issue("unexpectedError", step, screen, f"{request['action']}: {code} {message}")
                kind, out = cli.send("ls")
                if kind != "ok":
                    issue(kind, step, screen, f"ls after error: {out}")
                    break
                again = decode(out)
                if again is None or not again["ok"]:
                    issue("unexpectedError", step, screen, f"ls after error: {out.strip()[:300]}")
                    break
                snapshot = again["snapshot"]
                continue
            snapshot = response["snapshot"]
            if not settled(step, screen, request["action"]):
                break
        if fixed_steps is not None and not snapshot.get("availableActions"):
            issue("deadEnd", len(fixed_steps), snapshot.get("currentScreen", "?"), "no actions")
    except Exception:
        # スクリプト自身の想定外の例外でも、このシナリオ・シードの手順を残し、ほかの結果を失わない
        issue("internalError", len(history), "-", traceback.format_exc(limit=5))
    finally:
        cli.close()
    return result


def diff(a, b, path="") -> str:
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if a.get(k) != b.get(k):
                return diff(a.get(k), b.get(k), f"{path}.{k}")
        return path
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        for i, (x, y) in enumerate(zip(a, b)):
            if x != y:
                return diff(x, y, f"{path}[{i}]")
    return f"{path}: {json.dumps(a, ensure_ascii=False)[:120]} → {json.dumps(b, ensure_ascii=False)[:120]}"


# MARK: - 縮小


def reproduces(issue: Issue, steps: list[str], backend: str, timeout: float) -> bool:
    result = run_one(issue.scenario, issue.seed, 0, backend, timeout, 0, fixed_steps=steps)
    return any(i.kind == issue.kind and i.screen == issue.screen and i.step == len(steps) for i in result.issues)


def shrink(issue: Issue, backend: str, timeout: float) -> list[str]:
    steps = issue.steps[: issue.step]
    if not reproduces(issue, steps, backend, timeout):
        return steps
    i = 0
    while i < len(steps) - 1:
        trial = steps[:i] + steps[i + 1:]
        if reproduces(issue, trial, backend, timeout):
            steps = trial
        else:
            i += 1
    return steps


# MARK: - main


def list_scenarios() -> list[str]:
    out = subprocess.run([str(CLI), "--scenario", "today", "--backend", "fixture"], input="scenarios\nquit\n",
                         capture_output=True, text=True, timeout=60).stdout
    return [s["name"] for s in json.loads(out.splitlines()[0])["scenarios"]]


def command_run(args) -> None:
    scenarios = args.scenario or list_scenarios()
    if args.backend == "emulator" and args.jobs != 1:
        # CLIは起動のたびにエミュレーターの中身を消すので、並べて流すと互いのデータを消し合う
        print("emulator では --jobs 1 で流す", file=sys.stderr)
        args.jobs = 1
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    jobs = [(s, seed) for s in scenarios for seed in range(args.start_seed, args.start_seed + args.seeds)]
    started = time.monotonic()
    results: list[RunResult] = []
    with concurrent.futures.ProcessPoolExecutor(max_workers=args.jobs) as pool:
        futures = {
            pool.submit(run_one, s, seed, args.steps, args.backend, args.timeout, args.invalid_rate): (s, seed)
            for s, seed in jobs
        }
        for n, future in enumerate(concurrent.futures.as_completed(futures), 1):
            scenario, seed = futures[future]
            try:
                result = future.result()
            except Exception:
                # ワーカーのプロセスごと落ちても（BrokenProcessPool など）、ほかのシナリオの結果は残して報告に書く
                result = RunResult(scenario, seed)
                result.issues.append(Issue("internalError", scenario, seed, 0, "-", [], traceback.format_exc(limit=5)))
            results.append(result)
            if result.issues:
                print(f"[{n}/{len(jobs)}] {result.scenario} seed={result.seed}: "
                      + ", ".join(i.kind for i in result.issues), flush=True)
    elapsed = time.monotonic() - started

    groups: dict[str, list[Issue]] = {}
    for result in results:
        for i in result.issues:
            groups.setdefault(i.signature(), []).append(i)
    summary = []
    for sig, issues in sorted(groups.items(), key=lambda kv: (kv[1][0].kind, kv[0])):
        first = min(issues, key=lambda i: i.step)
        try:
            minimal = shrink(first, args.backend, args.timeout) if args.shrink else first.steps[: first.step]
        except Exception:
            minimal = first.steps[: first.step]
        entry = {
            "kind": first.kind,
            "screen": first.screen,
            "detail": first.detail,
            "occurrences": len(issues),
            "scenarios": sorted({i.scenario for i in issues}),
            "scenario": first.scenario,
            "seed": first.seed,
            "step": first.step,
            "minimal_steps": minimal,
            "stderr_tail": first.stderr[-1500:],
        }
        summary.append(entry)
    total_steps = sum(r.steps_done for r in results)
    report = {
        "backend": args.backend,
        "scenarios": len(scenarios),
        "runs": len(results),
        "total_steps": total_steps,
        "elapsed_seconds": round(elapsed, 1),
        "screens": sorted({s for r in results for s in r.screens}),
        "distinct_actions": len({a for r in results for a in r.actions}),
        "issues": summary,
    }
    (out_dir / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2))
    print(f"runs={len(results)} steps={total_steps} elapsed={elapsed:.0f}s issues={len(summary)} → {out_dir / 'report.json'}")


def command_replay(args) -> None:
    entry = json.loads(Path(args.file).read_text())
    if "issues" in entry:
        entry = entry["issues"][args.index]
    steps = entry["minimal_steps"]
    cli = CLIProcess(entry["scenario"], args.backend, args.timeout)
    for line in ["ls"] + steps:
        kind, out = cli.send(line)
        print(f"> {line}\n< [{kind}] {out.strip()[:2000]}")
        if kind != "ok":
            print(cli.stderr_tail)
            break
        response = decode(out)
        if response is None:
            print("< [unexpectedError] 応答を読めない")
            continue
        if not line.startswith("do ") or not response["ok"]:
            continue
        # 探索と同じく、do の直後の ls が do の返したスナップショットと同じかを見る（unsettled）
        kind, again_out = cli.send("ls")
        if kind != "ok":
            print(f"> ls\n< [{kind}] {again_out.strip()}")
            print(cli.stderr_tail)
            break
        again = decode(again_out)
        if again is None or not again["ok"]:
            print(f"> ls\n< [unexpectedError] {again_out.strip()[:2000]}")
        elif normalized(again["snapshot"]) != normalized(response["snapshot"]):
            print(f"> ls\n< [unsettled] do と直後の ls が違う ({diff(response['snapshot'], again['snapshot'])})")
    cli.close()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    run = sub.add_parser("run")
    run.add_argument("--scenario", action="append", help="流すシナリオ（複数可）。省略すると全シナリオ")
    run.add_argument("--seeds", type=int, default=5)
    run.add_argument("--start-seed", type=int, default=0)
    run.add_argument("--steps", type=int, default=200)
    run.add_argument("--jobs", type=int, default=4)
    run.add_argument("--timeout", type=float, default=20)
    run.add_argument("--invalid-rate", type=float, default=0.05, help="引数をわざと不正な値にする割合")
    run.add_argument("--backend", default="fixture")
    run.add_argument("--no-shrink", dest="shrink", action="store_false")
    run.add_argument("--out", default="Build/cli-monkey")
    replay = sub.add_parser("replay", help="report.json の issues の1件（JSON）を流し直す")
    replay.add_argument("file", help="report.json（--index で何件目か選ぶ）か、その issues の1件を書き出したJSON")
    replay.add_argument("--index", type=int, default=0)
    replay.add_argument("--backend", default="fixture")
    replay.add_argument("--timeout", type=float, default=20)
    args = parser.parse_args()
    {"run": command_run, "replay": command_replay}[args.command](args)


if __name__ == "__main__":
    main()

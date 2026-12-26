## タイトル: CLIの一番下の画面を、画面ごとの名前・状態・操作の求め方を持つstructにする

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-27
* 関連: [ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、Issue #560、PR #659

## 文脈、背景や問題点の説明

`AgentSession.Root`（CLI・行動テストが一番下に出している画面）はenumで、`AppIntrospector`は画面の名前・状態・操作・`settle()`の後の処理を、
それぞれ`Root`のswitchで画面ごとの関数へ振り分けていた。画面を足すたびに4か所へ1行ずつ足すことになり、
循環的複雑度・関数の長さのSwiftLintの警告が増え、#560で並行して画面を足すPRがどれも同じ行で衝突していた。
画面ごとの求め方を、共有の分岐を通さずにどう`AppIntrospector`へ渡すか。

## 決定事項

* `AgentSession.Root`をenumから、画面の名前・状態・操作・`settle()`の後の処理（iOSの`onDismiss`にあたるもの。無ければ`nil`）を
  `@MainActor`のクロージャで持つstructにする
* 画面ごとの作り方（`static func dashboard(_:calendar:)`など）は、その画面の操作と同じファイル（`AppIntrospector+Dashboard.swift`など）に置く。
  作り方の名前と引数はenumのcaseと同じにし、シナリオ側の書き方（`.dashboard(viewModel, calendar: calendar)`）は変えない
* `AppIntrospector`は、今の`Root`のクロージャを呼ぶだけにし、画面ごとの分岐を持たない
* シナリオ側の`Scenario.makeRoot`は、シナリオの設定のenum（`Scenario.Root`）の網羅性の検査を残したいのでswitchのままにし、
  渡す依存を`ScenarioRootDependencies`にまとめて1行ずつ振り分ける。分岐の数による循環的複雑度の警告は、この関数だけ止める

## 考慮した選択肢

* **enumのまま、4つのswitchを1つにまとめる**（switchで画面ごとの名前・状態・操作の組を返す）: 変更は小さく、`Root`をパターンマッチで見分けられ、
  caseの足し忘れをコンパイラが見つける。ただ、画面の数だけ分岐が残るので警告は消えず（止めるしかない）、画面を足すPRは同じswitchの行で衝突し続ける
* **enumのcaseに持たせる値を、共通のプロトコル（`IntrospectedScreen`など）に準拠させる**: ViewModel（`HometeAppCore`）に後から準拠を足すことになり、
  代役は`any XxxHosting`の存在型で持っているため準拠を足せない。画面ごとにラッパーの型が要り、structより記述が増える
* **画面ごとのクロージャを持つstructにし、作り方を画面ごとのファイルに置く（採用）**

## 決定結果

### 決定にあたり考慮したメリット

* 画面を足すときに、`AppIntrospector`・`AgentSession`の共有の行に足さずに済み、並行するPRの衝突がシナリオの振り分けの1行に減る
* 画面の名前・状態・操作の求め方が、画面ごとのファイルにそろう
* このあと、画面をまたぐシート・pushを表す（`screenStack`）ときも、画面ごとの作り方の中で重ねた画面を返せばよく、共有の分岐を増やさずに済む

### 決定にあたり考慮したデメリット

* `Root`を外からパターンマッチで見分けられなくなる。今は行動テストもCLIも`Root`の中身を見ていないが、見分ける必要が出たら、画面の名前で見分けるか、作り方に情報を足す
* `Root`の作り方を足し忘れても、コンパイラは見つけない（シナリオ側の`Scenario.Root`のswitchは網羅性を検査するので、シナリオを足して作り方が無ければコンパイルが通らない）
* 名前・状態・操作の組み合わせを作り方ごとに書くので、状態の`currentScreen`と画面の名前の求め方が食い違わないよう、状態は`AppIntrospector.currentScreen`を通して読む

## 参考

* [doc/tech/agent-cli.md](../tech/agent-cli.md) の「画面・操作・シナリオを足す」

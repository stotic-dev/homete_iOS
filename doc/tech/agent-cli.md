# CLIと行動テストでアプリの振る舞いを確かめる

> この仕組みを入れた背景は [ADR-0072](../adr/0072-app-core-view-models-and-behavior-cli.md) を参照。
> いくつもの画面から開くシートを、開く元の画面の代役から動かしている経緯は [ADR-0077](../adr/0077-housework-memo-edit-view-model-and-host-fixture.md) を参照。
> 端末内の保存を本物で通し、行動テストをLinux（Ubuntu）のCIで流している経緯は [ADR-0080](../adr/0080-split-persistence-target-and-linux-behavior-ci.md) を参照。

`AgentToolsPackage` の `homete-cli` と行動テストは、`HometeAppCore` のViewModel（iOSのアプリが使うものと同じ）を、
シミュレーターを起動せずに動かす。ViewModelにした画面の振る舞いを短い周期で確かめるときは、まずここで確かめる。

| 道具 | 使いどころ |
|---|---|
| `make run-cli` | 画面の状態と操作を対話的に確かめる。実装の途中で「この操作でこうなるか」を見る |
| `make test-behavior` | 一連の振る舞いを行動テストとして残し、CIで流し続ける |
| `make test-affected` | ViewModel単体（`HometeAppCoreTests`）・Store（`HometeDomainTests`）のユニットテスト |

見た目（レイアウト・文言）は確かめられない。それはVRTとシミュレーターで確かめる（`swift-code-verification`・`simulator-e2e-check` スキル）。

いまCLIから動かせる画面は、ダッシュボードの「今日の家事」と「完了にするシート」、家事メモの編集シート、貢献度のサマリーカードと分析画面。ほかの画面は、ViewModelにしたときに足す（下の「画面・操作・シナリオを足す」）。

一番下の画面はシナリオで決まる。メモの編集シートは家事・テンプレート・いつもの家事のどこからでも開く共通のシートなので、開く元の画面は代役（`FixtureMemoEditHost`。画面名 `memoEditHost`）にしている。代役は、保存されたメモを自分のメモにして `memoEditHost.memo` に出すことと、シートを開き直すことだけをする。

貢献度のサマリーカードは、ダッシュボードの一部だがダッシュボード全体はまだViewModelになっていないため、カード（`ContributionSummaryViewModel`。画面名 `contributionSummary`）を一番下の画面にする。
メモの編集シートと違って開く元の代役は置かない。分析画面へ進むかはカード自身のViewModelが持っていて、代わりに受け持つ役目が無いため。ダッシュボードをViewModelにしたら、カードをその子にする。

## CLIを動かす

```bash
make run-cli                                  # シナリオ today（今日の家事が3件）で起動
make run-cli SCENARIO=complete-fails-once     # シナリオを選ぶ
make run-cli SCENARIO=memo-edit               # メモの編集シートから始める
```

標準入力から1行に1つのコマンドを受け取り、標準出力へ1行に1つのJSONを返す。ビルドのログ・Storeの`print`などの診断は標準エラー出力に出るので、
標準出力はそのままJSONとして読める。

| コマンド | 返すもの |
|---|---|
| `ls` | 今の画面・状態・実行できる操作（`snapshot`） |
| `do <JSON>` | 操作を実行し、非同期の処理（書き込み）が終わった後の `snapshot` |
| `scenarios` | 選べるシナリオ |
| `quit` | 終了する |

まとめて流すときはパイプで渡す。

```bash
printf '%s\n' \
  'do {"action":"complete","arguments":{"id":"laundry"}}' \
  'do {"action":"selectEffort","arguments":{"effort":"hard"}}' \
  'do {"action":"toggleMember","arguments":{"userId":"partner"}}' \
  'do {"action":"save"}' \
  'do {"action":"finishPraise"}' \
  | make run-cli 2>/dev/null
```

### 出力

```json
{"ok":true,"snapshot":{"availableActions":[{"arguments":[],"name":"dismiss","summary":"シートを下へスワイプして閉じる"}, …],
  "currentScreen":"houseworkComplete",
  "houseworkComplete":{"completedPoint":12,"effort":"hard","executors":[{"percentage":50,"userId":"own"},{"percentage":50,"userId":"partner"}],
    "houseworkId":"laundry","isCompleting":false,"selectableMemberIds":["own","partner"],"title":"洗濯","totalPoint":12},
  "todayHousework":{"completedCount":2,"incomplete":[{"id":"cleaning","point":20,"title":"掃除"}],"totalCount":3}}}
```

- `currentScreen` は一番上に出ている画面。`availableActions` はその画面（と、それを出している親のシートを閉じる操作）で実行できる操作だけが並ぶ
- iOSの画面で押せない・出ていない操作も並ばない。完了にしている途中は `save`・`close`・`dismiss` が無く、完了にした後は入力と `close` が無く `finishPraise` が並ぶ。`dismissError` はエラーが出ているときだけ並ぶ
- 一番下の画面に関係ない項目は出ない。メモのシナリオでは `todayHousework` が無く、`memoEditHost`（とシートを出している間は `houseworkMemoEdit`）が入る
- 未完了の家事は、iOSと同じくポイントの大きい順に並ぶ
- 受け付けられない操作は `{"ok":false,"error":{"code":"…","message":"…"}}` で返り、続くコマンドも受け付ける

| `error.code` | 意味 |
|---|---|
| `invalidRequest` | JSONとして読めない・不明なコマンド |
| `unknownAction` | そういう名前の操作は無い |
| `actionNotAvailable` | 今の画面・状態では実行できない（シートが出ている間の背景の操作など） |
| `invalidArguments` | 引数が足りない・余っている・値が読めない |

### 今ある操作

| 画面 | 操作 | ViewModelへ送るAction |
|---|---|---|
| `todayHousework` | `complete`（`id`。未完了の家事があるときだけ） | `TodayHouseworkViewModel.Action.completeTapped` |
| `houseworkComplete` | `selectEffort`（`effort`: `normal`・`hard`・`veryHard`） | `HouseworkCompleteViewModel.Action.effortSelected` |
| `houseworkComplete` | `toggleMember`（`userId`） | `.memberToggled` |
| `houseworkComplete` | `save`（完了にできるときだけ） | `.completeTapped` |
| `houseworkComplete` | `close`（完了にする前だけ） | `.closeTapped` |
| `houseworkComplete` | `dismiss`（完了にしている途中は無い） | `TodayHouseworkViewModel.Action.completionDismissed`（シートを下へスワイプ） |
| `houseworkComplete` | `finishPraise`（完了にした後だけ） | `.praiseFinished` |
| `houseworkComplete` | `dismissError`（エラーが出ているときだけ） | `.errorDismissed` |
| `memoEditHost` | `openMemo` | 代役が`HouseworkMemoEditViewModel`を作ってシートを出す |
| `houseworkMemoEdit` | `inputText`（`text`。入力欄の内容を置き換える） | `HouseworkMemoEditViewModel.Action.textChanged` |
| `houseworkMemoEdit` | `addItem`（項目を足せるときだけ。IDは `item-1` から順に振る） | `.itemAddTapped` |
| `houseworkMemoEdit` | `editItem`（`id`・`title`。項目があるときだけ） | `.itemTitleChanged` |
| `houseworkMemoEdit` | `removeItem`（`id`。項目があるときだけ） | `.itemRemoveTapped` |
| `houseworkMemoEdit` | `showPremium`（無料プランで上限を超えたときだけ） | `.upgradeTapped` |
| `houseworkMemoEdit` | `save`（変更があり、上限を超えていないときだけ） | `.saveTapped` |
| `houseworkMemoEdit` | `close`（変更があれば破棄の確認を出す） | `.closeTapped` |
| `houseworkMemoEdit` | `dismiss`（変更が無いときだけ） | 代役がViewModelを閉じてシートを外す（シートを下へスワイプ） |
| `houseworkMemoEdit` | `confirmDiscard` / `cancelDiscard`（破棄の確認を出している間だけ。ほかの操作は並ばない） | `.discardConfirmed` / `.discardConfirmDismissed` |
| `houseworkMemoEdit` | `closePaywall`（ペイウォールを出している間だけ。ほかの操作は並ばない） | `.paywallDismissed` |
| `contributionSummary` | `showAnalytics`（今月の記録があるときだけ） | `ContributionSummaryViewModel.Action.analyticsTapped` |
| `contributionAnalytics` | `selectPeriodType`（`type`: `week`・`month`・`year`） | `ContributionAnalyticsViewModel.Action.periodTypeSelected` |
| `contributionAnalytics` | `showPreviousPeriod` | `.previousPeriodTapped` |
| `contributionAnalytics` | `showNextPeriod`（直近の期間でないときだけ） | `.nextPeriodTapped` |
| `contributionAnalytics` | `showLatestAchievedPeriod`（期間中に記録が無いときだけ） | `.latestAchievedPeriodTapped` |
| `contributionAnalytics` | `showPremium`（無料プランで保存期間を超えたときだけ） | `.upgradeTapped` |
| `contributionAnalytics` | `removeAds`（広告を出しているときだけ） | `.removeAdsTapped` |
| `contributionAnalytics` | `back` | `ContributionSummaryViewModel.Action.analyticsDismissed`（戻る） |
| `contributionAnalytics` | `closePaywall`（ペイウォールを出している間だけ。ほかの操作は並ばない） | `.paywallDismissed` |

シートの上でプレミアムプランを購読して戻る操作は、CLIには無い（購読はペイウォールの中で行われ、ViewModelは`.planChanged`を受け取るだけのため）。上限がその場で変わることは`HometeAppCoreTests`の`HouseworkMemoEditViewModelTest`で確かめている。

### シナリオ

| 名前 | 開始時点 |
|---|---|
| `empty` | 今日の家事が無い |
| `today` | 今日の家事が3件（洗濯 `laundry`・掃除 `cleaning` が未完了、料理 `cooking` が完了済み）。自分 `own` とパートナー `partner` の2人 |
| `complete-fails-once` | `today` と同じ。最初の書き込みだけ失敗する |
| `completed-by-partner` | `today` と同じ画面。サーバーでは、洗濯をパートナーが先に完了にしている（画面はまだ未完了のまま） |
| `template-registered-by-partner` | `today` に、未登録のテンプレートの家事（ゴミ出し `template-trash-20260101`）を足した画面。サーバーでは、パートナーが別のID `partner-trash` で同じゴミ出しを登録して完了にしている |
| `memo-new` | メモの編集シートを出した状態。メモが無い家事に新しく書く（無料プラン。上限200文字） |
| `memo-edit` | `memo-new` と同じ画面で、書いてあるメモ（テキスト「駅前のスーパーで」と、チェック済みの牛乳 `milk`・未チェックの卵 `egg`）を直す（無料プラン） |
| `memo-new-premium` | `memo-new` と同じ。プレミアムプランを購読中（上限5,000文字） |
| `contribution` | 貢献度のサマリーカード。今日に自分の洗濯 `laundry`（10pt）とパートナーの料理 `cooking`（30pt）、40日前に自分の掃除 `cleaning`（20pt）、半年前にパートナーの買い物 `shopping`（15pt）を終えている。起動時に取得済みなのは今日の分だけで、前の期間へ戻ると追加でフェッチする（無料プラン。3ヶ月より前は保存期間の案内を出す） |
| `contribution-premium` | `contribution` と同じ。プレミアムプランを購読中（保存期間の制限と広告が無い） |

現在日時は2026/1/1 12:00（JST）に固定している。プロセスごとに新しい保存先を作るので、起動をまたいで完了は残らない。

### 外部依存と保存先

| 外部依存 | CLI・行動テストでの扱い |
|---|---|
| 端末内の保存（GRDBのDB・UserDefaults） | 本物（InfraPackageの `HometePersistence`）。シナリオの環境ごとに分けた保存先（`ScenarioStorage`）を使う |
| Firestore・Cloud Functionsなど | fixture（`FixtureHouseworkBackend` など）。成功・失敗はシナリオで決める |

外部依存の向き先（`ScenarioBackend`）には、fixtureのほかにFirebase Emulator Suite（`emulator`）がある（[ADR-0081](../adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)）。
エミュレーターでは、`HometeFirebaseClients` の本物のClientを通して、クエリ・データの変換・セキュリティルール・Callableまで確かめられる。
いまエミュレーターに向けて動かせる入口は、iOSシミュレーターの行動テスト（下の「エミュレーターに向けて行動テストを流す」）。CLIの入口はこれから足す。

- シナリオごとに、どの向き先で動くか（`Scenario.supportedBackends`）。書き込みの失敗を注入するシナリオ（`writeFailures`）はfixtureだけで動く
- エミュレーターに入れるユーザーとドキュメント（`Scenario.makeSeed()`）。fixtureと同じメンバー・サーバーに保存されている家事から作り、`ScenarioSeed.apply(to:)` でエミュレーターの中身を消してから入れる
- エミュレーターのREST API（InfraPackageの `HometeEmulatorSupport`）。ホストはFirebaseの標準の環境変数（`FIRESTORE_EMULATOR_HOST`・`FIREBASE_AUTH_EMULATOR_HOST`）と `FIREBASE_FUNCTIONS_EMULATOR_HOST` から読む
- エミュレーターに向けたFirebaseの構成（InfraPackageの `HometeEmulatorClients`）。`EmulatorFirebase.configure()` が `demo-homete` の `FirebaseApp` を作ってAuth・Firestore・Functionsを向け、ダミーのApp Checkのトークンを付ける。`signIn(uid:)` は署名の無いカスタムトークンでサインインする
- エミュレーターに向けたシナリオの環境（AgentToolsPackageの `HometeScenarioEmulator`）。`Scenario.makeEmulatorEnvironment(storage:firebase:)` がシードを入れて本人（`own`）でサインインし、本物のClientで `AgentSession` を作る
- `AgentSession.settle()` は、エミュレーターでは書き込みがサーバーに届き、購読の反映が落ち着くまで（`EmulatorFirebase.waitForSync`）も待つ。操作のあと非同期に進む変化は `AgentSession.waitUntil(timeout:_:)` で条件が満たされるまで待つ
- シナリオの環境は、fixtureでもエミュレーターでもFirestoreを購読しない。`completed-by-partner` のように、サーバーより古い画面から始めるシナリオがあるため。サーバー側だけで起きた変化（パートナーの操作・Functionsが書いたドキュメント）は画面に届かないので、確かめるときは `driver.serverItems()` でサーバーを読む。画面で確かめたいシナリオを足すときは、購読と、環境を手放すときの解除を足す

起動したエミュレーターに向けるテスト（`ScenarioSeedEmulatorTests`・InfraPackageの `EmulatorRoundTripTest`）は、`FIRESTORE_EMULATOR_HOST` があるときだけ流れる。CIでは飛ばされる。

- CLIは、起動ごとに一時ディレクトリへDBのファイルを作り、そのパスを標準エラー出力に出す。動かしている間は `sqlite3 <パス>` で中身を見られる。終了すると、DBのファイルとUserDefaultsのsuiteを消す
- 行動テストは、テストごとにメモリ上のDBと使い捨てのsuiteを使う（`BehaviorDriver` が作る）
- いまCLIから動かせる画面は、端末内の保存を使っていない。使う画面を足すときは、fixtureを作らず、`Scenario` の中で `storage.database`・`storage.userDefaults` から本物のClientを作って渡す（`HouseworkEntryHistoryClient.live(database:userDefaults:)`・`ScreenTutorialStateClient.live(userDefaults:)` など）

## 行動テストを書く・流す

```bash
make test-behavior                                      # 全部
make test-behavior FILTER=HouseworkCompleteBehaviorTests
```

テストは `AgentToolsPackage/Tests/HometeBehaviorTests/` に置き、`BehaviorDriver` でCLIと同じ `AppIntrospector` を通して操作する。

```swift
let driver = try await BehaviorDriver(.today)
try driver.perform("complete", ["id": "laundry"])
try await driver.performAndSettle("save")

#expect(driver.snapshot == AppSnapshot(…))   // 状態は丸ごと比べる（swift-test-implementation スキル）
```

- 非同期の処理の完了は `performAndSettle` / `introspector.settle()` で待つ。固定時間のsleepは使わない
- サーバーに書かれた家事は `driver.serverItems()` で確かめる（fixtureなら手元の家事、エミュレーターならFirestoreから読んだ家事）
- `BehaviorDriver` は `try await BehaviorDriver(.today)` で作る。向き先は環境変数 `HOMETE_BACKEND`（`fixture`・`emulator`）で決まり、既定はfixture
- fixtureでしか動かないシナリオ（失敗を注入するもの）のテストには、`@Test(…, .supported(by: .completeFailsOnce))` を付ける。エミュレーターに向けたときは飛ばされる
- CLIのプロセスそのもの（JSONの入出力）は `CLIProcessTests` で確かめている。操作を足しただけなら、行動テストはIntrospection経由で書けばよい

### エミュレーターに向けて行動テストを流す

同じ行動テストを、iOSシミュレーターでFirebase Emulator Suiteに向けて流せる。CIでは流さないので、Clientの実装・シナリオのシード・セキュリティルール・Callableに関わる変更をしたら手元で流す。

FirebaseAuthはサインインをKeychainに保存するので、ホストアプリのないテスト（`swift test`・SwiftPMのテスト）では `-34018` で失敗する。
そのため専用のxcodeproj（`hometeEmulator.xcodeproj`）のホストアプリ `hometeEmulatorHost` の中で、`AgentToolsPackage/Tests/HometeBehaviorTests` と同じソースを動かす（`CLIProcessTests` だけは外している）。
向き先（`HOMETE_BACKEND=emulator` とエミュレーターのホスト）はテストプラン `hometeEmulatorTests.xctestplan` で渡す。

前提:

- homete_backendのチェックアウト。場所は `HOMETE_BACKEND_DIR`（既定はこのリポジトリの隣の `../homete_backend`）。**homete_backendの最新のmainで `npm run build` 済みのもの**を指すこと（`firebase/functions` で `npm ci && npm run build`）。エミュレーターはビルドしたJSを読むので、既定の `../homete_backend` が古いブランチのままだと、家事の完了のCallableなどが無くて行動テストが失敗する（ソースのほうが新しいと警告は出すが、ブランチが古いことは検知できない）
- Node・Java・Firebase CLI

```bash
make emulator-start HOMETE_BACKEND_DIR=~/work/homete_backend   # バックグラウンドで起動し、使えるようになるまで待つ
xq run --label "homete エミュレーターの行動テスト" --sim "iPhone 17" -- make test-behavior-simulator
xq run --label "homete エミュレーターの行動テスト" --sim "iPhone 17" -- make test-behavior-simulator FILTER=HouseworkCompleteBehaviorTests
make emulator-stop                                               # startで起動したものだけを止める
```

- エミュレーターのプロジェクトIDは `demo-homete`。ログ・PIDはworktreeの `Build/firebase-emulator/`、DerivedDataは `Build/EmulatorDerivedData` に置く。homete_backendのファイルは書き換えない
- ポート（Auth 9099・Firestore 8080・Functions 5001）をほかのエミュレーターが使っていれば、起動せずに止まる。ほかの人が起動したエミュレーターは止めない
- シミュレーターはxqで借りたもの（`XQ_SIM_UDID`）を使う。xqを通さないときは `SIMULATOR=<名前>`（既定は `iPhone 17`）
- テストは並べずに1件ずつ流す（テストプランで並列を切っている）。シナリオを始めるたびにエミュレーターの中身を消してシードを入れ直す

CI（`ci_agent_tools.yml`）は、Ubuntuで、Dockerの公式イメージ `swift:6.3-noble` を使って流す。端末内の保存先とエミュレーターのREST APIの道具のテスト（InfraPackageの `HometePersistenceTests`・`HometeEmulatorSupportTests`）も同じジョブで流す。

- Linuxでは文言の訳を引かない。文言を比べるときは日本語（String Catalogのキー）になる
- CLI・行動テストが通る経路に、Apple専用のフレームワーク（CoreGraphics・AuthenticationServicesなど）を使うコードを入れると、CIのビルドが落ちる。`#if canImport(...)` で分けるか、経路の外に置く
- 手元で同じことを確かめるなら、Docker（colima）で `swift:6.3-noble` を使う。GRDBのビルドに `libsqlite3-dev`、`make test-behavior` に `make` が要る（イメージに入っていない）。依存は `Package.linux.resolved` を `Package.resolved` に置いてから解決する（CIと同じ手順は `ci_agent_tools.yml` を見る）

## 画面・操作・シナリオを足す

1. 画面の状態と操作を `HometeAppCore` のViewModel（`State`・`Action`・`Message`・`update`）に足し、`HometeAppCoreTests` でテストする。
   UIPackageの `XxxScreen` は状態を読んで `send(_:)` するだけにする（[multimodules_structure.md](../multimodules_structure.md)）
2. `HometeIntrospection` の `AppSnapshot` に状態を、`AppIntrospector` の `availableActions()` と `allActionNames` に操作を足す。ここではActionへ渡すだけにし、判断はViewModelに置く
3. 外部依存の振る舞いを変えたいなら、`HometeScenarioSupport` のfixture（`FixtureHouseworkBackend` など）に制御を足し、`Scenario` に名前付きのシナリオを足す（CLIから選べるのは `Scenario.all` に入れたものだけ）。
   `FixtureHouseworkBackend` の家事の状態を変える関数は、サーバー（homete_backend の `docs/api.md`）と同じ規則（`expectedState`・担当者の割合の検査とポイントの計算・テンプレートの家事の重複・ありがとうの判定）で検査する。サーバーの規則を変えたら、fixtureもそろえる
   端末内の保存はfixtureにせず、`ScenarioStorage` から本物のClientを作る（上の「外部依存と保存先」）。
   いくつもの画面から開くシートのように、開く元の画面がViewModelになっていない画面は、`AgentSession.Root` に一番下の画面を足し、開く元の画面の代役（`FixtureMemoEditHost` など）から始める
4. 一連の振る舞いを `HometeBehaviorTests` に足し、このドキュメントの「今ある操作」「シナリオ」の表を更新する

Introspectionに業務ロジックや画面ごとの分岐を書き足さない。CLIからDomainのStoreを直接呼んでViewModelを迂回しない。

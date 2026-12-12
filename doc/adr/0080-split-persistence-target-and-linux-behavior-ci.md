## タイトル: 端末内の保存先をInfraPackageのHometePersistenceに分け、行動テストをLinuxのCIで本物の保存先を通して流す

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-12
* 関連: [ADR-0046](0046-split-infra-package-from-local-package.md)、[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0081](0081-switch-behavior-test-backend-between-fixture-and-emulator.md)

## 文脈、背景や問題点の説明

CLI（`homete-cli`）と行動テストは、外部依存をすべてfixture（`FixtureHouseworkBackend`などClientの境界の偽物）に差し替えて動いている（ADR-0072）。
Firestore・Cloud Functionsだけでなく、端末内の保存先（GRDBの`AppDatabase`、UserDefaultsを使う各Client）も本物を通っていない。
本物の実装は`InfraPackage`にあるが、同じパッケージにFirebase・AdMob・RevenueCat・UIPackageへの依存があり、
AgentToolsPackageから使うとそれらを解決・ビルドすることになる。Linuxではビルドもできない。

端末内の保存先だけを、CLI・行動テストからも、Linux（Ubuntu）のCIからも本物で通すにはどう分ければよいか。

## 決定事項

* `InfraPackage`の中に、端末内の保存先だけのターゲット`HometePersistence`を分ける。依存は`HometeDomain`と`GRDB`だけにする
  * 移すのは、GRDBの部分（`AppDatabase`・`HouseworkEntryHistoryRecord`・`HouseworkEntryHistoryService`・その`Client`）と、UserDefaultsだけを使う`Client`の実装
  * `AppDatabase`は置き場所（Application Supportの固定のファイル・指定したファイル・メモリ上）を受け取れるようにする。`shared`は今のパスのまま
  * UserDefaultsを使う`Client`は、使う`UserDefaults`を受け取る`live(userDefaults:)`を持ち、`liveValue`は`.standard`を使う
  * 新しいパッケージは作らない
* `InfraPackage`・`LocalPackage`・`AgentToolsPackage`の`Package.swift`を`#if os(Linux)`で分ける
  * `InfraPackage`は、Linuxのとき`HometePersistence`とその依存（`ProjectTools`・`LocalPackage`・`GRDB`）だけを書き、Firebase・広告・RevenueCat・UIPackage・`AppRoot`は`.package`もターゲットも書かない
  * `LocalPackage`は、Linuxのとき`HometeLocalNotification`・`HometeLiveActivity`・`HometeAppIntents`（とそのテスト）を書かない
  * SwiftLintのプラグインは、Linux向けのバイナリがx86_64だけなので、arm64のLinux（手元のDocker）では外す
* `AgentToolsPackage`は`InfraPackage`の`HometePersistence`プロダクトに依存する
* 行動テストのCI（`ci_agent_tools.yml`）をUbuntuへ移し、本物の保存先を使う
  * GRDBはテストごとにメモリ上のDB、UserDefaultsはテストごと（シナリオの環境ごと）のsuiteを使い、閉じるときに消す
  * CLIは、セッションごとの一時ディレクトリのファイルを使う（中身を`sqlite3`で見られるように）
* Linux用の`Package.resolved`は別のファイルにする（例: `AgentToolsPackage/Package.linux.resolved`）
  * 中身は`InfraPackage/Package.resolved`から、Linuxで使うピン（今は`GRDB`だけ）を抜き出したもの。`scripts/sync-package-resolved.py`で作る
  * CIは、これを`Package.resolved`へ置いてから`--only-use-versions-from-resolved-file`で解決する

## 考慮した選択肢

* **新しいパッケージ（PersistencePackage）を作る**: 依存の向きはきれいになるが、パッケージ・CIのキャッシュ・`affected-modules.py`の対象が1つ増える。
  `#if os(Linux)`でInfraPackageの依存を絞れば、同じ効果を既存のパッケージの中で得られる
* **LocalPackageにGRDBを入れる**: LocalPackageは外部依存を持たない方針（ADR-0046）に反し、LocalPackageのテスト全部がGRDBを解決するようになる
* **`.when(platforms:)`で依存を絞る**: ビルドの対象からは外れるが、依存の解決には効かない。Linuxでも`firebase-ios-sdk`などを取ってくる
* **package traitsで依存を絞る**: 依存の解決から外れる挙動がまだ安定しておらず、Xcodeが無視する報告もある
* **CIをmacOSのままにする**: 今のままでも動くが、macOSのランナーは遅く高い。Linuxで動く形にしておけば、Apple専用のAPIへの依存がCLI・行動テストの経路に入り込んだことにもCIで気づける

## 決定結果

### 決定にあたり考慮したメリット

* 端末内の保存先（マイグレーション・クエリ・UserDefaultsのキー）を、CLI・行動テストで本物のまま通せる
* Linuxでの依存の解決はGRDBだけになる（スパイクで確かめた。ProjectToolsの`swiftformat`も、使われないので取ってこない）
* 行動テストのCIをUbuntuで流せる。スパイクでは、AgentToolsPackageのテスト20件と、Apple専用のターゲットを除いたLocalPackageのテスト1274件がLinuxで通った

### 決定にあたり考慮したデメリット

* Linuxでビルドを通すため、次の箇所を`#if`で分ける必要がある（スパイクで止まった箇所）
  * `LocalizedStringResource`・`String.LocalizationValue`・`#bundle`マクロがLinuxに無い。
    `.localized`・`resolved`を`#if canImport(Darwin)`で囲み、Linuxではキー（日本語の文言）をそのまま返す最小限の代わりを置く（1ファイル）
  * CoreGraphics・ImageIO・UniformTypeIdentifiers（`HouseworkImageProcessor`とその呼び出し元、`CGImage+Preview`）、
    AuthenticationServices（`SignInWithAppleResultFactory`）を`#if canImport(...)`で囲む
  * UserNotifications・ActivityKit・AppIntentsを使うターゲットは、LocalPackageのマニフェストでLinuxのとき書かない
  * CLIのプロセスのテストは、実行ファイルの場所をLinuxでは`Bundle.main.bundleURL`から辿る（`Bundle(for:)`は1つ上を指す）
* LinuxではGRDBのビルドに`libsqlite3-dev`が要る（公式のswiftイメージには入っていない）。CIで入れる
* x86_64のLinuxでSwiftLintのプラグインが動くかは、手元（Apple SiliconのDockerでqemuを使うとswiftcが落ちる）では確かめられていない。
  本物のCIで確かめ、動かなければLinuxではプラグインを外す（lintはmacOSのビルドで流れる）
* macOSでは、AgentToolsPackageがInfraPackageに依存するため、`make test-behavior`を初めて流すとInfraPackage・UIPackageの依存（Firebaseなど）も取ってくるようになる。
  2回目からはキャッシュが効く
* macOSで作った`AgentToolsPackage/Package.resolved`をLinuxへ持ち込むと、使わないピンまで取ってくる（解決のモードによらない）。そのため、Linux用は別のファイルにし、macOSの`AgentToolsPackage/Package.resolved`はコミットしない
* Linuxでは文言の訳を引かないので、行動テストで文言を比べるときは日本語になる

## 参考

* スパイクのブランチ: `spike/persistence-linux`（pushしていない）
* 確かめた環境: Docker公式イメージ`swift:6.3-noble`（Swift 6.3.3、aarch64）

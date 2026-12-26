## タイトル: P2P登録のMultipeerConnectivityを`P2PSessionClient`の境界に切り出し、実体をHometeInfrastructureに置く

* **ステータス: 承認済**
* 意思決定者: @stotic-dev
* 日付: 2026-12-27
* 技術的背景やその他関連チケット No: [#560](https://github.com/stotic-dev/homete_iOS/issues/560)、[ADR-0040](0040-p2p-registration-via-invitation-join.md)（P2P登録の進め方）、[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)（画面のViewModelとCLI・行動テスト）

## 文脈、背景や問題点の説明

P2P登録の進め方（役割決め・招待トークンの受け渡し・完了の待ち合わせ）は、ADR-0040のときに`HometeDomain`の状態機械（`CohabitantRegistrationStateMachine`）と`CohabitantRegistrationStore`へ寄せてある。
一方で、近くの端末を探してつなぐMultipeerConnectivityの部分は、`CohabitantRegistrationFeature`（UIPackage）のViewが持っていた。
`MCSession`を張り、`@AppStorage`に自分のピアIDを保存し、デリゲートの出来事を`@State`とEnvironmentで子のViewへ流している。
送信の口（`CohabitantRegistrationMessageSender`）だけがプロトコルで、「セッションは画面ごとに張られ`AppDependencies`には載らない」としていた。

#560でこの画面をViewModelにし、CLI・行動テストから動かすには、相手が見つかる・つながる・切れる・送信に失敗するといった出来事を、Viewを通さずにViewModelへ渡す必要がある。
しかし、差し替えられる境界が無い。P2Pの境界をどこに置き、実体をどこに置くか。

## 決定事項

* `HometeDomain/Dependencies/`に`P2PSessionClient`を足し、`AppDependencies`に載せる
  * `makeSession(userName, onEvent)`で画面ごとのセッション（`P2PSessionConnection`）を張る。アプリ全体で1つのセッションを共有するのではなく、画面ごとに張るのはこれまでと同じ
  * つながった・切れた・受け取ったの出来事は、張るときに渡すメインアクターのハンドラ（`onEvent`）へ届いた順に渡す
    * `AsyncStream`で渡すと、受け取る側に終わらない繰り返しが要り、CLI・行動テストが操作のあとに出来事の処理を待てない。ハンドラなら、fixtureは操作と同じ流れの中で出来事を届けられる
    * 実体では、別のスレッドで呼ばれる`MCSession`のデリゲートの出来事をいったん`AsyncStream`に積み、メインアクターで順にハンドラへ渡す
  * セッションは自分のピアIDを持ち、探すのを始める・やめる（広告と検索）、送る、止めるを行う。止めたらハンドラを手放す
  * ピアは`CohabitantRegistrationPeerID`（表示名）で表し、`MCPeerID`を境界の外へ出さない
  * 送信の口（`CohabitantRegistrationMessageSender`）は残し、セッションの送信で実装する。`CohabitantRegistrationStore`と状態機械は変えない
* MultipeerConnectivityを使う実体は`InfraPackage/Sources/HometeInfrastructure/P2P/`へ移す
  * 実体（`liveValue`）はHometeInfrastructureに置く、というこれまでのClientの決まりに合わせる
  * 自分のピアIDの保存（`UserDefaults`の`archivedPeerIDDataKey`）も実体へ移す。キーはこれまでと同じなので、保存済みのピアIDはそのまま使える
* 役割の通知を送り直す1秒ごとの`tick`は、これまでどおりViewのTimerから送る。ViewModelに終わらない繰り返しを持たせない（CLI・行動テストでは操作として送る）
* ADR-0040の「参考」の実装部分を、この境界に合わせて改める

## 考慮した選択肢

* **選択肢1: Clientを切り出し、実体をHometeInfrastructureに置く（採用）**
* 選択肢2: Clientを切り出し、実体は`CohabitantRegistrationFeature`に残してAppRootから注入する
  * 移すコードは少ないが、実体をHometeInfrastructureに置く決まりから外れる。Featureが`AppDependencies`の実体を持つ前例ができる
* 選択肢3: Clientにせず、Viewの中でMultipeerConnectivityを持ったままにする
  * ViewModelに出来事を渡せず、CLI・行動テストで相手が見つかる・つながる・失敗するといった場面を再現できない

## 決定結果

### 決定にあたり考慮したメリット

* `CohabitantRegistrationFeature`がMultipeerConnectivityをimportしなくなり、P2Pの出来事をfixtureで差し替えられる
  * CLI・行動テストでは、相手の端末をもう1つの状態機械で動かし、役割決めから招待の受け渡しまでを端末なしで通せる
* ViewModelは出来事を1つずつハンドラで受け取るので、Viewの`onChange`で続けて届いた受信がまとまって取りこぼされることが無くなる

### 決定にあたり考慮したデメリット

* `AppDependencies`のClientが1つ増える
* `DebugCohabitantRegistrationScreen`のように`AppDependencies`を作り直す画面は、`p2pSessionClient`を引き継がないと何もしない実装（`previewValue`）になる
* MultipeerConnectivityの実体はユニットテストで確かめられない。実機2台での確認が要るのは、これまでと変わらない

## 参考

* `LocalPackage/Sources/HometeDomain/Dependencies/P2PSessionClient.swift`
* `InfraPackage/Sources/HometeInfrastructure/P2P/`
* `LocalPackage/Sources/HometeDomain/Cohabitant/CohabitantRegistration/CohabitantRegistrationStore.swift`

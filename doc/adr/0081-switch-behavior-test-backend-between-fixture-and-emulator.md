## タイトル: CLI・行動テストの外部依存を、fixtureとFirebase Emulator Suiteで切り替えられるようにする

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-12
* 関連: [ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0080](0080-split-persistence-target-and-linux-behavior-ci.md)

## 文脈、背景や問題点の説明

CLI・行動テストは、Firestore・Cloud Functions（Callable）をfixture（`FixtureHouseworkBackend`など）に差し替えて動いている（ADR-0072）。
fixtureでは、クエリ・データの変換・セキュリティルール・Callableの入出力が本物のとおりかは確かめられない。
手元では、同じシナリオをFirebase Emulator Suiteに向けて、本物のClientの実装を通して動かしたい。
一方でCI（Ubuntu、ADR-0080）は、エミュレーターの起動やFirebase SDKのビルドを持ち込まず、今の速さのまま流したい。

## 決定事項

* シナリオの環境に、外部依存の向き先（`backend`）として`fixture`と`emulator`を持たせる
  * CLIは`--backend emulator`（makeでは`BACKEND=emulator`）、行動テストは環境変数`HOMETE_BACKEND=emulator`で選ぶ。既定は`fixture`
  * 端末内の保存先は、どちらの`backend`でも本物を使う（ADR-0080）
  * エミュレーターのホスト・ポートは、Firebaseの標準の環境変数（`FIRESTORE_EMULATOR_HOST`など）から読む
* CIは`fixture`のまま。エミュレーター版は手元だけで流し、CIには載せない
* エミュレーターに向ける部分だけが`InfraPackage`（Firebase SDK）に依存する
  * そのモジュールは`#if os(Linux)`で、Linuxのビルドと依存の解決から外す
  * 前提として、Firestore・Functionsを使う`Impl*Client`を`AppRoot`から`HometeInfrastructure`（またはFirebaseのClientだけのターゲット）へ移し、AppRootを通さずに使えるようにする
* 認証はAuthエミュレーターを使う。Sign in with Appleは使わず、シードで作ったユーザー（uidはシナリオの`own`・`partner`）でサインインする
* シードと消去は、エミュレーターのREST APIでSwiftから行う
  * Firestoreは`Authorization: Bearer owner`でルールを飛ばして書き、Authは同じ方法でuidを指定してユーザーを作る
  * シードはシナリオの家事などの定義から作り、fixtureと同じ定義を使う
  * シナリオを始めるたびに、エミュレーターの消去のAPIで中身を消してから入れる
* エミュレーターのプロジェクトIDは`demo-homete`にする。`demo-`で始まるIDは本物のプロジェクトにつながらない
* エミュレーターの起動・停止はhomete_iOSのmakeのターゲットにする。設定（`firebase.json`・ルール・Functions）はhomete_backendのものを使う
* `InfraPackage`に、エミュレーターに向けてClientごとの本物の実装を確かめるテスト（クエリ・データの変換・セキュリティルール・Callable）を置く。これもCIには載せない
* 失敗を注入するシナリオ（`writeFailures`など）はfixtureでしか作れないので、fixtureだけで動かす（シナリオにどの`backend`で動くかを持たせる）

### 未確定のこと

* **FirebaseAuthのKeychain（-34018）**: 署名していないmacOSのCLI・xctestからFirebaseAuthを使うと、Keychainへの保存が失敗する可能性がある。
  実装の最初にスパイクで確かめ、失敗するなら、entitlementを付けた署名か、エミュレーター版だけiOSシミュレーターで流す形に変える
* **App Check**: Callableは`enforceAppCheck: true`のため、エミュレーターでもトークンが無いと拒否される可能性がある。
  まずCLI側でダミーのトークンを返す`AppCheckProviderFactory`で試し、通らなければhomete_backendの`enforceAppCheck`を、
  Functionsのエミュレーターで動いているときだけ外す（本番の強制には影響させない）
* **購読の反映の待ち方**: エミュレーターでは、SnapshotListenerの反映が`TaskTracker`の外で起きる。行動テストの`settle()`がそれを待てるようにする方法は、実装で決める

## 考慮した選択肢

* **fixtureだけにする（今のまま）**: CIは速いが、Clientの本物の実装（クエリ・変換・ルール・Callable）を通す手段がない
* **エミュレーターもCIに載せる**: 本物の実装をPRごとに確かめられるが、JavaとNode・Firebase CLI・Firebase SDKのビルドがCIに入り、Linuxでは動かない。時間とメンテナンスの負担が大きい
* **STGのFirebaseプロジェクトに向ける**: 本物のデータを汚し、App Checkの強制にも引っかかる
* **package traitsでエミュレーター版を切り替える**: 依存の解決から外れる挙動が安定していない（ADR-0080）

## 決定結果

### 決定にあたり考慮したメリット

* 同じシナリオ・同じ行動テストを、fixtureとエミュレーターの両方で動かせる
* Clientの本物の実装を、セキュリティルールとCallableまで含めて手元で確かめられる
* CIは今の速さのまま、Firebase SDKを持ち込まない

### 決定にあたり考慮したデメリット

* エミュレーター版はCIで流れないので、壊れても気づくのが遅れる。手元で流す手順をドキュメントに残す
* homete_backendのチェックアウトとNode・Java・Firebase CLIが手元に要る
* `demo-homete`では、FCMの送信やRevenueCatなど、エミュレートされない外部サービスを呼ぶ処理は失敗する（ログにエラーが出る）
* 上の未確定のことの結果しだいで、エミュレーター版の流し方（CLIかiOSシミュレーターか）や、homete_backendへの変更が必要になる

## 参考

* [homete_backend の firebase/firebase.json](https://github.com/stotic-dev/homete_backend/blob/main/firebase/firebase.json)（エミュレーターのポート: Auth 9099・Firestore 8080・Functions 5001・Storage 9199）

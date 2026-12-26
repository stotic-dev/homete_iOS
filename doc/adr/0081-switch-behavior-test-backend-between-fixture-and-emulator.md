## タイトル: CLI・行動テストの外部依存を、fixtureとFirebase Emulator Suiteで切り替えられるようにする

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-12（2026-12-13 にスパイクの結果を受けて書き直し）
* 関連: [ADR-0029](0029-vrt-dedicated-host-app-target.md)、[ADR-0047](0047-vrt-dedicated-xcode-project.md)、[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0080](0080-split-persistence-target-and-linux-behavior-ci.md)

## 文脈、背景や問題点の説明

CLI・行動テストは、Firestore・Cloud Functions（Callable）をfixture（`FixtureHouseworkBackend`など）に差し替えて動いている（ADR-0072）。
fixtureでは、クエリ・データの変換・セキュリティルール・Callableの入出力が本物のとおりかは確かめられない。
手元では、同じシナリオをFirebase Emulator Suiteに向けて、本物のClientの実装を通して動かしたい。
一方でCI（Ubuntu、ADR-0080）は、エミュレーターの起動やFirebase SDKのビルドを持ち込まず、今の速さのまま流したい。

最初の版では、エミュレーター版をCLI（`--backend emulator`）から動かすつもりだったが、FirebaseAuthのKeychain・App Check・購読の待ち方を未確定のまま残していた。
スパイクで確かめたところ、署名していないmacOSのプロセスとホストアプリのないiOSシミュレーターのテストでは、FirebaseAuthがKeychainに保存できずサインインが失敗した（結果は下の「スパイクの結果」）。
これを受けて、エミュレーター版の入口を、iOSシミュレーターとmacOSのCLIの両方にする。

## 決定事項

### 向き先の切り替え

* シナリオの環境に、外部依存の向き先（`backend`）として`fixture`と`emulator`を持たせる
  * CLIは`--backend emulator`（makeでは`BACKEND=emulator`）、行動テストは環境変数`HOMETE_BACKEND=emulator`で選ぶ。既定は`fixture`
  * 端末内の保存先は、どちらの`backend`でも本物を使う（ADR-0080）
  * エミュレーターのホスト・ポートは、Firebaseの標準の環境変数（`FIRESTORE_EMULATOR_HOST`など）から読む
  * 失敗を注入するシナリオ（`writeFailures`など）はfixtureでしか作れないので、fixtureだけで動かす（シナリオにどの`backend`で動くかを持たせる）。家事テンプレートの画面も、テンプレートのClientをエミュレーターに向けるまではfixtureだけで動かす
* CIは`fixture`のまま。エミュレーター版は手元だけで流し、CIには載せない

### 入口: iOSシミュレーターとmacOSのCLIの両方

* **iOSシミュレーター**: 専用のxcodeprojに、空のホストアプリと、行動テストを動かすテストターゲットを置く（VRTの`hometeVRT.xcodeproj`・`hometeVRTHost`と同じ作り方。ADR-0029・ADR-0047）
  * ホストアプリのプロセスの中でテストを動かすことで、FirebaseAuthがKeychainを使える。ホストアプリにエンタイトルメント・チームの設定は要らない
  * SwiftPMのテストターゲットにはホストアプリを付けられないので、テストターゲットは`AgentToolsPackage/Tests/HometeBehaviorTests`と同じソースをコンパイルする
  * テストプランで`HOMETE_BACKEND=emulator`とエミュレーターのホストを渡す。流すときはxqでシミュレーターを借りる
* **macOSのCLI（と`swift test`）**: FirebaseAuthが呼ぶKeychainのAPI（`SecItemAdd`・`SecItemCopyMatching`・`SecItemUpdate`・`SecItemDelete`）を、プロセスの中のメモリに置き換える小さなCのライブラリを使う
  * 置き換えるのは汎用パスワード（`kSecClassGenericPassword`）の項目だけで、それ以外は本物のAPIへ渡す。dyldのinterpose（`__DATA,__interpose`）で差し替える
  * FirebaseAuth・App Checkの保存はどちらもこのAPIを通るので、Firebaseの内部の実装には触らない。ログインキーチェーンにも何も残らない
  * CLIの実行ファイルはこのライブラリをリンクする（起動時に読み込まれるので、環境変数なしで効く）
  * `swift test`では、テストバンドルが後から読み込まれるためリンクでは効かない。`DYLD_INSERT_LIBRARIES`で入れ、`/usr/bin/swift`を通さずツールチェーンの`swift-test`（`xcrun --find swift-test`）を直接呼ぶ（`/usr/bin/swift`はSIPで守られていて`DYLD_*`を落とす）。makeのターゲットでこの手順を隠す
  * サインインは実行のたびに消える。シナリオごとにまっさらから始める行動テストにはその方が都合がよい
  * Firebase SDKはLinuxでビルドできないので、エミュレーター版のCLIはmacOSだけ。LinuxのCLI・行動テストはfixtureだけ

### モジュールの分け方

* エミュレーターに向ける部分だけが`InfraPackage`（Firebase SDK）に依存する
  * Firestore・Functionsを使うClientの実装は`HometeFirebaseClients`に移してあり、AppRootを通さずに使える
  * Firebase SDKを使うモジュールは`#if os(Linux)`で、Linuxのビルドと依存の解決から外す
* 共通にする部分と、入口ごとの部分を分ける

| 部分 | 置き場所 | 中身 |
|---|---|---|
| 向き先の選択 | `HometeScenarioSupport` | `ScenarioBackend`（`fixture`・`emulator`）、シナリオが動く`backend` |
| シード・消去 | `HometeEmulatorSupport`（新設。InfraPackageに置き、Firebase SDKに依存させない。Linuxでもビルドする） | 環境変数からのホストの読み取り、FirestoreのREST（`Bearer owner`）での消去・シード、Codableの値からFirestoreのREST形式への変換、AuthのRESTでのユーザー作成と署名なしのカスタムトークン |
| エミュレーター向けのClientの組み立て | `HometeEmulatorClients`（新設。Firebase SDKに依存する） | `demo-homete`の`FirebaseApp`の設定と`useEmulator`、ダミーの`AppCheckProviderFactory`、カスタムトークンでのサインイン、`HometeFirebaseClients`のClientの組み立て |
| 反映の待ち方 | `AgentSession.settle()`に`backend`ごとの待ち方を渡す | 下の「購読の反映の待ち方」 |
| シミュレーターの入口 | 専用のxcodeproj | ホストアプリとテストターゲット |
| CLIの入口 | `homete-cli`・make | `--backend emulator`、Keychainをメモリに置き換えるライブラリ、`BACKEND=emulator` |

* シミュレーターから使うため、`AgentToolsPackage`の`platforms`に`.iOS`を足す

### 認証・シード・App Check

* 認証はAuthエミュレーターを使う。Sign in with Appleは使わず、シードで作ったユーザー（uidはシナリオの`own`・`partner`）で、署名なし（`alg: none`）のカスタムトークンを使ってサインインする。Authエミュレーターは署名を確かめない
* シードと消去は、エミュレーターのREST APIでSwiftから行う
  * Firestoreは`Authorization: Bearer owner`でルールを飛ばして書き、Authは同じ方法でuidを指定してユーザーを作る
  * シードはシナリオの家事などの定義から作り、fixtureと同じ定義を使う
  * シナリオを始めるたびに、エミュレーターの消去のAPIで中身を消してから入れる
* App Checkは、ダミーのトークンを返す`AppCheckProviderFactory`をクライアントに設定する。homete_backendの`enforceAppCheck: true`は変えない
  * Functionsのエミュレーターはトークンを検証せずに読むだけで、ヘッダーが無いときだけ拒否する
* エミュレーターのプロジェクトIDは`demo-homete`にする。`demo-`で始まるIDは本物のプロジェクトにつながらない
* エミュレーターはGoogleの認証情報（ADC・firebase-toolsのログイン情報）が見えない環境で起動する（`scripts/firebase-emulator.sh`）。`demo-`のプロジェクトでも、認証情報が見えるとFunctionsはエミュレートしていないStorageへ本番のGoogle APIを叩きに行く。見えなければ、本番には行かない
* Storageのエミュレーターも起動する。アプリからは使わないが、Storageを使うトリガー（`deleteuserdata`・`deletehouseworkimages`）が無いと1件ずつ数秒かけて失敗し、Functionsのエミュレーターが詰まってほかのトリガー（`sethouseworkexpiredat`など）が遅れるため
* エミュレーター版の行動テストは、シードした家事に保持期限（`expiredAt`）が付くまで待ってからシナリオを始める。保持期限を付けるトリガーのトランザクションが、次のシナリオのシード（同じメンバーのAccountに書く）とぶつからないようにするため
* エミュレーターの起動・停止はhomete_iOSのmakeのターゲットにする。設定（`firebase.json`・ルール・Functions）はhomete_backendのものを使う（チェックアウトの場所は`HOMETE_BACKEND_DIR`、既定は`../homete_backend`）

### 購読の反映の待ち方

* エミュレーターでは、SnapshotListenerの反映が`TaskTracker`の外で起きる。`settle()`は`backend`が`emulator`のとき、次の順で待つ
  1. `TaskTracker.waitUntilIdle()`と`Task.yield()`（今と同じ）
  2. Firestoreの`waitForPendingWrites()`
  3. 次の`snapshotsInSync`
  4. 0.3秒ほどイベントが来ないこと（上限は数秒）
  5. もう一度`waitUntilIdle()`
* Functionsが書いた結果など、アプリの外で起きる変化を確かめるテストは、条件が満たされるまで上限つきで待つ（`waitUntil(条件, timeout)`）

### テスト

* `InfraPackage`に、エミュレーターに向けてClientごとの本物の実装を確かめるテスト（クエリ・データの変換・セキュリティルール・Callable）を置く。これもCIには載せない
  * macOSでは、CLIと同じくKeychainをメモリに置き換えて、ツールチェーンの`swift-test`で流す
  * シミュレーターで流す場合は、ホストアプリが要る（ホストアプリのないテストでは-34018で失敗する）

#### Clientのテストの分け方と流し方（2026-12-20 追記）

`HometeFirebaseClients`のClientのテスト（`InfraPackage/Tests/HometeFirebaseClientsTests`、`make test-emulator-clients`）を足すときに、次のように決めた。

* **入口はmacOSの`swift-test`とKeychainの差し替えだけにする。シミュレーターの入口は作らない**
  * Clientの振る舞いはOSによらず同じで、シミュレーターを借りる手間に見合わない。iOSだけの分岐は`LiveActivityTokenClient`のバックグラウンドタスク（`#if canImport(UIKit)`）くらい
  * InfraPackageはmacOSで`AppRoot`をビルドできない（UIPackageはiOSだけ）。`--build-tests`は全部のターゲットをビルドするので、テストバンドルのプロダクト（`InfraPackagePackageTests`）だけをビルドする
  * 流すのは`HometeFirebaseClientsTests`だけにする。`HometeEmulatorSupportTests`はエミュレーターの中身を全部消すので、同じ実行に混ぜない
* **データはテストごとの名前空間で分け、エミュレーターの中身は消さない**
  * uid・グループのIDに、テストごとの値（`UUID().uuidString`）を付ける（`EmulatorTestGroup`）。前に流した分が残っていてもぶつからないので、エミュレーターを起動し直さずに何度でも流せる
  * 固定のuidを並べて作ると、Authのエミュレーターが`DUPLICATE_LOCAL_ID`で拒否する（行動テストを並列で流したときに起きた）
  * 残ったデータは`make emulator-stop`で消える（エミュレーターはメモリにだけ持つ）。テストごとの後片付けはしない
  * 1つのプロセスの中では、FirebaseAuthのサインイン中のユーザーと`FirestoreService.shared`が1つなので、テストは1件ずつ流す（親のSuiteに`.serialized`）
* **エミュレーターに向けるテストは、Mac全体で1本ずつ流す（`scripts/with-emulator-lock.sh`）**
  * エミュレーターはポートが決まっていて、Macに1つしか起動できない。行動テストのエミュレーター版はシナリオのたびに中身を全部消すので、Clientのテストと同時に流すと、相手のデータを途中で消してしまう
  * `make test-emulator-clients`・`make test-behavior BACKEND=emulator`・`make test-behavior-simulator`は、どれも`/tmp`の同じロックを取ってから流す。ビルドはロックの外で済ませる（シミュレーターの入口はxcodebuildがビルドも行うので、全体をロックの中で流す）
  * ロックはflock（`/usr/bin/perl`）で取る。持っているプロセスが異常終了してもカーネルが外すので、古いロックは残らない。PIDで生死を確かめる方法は、サンドボックスの中から他人のプロセスが見えず、生きているロックを古いと取り違えるので使わない
  * `/usr/bin/perl`はSIPで守られていて`DYLD_*`を落とすので、Keychainの差し替えを読み込ませる環境変数は`env`の引数で渡す
* **Sign in with Appleは、署名の無いIDトークン（`alg: none`）で確かめる。エミュレーターが本物と違う振る舞いをするものは確かめない**
  * Authのエミュレーターは署名を確かめずに`sub`でAppleのユーザーを作るので、`signIn`・`linkWithApple`・`reauthenticateWithApple`・`signInWithExistingCredential`は本物のSDKで流せる（`AuthEmulator.unsignedAppleIDToken`）
  * `revokeAppleToken`は確かめない。エミュレーターが`accounts:revokeToken`を実装していない（501）
  * 別のAppleアカウントでの再認証が`userMismatch`で失敗することは確かめない。エミュレーターは通してしまう
  * `DebugAuthClient.revokeOwnRefreshTokens`は、stgのプロジェクトでないと関数が拒否する（`demo-homete`では拒否されることだけを確かめる）

### 未確定のこと

* **Cのライブラリの組み込み方**: スパイクでは、ビルドした`.dylib`を`-Xlinker`でリンクして確かめた。SwiftPMのCのターゲット（`type: .dynamic`のプロダクト）にしたときに、CLIで同じく効くかはCLIの入口の実装で確かめる
* **xcodeprojのテストターゲット**: スパイクでは、同じバイナリを手で`.app`に包んで、シミュレーターのアプリのプロセスで通ることを確かめた。xcodeprojのテストターゲット（ホストアプリ付きのXCTest）として同じ結果になるかは、シミュレーターの入口の実装で最初に確かめる

## 考慮した選択肢

### エミュレーター版の入口

* **CLIだけにする（最初の版）**: 署名していないmacOSのプロセスではFirebaseAuthがKeychainに保存できず、サインインが失敗する
* **iOSシミュレーターだけにする**: 回避策なしで動くが、CLIからエミュレーターに向けて手で操作できない。シミュレーターを借りる手間もかかる
* **両方にする（採用）**: シミュレーターは回避策なし、CLIはKeychainをメモリに置き換えて動かす

### macOSでFirebaseAuthを動かす方法

FirebaseAuthは、macOSでも必ずデータ保護キーチェーン（`kSecUseDataProtectionKeychain`）に保存する。そのためにはプロセスにKeychainのエンタイトルメントが要る。保存先を差し替えたり、保存をやめたりする公開APIはない（`keychainStorageProvider`などはinternal・privateで、`FirebaseApp.configure`のときに本物のKeychainでAuthが作られる）。

* **署名した.app（App IDとプロビジョニングプロファイル付き）**: Developer Portalへの登録が要る
  * 要るもの: Macを端末として登録、macOSのApp ID（Capabilityは不要）、macOS App Developmentのプロファイル
  * Xcodeの自動署名でも、これらはアカウントに作られる。開発に使うMacごとに登録が要る
  * xctestのプロセスにはエンタイトルメントを付けられないので、行動テストはCLIを別プロセスで動かす形になる
  * アカウントを変えずに済む方法として、今あるものの流用も確かめたが、手元のプロファイルは全部iOS向けで、このMacも登録されていなかった
* **KeychainAccessなどのKeychainのライブラリ**: FirebaseAuthの中の保存先は差し替えられない。KeychainAccessも同じ`SecItem*`を呼ぶだけなので、エンタイトルメントが無ければ同じく-34018になる
* **App Group・`useUserAccessGroup`**
  * `useUserAccessGroup(nil)`は呼べるが、サインインは-34018のまま
  * チームIDで始まるApp Groupのエンタイトルメント（macOSではプロファイルが要らない）を開発用の証明書で付けると起動はするが、実行ファイル単体でも`.app`に包んでも-34018のまま
  * `keychain-access-groups`・`application-identifier`をプロファイルなしで付けると、起動直後に強制終了する（exit 137）
* **RESTで発行したIDトークンをFirestore・Functionsに渡す（Authを使わない）**
  * SDKのFirestore・Functionsは、`FirebaseApp`に登録されたAuthのコンポーネント（`FIRAuthInterop`）からしかトークンを取らず、トークンやヘッダーを渡す公開APIがない
  * 自前のコンポーネントを登録するには、プロダクトとして公開されていない`FirebaseAuthInterop`・`FirebaseCoreExtension`を使うことになる。しかも`HometeFirebaseClients`がFirebaseAuthをリンクしていて、登録がぶつかる
  * ルールは`request.auth`を見るのでトークンは要る。エミュレーターは署名なしのトークンを受け付けるが、それを送れるのはRESTだけ
  * 全部をRESTにすると、Clientの本物の実装を通すという目的から外れる
* **ログインキーチェーンに保存先を逃がす（`SecItem*`を横取りして`kSecUseDataProtectionKeychain`だけを外す）**: 動くが、Mac本体のログインキーチェーンに保存される
  * 再ビルドで実行ファイルの署名が変わると、前の項目へのアクセス許可のダイアログが出て、プロセスが止まる（スパイクではAuthとApp Checkの項目の両方で起きた）
* **Keychainをプロセスの中のメモリに置き換える（採用）**
  * Keychainにもアカウントにも触らない
  * 差し替えるのはSecurityの公開APIだけで、Firebaseの内部に依存しない

### その他

* **fixtureだけにする（今のまま）**: CIは速いが、Clientの本物の実装（クエリ・変換・ルール・Callable）を通す手段がない
* **エミュレーターもCIに載せる**: 本物の実装をPRごとに確かめられるが、JavaとNode・Firebase CLI・Firebase SDKのビルドがCIに入り、Linuxでは動かない。時間とメンテナンスの負担が大きい
* **STGのFirebaseプロジェクトに向ける**: 本物のデータを汚し、App Checkの強制にも引っかかる
* **package traitsでエミュレーター版を切り替える**: 依存の解決から外れる挙動が安定していない（ADR-0080）
* **homete_backendの`enforceAppCheck`をエミュレーターのときだけ外す**: ダミーのトークンで通るので要らない

## 決定結果

### 決定にあたり考慮したメリット

* 同じシナリオ・同じ行動テストを、fixtureとエミュレーターの両方で動かせる
* エミュレーター版を、iOSシミュレーター（アプリと同じKeychainの経路）とmacOSのCLI（手で操作できる）のどちらからも動かせる
* Clientの本物の実装を、セキュリティルールとCallableまで含めて手元で確かめられる
* CIは今の速さのまま、Firebase SDKを持ち込まない
* Apple Developerのアカウントへの登録も、homete_backendの変更も要らない

### 決定にあたり考慮したデメリット

* エミュレーター版はCIで流れないので、壊れても気づくのが遅れる。手元で流す手順をドキュメントに残す
* homete_backendのチェックアウトとNode・Java・Firebase CLIが手元に要る
* macOSの入口は、dyldのinterposeでSecurityのAPIを差し替えることに頼る。macOSだけの仕組みで、`swift test`では`DYLD_INSERT_LIBRARIES`とツールチェーンの`swift-test`を使う手順が要る
* シミュレーターの入口のために、専用のxcodeprojとホストアプリを持つ。行動テストのソースを2つのターゲットでコンパイルする
* `demo-homete`では、FCMの送信やRevenueCatなど、エミュレートされない外部サービスを呼ぶ処理は失敗する（ログにエラーが出る）

## スパイクの結果

firebase-ios-sdk 13.1.1（InfraPackageと同じ版）だけのパッケージで、`demo-homete`のエミュレーター（homete_backendの`firebase.json`）に対して、サインイン → `currentUser` → Firestoreの読み書き → 他人のドキュメントの読み取り（ルールで拒否されること） → SnapshotListener → Callable（`listannouncements`）の順に動かした。

### Keychain

| 動かし方 | 結果 |
|---|---|
| macOSの`swift run`（アドホック署名） | ✘ `SecItemAdd (-34018) A required entitlement is not present.` |
| macOSの`swift test` | ✘ 同じ |
| iOSシミュレーターの、ホストアプリのないテスト | ✘ 同じ |
| iOSシミュレーターのアプリのプロセス（エンタイトルメントなし） | ✔ 全部通り、2回目の起動でサインインが戻った |
| macOSのCLI＋Keychainをメモリに置き換えるライブラリ（`DYLD_INSERT_LIBRARIES`・リンクのどちらでも） | ✔ 全部通り、ログインキーチェーンに項目は残らなかった |
| ツールチェーンの`swift-test`＋`DYLD_INSERT_LIBRARIES` | ✔ |
| `/usr/bin/swift test`＋`DYLD_INSERT_LIBRARIES` | ✘ -34018（`DYLD_*`が落ちる） |

### App Check（Functionsのエミュレーター、`enforceAppCheck: true`）

| `X-Firebase-AppCheck` | 結果 |
|---|---|
| なし | `{"error":{"message":"Unauthenticated","status":"UNAUTHENTICATED"}}` |
| 任意の文字列 | ✔ |
| 署名なしのJWT | ✔ |

### 購読の反映（起点からの秒数。iOSシミュレーター / macOS）

| 出来事 | 時刻 |
|---|---|
| 自分の書き込みがリスナーに届く（`hasPendingWrites=true`） | 0.318 / 0.305 |
| その`updateData`が返る | 0.338 / 0.327 |
| 外からの書き込み（RESTで`Bearer owner`）を送る | 1.073 / 1.038 |
| それがリスナーに届く（`hasPendingWrites=false`） | 1.177 / 1.072 |
| `snapshotsInSync` | 1.073・1.177 / 1.039・1.072 |

* リスナーはすべてメインスレッドで呼ばれた
* 自分の書き込みは、`updateData`が返る前にリスナーに届く
* 外からの書き込みは30〜100ミリ秒ほどで届き、`snapshotsInSync`もその時刻に呼ばれる

## 参考

* [homete_backend の firebase/firebase.json](https://github.com/stotic-dev/homete_backend/blob/main/firebase/firebase.json)（エミュレーターのポート: Auth 9099・Firestore 8080・Functions 5001・Storage 9199）
* [TN3137: On Mac keychain APIs and implementations](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains)

## タイトル: 年齢確認の法令に、Declared Age Range で対象の利用者にだけ年齢区分を求めて対応する

* **ステータス: 承認済**
* 意思決定者: オーナー、Claude Code
* 日付: 2026-12-27（2026-12-30 に、対応する版と呼ぶタイミングを改訂）
* 技術的背景やその他関連チケット No: [#689](https://github.com/stotic-dev/homete_iOS/issues/689)

## 文脈、背景や問題点の説明

米カリフォルニア州の Digital Age Assurance Act（AB 1043）が 2027-01-01 に施行される。テキサス州・ブラジルなどにも同じ趣旨の法令がある。これらは、アプリの開発者に、利用者の年齢区分を OS・ストアから受け取るよう求めている。Apple はその仕組みとして `DeclaredAgeRange` フレームワークを用意している（[Apple の案内](https://developer.apple.com/support/age-assurance/)）。

homete には年齢で変わる機能が無い。デプロイターゲットは iOS 17.0 で、判定に要る API は、`isEligibleForAgeFeatures` が iOS 26.2 から、`requiredRegulatoryFeatures` が iOS 26.4 から使える。この 2 つを踏まえて、法令に沿うための最小の形を決める必要があった。

## 決定事項

* `DeclaredAgeRange` を採用する。対象の地域かどうかは OS が利用者の場所とアカウントから判定するので、アプリ側で地域の一覧は持たない
* 次の 2 つを両方満たす利用者にだけ、`requestAgeRange(ageGates: 13, 16, 18)` で年齢区分を求める
  * `AgeRangeService.isEligibleForAgeFeatures` が true
  * `requiredRegulatoryFeatures` に `.declaredAgeRangeRequired` が含まれる
* API は `#available(iOS 26.2, *)` で囲み、OS の版で判定を分ける
  * 26.4 以上: 上の 2 つを両方満たすときだけ求める
  * 26.2〜26.3: `requiredRegulatoryFeatures` が無いので、`isEligibleForAgeFeatures` が true のときだけ求める
  * 26.2 未満: 何もしない
  * 版ごとの違いは Client の `liveValue` の中に閉じる。26.2〜26.3 では、法令の判定を「求めている」とみなして返す。UseCase の判断（両方満たすときだけ求める）は版によらず同じにする
* 返ってきた年齢区分は保存も送信もしない（使い道が無いため）
* アプリ独自の「求めた」記録も持たない。持つと、利用者が設定から共有し直したときに、次の起動で受け取り直せなくなるため。共有済みなら OS はシートを出さないので、何度呼んでも同じシートが繰り返し出ることはない
* アプリを起動して、最初に前面に出たとき（`RootView` で `scenePhase` が `active` になったとき）に求める。ログインの前でも求める
  * 起動ごとに 1 回だけ求める。前面に戻るたびには求めない。UseCase がプロセスの中で 1 回目の処理を持ち、2 回目からはその終わりを待つだけにする
  * 起動直後はキーウィンドウや表示中の画面がまだ無いことがある。そのため、シートを出せる画面（キーウィンドウに載っていて、表示の切り替えの途中でないもの）が見つかるまで、少し待ってから求める
  * ホームの着地時の処理（通知権限 → 広告の同意・ATT）は、年齢区分のシートが閉じるのを待ってから始め、ダイアログを重ねない。起動時の呼び出しより先にホームが待ち始めた場合は、そこで求め始めてから待つ
  * 起動時のお知らせのシートも、年齢区分のシートが閉じるまで出さない。ルートの画面がすでにシートを出していると、出せないため
* 既存の DI に乗せる
  * `AgeRangeClient` と `AgeRangeUseCase` を `HometeDomain` に置く。「2 つの判定を両方満たすときだけ、13・16・18 で求める」の判断は UseCase に置き、ユニットテストで確かめる
  * 実体（`liveValue`）は `HometeInfrastructure` に置き、`AppRoot` は注入するだけにする
  * `.previewValue` は「対象外・何もしない」にする。CLI・行動テストはこれを使うので、年齢区分を求めない
* 判定や要求が失敗したら、求めない側に倒す。エラーは Crashlytics に送らない。`notAvailable` などは対象外の端末でふつうに起きるため
* entitlement `com.apple.developer.declared-age-range` をアプリに足す。App ID で機能を有効にするのは、Apple Developer で手で行う

## 考慮した選択肢

* 選択肢1: 対象の利用者にだけ、UIKit 版の `AgeRangeService.requestAgeRange(ageGates:_:_:in:)` で求める（採用）
* 選択肢2: SwiftUI の `@Environment(\.requestAgeRange)`（`DeclaredAgeRangeAction`）を View から呼ぶ
  * View から直接呼ぶことになり、DI に乗らない。CLI・行動テストで差し替えられない
  * [参考の記事](https://zenn.dev/kyome/articles/cf1105e122d9ee) によると、Xcode 27.2 の SDK では `DeclaredAgeRangeAction` が Sendable でないためにエラーになる（27.3 で直った）
* 選択肢3: 判定せずに、全員に年齢区分を求める
  * 法令の対象外の利用者にまでシートを出すことになり、体験を損ねる
* 選択肢4: 何もしない
  * 対象の地域では、年齢の確認が義務になっている。オーナーの判断で、対応する方針にした

## 決定結果

### 決定にあたり考慮したメリット

* 対象の地域の利用者に、法令が求める年齢区分を受け取れる
* 対象かどうかの判定を OS に任せるので、法令の対象の地域が増えても、アプリの更新が要らない
* 年齢区分を保存も送信もしないので、プライバシーポリシーに書き足すことが無い

### 決定にあたり考慮したデメリット

* iOS 26.2 未満の端末では、年齢区分を求めない
* iOS 26.2〜26.3 では法令の判定ができないので、対象の地域の外でも、年齢に応じた機能の対象なら求める
* 起動直後に出すため、ホームの通知権限・広告の同意は、年齢区分のシートが閉じるまで出ない
* App ID で機能を有効にすることと、プロビジョニングプロファイルを作り直すことを、手で行う必要がある
* ビルドに iOS 26.4 以降の SDK が要る（26.2〜26.3 でも動かすが、26.4 の API を `#available` で使うため）。Xcode 27.2 の SDK では Sendable のエラーが報告されているので、CI の Xcode を上げるときは注意する
* 将来、年齢で変わる機能を足すときは、受け取った年齢区分の扱い（保存するかどうか）を決め直す必要がある

## 参考

* [Apple: Age assurance](https://developer.apple.com/support/age-assurance/)
* [Declared Age Range の実装記録（macOS アプリ）](https://zenn.dev/kyome/articles/cf1105e122d9ee)
* AB 1043（Digital Age Assurance Act）

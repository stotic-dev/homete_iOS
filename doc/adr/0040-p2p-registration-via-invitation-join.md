## タイトル: P2P登録のグループ作成を招待の参加処理に寄せ、クライアントから`Cohabitant`を書かせない

* **ステータス: 承認済**
* 意思決定者: 佐藤汰一
* 日付: 2026-10-05
* 技術的背景: #367、[ADR-0017](0017-create-cohabitant-on-invitation-join.md)、[ADR-0035](0035-force-update-with-realtime-remote-config.md)

## 文脈、背景や問題点の説明

P2P登録では、リーダーの端末が自分とフォロワー全員のuidを`members`に入れた`Cohabitant`をクライアントから作っていた。そのためFirestoreルールの`Cohabitant`は「自分が`members`に含まれること」しか確認できず、**本人の同意なしに他人のuidを入れたグループを作れた**。既存メンバーなら更新で任意のuidを追加したり、他のメンバーを外したりもできた。

これを使うと次のことができてしまう。

* プレミアム会員のuidを自分のグループに入れて`synchouseworkretention`を呼び、家事データを無期限に保持させる（プレミアムの借用）
* 狙った相手のuidを入れた自分のグループを作り、`notifyothercohabitants`でその相手に任意の文面の通知を送る
* 既存メンバーが他のメンバー全員を外す（グループの乗っ取り）

メンバーの追加（招待）と削除（退会）はすでにFunctions（Admin SDK）に寄っており、クライアントが`members`を書く場面はP2P登録の作成だけだった。

## 決定事項

* P2P登録では、リーダーが`issuecohabitantinvitation`で招待トークンを発行してP2Pでフォロワーへ配り、フォロワーが自分で`joincohabitant`を呼んで参加する
  * リーダーは未所属なので、最初のフォロワーの参加でリーダーとの2人のグループが作られ、2人目以降も同じグループへ入る（ADR-0017の挙動をそのまま使う）
  * リーダーは全フォロワーの参加完了を受け取ってから、サーバー側でグループIDが書き込まれた自分の`Account`を取り直し、完了を通知する
  * この時点でグループは確定しているため、取り直しに失敗しても完了に進める（反映できなかった分は`Account`の購読で取り込まれる）
* `firestore.rules`の`Cohabitant`は`allow create, update: if false`にする。移行期間（作成を`members == [request.auth.uid]`に限る段階）は設けない
  * 旧バージョンのリーダーは必ずフォロワーを含めて作るため、自分だけのグループに限定しても救える旧クライアントが無い
* P2Pのメッセージに登録方式のバージョン（`protocolVersion`）を載せ、メンバー確定の段階で相手が旧方式なら登録へ進まずにアップデートを案内する
* 解読できないP2Pメッセージを受け取っても落とさず捨てる

## 考慮した選択肢

* **選択肢1: 招待の仕組みを使い回す（採用）**
  * Functions側の変更が不要。参加はトランザクションで行われ、同じ招待への同時参加もトランザクションの再試行で同じグループへ収束する
* **選択肢2: P2P登録のグループ作成をcallable関数に移す**
  * フォロワーそれぞれがFunctionsに「同意」を記録し、全員そろったらAdmin SDKでグループを作る。招待とほぼ同じことを別実装で持つことになり、実装量が多い
* **選択肢3: `members`の変更を自分の追加・削除だけに限るルール**
  * 作成時にフォロワーを入れる問題が残るため、P2P登録が成立しない

## 決定結果

### 決定にあたり考慮したメリット

* クライアントが他人のuidを`members`へ書く経路が無くなり、ルールで`Cohabitant`への書き込みを全面的に閉じられる
* グループの作成・メンバーの追加が招待リンクとP2P登録で同じ処理（`joincohabitant`）に揃う
* `CohabitantClient.register`・`AccountStore.registerCohabitantId`が不要になった

### 決定にあたり考慮したデメリット

* P2P登録でも`joincohabitant`の参加通知が飛ぶ。リーダーと先に参加したフォロワーへ「〇〇さんが参加しました」が届くが、その場にいる相手なので実害は小さいと判断した
* 招待トークンは24時間有効なまま残る。P2Pで直接受け渡した相手にしか渡らないため、招待リンクと同じ扱いで許容する
* 旧バージョン（`protocolVersion`を持たないv1.0.x）とはP2P登録ができない。v1.0.xには強制アップデート（ADR-0035）が無いため、画面で案内するしかない
* フォロワーが複数いて、一部の参加の後で失敗（接続断・別グループに所属済みなど）すると、参加できた分だけでグループが残る。旧方式でもリーダーの作成後に一部の保存が失敗すれば同じことが起きていた。参加済みの端末は同じグループへの再参加が成功扱いになるため、選び直して再試行すれば残りのメンバーも同じグループに入れる

### 旧バージョンのアプリとの組み合わせ

| 組み合わせ | 挙動 |
|---|---|
| 新 ↔ 新 | 招待トークン方式で登録できる |
| 新 ↔ 旧 | 新しい側がメンバー確定の段階で旧方式を検知し、「相手のアプリのアップデートが必要です」を出して選び直しに戻る。旧い側へは宣言の取り消しを送り、旧い側がまだ選び直しの段階にいればキャンセルとして届く。新しい側から旧い側へ招待トークンのメッセージは送らない（旧バージョンは解読できず`preconditionFailure`で落ちるため） |
| 旧 ↔ 旧 | ルールのデプロイ後は、リーダーの作成がルールで拒否され「登録に失敗しました」になる。強制アップデートを持つバージョン（v1.1.0以降）なら`minimum_required_version`で止められる |

`protocolVersion`はトップレベルの新しいキーなので、旧バージョンの解読（Codableの合成実装）は読み飛ばし、旧い側が落ちることはない（`CohabitantRegistrationMessageTests`で旧形式による解読を固定している）。

**既知の制約:** 旧い側が後から「登録を開始する」を押すと、新しい側の宣言が先に届いているため、旧い側は検知される前に登録処理へ進んでしまう。旧バージョンは登録処理中に届いた取り消しを無視するので、旧い側は処理中の画面のまま止まり、利用者が閉じるまで抜けられない。止める手段はセッションを切ることしかなく、旧バージョンが減るまでの一時的な問題として許容する。

### リリース手順

1. この変更を含むアプリを配信する
2. Remote Configの`minimum_required_version`を、この変更を含むバージョンへ引き上げる（v1.1.0以降のアプリに効く）
3. `deploy-firestore.yml`（現在は [homete_backend](https://github.com/stotic-dev/homete_backend) にある）を`environment=prod`で手動実行し、本番のルールを反映する

STGへはmainへのマージでルールが自動デプロイされるため、マージ後はTestFlightの旧ビルドでP2P登録ができなくなる。

## 参考

* [`firebase/firestore.rules`](https://github.com/stotic-dev/homete_backend/blob/main/firebase/firestore.rules)
* [`firebase/functions/src/models/InvitationManager.ts`](https://github.com/stotic-dev/homete_backend/blob/main/firebase/functions/src/models/InvitationManager.ts)
* `LocalPackage/Sources/HometeDomain/Cohabitant/CohabitantRegistration/CohabitantRegistrationStateMachine.swift`
* `LocalPackage/Sources/HometeDomain/Cohabitant/CohabitantRegistration/CohabitantRegistrationMessage.swift`
* P2Pでつなぐ部分（MultipeerConnectivity）の境界と実体の置き場所は、[ADR-0084](0084-p2p-session-client-boundary.md) で改めた

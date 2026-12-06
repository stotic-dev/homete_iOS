## タイトル: 家事メモの編集シートをViewModelにし、いくつもの画面から開くシートは開く元の画面の代役からCLIで動かす

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-05
* 関連: [ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0076](0076-housework-memo-feature-as-shared-parts.md)、[ADR-0034](0034-housework-memo-limit-on-client.md)、Issue #560・#558

## 文脈、背景や問題点の説明

#560では、homete-cliで動かせる範囲を全画面へ広げるため、画面を[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)の形のViewModelにしていく。
最初の家事メモの編集シート（`HouseworkMemoEditScreen`）は、家事の登録・詳細、テンプレート・いつもの家事の編集の4画面から開く共通のシートで、
保存の反映先（未保存の入力か、Firestoreか）は開く元の画面ごとに違う。開く元の画面はどれもViewModelになっていない。
また、購読の状態・ペイウォール・画面の計測は4画面がそれぞれ書いていて、書き漏らしやすかった（#558）。
開く元の画面がViewModelでないシートを、どうViewModelにし、CLI・行動テストでどこから動かすか。

## 決定事項

* `HometeAppCore`に`HouseworkMemoEditViewModel`を置く（ADR-0072の形）
  * `State`は下書き（`HouseworkMemoDraft`）・プラン・破棄の確認・ペイウォールの表示を持ち、保存できるか・上限の案内・スワイプで閉じられるか（`canDismiss`）は`State`から求める
  * 保存はしない。結果を`Outcome`（`saved(HouseworkMemo)` / `cancelled`）で`onFinish`へ返し、反映先は呼び出し側が決める。結果を返したら閉じ、連打で2度返さない
  * 追加する項目のIDを作る`makeItemId`は注入する。既定引数のクロージャにはしない（Xcode 26でクラッシュしたため）。iOSは`HouseworkMemoEditViewModel.make`でUUIDを渡す
  * 購読の状態の変化は`planChanged(isPremium:)`で受け取り、シートの上でプレミアムプランを購読したら上限をその場で変える
* 呼び出し側はシートの表示を`memoEdit: HouseworkMemoEditViewModel?`で持ち、`.houseworkMemoEditSheet(_:)`（`.sheet(item:)`）で出す。下へのスワイプで閉じたら、ViewModelを`close()`してから`nil`にする
  * これは[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)の「シートを出すかは親のViewModelを唯一の正にし、下へのスワイプで閉じたこともActionとして送る」からの例外にする。開く元の画面がまだViewModelになっておらず、表示を持てる親のViewModelが無いため
    * シートの表示は、親のViewModelではなく呼び出し側のViewの`@State`（`memoEdit`）で持つ
    * 下へのスワイプで閉じたときは、Actionを送らず、呼び出し側（`.houseworkMemoEditSheet(_:)`）がViewModelの`close()`を直接呼ぶ
    * 変更があるときにスワイプで閉じさせない判断（`canDismiss`）は、iOSでは`.interactiveDismissDisabled`、CLIでは`AppIntrospector`が`dismiss`を並べないことに頼る。ViewModel自身は`close()`を弾かない
    * 呼び出し側はViewで`[weak self]`を使えず、`onFinish`のクロージャがViewModelを持つ`@State`を捕まえる。ViewModelは閉じたら`onFinish`を手放し、循環を残さない
    * 開く元の画面をViewModelにしたら、そのViewModelが子として`memoEdit`を持ち、`TodayHouseworkViewModel.completionDismissed`と同じ形（スワイプで閉じたことをActionで送り、`canDismiss`を親のViewModelで確かめる）に寄せる
* ペイウォール・画面の計測（`.trackScreenView(.houseworkMemoEdit)`）は`HouseworkMemoEditScreen`が扱い、呼び出し側には書かない。購読の状態は、開いたときの初期値だけを呼び出し側が渡し、その後の変化は`HouseworkMemoEditScreen`が追う（`planChanged`を送る）
* 家事詳細のメモの保存・チェックの処理は、今回は`HouseworkDetailScreen`に残す（詳細画面をViewModelにするときに移す）
* CLI・行動テストでは、`AgentSession`の一番下の画面をシナリオごとに選べるようにする（`AgentSession.Root`: `today` / `memoEdit`）
  * メモの編集シートは、開く元の画面の代役（`HometeScenarioSupport`の`FixtureMemoEditHost`。`HometeIntrospection`の`MemoEditHosting`に準拠）が持って出す。代役は、保存されたメモを自分のメモにすることと、シートを開き直すことだけをする
  * `AppSnapshot.todayHousework`はOptionalにし、一番下が「今日の家事」のときだけ入れる。メモの画面は`memoEditHost`・`houseworkMemoEdit`に出す
  * シナリオ`memo-new`・`memo-edit`・`memo-new-premium`を足す

## 考慮した選択肢

* **ViewModelが保存まで受け持つ**: 反映先が4通りあり、未保存の家事の入力までViewModelに知らせることになる。開く元の画面がViewModelになった後で、親が結果を受け取る形の方が自然
* **開く元の画面（家事詳細など）を先にViewModelにし、その子としてシートを動かす**: 代役は要らないが、変更が大きくなり、メモのシートを確かめられるようになるまでが遠い
* **シートだけを一番上の画面にし、閉じた後の画面を持たない**: 代役は要らないが、保存した結果（反映されたメモ）と、閉じた後に開き直せることを確かめられない
* **購読の状態・ペイウォールを呼び出し側に残す**: 今の形のままで済むが、4画面に同じ処理が残り、#558と同じ種類の書き漏らしが起きやすい
* **ViewModelにし、開く元の画面は代役にする（採用）**

## 決定結果

### 決定にあたり考慮したメリット

* 入力・上限・破棄の確認・スワイプで閉じられるか・ペイウォールを、SwiftUIを作らずにテストとCLIで確かめられる
* 購読の状態の追従・ペイウォール・計測がシートの中にまとまり、開く元の画面を足しても書き漏らさない
* 開く元の画面がまだViewModelでないシートも、同じ形で先にCLIへ載せられる

### 決定にあたり考慮したデメリット

* 代役はiOSの開く元の画面そのものではない。保存の反映先ごとの違い（未保存の家事では空のメモを「メモなし」に戻すなど）は、代役では確かめられない
* `AgentSession`・`AppSnapshot`・`AppIntrospector`に、一番下の画面ごとの分岐が増える
* `HouseworkMemoEditView`はBindingをやめて値とクロージャで受け取るようにしたため、入力のたびにViewModelを通る

## 参考

* [doc/tech/agent-cli.md](../tech/agent-cli.md)
* [doc/multimodules_structure.md](../multimodules_structure.md)

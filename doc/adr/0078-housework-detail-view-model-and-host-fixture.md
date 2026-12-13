## タイトル: 家事詳細をViewModelにし、まだViewModelでない子のシートは表示だけを持ち、pushで開く画面も代役からCLIで動かす

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-06
* 関連: [ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0077](0077-housework-memo-edit-view-model-and-host-fixture.md)、Issue #560

## 文脈、背景や問題点の説明

#560では、画面を[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)の形のViewModelにして、homete-cliで動かせる範囲を広げている。
家事詳細（`HouseworkDetailScreen`）は、完了にする・ありがとう・手伝った人の追加・メモの編集・まわす日のカレンダーと、多くのシートを開く。
そのうち完了にするシートとメモの編集シートはViewModelになっているが、ありがとう・手伝った人の追加はまだなっていない。
また、家事詳細は今日の家事・過去の未完了・家事ボード・通知からナビゲーションのpushで開き、開く元の画面の遷移はどれもViewModelになっていない。
メモの編集シートのViewModel化（ADR-0077）では、開く元の画面がViewModelになるまで、シートの表示を呼び出し側のViewが持つ例外を置いていた。
家事詳細をどうViewModelにし、まだViewModelでない子のシートと、pushで開く画面をCLI・行動テストでどう扱うか。

## 決定事項

* `HometeAppCore`に`HouseworkDetailViewModel`を置く（ADR-0072の形）。新しいモジュールは作らない
  * `State`は表示している家事・出しているシート・まわす日・確認のアラート・チェックの保存中・処理の途中・アラート・エラー・ありがとうの演出の回数を持つ。出すアクションは`State`と`Context`（アカウント・メンバー・プラン・テンプレート）から求める
  * やり直し・未完了に戻す・「やらない」・メモの保存・チェックの切り替え・別の日へまわす処理は、このViewModelが`HouseworkListStore`を呼ぶ。結果は`Message`で`update(_:)`へ戻す
  * 「やらない」にした・別の日へまわしたら、`Outcome`を`onFinish`へ返して閉じる。呼び出し側（Screen）は詳細を閉じるだけにする。返したら`onFinish`を手放す
  * 家事の一覧の変化で表示している家事を最新の記録に合わせる処理は、Screenの`onChange`ではなく、ViewModelが`withObservationTracking`で一覧を見て行う。CLI・行動テストには`onChange`を送る役がいないため。iOSで一覧の変化のときだけアニメーションを付けられるよう、合わせた回数（`storeSyncCount`）を出す
  * メモの編集シートで追加する項目のIDを作る`makeMemoItemId`は注入する（ADR-0077と同じく既定引数のクロージャにはしない）
* 子のシートは、中身のViewModelがあるかどうかで持ち方を分ける
  * 完了にするシート・メモの編集シートは、子のViewModel（`completion`・`memoEdit`）として持つ。下へのスワイプで閉じたことはActionで送り、閉じてよいか（`canDismiss`）は家事詳細のViewModelが確かめる。家事詳細では、ADR-0077の「シートの表示を呼び出し側のViewが持つ」例外を解消する（`.houseworkMemoEditSheet(_:onDismiss:)`）
  * ありがとう・手伝った人の追加・まわす日のカレンダーは、出すかどうか（`State.presentedSheet`）だけを持ち、中身は今のViewのまま出す。閉じ始めたこと（`sheetDismissed`）と閉じきったこと（`sheetDisappeared`）を分けて送る。閉じきってからまわす・演出を出す振る舞いを保つため
  * これらのシートをViewModelにしたら、完了にするシートと同じく子のViewModelとして持つ形に寄せる
* 先送りの確認のアラートは、家事詳細では見た目だけを使い、了承されたことを`postponeConfirmed(HouseworkPostponeConfirmation)`で送る。ほかの4画面（家事ボード・今日の家事・未完了・クイックアクション）は、Storeを呼ぶ今のModifierのまま使う
  * 了承と、アラートが閉じたこと（`postponeConfirmationDismissed`）のどちらが先に届いてもまわせるよう、確かめた内容をActionに載せる
* 画像の欄は、子のViewModel（`HouseworkDetailImageViewModel`。`image`）として持つ
  * 表示している家事とプランは、家事詳細のViewModelが変わるたびに子へ渡す。画像を上げている途中は、詳細と同じ全画面の通信中の表示を出す
  * 上げる画像のIDを作る`makeImageId`は注入する。縮小は呼び出し元のアクターの外で行うため、IDは先に作り、読み込めた画像に順に振る
  * 画像を選ぶ元の種類（`HouseworkImagePickSource`）は、ViewModelから使えるよう`HometeModel`へ移す
  * 拡大表示の画面（`HouseworkImageViewerScreen`）は、消す前の確認と通信中・エラーの表示をまだ自分で持つため、消す処理だけを`deleteImage(_:)`（`async throws`）で渡す。拡大表示をViewModelにしたら、Actionで送る形に寄せる
  * CLI・行動テストでは、フォトライブラリ・カメラが渡す画像を読み込む処理だけを、画像として読める決まったデータを返す処理に置き換える。消す操作はCLIには無い
* CLI・行動テストでは、家事詳細を開く元の画面を代役にする（`HometeIntrospection`の`HouseworkDetailHosting`、`HometeScenarioSupport`の`FixtureHouseworkDetailHost`。`AgentSession.Root.houseworkDetail`）
  * 代役は、家事の一覧にある最新の記録で詳細を開くことと、閉じた結果を覚えることだけをする。開く元の画面の遷移（今日の家事のpushなど）はViewModelにしない
  * ありがとう・手伝った人の追加のシートは、閉じる操作（`dismiss`）だけを並べる。中身を動かす操作はiOSにあってもCLIには無い
  * iOSでシートが閉じきったときに届く`sheetDisappeared`は、CLIでは閉じる操作・日を選ぶ操作に続けて送る
  * まわす日は、iOSのカレンダーで選べる範囲（`HouseworkPostponeDateRange`）だけを受け付ける
  * シナリオ`detail`・`detail-completed`・`detail-postpone-same-title`・`detail-images`を足す
* CLI・行動テストの`AgentSession.settle()`は、処理が終わった後、保存先に書き込みがあったときだけ家事の一覧を取り直してStoreへ届ける（`waitForBackend`に渡す`FixtureStoreRefresher`。のちにエミュレーターと共通の`ScenarioStoreRefresher`にし、書き込みの回数ではなくサーバーの家事が変わったかで決める。ADR-0081）
  * 書き込みが無ければ取り直さない。CLIは操作を受け付ける前にも`settle()`を呼ぶので、競合のシナリオで操作する前の古い画面を保つため
  * iOSでは家事のリスナーが届けるが、CLIにはリスナーが無い。メモの保存・別の日へまわすのように、書いた後に一覧を取り直さない操作も反映するため

## 考慮した選択肢

* **開く元の画面（今日の家事など）の遷移をViewModelにし、その子として家事詳細を動かす**: 代役は要らないが、HomeFeature・家事ボードの遷移まで変わり、#560の別の項目と重なる。家事詳細を確かめられるようになるまでが遠い
* **ありがとう・手伝った人の追加のシートも、この項目でViewModelにする**: 子のシートの持ち方が完了にするシートとそろうが、変更が大きくなり、#560の「ありがとう」「家事登録」の項目と重なる
* **一覧の変化を写す処理をScreenの`onChange`に残す**: iOSの振る舞いは今のまま保てるが、CLI・行動テストで一覧の変化が詳細に届かない
* **CLIで、リスナーの代わりに保存先から書き込みのたびに一覧を流す（`HouseworkManager.setupObserver`を使う）**: iOSに近いが、シナリオの組み立てを非同期にする必要があり、既存のシナリオ・行動テストの入口まで変わる
* **先送りの確認のアラートのModifierを分け、5画面すべてをViewModelから使う形にそろえる**: 形はそろうが、ほかの画面はまだViewModelでないので、使う先がない
* **家事詳細をViewModelにし、まだViewModelでない子のシートは表示だけを持ち、開く元の画面は代役にする（採用）**

## 決定結果

### 決定にあたり考慮したメリット

* 家事詳細の操作（やり直し・「やらない」・まわす・メモ・チェック・画像の追加）と、子のシートの出し入れを、SwiftUIを作らずにテストとCLIで確かめられる
* メモの編集シートの表示を家事詳細のViewModelが持つようになり、ADR-0077の例外が1つ減る
* ありがとう・手伝った人の追加のシートを後からViewModelにしても、家事詳細の側は持ち方を寄せるだけで済む

### 決定にあたり考慮したデメリット

* 拡大表示の画面で画像を消す操作は、CLIでは確かめられない。`HometeAppCoreTests`でだけ確かめる
* ありがとう・手伝った人の追加のシートの中身は、CLIでは確かめられない。初めてありがとうを伝えた後の演出は`HometeAppCoreTests`でだけ確かめる
* 代役はiOSの開く元の画面そのものではない。未登録のテンプレートの家事から詳細を開く場合など、開く元の画面ごとの違いは代役では確かめられない
* 先送りの確認のアラートに、Storeを呼ぶ形と了承を返すだけの形の2つの入口ができる
* `settle()`が書き込みのたびに家事の一覧を取り直すため、CLI・行動テストの家事の一覧の届き方はiOSのリスナーと同じではない

## 参考

* [doc/tech/agent-cli.md](../tech/agent-cli.md)
* [doc/multimodules_structure.md](../multimodules_structure.md)

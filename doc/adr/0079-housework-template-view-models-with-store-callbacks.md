## タイトル: 家事テンプレートの画面をViewModelにし、他のメンバーの保存・編集はStoreのコールバックで受け取る

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-06
* 関連: [ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、[ADR-0077](0077-housework-memo-edit-view-model-and-host-fixture.md)、Issue #560

## 文脈、背景や問題点の説明

#560では、homete-cliで動かせる範囲を全画面へ広げるため、画面を[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)の形のViewModelにしていく。
家事テンプレートの画面（`HouseworkTemplateScreen`）は、一覧・pushで開く家事の詳細（`HouseworkTemplateItemDetailScreen`）・家事の追加と編集のモーダル（`HouseworkTemplateItemEditModal`）の3つからなる。
編集中の下書き・保存の楽観ロック（バージョン）・同時に編集しているメンバーの表示を、Viewの`@State`と`.onChange`で持っていた。
他のメンバーの保存（バージョンの変化）・編集しているメンバーの変化・テンプレートの作成は、`HouseworkTemplateEditStore`・`HouseworkTemplateListStore`の値を`.onChange`で見て受け取っていた。
また、詳細は開いたときの家事の写しを持っていたため、詳細から編集すると繰り返し方が古いまま・書いたメモが消えて見えていた。
SwiftUIの`.onChange`に頼っていた、Storeの変化を受け取る処理と、3つの画面の状態を、どうViewModelに移すか。

## 決定事項

* `HometeAppCore`に2つのViewModelを置く（ADR-0072の形）
  * `HouseworkTemplateViewModel`: 一覧と詳細。下書き（比較元と編集中）・`TemplateEditorContext`・確認とエラーの表示・閉じたかを`State`に持つ
  * `HouseworkTemplateItemEditViewModel`: 追加と編集のモーダル。入力・プランを`State`に持ち、結果を`Outcome`（`confirmed(TemplateItemEditInput)` / `cancelled`）で`onFinish`へ返す。メモの編集シート（`HouseworkMemoEditViewModel`）を子として持つ
* 詳細はViewModelを分けない。`HouseworkTemplateViewModel`が詳細の家事のIDだけを持ち、家事と繰り返し方は編集中の下書きから引く（`HouseworkTemplateDraft.item(for:)`）。写しを持たないので、詳細から編集した内容がそのまま出る
* 追加と編集のモーダルを出すかは、`HouseworkTemplateViewModel`の`itemEdit`を唯一の正にする。下へのスワイプで閉じたことは`itemEditDismissed`で送る（[ADR-0077](0077-housework-memo-edit-view-model-and-host-fixture.md)で予告した形）
* 他のメンバーの保存・編集とテンプレートの作成は、Storeのコールバックで受け取り、ViewModelの`Message`にする
  * `HouseworkTemplateEditStore`に`onEditorsChange`・`onVersionChange`、`HouseworkTemplateListStore`に`onSelectedTemplateIdChange`（値が変わったときだけ呼ぶ）を足す
  * `HouseworkTemplateEditStore`はこの画面だけが使うので、ViewModelが作って持つ。`HouseworkTemplateListStore`は家事一覧と共有するため、画面が出ている間（`appeared`〜`disappeared`）だけコールバックを設定する
* 編集しているメンバーの時間切れ（5分）は、現在日時`now`を注入して判断する。経過時間での見直しは、Screenの周期処理（30秒ごと）から`timeElapsed`を送る。CLIには時刻を進める操作を出さない
* 現在日時`now`と、作るテンプレート・家事・メモの項目のID`makeId`は注入する。既定引数のクロージャにはしない（Xcode 26でクラッシュしたため）
* 初めて開いたときのチュートリアルはScreenに残す。読み込みの状態だけをViewModelから読む（`editingLoadState`）
* CLI・行動テストでは、`AgentSession.Root`に`houseworkTemplate`を足し、テンプレートの保存先のfixture（`FixtureHouseworkTemplateBackend`）で動かす
  * fixtureは本番と同じく、リスナーを始めたときに今の値を流し、書き込みのたびに新しい値を流す。保存はバージョンの楽観ロックで、最初の保存の前にパートナーが保存する場面（競合）を作れる
  * iOSと同じく`HouseworkTemplateListStore`の初期設定が済んでから画面を出すため、`TaskTracker.run`を公開し、シナリオが初期設定を追跡付きで流す
  * 操作は`AppIntrospector+HouseworkTemplate.swift`に分ける。メモの編集シートの操作は、モーダルを開く元の画面として扱い、ほかの画面と同じものを使う

## 考慮した選択肢

* **Storeの値の変化を`Observations`で購読する**: コールバックを足さずに済むが、デプロイターゲット（iOS 17）では使えない
* **`withObservationTracking`で購読し直し続ける**: iOS 17でも使えるが、変化のたびに登録し直す処理が要り、どの値で呼ばれたかが分からない
* **Storeの変化をScreenの`.onChange`で受けてActionで送る**: 今の形に近いが、CLI・行動テストでは誰も送らないので、他のメンバーの保存や競合を確かめられない
* **詳細を別のViewModelにする**: 詳細は下書きの一部を見て操作を返すだけで、状態を持たない。分けると下書きを2か所で持つことになる
* **Storeのコールバックで受け取り、詳細は下書きから引く（採用）**

## 決定結果

### 決定にあたり考慮したメリット

* 他のメンバーの保存（競合）・編集しているメンバーの表示・テンプレートの作成を、SwiftUIを作らずにテストとCLIで確かめられる
* 詳細と一覧が同じ下書きを見るので、詳細の表示が古くならない
* モーダルの表示とスワイプで閉じたことが親のViewModelにまとまり、メモの編集シートと同じ形になった

### 決定にあたり考慮したデメリット

* Storeにコールバックが増える。コールバックは1つしか持てないので、同じStoreを2つの画面が同時に見る場合は持ち方を考え直す必要がある
* `TaskTracker.run`がモジュールの外から呼べるようになった（シナリオのため）
* 編集しているメンバーの時間切れは、CLIでは確かめられない（ユニットテストで`now`を進めて確かめる）

## 参考

* [doc/tech/agent-cli.md](../tech/agent-cli.md)
* [doc/multimodules_structure.md](../multimodules_structure.md)

## タイトル: 家事メモの部品を、単独の遷移先を持たないFeature（HouseworkMemoFeature）にまとめ、Feature間の依存の例外にする

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-05
* 関連: [ADR-0001](0001-spm-multimodule-structure.md)、[ADR-0063](0063-split-ui-modules-from-domain-for-affected-vrt.md)、[ADR-0071](0071-split-ui-package.md)、[ADR-0072](0072-app-core-view-models-and-behavior-cli.md)、Issue #560、#558

## 文脈、背景や問題点の説明

家事メモの表示・入力の部品と編集シート（`HouseworkMemoEditScreen`）は`HometeUI`に、家事詳細のメモ欄（`HouseworkDetailMemoContent`）は`HouseworkFeatureUI`にあった。
編集シートは家事詳細・家事登録・テンプレート・いつもの家事の4画面から開く共通のシートで、HouseworkFeature・HouseworkTemplateFeature・FrequentHouseworkFeatureの3つにまたがる。
#560で編集シートをViewModelにすると、Screenが`HometeAppCore`に依存する。しかし`HometeUI`は`HometeDomain`（とそれに依存する`HometeAppCore`）に依存させない決まり（ADR-0063）で、
Feature同士の直接の依存はADR-0001で禁止している。**3つのFeatureから使う、ViewModelを持つ共通のシートをどこに置くか？**

## 決定事項

* UIPackageに`HouseworkMemoFeature`と`HouseworkMemoFeatureUI`を足す。単独の遷移先（Route）を持たず、各画面から使うメモの部品だけを持つ
  * `HouseworkMemoFeatureUI`: UIのみの部品とプレビュー（`HouseworkMemoContent`・`HouseworkMemoRow`・`HouseworkDetailMemoContent`・`HouseworkMemoEditView`）
  * `HouseworkMemoFeature`: 編集シート（`HouseworkMemoEditScreen`）
* ADR-0001のFeature間の直接依存の禁止の例外として、HouseworkFeature・HouseworkTemplateFeature・FrequentHouseworkFeature（と、それぞれの`XxxFeatureUI`）が`HouseworkMemoFeature`（`HouseworkMemoFeatureUI`）に依存することを認める
  * 例外は「単独の遷移先を持たず、各画面から使う部品だけを持つFeature」に限る。画面を持つFeature同士の依存は引き続き禁止し、画面への遷移はRouteResolverを使う
  * `HouseworkMemoFeature`からほかのFeatureへは依存させない
* メモの値型（`HouseworkMemo`・`HouseworkMemoDraft`・`HouseworkMemoLimitPolicy`など）は`HometeModel`に、保存は各ドメインのStore（`HouseworkListStore`など）に残し、このモジュールには置かない
* `HouseworkMemoFeatureUI`のプレビューをVRTの対象にする（`.prefire.yml`・`hometeVRT.xcodeproj`・`scripts/affected-modules.py`の`VRT_MODULES`）
* 部品の移動だけを先に行い、振る舞いは変えない。編集シートのViewModel化は、この上で別に進める

## 考慮した選択肢

* **`HometeUI`に残す**: 移動は要らないが、Screenが`HometeAppCore`に依存できずViewModelにできない。依存を足すとADR-0063の分離が崩れ、StoreやViewModelの変更でVRTが全件になる。また、`HometeUI`の変更はVRTが全件になるので、メモの見た目を直すたびに全件流れる
* **Screenを`HometeDomainUI`に置く**: 新しいモジュールは要らないが、Environmentへの登録・DI・RouteResolverという役目と混ざり、共通のシートが集まる置き場になる。`HometeAppCore`・`HometeUI`への依存も足すことになる
* **Screenを`HouseworkFeature`に置き、テンプレート・いつもの家事のFeatureから依存する**: 画面を持つFeature同士の依存になり、ADR-0001の禁止をそのまま破る。メモと関係ない家事画面の変更でも、テンプレート・いつもの家事のFeatureが影響範囲に入る
* **共通のScreenを作らず、各Featureに重複させる**（呼び出し側がUIのみのViewを直接出す）: シートの外側（スワイプで閉じる制御・破棄の確認・ペイウォール・Binding）が4か所に重複し、1か所だけ抜ける不具合（#558と同じ種類）が起きやすい
* **State・ActionをHometeModelに値型で置き、`HometeUI`のシートが`state`と`send`を受け取る**: 新しいモジュールは要らず重複も無いが、State・ActionをViewModelの中に持つADR-0072の形から外れる。Stateの形を変えるたびにVRTが全件になる
* **部品だけを持つFeatureを足し、Feature間の依存の例外として認める（採用）**

## 決定結果

### 決定にあたり考慮したメリット

* 編集シートのScreenが`HometeAppCore`・`HometeDomainUI`に依存できるので、ViewModel化と、呼び出し側4か所に重複しているペイウォール・プラン・画面計測の取り込みを1か所でできる
* メモの見た目を変えたときに流れるVRTが、メモ自身と、それを使うFeatureのUIだけになる（`HometeUI`にあったときは全件）
* 例外を「単独の遷移先を持たず部品だけを持つFeature」に限るので、画面を持つFeature同士の依存は禁止のまま保てる

### 決定にあたり考慮したデメリット

* モジュールが2つ増え、`Package.swift`・VRTの設定・判定スクリプトの保守が増える
* Feature間の依存の禁止に例外ができる。同じ形のFeatureを足すときは、例外の条件（単独の遷移先を持たず、部品だけを持つ）に当てはまるかを都度確かめる必要がある

## 参考

* [doc/multimodules_structure.md](../multimodules_structure.md)

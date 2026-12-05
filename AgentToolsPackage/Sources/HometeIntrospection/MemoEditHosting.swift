//
//  MemoEditHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 家事メモの編集シートを開く元の画面の代役
///
/// iOSでは家事の登録・詳細、テンプレート・いつもの家事の編集が、それぞれ`HouseworkMemoEditViewModel`を持ってシートを出し、
/// 保存されたメモを自分の入力へ反映する。CLI・行動テストでは、その役目だけを持つ代役を一番下の画面に置く
/// （`HometeScenarioSupport`の`FixtureMemoEditHost`）。
@MainActor
public protocol MemoEditHosting: AnyObject {

    /// 保存されたメモを反映した、開く元の画面のメモ。メモが無ければ`nil`
    var memo: HouseworkMemo? { get }
    /// 出している編集シートのViewModel。出していなければ`nil`
    var memoEdit: HouseworkMemoEditViewModel? { get }

    /// 「メモ」を押して、編集シートを出す
    func openMemoEdit()
    /// シートを下へスワイプして閉じる。iOSと同じく、ViewModelを閉じてから外す
    func dismissMemoEdit()

}

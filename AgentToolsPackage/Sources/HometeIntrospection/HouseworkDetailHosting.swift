//
//  HouseworkDetailHosting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事詳細を開く元の画面の代役
///
/// iOSでは今日の家事・過去の未完了・家事ボード・通知が、家事を押して詳細を開き（ナビゲーションのpush）、
/// 「やらない」にした・別の日へまわしたら詳細を閉じて戻る。CLI・行動テストでは、詳細を開くこと・閉じた結果を覚えることだけを持つ
/// 代役を一番下の画面に置く（`HometeScenarioSupport`の`FixtureHouseworkDetailHost`）。
@MainActor
public protocol HouseworkDetailHosting: AnyObject {

    /// 開く家事のID
    var houseworkId: String { get }
    /// 開いている詳細のViewModel。閉じていれば`nil`
    var detail: HouseworkDetailViewModel? { get }
    /// 詳細が最後に返した結果。返していなければ`nil`
    var lastOutcome: HouseworkDetailViewModel.Outcome? { get }
    /// 家事の一覧にある、開く家事の最新の記録。一覧に無ければ`nil`
    var storedItem: HouseworkItem? { get }
    /// 詳細の家事をまわせる日の範囲（iOSのカレンダーで選べる範囲）。詳細を開いていなければ`nil`
    var postponeDateRange: HouseworkPostponeDateRange? { get }
    /// まわす日の読み書きに使う暦
    var calendar: Calendar { get }

    /// 画像を選ぶ画面で選んだ`count`枚の画像を読み込む処理
    ///
    /// iOSではフォトライブラリ・カメラが渡す。CLI・行動テストでは、画像として読める決まったデータを返す
    func pickedImages(count: Int) -> [@Sendable () async -> Data?]
    /// 家事を押して、詳細を開く
    func openDetail()
    /// 戻るボタンを押して、詳細を閉じる
    func closeDetail()

}

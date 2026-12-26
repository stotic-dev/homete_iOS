//
//  CohabitantRegistrationHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 近くの相手とP2Pで登録する画面（全画面）を開く元の画面の代役
///
/// iOSでは、未参加のホームとオンボーディングのパートナー登録が全画面で出す。
/// CLI・行動テストでは代役が登録の画面を出し、画面の表示・非表示（相手を探す画面・閉じたこと）をiOSと同じ順にViewModelへ伝える。
/// 近くの相手の端末は、代役の実装（`HometeScenarioSupport`）が状態機械をもう1つ動かして演じる
@MainActor
public protocol CohabitantRegistrationHosting: AnyObject {

    /// 本人のアカウント。登録できたら、グループのIDが入る
    var accountStore: AccountStore { get }
    /// 出している登録の画面のViewModel。閉じていれば`nil`
    var registration: CohabitantRegistrationViewModel? { get }
    /// 相手の端末の登録の状態
    var partnerState: CohabitantRegistrationState { get }

    /// 登録の画面を出す
    func openRegistration()
    /// 1秒進める。iOSの画面のTimerが送る`tick`と、相手の端末の送り直し
    func tick()
    /// 処理が落ち着いた後に、iOSで画面の表示が変わるのに合わせてViewModelへ伝える（相手を探す画面の表示・非表示、閉じたこと）
    func didSettle()

}

//
//  RegisterHouseworkHosting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore

/// 家事の登録シートを開く元の画面の代役
///
/// iOSではダッシュボード・家事ボードの「＋」が登録シートを出し、登録した・登録せずに閉じたらシートを閉じる。
/// CLI・行動テストでは、シートを開くこと・閉じた結果を覚えることだけを持つ代役を一番下の画面に置く
/// （`HometeScenarioSupport`の`FixtureRegisterHouseworkHost`）。
@MainActor
public protocol RegisterHouseworkHosting: AnyObject {

    /// 出している登録シートのViewModel。閉じていれば`nil`
    var register: RegisterHouseworkViewModel? { get }
    /// 登録シートが最後に返した結果。返していなければ`nil`
    var lastOutcome: RegisterHouseworkViewModel.Outcome? { get }

    /// 「＋」を押して、登録シートを出す
    func openRegister()
    /// 登録シートを下へスワイプして閉じる（入力していないときだけ閉じられる）
    func dismissRegister()
    /// 画像を選ぶ画面で選んだ・撮った画像。代役は画像として読める決まったデータを、渡した枚数だけ返す
    func pickedImages(count: Int) -> [@Sendable () async -> Data?]

}

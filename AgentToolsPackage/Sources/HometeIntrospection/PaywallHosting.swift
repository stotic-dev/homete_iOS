//
//  PaywallHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ペイウォールを開く元の画面
///
/// ペイウォールは設定・テンプレート・いつもの家事など、いくつもの画面から全画面で開く
/// （iOSでは`PaywallGate`がApple連携と購入者の準備を済ませてから出す）。CLIでは代役を置き、
/// 開くことと、閉じた後に今のプランを出すことだけをさせる。
@MainActor
public protocol PaywallHosting: AnyObject {

    /// 購入・復元の結果を反映した、今のプラン
    var subscriptionStore: SubscriptionStore { get }
    /// 出しているペイウォールのViewModel。出していなければ`nil`
    var paywall: PaywallViewModel? { get }

    /// ペイウォールを開く
    func openPaywall()

}

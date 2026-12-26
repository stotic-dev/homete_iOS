//
//  SettingNavigationHosting.swift
//  AgentToolsPackage
//

import HometeAppCore

/// 設定画面と、そこから開く画面（push・全画面・シート）をまとめて動かす代役
@MainActor
public protocol SettingNavigationHosting: SettingHosting {

    var screens: any SettingScreensProviding { get }

}

/// 設定画面から開く画面の作り方。シナリオが、その画面を一番下に出すときと同じ作り方で作る（doc/adr/0086）
///
/// 呼ぶたびに新しく作ってよい。開いている間は、Introspectionが同じものを使い続ける
@MainActor
public protocol SettingScreensProviding: AnyObject {

    /// pushで開く画面。ライセンスの一覧・詳細はViewModelが無いのでIntrospectionが作り、ここには渡さない。
    /// 問い合わせの詳細は、問い合わせの一覧と同じ画面（`InquiryHosting`）が出すので、ここには渡さない
    func pushedScreen(_ destination: SettingDestination) -> PushedScreen
    /// 全画面で出す画面
    func fullScreen(_ fullScreen: SettingViewModel.FullScreen) -> AgentSession.Root
    /// Apple連携のシート
    func accountLink() -> AgentSession.Root
    /// プロフィール設定のシート。ViewModelは設定画面のViewModelが作る
    func profileSetting(_ profileSetting: ProfileSettingViewModel) -> AgentSession.Root
    /// 処理が終わった後に、開いた画面が自分で閉じたことと、変わった画面の外の値を設定画面へ伝える
    /// （iOSの`onChange(of: isDismissed)`・シートの`onDismiss`・設定画面の`onChange(of: context)`）
    func syncWithScreens()

}

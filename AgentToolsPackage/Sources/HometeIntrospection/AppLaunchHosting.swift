//
//  AppLaunchHosting.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// アプリの一番下（RootView）と、そこに出す説明画面・オンボーディング
///
/// iOSでは、RootViewが認証・アカウントの変化を`onChange`で`AppLaunchViewModel`へ渡し、出す画面を差し替える。
/// CLIでは代役が同じ変化を見張って渡し、説明画面・オンボーディングの操作はそれぞれの画面の操作をそのまま並べる
@MainActor
public protocol AppLaunchHosting: AnyObject {

    var launch: AppLaunchViewModel { get }
    /// 説明画面を出しているときの、説明画面。出していなければnil
    var welcome: WelcomeViewModel? { get }
    /// サインインした結果を見せるのに使う認証のStore
    var accountAuthStore: AccountAuthStore { get }
    /// オンボーディングを出しているときの流れ。出していなければnil
    var onboarding: OnboardingSession? { get }
    /// ホームに入っているときの、タブの画面。入っていなければnil
    var home: (any AppTabHosting)? { get }

}

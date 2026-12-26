//
//  AppIntrospector+SettingNavigation.swift
//  AgentToolsPackage
//

import HometeAppCore

@MainActor
public extension AgentSession.Root {

    /// 設定画面（メニュー）と、そこから開いた画面を重ねる（doc/adr/0086）
    ///
    /// pushした画面は`SettingViewModel`の`state.path`から、全画面・シートは`state`から決める。
    /// 招待の共有シートはOSのシートなので重ねず、設定画面の操作のまま
    static func setting(navigating host: any SettingNavigationHosting) -> Self {
        let setting = host.setting
        let pushed = PushedScreens(
            // 問い合わせの詳細は、問い合わせの一覧と同じ画面が出す
            path: { setting.state.path.filter(\.isLayer) },
            destination: { destination in
                SettingLicenseScreens.pushedScreen(destination, setting: setting)
                    ?? host.screens.pushedScreen(destination)
            }
        )
        let presented = PresentedSettingScreen()
        return .layering(
            onto: .setting(.menu(host)),
            overlays: {
                let overlays = pushed.overlays {
                    setting.send(.pathChanged(Array(setting.state.path.dropLast())))
                }
                return overlays + [presented.current(host)].compactMap(\.self)
            },
            didSettle: { _ in host.screens.syncWithScreens() }
        )
    }

}

private extension SettingDestination {

    var isLayer: Bool {
        if case .inquiryDetail = self {
            return false
        }
        return true
    }

}

/// 設定画面が全画面・シートで出している画面。出している間は同じ画面を使い続ける
@MainActor
private final class PresentedSettingScreen {

    private enum Key: Equatable {

        case fullScreen(SettingViewModel.FullScreen)
        case accountLink
        case profileSetting(ObjectIdentifier)

    }

    private var presented: (key: Key, overlay: ScreenOverlay)?

    func current(_ host: any SettingNavigationHosting) -> ScreenOverlay? {
        guard let key = key(host.setting) else {
            presented = nil
            return nil
        }
        if let presented, presented.key == key {
            return presented.overlay
        }
        let overlay = makeOverlay(key, host: host)
        presented = (key, overlay)
        return overlay
    }

    private func key(_ setting: SettingViewModel) -> Key? {
        if let profileSetting = setting.profileSetting {
            return .profileSetting(ObjectIdentifier(profileSetting))
        }
        if setting.state.isPresentedAccountLink {
            return .accountLink
        }
        return setting.state.fullScreen.map(Key.fullScreen)
    }

    /// 全画面・シートは、出した画面が自分の閉じるボタンを持つ
    private func makeOverlay(_ key: Key, host: any SettingNavigationHosting) -> ScreenOverlay {
        switch key {
        case let .fullScreen(fullScreen):
            ScreenOverlay(root: host.screens.fullScreen(fullScreen), presentation: .fullScreen, back: nil)

        case .accountLink:
            ScreenOverlay(
                root: host.screens.accountLink(),
                presentation: .sheet,
                back: nil,
                swipeToDismiss: .init(screens: [.accountLink]) { [setting = host.setting] in
                    setting.send(.accountLinkDismissed)
                }
            )

        case .profileSetting:
            ScreenOverlay(
                root: host.setting.profileSetting.map(host.screens.profileSetting) ?? .setting(.menu(host)),
                presentation: .sheet,
                back: nil
            )
        }
    }

}

/// ライセンスの一覧・詳細。ViewModelが無いので、画面の名前と、一覧から詳細を開く操作だけを持つ
@MainActor
private enum SettingLicenseScreens {

    static func pushedScreen(_ destination: SettingDestination, setting: SettingViewModel) -> PushedScreen? {
        switch destination {
        case .licenseList:
            PushedScreen(root: licenseList(setting), screen: .licenseList)

        case .licenseDetail:
            PushedScreen(root: screenOnly(.licenseDetail), screen: .licenseDetail)

        default:
            nil
        }
    }

    static func licenseList(_ setting: SettingViewModel) -> AgentSession.Root {
        AgentSession.Root(
            screen: { _ in .licenseList },
            snapshot: { AppSnapshot(currentScreen: $0.currentScreen, availableActions: $1) },
            actions: { _ in
                [
                    AppIntrospector.AvailableAction(
                        "selectLicense",
                        summary: "ライセンスの一覧で項目を押す（id はライセンスのID）",
                        arguments: ["id"]
                    ) { arguments in
                        setting.send(.licenseTapped(id: arguments["id", default: ""]))
                    },
                ]
            }
        )
    }

    static func screenOnly(_ screen: ScreenName) -> AgentSession.Root {
        AgentSession.Root(
            screen: { _ in screen },
            snapshot: { AppSnapshot(currentScreen: $0.currentScreen, availableActions: $1) },
            actions: { _ in [] }
        )
    }

}

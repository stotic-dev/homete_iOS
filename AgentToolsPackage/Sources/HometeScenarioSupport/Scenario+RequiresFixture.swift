//
//  Scenario+RequiresFixture.swift
//  AgentToolsPackage
//

extension Scenario {

    /// fixtureでしか動かせないか
    ///
    /// 書き込みの失敗の注入はfixtureでしか作れない。家事テンプレートの画面は、テンプレートのClientを
    /// fixture（`FixtureHouseworkTemplateBackend`）にしか向けていないので、エミュレーターに向けても確かめられない
    /// （テンプレートを最初に保存しようとしたときの競合`partnerSave`の注入も、fixtureでしか作れない）。
    /// プロフィール設定の画面はStorageを使うが、エミュレーターの向き先（`HometeEmulatorSupport`）はStorageを持たない
    /// いつもの家事の画面と家事の登録シートも、いつもの家事のClientをfixture（`FixtureFrequentHouseworkBackend`）にしか向けていない
    var requiresFixture: Bool {
        if writeFailures > 0 {
            return true
        }
        switch root {
        case .houseworkTemplate, .profileSetting, .frequentHousework, .registerHousework:
            return true

        // StoreKitとの境界（`PurchaseClient`）は、どちらの向き先でもfixtureにしか向けていない
        // 設定画面も、招待・サインアウト・通知の許可などの境界をfixtureにしか向けていない
        case .paywall, .subscriptionManagement, .setting:
            return true

        // 認証の境界（`AccountAuthClient`）は、どちらの向き先でもfixtureにしか向けていない
        case .auth:
            return true

        // グループの購読はどの向き先でもfixture（`FixtureCohabitantBackend`）なので、失敗の注入もfixtureでしか確かめない
        case let .dashboard(setup) where setup.cohabitantLoadFailures > 0:
            return true

        case .announcementList:
            // お知らせのClientはfixture（`FixtureAnnouncementBackend`）にしか向けていない
            return true

        case .inquiry:
            // 問い合わせのClient（Functions）はfixture（`FixtureInquiryBackend`）にしか向けていない
            return true

        // 招待のClient（Functions）はfixture（`FixtureCohabitantInvitationBackend`）にしか向けていない。
        // P2P登録の近くの相手の端末も、fixture（`FixtureP2PBackend`）が演じる
        case .cohabitantJoin, .cohabitantRegistration:
            return true

        // 認証（`AccountAuthClient`）とアカウントの取得は、fixtureにしか向けていない
        case .appLaunch:
            return true

        default:
            return false
        }
    }

}

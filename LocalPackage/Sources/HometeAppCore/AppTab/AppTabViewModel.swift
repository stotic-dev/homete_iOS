//
//  AppTabViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// ログイン後のタブの画面（AppTabView）で、どのタブを出すかと、招待リンクの参加画面を出すか
///
/// 招待リンク・通知・App Intentから届いた未処理の値は、それぞれの`PendingInvitationStore`・`PendingRouteStore`が持つ。
/// このViewModelは、その値からタブと全画面を決め、閉じたときに破棄する
@MainActor
@Observable
public final class AppTabViewModel {

    public enum Action: Equatable {

        /// タブバーでタブを選んだ（選び直しも含む）
        case tabSelected(TabType)
        /// 登録のチュートリアルのステップが変わった
        case tutorialStepChanged(from: RegistrationTutorialStep?, to: RegistrationTutorialStep?)
        /// 通知やApp Intentから開く画面が届いた。`hasCohabitant`はそのときグループに参加しているか
        case pendingRouteChanged(hasCohabitant: Bool)
        /// 招待リンクの参加画面を閉じた
        case cohabitantJoinDismissed

    }

    public struct State: Equatable {

        /// 出しているタブ
        public var selectedTab: TabType
        /// 招待リンクの参加画面を出すときの、招待のトークン。`nil`なら出さない
        public var cohabitantJoinToken: String?

        public init(selectedTab: TabType, cohabitantJoinToken: String?) {
            self.selectedTab = selectedTab
            self.cohabitantJoinToken = cohabitantJoinToken
        }

    }

    /// 招待のトークンは`PendingInvitationStore`が持つ値をそのまま出す（届いたらすぐ参加画面を出すため）
    public var state: State {
        .init(selectedTab: selectedTab, cohabitantJoinToken: pendingInvitationStore.pendingToken)
    }

    private var selectedTab: TabType = .dashboard

    @ObservationIgnored private let pendingInvitationStore: PendingInvitationStore
    @ObservationIgnored private let pendingRouteStore: PendingRouteStore

    public init(pendingInvitationStore: PendingInvitationStore, pendingRouteStore: PendingRouteStore) {
        self.pendingInvitationStore = pendingInvitationStore
        self.pendingRouteStore = pendingRouteStore
    }

    public func send(_ action: Action) {
        switch action {
        case let .tabSelected(tab):
            selectedTab = tab

        case let .tutorialStepChanged(oldStep, newStep):
            switchTabForTutorial(from: oldStep, to: newStep)

        case let .pendingRouteChanged(hasCohabitant):
            switchTabForPendingRoute(hasCohabitant: hasCohabitant)

        case .cohabitantJoinDismissed:
            // 同じ招待で再び出さないよう、未処理のトークンを破棄する
            pendingInvitationStore.clear()
        }
    }

}

private extension AppTabViewModel {

    /// チュートリアルの説明に合わせてタブを切り替え、終わったらダッシュボードに戻す
    /// - Note: チュートリアルを出していないときは触らない。通知から開いて家事タブに切り替えたのを、
    ///         画面を出したときの呼び出しでダッシュボードに戻さないため
    func switchTabForTutorial(from oldStep: RegistrationTutorialStep?, to newStep: RegistrationTutorialStep?) {
        guard let newStep else {
            if oldStep != nil {
                selectedTab = .dashboard
            }
            return
        }
        selectedTab = newStep == .dashboard ? .dashboard : .homework
    }

    /// 通知やApp Intentから開く画面があれば、その画面を持つタブに切り替える
    /// - Note: 画面は家事の読み込みを待って切り替え先のタブが開く。家事やがんばりの画面はグループ未所属なら開けないので破棄する。
    ///         問い合わせとお知らせはグループに関係なく使えるため、未所属でもダッシュボードから開く
    func switchTabForPendingRoute(hasCohabitant: Bool) {
        guard let route = pendingRouteStore.pendingRoute else { return }
        switch route {
        case .houseworkDetail, .houseworkComplete:
            guard hasCohabitant else {
                pendingRouteStore.clear()
                return
            }
            selectedTab = .homework

        case .contributionAnalytics, .thanksTargetList:
            guard hasCohabitant else {
                pendingRouteStore.clear()
                return
            }
            selectedTab = .dashboard

        case .inquiryDetail, .announcementList:
            selectedTab = .dashboard
        }
    }

}

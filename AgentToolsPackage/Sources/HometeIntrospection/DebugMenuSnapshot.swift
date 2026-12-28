//
//  DebugMenuSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 設定画面のデバッグメニュー
public struct DebugMenuSnapshot: Codable, Equatable, Sendable {

    /// 端末に保存したアプリの評価の記録
    public struct AppReview: Codable, Equatable, Sendable {

        public var receivedThanksCount: Int
        /// 使い始めてから経った日数
        public var usedDays: Int
        /// リクエストに使ったきっかけ（`purchase`・`thanks_count`・`thanks_after_two_weeks`。名前の順）
        public var requestedTriggers: [String]
        /// 前にリクエストしたことがあるか
        public var hasRequested: Bool

        public init(receivedThanksCount: Int, usedDays: Int, requestedTriggers: [String], hasRequested: Bool) {
            self.receivedThanksCount = receivedThanksCount
            self.usedDays = usedDays
            self.requestedTriggers = requestedTriggers
            self.hasRequested = hasRequested
        }

    }

    /// デバッグメニューから、端末・サーバーに頼んだこと
    public struct Effects: Codable, Equatable, Sendable {

        public var startedRegistrationTutorialCount: Int
        /// チュートリアルの記録を未読に戻した画面（戻した順）
        public var resetScreenTutorials: [String]
        public var startedLiveActivityCount: Int
        public var endedLiveActivityCount: Int
        /// ログイン情報を失効させた回数（失敗した分は数えない）
        public var revokedCount: Int
        public var deletedAccountCount: Int
        /// 端末に残したデータ（家事の登録の履歴を含む）を消した回数
        public var removedLocalDataCount: Int

        public init(
            startedRegistrationTutorialCount: Int = 0,
            resetScreenTutorials: [String] = [],
            startedLiveActivityCount: Int = 0,
            endedLiveActivityCount: Int = 0,
            revokedCount: Int = 0,
            deletedAccountCount: Int = 0,
            removedLocalDataCount: Int = 0
        ) {
            self.startedRegistrationTutorialCount = startedRegistrationTutorialCount
            self.resetScreenTutorials = resetScreenTutorials
            self.startedLiveActivityCount = startedLiveActivityCount
            self.endedLiveActivityCount = endedLiveActivityCount
            self.revokedCount = revokedCount
            self.deletedAccountCount = deletedAccountCount
            self.removedLocalDataCount = removedLocalDataCount
        }

    }

    /// 全画面で出している画面（`onboarding`・`paywall`・`cohabitantRegistration`）
    public var cover: String?
    /// 出しているアラート（`resetConfirm`・`resetFailed`・`liveActivityFailed`・
    /// `revoked`・`revokeFailed`・`refreshSucceeded`・`refreshFailed`）
    public var alert: String?
    /// アラートに添えるエラー
    public var alertMessage: String?
    /// まだ記録が無ければ`nil`
    public var appReview: AppReview?
    /// 退会してデータを消している途中か
    public var isResetting: Bool
    public var effects: Effects

    public init(
        cover: String? = nil,
        alert: String? = nil,
        alertMessage: String? = nil,
        appReview: AppReview? = nil,
        isResetting: Bool = false,
        effects: Effects = .init()
    ) {
        self.cover = cover
        self.alert = alert
        self.alertMessage = alertMessage
        self.appReview = appReview
        self.isResetting = isResetting
        self.effects = effects
    }

}

@MainActor
extension DebugMenuSnapshot {

    init(_ host: any DebugMenuHosting) {
        let state = host.debugMenu.state
        let alert = state.alert.map(Self.alert)
        self.init(
            cover: state.cover.map(Self.cover),
            alert: alert?.name,
            alertMessage: alert?.message,
            appReview: state.appReviewState.map { Self.appReview($0, now: host.now) },
            isResetting: state.isResetting,
            effects: host.effects
        )
    }

}

private extension DebugMenuSnapshot {

    static func cover(_ cover: DebugMenuViewModel.Cover) -> String {
        switch cover {
        case .onboarding: "onboarding"
        case .paywall: "paywall"
        case .cohabitantRegistration: "cohabitantRegistration"
        }
    }

    static func alert(_ alert: DebugMenuViewModel.Alert) -> (name: String, message: String?) {
        switch alert {
        case .resetConfirm:
            ("resetConfirm", nil)

        case let .resetFailed(message):
            ("resetFailed", message)

        case let .liveActivityFailed(message):
            ("liveActivityFailed", message)

        case .revokeResult(.revoked):
            ("revoked", nil)

        case let .revokeResult(.revokeFailed(message)):
            ("revokeFailed", message)

        case .revokeResult(.refreshSucceeded):
            ("refreshSucceeded", nil)

        case .revokeResult(.refreshFailed):
            ("refreshFailed", nil)
        }
    }

    static func appReview(_ state: AppReviewState, now: Date) -> AppReview {
        AppReview(
            receivedThanksCount: state.receivedThanksCount,
            usedDays: Int(now.timeIntervalSince(state.startedAt) / (24 * 60 * 60)),
            requestedTriggers: state.requestedTriggers.map(\.rawValue).sorted(),
            hasRequested: state.lastRequestedAt != nil
        )
    }

}

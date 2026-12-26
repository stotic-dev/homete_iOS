//
//  SettingViewModel+Types.swift
//  LocalPackage
//

import Foundation
import HometeDomain

/// 設定画面からpushで開く画面
public enum SettingDestination: Hashable, Sendable {

    /// 通知設定（権限が無い場合は権限の案内、ある場合はふりかえり通知の設定）
    case notification
    /// サブスクリプション管理
    case subscriptionManagement
    /// 問い合わせの一覧
    case inquiryList
    /// 問い合わせの詳細（メッセージ履歴と追加の送信）
    case inquiryDetail(inquiryId: String)
    /// ライセンスの一覧
    case licenseList
    /// ライセンスの詳細。`licenseId`はライセンスの一覧の項目のID
    case licenseDetail(licenseId: String)
    #if DEBUG
    /// デバッグメニュー
    case debugMenu
    #endif

}

/// 設定画面から外部のブラウザで開くページ
public enum SettingExternalPage: Equatable, Sendable {

    case termsOfService
    case privacyPolicy

}

public extension SettingViewModel {

    /// 画面の外から決まる値。変わったら`contextChanged`で送る
    struct Context: Equatable, Sendable {

        public var account: Account
        /// 匿名認証のまま（Appleアカウントと未連携）か
        public var isAnonymous: Bool
        /// 契約中のプラン
        public var plan: SubscriptionPlan
        /// 招待リンクを作れるビルドか
        public var isInvitationLinkAvailable: Bool

        public init(account: Account, isAnonymous: Bool, plan: SubscriptionPlan, isInvitationLinkAvailable: Bool) {
            self.account = account
            self.isAnonymous = isAnonymous
            self.plan = plan
            self.isInvitationLinkAvailable = isInvitationLinkAvailable
        }

    }

    /// 全画面で出す画面
    enum FullScreen: Equatable, Sendable {

        case houseworkTemplate
        case frequentHousework
        case paywall

    }

    /// 確認のアラート
    enum Alert: Equatable, Sendable {

        /// ログアウトの確認
        case logoutConfirm
        /// 退会の確認。自動更新中なら解約手続きへの導線も出す
        case accountDeletionConfirm

    }

    struct State: Equatable, Sendable {

        /// pushで開いている画面（積んだ順）
        public var path: [SettingDestination]
        /// 全画面で出している画面
        public var fullScreen: FullScreen?
        /// 出している確認のアラート
        public var alert: Alert?
        /// 共有シートで共有している招待
        public var sharingInvitation: CohabitantInvitation?
        /// Apple連携のシートを出しているか
        public var isPresentedAccountLink: Bool
        /// 招待の発行・ログアウト・退会の途中か（全画面の通信中の表示を出す）
        public var isProcessing: Bool
        /// 招待の発行に失敗した理由
        public var error: DomainError?
        /// 閉じるボタンで設定画面を閉じるか
        public var isDismissed: Bool

        public init(
            path: [SettingDestination] = [],
            fullScreen: FullScreen? = nil,
            alert: Alert? = nil,
            sharingInvitation: CohabitantInvitation? = nil,
            isPresentedAccountLink: Bool = false,
            isProcessing: Bool = false,
            error: DomainError? = nil,
            isDismissed: Bool = false
        ) {
            self.path = path
            self.fullScreen = fullScreen
            self.alert = alert
            self.sharingInvitation = sharingInvitation
            self.isPresentedAccountLink = isPresentedAccountLink
            self.isProcessing = isProcessing
            self.error = error
            self.isDismissed = isDismissed
        }

    }

    enum Action: Equatable, Sendable {

        /// 画面を開いた（未読のバッジと同居人のプロフィールを取り直す）
        case appeared
        /// アプリが前面に戻った（未読のバッジを取り直す）
        case becameActive
        case contextChanged(Context)
        /// 通知から開く画面が届いた
        case pendingRouteChanged
        /// 戻るなどで、pushで開いている画面が変わった
        case pathChanged([SettingDestination])
        /// メニューの項目を押した
        case menuItemTapped(SettingMenuItem)
        /// プロフィールの行を押した
        case profileTapped
        /// プロフィール設定のシートが閉じた
        case profileSettingDismissed
        /// ライセンスの一覧で項目を押した
        case licenseTapped(id: String)
        /// 招待の共有シートが閉じた
        case shareDismissed
        /// 招待の共有を終えた・やめた（共有シートが閉じきった後に届く）。`isCompleted`は共有を終えたか
        case shareFinished(CohabitantInvitation, isCompleted: Bool)
        /// 「Appleアカウントと連携」を押した
        case accountLinkTapped
        /// Apple連携のシートが閉じた
        case accountLinkDismissed
        /// 「ログアウト」の行を押した
        case logoutTapped
        /// ログアウトの確認で「ログアウト」を押した
        case logoutConfirmed
        /// 「退会」の行を押した
        case accountDeletionTapped
        /// 退会の確認で「退会する」を押した
        case accountDeletionConfirmed
        /// 退会の確認で「解約手続きへ」を押した
        case manageSubscriptionInDeletionTapped
        /// 確認のアラートを閉じた
        case alertDismissed
        /// 全画面の画面が閉じた
        case fullScreenDismissed
        /// エラーの表示を閉じた
        case errorDismissed
        /// 閉じるボタンを押した
        case closeTapped

    }

}

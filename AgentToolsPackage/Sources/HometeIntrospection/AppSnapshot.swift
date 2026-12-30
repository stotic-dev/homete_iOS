//
//  AppSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 今の画面・状態・実行できる操作
public struct AppSnapshot: Codable, Equatable, Sendable {

    /// 一番上に出ている画面
    public var currentScreen: ScreenName
    /// 一番下が「今日の家事」・ダッシュボードでなければ`nil`
    public var todayHousework: TodayHouseworkSnapshot?
    /// 完了にするシートを出していなければ`nil`
    public var houseworkComplete: HouseworkCompleteSnapshot?
    /// 一番下がメモの編集シートを開く元の画面でなければ`nil`
    public var memoEditHost: MemoEditHostSnapshot?
    /// メモの編集シートを出していなければ`nil`
    public var houseworkMemoEdit: HouseworkMemoEditSnapshot?
    /// 一番下が家事詳細を開く元の画面でなければ`nil`
    public var houseworkDetailHost: HouseworkDetailHostSnapshot?
    /// 家事詳細を開いていなければ`nil`
    public var houseworkDetail: HouseworkDetailSnapshot?
    /// 一番下がダッシュボードでなければ`nil`
    public var contributionSummary: ContributionSummarySnapshot?
    /// 貢献度の分析画面を出していなければ`nil`
    public var contributionAnalytics: ContributionAnalyticsSnapshot?
    /// 一番下がプロフィール設定でなければ`nil`
    public var profileSetting: ProfileSettingSnapshot?
    /// 今の画面で実行できる操作
    public var availableActions: [ActionDescriptor]
    /// 重ねて出している画面の並び（一番下から一番上まで）。画面をまたぐpushで2つ以上重ねているときだけ入れ、それ以外は`nil`（doc/adr/0086）
    ///
    /// 重ねていないときはJSONに出さず、今までのシナリオの出力を変えないため、空の配列ではなく`nil`にする
    public var screenStack: [ScreenLayer]? // swiftlint:disable:this discouraged_optional_collection
    /// 一番下が家事テンプレートの画面でなければ`nil`
    public var houseworkTemplate: HouseworkTemplateSnapshot?
    /// テンプレートの家事の追加・編集モーダルを出していなければ`nil`
    public var houseworkTemplateItemEdit: HouseworkTemplateItemEditSnapshot?
    /// 一番下がいつもの家事の管理画面でなければ`nil`
    public var frequentHousework: FrequentHouseworkManagementSnapshot?
    /// 手伝った人を足すシートを出していなければ`nil`
    public var houseworkAddHelper: HouseworkAddHelperSnapshot?
    /// お願いする人を選ぶシートを出していなければ`nil`
    public var houseworkRequest: HouseworkRequestSnapshot?
    /// 一番下が家事の登録シートを開く元の画面でなければ`nil`
    public var registerHouseworkHost: RegisterHouseworkHostSnapshot?
    /// 家事の登録シートを出していなければ`nil`
    public var registerHousework: RegisterHouseworkSnapshot?
    /// 一番下がありがとうの一覧（今日・過去）でなければ`nil`
    public var thanksTargetList: ThanksTargetListSnapshot?
    /// ありがとうの一覧からメッセージを添えるシートを出していなければ`nil`
    public var houseworkThanks: HouseworkThanksSnapshot?
    /// 一番下がペイウォールを開く元の画面でなければ`nil`
    public var paywallHost: PaywallHostSnapshot?
    /// ペイウォールを出していなければ`nil`
    public var paywall: PaywallSnapshot?
    /// 一番下が家事ボードでなければ`nil`
    public var houseworkBoard: HouseworkBoardSnapshot?
    /// 一番下が今日の未完了の家事の一覧でなければ`nil`
    public var incompleteHouseworkList: IncompleteHouseworkListSnapshot?
    /// 一番下がダッシュボードでなければ`nil`
    public var dashboard: DashboardSnapshot?
    /// 一番下がダッシュボードでなければ`nil`
    public var pastIncompleteHousework: PastIncompleteHouseworkSnapshot?
    /// 一番下がダッシュボードでなければ`nil`
    public var encouragement: EncouragementSnapshot?
    /// 一番下がお知らせの一覧を開く元の画面でなければ`nil`
    public var announcementListHost: AnnouncementListHostSnapshot?
    /// お知らせの一覧を出していなければ`nil`
    public var announcementList: AnnouncementListSnapshot?
    /// お知らせの詳細を開いていなければ`nil`
    public var announcementDetail: AnnouncementDetailSnapshot?
    /// 一番下が説明画面かアカウント連携の画面を開く元の画面でなければ`nil`
    public var auth: AuthSnapshot?
    /// 一番下が説明画面でなければ`nil`
    public var welcome: WelcomeSnapshot?
    /// ログインのシートを出していなければ`nil`
    public var login: LoginSnapshot?
    /// 一番下がアカウント連携の画面を開く元の画面でなければ`nil`
    public var accountLinkHost: AccountLinkHostSnapshot?
    /// アカウント連携の画面を出していなければ`nil`（オンボーディングのApple連携のステップでも使う）
    public var accountLink: AccountLinkSnapshot?
    /// 一番下が問い合わせの一覧でなければ`nil`
    public var inquiryList: InquiryListSnapshot?
    /// 問い合わせを作るシートを出していなければ`nil`
    public var inquiryCreation: InquiryCreationSnapshot?
    /// 問い合わせの詳細を積んでいなければ`nil`
    public var inquiryDetail: InquiryDetailSnapshot?
    /// 一番下がサブスクリプション管理でなければ`nil`
    public var subscriptionManagement: SubscriptionManagementSnapshot?
    /// 一番下が設定画面（メニュー）でなければ`nil`
    public var setting: SettingSnapshot?
    /// 一番下が通知設定でなければ`nil`
    public var settingNotification: SettingNotificationSnapshot?
    /// 一番下がデバッグメニューでなければ`nil`
    public var debugMenu: DebugMenuSnapshot?
    /// 一番下がオンボーディングでなければ`nil`
    public var onboarding: OnboardingSnapshot?
    /// オンボーディングのニックネームの登録でなければ`nil`
    public var onboardingRegistration: OnboardingRegistrationSnapshot?
    /// オンボーディングのパートナー登録でなければ`nil`
    public var partnerRegistration: PartnerRegistrationSnapshot?
    /// オンボーディングのプレミアムプランの特典の説明でなければ`nil`
    public var premiumIntroduction: PremiumIntroductionSnapshot?
    /// オンボーディングのプッシュ通知の案内でなければ`nil`
    public var onboardingNotification: OnboardingNotificationSnapshot?
    /// 一番下が参加の画面を開く元の画面でなければ`nil`
    public var cohabitantJoinHost: CohabitantJoinHostSnapshot?
    /// 参加の画面を出していなければ`nil`
    public var cohabitantJoin: CohabitantJoinSnapshot?
    /// 一番下がアプリの一番下（RootView）でなければ`nil`
    public var appLaunch: AppLaunchSnapshot?
    /// ログイン後のタブの画面。ホームに入っているときだけ出す
    public var appTab: AppTabSnapshot?
    /// 一番下がP2Pで登録する画面を開く元の画面でなければ`nil`
    public var cohabitantRegistrationHost: CohabitantRegistrationHostSnapshot?
    /// P2Pで登録する画面を出していなければ`nil`
    public var cohabitantRegistration: CohabitantRegistrationSnapshot?

    // 画面ごとの状態を代入するだけなので、画面が増えるほど長くなる（関数の長さの警告は、この初期化では止める）
    // swiftlint:disable:next function_body_length
    public init(
        currentScreen: ScreenName,
        availableActions: [ActionDescriptor],
        todayHousework: TodayHouseworkSnapshot? = nil,
        houseworkComplete: HouseworkCompleteSnapshot? = nil,
        memoEditHost: MemoEditHostSnapshot? = nil,
        houseworkMemoEdit: HouseworkMemoEditSnapshot? = nil,
        houseworkTemplate: HouseworkTemplateSnapshot? = nil,
        houseworkTemplateItemEdit: HouseworkTemplateItemEditSnapshot? = nil,
        houseworkDetailHost: HouseworkDetailHostSnapshot? = nil,
        houseworkDetail: HouseworkDetailSnapshot? = nil,
        contributionSummary: ContributionSummarySnapshot? = nil,
        contributionAnalytics: ContributionAnalyticsSnapshot? = nil,
        profileSetting: ProfileSettingSnapshot? = nil,
        frequentHousework: FrequentHouseworkManagementSnapshot? = nil,
        houseworkAddHelper: HouseworkAddHelperSnapshot? = nil,
        houseworkRequest: HouseworkRequestSnapshot? = nil,
        registerHouseworkHost: RegisterHouseworkHostSnapshot? = nil,
        registerHousework: RegisterHouseworkSnapshot? = nil,
        thanksTargetList: ThanksTargetListSnapshot? = nil,
        houseworkThanks: HouseworkThanksSnapshot? = nil,
        paywallHost: PaywallHostSnapshot? = nil,
        paywall: PaywallSnapshot? = nil,
        houseworkBoard: HouseworkBoardSnapshot? = nil,
        incompleteHouseworkList: IncompleteHouseworkListSnapshot? = nil,
        dashboard: DashboardSnapshot? = nil,
        pastIncompleteHousework: PastIncompleteHouseworkSnapshot? = nil,
        encouragement: EncouragementSnapshot? = nil,
        announcementListHost: AnnouncementListHostSnapshot? = nil,
        announcementList: AnnouncementListSnapshot? = nil,
        announcementDetail: AnnouncementDetailSnapshot? = nil,
        auth: AuthSnapshot? = nil,
        welcome: WelcomeSnapshot? = nil,
        login: LoginSnapshot? = nil,
        accountLinkHost: AccountLinkHostSnapshot? = nil,
        accountLink: AccountLinkSnapshot? = nil,
        inquiryList: InquiryListSnapshot? = nil,
        inquiryCreation: InquiryCreationSnapshot? = nil,
        inquiryDetail: InquiryDetailSnapshot? = nil,
        subscriptionManagement: SubscriptionManagementSnapshot? = nil,
        setting: SettingSnapshot? = nil,
        settingNotification: SettingNotificationSnapshot? = nil,
        debugMenu: DebugMenuSnapshot? = nil,
        onboarding: OnboardingSnapshot? = nil,
        onboardingRegistration: OnboardingRegistrationSnapshot? = nil,
        partnerRegistration: PartnerRegistrationSnapshot? = nil,
        premiumIntroduction: PremiumIntroductionSnapshot? = nil,
        onboardingNotification: OnboardingNotificationSnapshot? = nil,
        cohabitantJoinHost: CohabitantJoinHostSnapshot? = nil,
        cohabitantJoin: CohabitantJoinSnapshot? = nil,
        appLaunch: AppLaunchSnapshot? = nil,
        cohabitantRegistrationHost: CohabitantRegistrationHostSnapshot? = nil,
        cohabitantRegistration: CohabitantRegistrationSnapshot? = nil
    ) {
        self.currentScreen = currentScreen
        self.todayHousework = todayHousework
        self.houseworkComplete = houseworkComplete
        self.memoEditHost = memoEditHost
        self.houseworkMemoEdit = houseworkMemoEdit
        self.houseworkDetailHost = houseworkDetailHost
        self.houseworkDetail = houseworkDetail
        self.contributionSummary = contributionSummary
        self.contributionAnalytics = contributionAnalytics
        self.profileSetting = profileSetting
        self.availableActions = availableActions
        self.houseworkTemplate = houseworkTemplate
        self.houseworkTemplateItemEdit = houseworkTemplateItemEdit
        self.frequentHousework = frequentHousework
        self.houseworkAddHelper = houseworkAddHelper
        self.houseworkRequest = houseworkRequest
        self.registerHouseworkHost = registerHouseworkHost
        self.registerHousework = registerHousework
        self.thanksTargetList = thanksTargetList
        self.houseworkThanks = houseworkThanks
        self.paywallHost = paywallHost
        self.paywall = paywall
        self.houseworkBoard = houseworkBoard
        self.incompleteHouseworkList = incompleteHouseworkList
        self.dashboard = dashboard
        self.pastIncompleteHousework = pastIncompleteHousework
        self.encouragement = encouragement
        self.announcementListHost = announcementListHost
        self.announcementList = announcementList
        self.announcementDetail = announcementDetail
        self.auth = auth
        self.welcome = welcome
        self.login = login
        self.accountLinkHost = accountLinkHost
        self.accountLink = accountLink
        self.inquiryList = inquiryList
        self.inquiryCreation = inquiryCreation
        self.inquiryDetail = inquiryDetail
        self.subscriptionManagement = subscriptionManagement
        self.setting = setting
        self.settingNotification = settingNotification
        self.debugMenu = debugMenu
        self.onboarding = onboarding
        self.onboardingRegistration = onboardingRegistration
        self.partnerRegistration = partnerRegistration
        self.premiumIntroduction = premiumIntroduction
        self.onboardingNotification = onboardingNotification
        self.cohabitantJoinHost = cohabitantJoinHost
        self.cohabitantJoin = cohabitantJoin
        self.appLaunch = appLaunch
        self.cohabitantRegistrationHost = cohabitantRegistrationHost
        self.cohabitantRegistration = cohabitantRegistration
    }

}

public struct TodayHouseworkSnapshot: Codable, Equatable, Sendable {

    /// 今日の未完了の家事（表示順）
    public var incomplete: [HouseworkSnapshot]
    /// 今日の家事のうち、完了した数
    public var completedCount: Int
    /// 今日の家事の数（「やらない」にしたものを含む）
    public var totalCount: Int
    /// 完了にするシートを閉じた後に失敗した書き込みの`DomainError`の名前。今日の家事だけを出す画面で使う
    /// - Note: ダッシュボードでは、行のクイックアクションの失敗と同じ`DashboardSnapshot.quickActionError`に出る
    public var error: String?

    public init(incomplete: [HouseworkSnapshot], completedCount: Int, totalCount: Int, error: String? = nil) {
        self.incomplete = incomplete
        self.completedCount = completedCount
        self.totalCount = totalCount
        self.error = error
    }

    init(_ summary: TodayHouseworkSummary, error: DomainError? = nil) {
        self.init(
            incomplete: summary.incompleteItems.map(HouseworkSnapshot.init),
            completedCount: summary.allItems.count { $0.state == .completed },
            totalCount: summary.allItems.count,
            error: error.map(SnapshotName.error)
        )
    }

}

public struct HouseworkSnapshot: Codable, Equatable, Sendable {

    public var id: String
    public var title: String
    public var point: Int

    public init(id: String, title: String, point: Int) {
        self.id = id
        self.title = title
        self.point = point
    }

    init(_ item: HouseworkBoardItem) {
        self.init(id: item.id, title: item.title, point: item.originalItem.point)
    }

}

public struct HouseworkCompleteSnapshot: Codable, Equatable, Sendable {

    public struct Executor: Codable, Equatable, Sendable {

        public var userId: String
        public var percentage: Int

        public init(userId: String, percentage: Int) {
            self.userId = userId
            self.percentage = percentage
        }

    }

    public var houseworkId: String
    public var title: String
    /// `HouseworkEffort`の名前（`normal`・`hard`・`veryHard`）
    public var effort: String
    /// 担当者として選べるメンバー（メンバー一覧の並び順）。名前とプロフィール画像を並べて出す
    public var selectableMembers: [MemberSnapshot]
    /// 選んでいる担当者と、ポイントの割合
    public var executors: [Executor]
    /// 頑張り度を反映した、担当者に配るポイントの合計
    public var totalPoint: Int
    public var isCompleting: Bool
    /// 完了にできたときに配ったポイントの合計。入るとほめる演出が出ている
    public var completedPoint: Int?
    /// `DomainError`の名前
    public var error: String?

    public init(
        houseworkId: String,
        title: String,
        effort: String,
        selectableMembers: [MemberSnapshot],
        executors: [Executor],
        totalPoint: Int,
        isCompleting: Bool = false,
        completedPoint: Int? = nil,
        error: String? = nil
    ) {
        self.houseworkId = houseworkId
        self.title = title
        self.effort = effort
        self.selectableMembers = selectableMembers
        self.executors = executors
        self.totalPoint = totalPoint
        self.isCompleting = isCompleting
        self.completedPoint = completedPoint
        self.error = error
    }

    @MainActor
    init(_ viewModel: HouseworkCompleteViewModel) {
        let state = viewModel.state
        self.init(
            houseworkId: viewModel.item.id,
            title: viewModel.item.title,
            effort: SnapshotName.effort(state.allocation.effort),
            selectableMembers: viewModel.selectableMembers.map(MemberSnapshot.init),
            executors: state.allocation.entries.map { .init(userId: $0.userId, percentage: $0.percentage) },
            totalPoint: state.allocation.totalPoint,
            isCompleting: state.isCompleting,
            completedPoint: state.completedPoint,
            error: state.error.map(SnapshotName.error)
        )
    }

}

/// スナップショット・操作の引数で使う、値の名前
///
/// `CustomStringConvertible`の有無で出力が変わらないよう、名前は明示的に決める
enum SnapshotName {

    static let efforts: [(name: String, effort: HouseworkEffort)] = [
        ("normal", .normal),
        ("hard", .hard),
        ("veryHard", .veryHard),
    ]

    static func effort(_ effort: HouseworkEffort) -> String {
        efforts.first { $0.effort == effort }?.name ?? "unknown"
    }

    static func effort(named name: String) -> HouseworkEffort? {
        efforts.first { $0.name == name }?.effort
    }

    static func error(_ error: DomainError) -> String {
        switch error {
        case .failAuth:
            "failAuth"

        case .noNetwork:
            "noNetwork"

        case .offline:
            "offline"

        case .accountNotFound:
            "accountNotFound"

        case .houseworkChangedByOther:
            "houseworkChangedByOther"

        case .houseworkAlreadyRegistered:
            "houseworkAlreadyRegistered"

        case .houseworkNotSavedYet:
            "houseworkNotSavedYet"

        case .other:
            "other"
        }
    }

}

// MARK: 貢献度

extension SnapshotName {

    static let periodTypes: [(name: String, type: DisplayPointPeriod.PeriodType)] = [
        ("week", .week),
        ("month", .month),
        ("year", .year),
    ]

    static func periodType(_ type: DisplayPointPeriod.PeriodType) -> String {
        periodTypes.first { $0.type == type }?.name ?? "unknown"
    }

    static func periodType(named name: String) -> DisplayPointPeriod.PeriodType? {
        periodTypes.first { $0.name == name }?.type
    }

}

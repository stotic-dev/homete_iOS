//
//  AppSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

public enum ScreenName: String, Codable, Equatable, Sendable {

    /// ダッシュボードの「今日の家事」
    case todayHousework
    /// 家事を完了にするハーフモーダル
    case houseworkComplete
    /// 家事メモの編集シートを開く元の画面（代役）。シートを閉じた後に出る
    case memoEditHost
    /// 家事メモの編集シート
    case houseworkMemoEdit
    /// 家事テンプレートの画面
    case houseworkTemplate
    /// テンプレートの家事の詳細（テンプレートからpushで開く）
    case houseworkTemplateDetail
    /// テンプレートの家事の追加・編集モーダル
    case houseworkTemplateItemEdit
    /// 家事詳細を開く元の画面（代役）。詳細を閉じた後に出る
    case houseworkDetailHost
    /// 家事詳細
    case houseworkDetail
    /// ありがとうを伝えるシート（ありがとうの一覧から開いたときだけ中身を動かせる。家事詳細から開いたものは閉じるだけ）
    case houseworkThanks
    /// 家事詳細から開く、手伝った人を足すシート
    case houseworkAddHelper
    /// 家事詳細から開く、まわす日を選ぶカレンダー
    case houseworkPostponeDatePicker
    /// 家事詳細の画像の欄から開く、画像を選ぶ画面（フォトライブラリ・カメラ）
    case houseworkImagePicker
    /// 家事詳細の画像の欄から開く、画像の拡大表示
    case houseworkImageViewer
    /// 貢献度の分析画面（家事の記録）
    case contributionAnalytics
    /// プロフィール設定
    case profileSetting
    /// プロフィール画像にする範囲を決める画面（プロフィール設定で写真を選ぶと出る）
    case profileImageCrop
    /// いつもの家事の管理画面
    case frequentHouseworkManagement
    /// いつもの家事のカテゴリ管理（管理画面からpushで開く）
    case frequentHouseworkCategory
    /// いつもの家事の追加・編集モーダル
    case frequentHouseworkEdit
    /// テンプレートの家事をいつもの家事に取り込むシート
    case frequentHouseworkImport
    /// 家事の登録シートを開く元の画面（代役）
    case registerHouseworkHost
    /// 家事の登録シート
    case registerHousework
    /// ありがとうを伝えられる今日の家事の一覧
    case thanksTargetList
    /// 過去のありがとう漏れの一覧
    case pastThanksTargetList
    /// ペイウォールを開く元の画面（代役）
    case paywallHost
    /// ペイウォール
    case paywall
    /// 家事ボード
    case houseworkBoard
    /// 家事ボードから開く、家事の登録のシート（中身はCLIでは動かせない）
    case houseworkRegister
    /// 家事ボードの年月ラベルから開く、日付を選ぶカレンダー
    case houseworkBoardDatePicker
    /// 今日の未完了の家事の一覧
    case incompleteHouseworkList
    /// ダッシュボード（グループに所属しているとき）
    case dashboard
    /// お知らせの一覧を開く元の画面（ベル）の代役
    case announcementListHost
    /// お知らせの一覧
    case announcementList
    /// お知らせの詳細
    case announcementDetail
    /// ログイン前の説明画面
    case welcome
    /// 説明画面からシートで出す、Apple IDでのログイン
    case login
    /// アカウント連携の画面を開く元の画面（代役）
    case accountLinkHost
    /// 匿名のアカウントをAppleアカウントと連携する画面
    case accountLink

}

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
    /// 一番下が家事テンプレートの画面でなければ`nil`
    public var houseworkTemplate: HouseworkTemplateSnapshot?
    /// テンプレートの家事の追加・編集モーダルを出していなければ`nil`
    public var houseworkTemplateItemEdit: HouseworkTemplateItemEditSnapshot?
    /// 一番下がいつもの家事の管理画面でなければ`nil`
    public var frequentHousework: FrequentHouseworkManagementSnapshot?
    /// 手伝った人を足すシートを出していなければ`nil`
    public var houseworkAddHelper: HouseworkAddHelperSnapshot?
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
    /// アカウント連携の画面を出していなければ`nil`
    public var accountLink: AccountLinkSnapshot?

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
        announcementListHost: AnnouncementListHostSnapshot? = nil,
        announcementList: AnnouncementListSnapshot? = nil,
        announcementDetail: AnnouncementDetailSnapshot? = nil,
        auth: AuthSnapshot? = nil,
        welcome: WelcomeSnapshot? = nil,
        login: LoginSnapshot? = nil,
        accountLinkHost: AccountLinkHostSnapshot? = nil,
        accountLink: AccountLinkSnapshot? = nil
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
        self.announcementListHost = announcementListHost
        self.announcementList = announcementList
        self.announcementDetail = announcementDetail
        self.auth = auth
        self.welcome = welcome
        self.login = login
        self.accountLinkHost = accountLinkHost
        self.accountLink = accountLink
    }

}

public struct TodayHouseworkSnapshot: Codable, Equatable, Sendable {

    /// 今日の未完了の家事（表示順）
    public var incomplete: [HouseworkSnapshot]
    /// 今日の家事のうち、完了した数
    public var completedCount: Int
    /// 今日の家事の数（「やらない」にしたものを含む）
    public var totalCount: Int

    public init(incomplete: [HouseworkSnapshot], completedCount: Int, totalCount: Int) {
        self.incomplete = incomplete
        self.completedCount = completedCount
        self.totalCount = totalCount
    }

    init(_ summary: TodayHouseworkSummary) {
        self.init(
            incomplete: summary.incompleteItems.map(HouseworkSnapshot.init),
            completedCount: summary.allItems.count { $0.state == .completed },
            totalCount: summary.allItems.count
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
    /// 担当者として選べるメンバーのユーザーID（メンバー一覧の並び順）
    public var selectableMemberIds: [String]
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
        selectableMemberIds: [String],
        executors: [Executor],
        totalPoint: Int,
        isCompleting: Bool = false,
        completedPoint: Int? = nil,
        error: String? = nil
    ) {
        self.houseworkId = houseworkId
        self.title = title
        self.effort = effort
        self.selectableMemberIds = selectableMemberIds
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
            selectableMemberIds: viewModel.selectableMembers.map(\.id),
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

        case .accountNotFound:
            "accountNotFound"

        case .houseworkChangedByOther:
            "houseworkChangedByOther"

        case .houseworkAlreadyRegistered:
            "houseworkAlreadyRegistered"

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

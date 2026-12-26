//
//  SettingViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 設定画面（メニュー）の状態
///
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す（doc/adr/0072）。
/// メニューから開く画面（push・全画面・シート）、招待リンクの発行と共有、ログアウト・退会の確認を受け持つ。
/// pushで開いた先の画面（通知設定・問い合わせなど）の中身は、それぞれの画面が持つ。
@MainActor
@Observable
public final class SettingViewModel {

    enum Message {

        case action(Action)
        case invitationIssued(Result<CohabitantInvitation, DomainError>)
        case processingFinished

    }

    public private(set) var state = State()
    public private(set) var context: Context
    /// プロフィール設定のシートに出しているViewModel。出していなければ`nil`
    public private(set) var profileSetting: ProfileSettingViewModel?

    @ObservationIgnored private let inquiryListStore: InquiryListStore
    @ObservationIgnored private let cohabitantStore: CohabitantStore
    @ObservationIgnored private let sentInvitationStore: SentInvitationStore
    @ObservationIgnored private let accountAuthStore: AccountAuthStore
    @ObservationIgnored private let pendingRouteStore: PendingRouteStore
    @ObservationIgnored private let dependencies: Dependencies
    @ObservationIgnored private let tasks: TaskTracker

    /// Storeに載っていない依存
    public struct Dependencies {

        let cohabitantInvitationClient: CohabitantInvitationClient
        let analyticsClient: AnalyticsClient
        let thanksLiveActivityUseCase: ThanksLiveActivityUseCase
        let makeProfileSetting: @MainActor () -> ProfileSettingViewModel
        let openExternalPage: @MainActor (SettingExternalPage) -> Void
        let now: @MainActor () -> Date

        /// - Parameters:
        ///   - makeProfileSetting: プロフィール設定のシートのViewModelを作る。iOSでは画像の切り抜きにUIKitを使うため、外から渡す
        ///   - openExternalPage: 規約などのページを外部のブラウザで開く
        ///   - now: ログアウトの前にLive Activityのトークンを消すときの時刻
        public init(
            cohabitantInvitationClient: CohabitantInvitationClient,
            analyticsClient: AnalyticsClient,
            thanksLiveActivityUseCase: ThanksLiveActivityUseCase,
            makeProfileSetting: @escaping @MainActor () -> ProfileSettingViewModel,
            openExternalPage: @escaping @MainActor (SettingExternalPage) -> Void,
            now: @escaping @MainActor () -> Date
        ) {
            self.cohabitantInvitationClient = cohabitantInvitationClient
            self.analyticsClient = analyticsClient
            self.thanksLiveActivityUseCase = thanksLiveActivityUseCase
            self.makeProfileSetting = makeProfileSetting
            self.openExternalPage = openExternalPage
            self.now = now
        }

    }

    public init(
        context: Context,
        inquiryListStore: InquiryListStore,
        cohabitantStore: CohabitantStore,
        sentInvitationStore: SentInvitationStore,
        accountAuthStore: AccountAuthStore,
        pendingRouteStore: PendingRouteStore,
        dependencies: Dependencies,
        tasks: TaskTracker
    ) {
        self.context = context
        self.inquiryListStore = inquiryListStore
        self.cohabitantStore = cohabitantStore
        self.sentInvitationStore = sentInvitationStore
        self.accountAuthStore = accountAuthStore
        self.pendingRouteStore = pendingRouteStore
        self.dependencies = dependencies
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// メニューに並べる項目（区分ごと）
    public var menuGroups: [SettingMenuGroup] {
        SettingMenuGroup.make(from: SettingMenuItem.displayItems(
            isRegisteredGroup: context.account.cohabitantId != nil,
            isAvailableInvitationLink: context.isInvitationLinkAvailable
        ))
    }

    /// 問い合わせの導線に出す、未読の数
    public var unreadInquiryCount: Int {
        inquiryListStore.state.unreadCount
    }

}

// MARK: - 状態の変更

private extension SettingViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .invitationIssued(.success(invitation)):
            state.isProcessing = false
            state.sharingInvitation = invitation

        case let .invitationIssued(.failure(error)):
            state.isProcessing = false
            state.error = error

        case .processingFinished:
            state.isProcessing = false
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared:
            refreshInquiries()
            // 同居人が変えた名前・プロフィール画像を出すため、設定画面を開いたら取り直す
            tasks.run { [cohabitantStore] in
                await cohabitantStore.refreshMemberProfiles()
            }

        case .becameActive:
            refreshInquiries()

        case let .contextChanged(context):
            self.context = context

        case .pendingRouteChanged:
            openPendingInquiryDetail()

        case let .pathChanged(path):
            state.path = path

        case let .menuItemTapped(item):
            menuItemTapped(item)

        case let .licenseTapped(id):
            state.path.append(.licenseDetail(licenseId: id))

        default:
            handleSheet(action)
        }
    }

    /// シート・全画面の画面を出す・閉じる
    func handleSheet(_ action: Action) {
        switch action {
        case .profileTapped:
            profileSetting = dependencies.makeProfileSetting()

        case .profileSettingDismissed:
            profileSetting = nil

        case .shareDismissed:
            state.sharingInvitation = nil

        case let .shareFinished(invitation, isCompleted):
            shareFinished(invitation, isCompleted: isCompleted)

        case .accountLinkTapped:
            state.isPresentedAccountLink = true

        case .accountLinkDismissed:
            state.isPresentedAccountLink = false

        case .fullScreenDismissed:
            state.fullScreen = nil

        case .errorDismissed:
            state.error = nil

        case .closeTapped:
            state.isDismissed = true

        default:
            handleConfirmation(action)
        }
    }

    /// ログアウト・退会の確認
    func handleConfirmation(_ action: Action) {
        switch action {
        case .logoutTapped:
            state.alert = .logoutConfirm

        case .accountDeletionTapped:
            state.alert = .accountDeletionConfirm

        case .logoutConfirmed, .accountDeletionConfirmed:
            guard !state.isProcessing else { return }
            state.alert = nil
            state.isProcessing = true
            if action == .logoutConfirmed {
                logOut()
            } else {
                deleteAccount()
            }

        case .manageSubscriptionInDeletionTapped:
            state.alert = nil
            state.path.append(.subscriptionManagement)

        case .alertDismissed:
            state.alert = nil

        default:
            break
        }
    }

    func menuItemTapped(_ item: SettingMenuItem) {
        if let destination = Self.pushedDestination(of: item) {
            state.path.append(destination)
            return
        }
        switch item {
        case .taskTemplate:
            state.fullScreen = .houseworkTemplate

        case .frequentHousework:
            state.fullScreen = .frequentHousework

        case .memberInvitation:
            issueInvitation()

        case .premiumPlan:
            switch context.plan {
            case .free:
                state.fullScreen = .paywall

            case .subscription:
                state.path.append(.subscriptionManagement)
            }

        case .termsOfService:
            dependencies.openExternalPage(.termsOfService)

        case .privacyPolicy:
            dependencies.openExternalPage(.privacyPolicy)

        default:
            break
        }
    }

    /// 押すとそのままpushで開く項目の、開く画面。ほかの項目は`nil`
    static func pushedDestination(of item: SettingMenuItem) -> SettingDestination? {
        switch item {
        case .notificationPermission:
            return .notification

        case .inquiry:
            return .inquiryList

        case .license:
            return .licenseList

        #if DEBUG
        case .debugMenu:
            return .debugMenu
        #endif

        default:
            return nil
        }
    }

    /// 通知から開く問い合わせがあれば、その詳細画面を開く
    /// - Note: 別の画面を開いていても、問い合わせの一覧と詳細だけが積まれた状態にする。詳細から戻ると一覧が見える。
    ///         家事テンプレートなどの全画面の画面は閉じず、その裏に詳細画面を積む。
    ///         削除された・別のアカウントの問い合わせだった場合は、詳細画面が見つからないと表示する
    func openPendingInquiryDetail() {
        guard let inquiryId = pendingRouteStore.takeInquiryDetailId() else { return }
        state.path = [.inquiryList, .inquiryDetail(inquiryId: inquiryId)]
    }

    /// 匿名のまま招待を送ると、相手が参加した時点でApple連携の画面から先に進めなくなる。
    /// 共有を終えたその場で連携してもらう
    func shareFinished(_ invitation: CohabitantInvitation, isCompleted: Bool) {
        state.sharingInvitation = nil
        guard isCompleted else { return }
        tasks.run { [sentInvitationStore, accountId = context.account.id] in
            await sentInvitationStore.save(invitation, accountId: accountId)
        }
        if context.isAnonymous {
            state.isPresentedAccountLink = true
        }
    }

}

// MARK: - 副作用

private extension SettingViewModel {

    /// 導線に未読のバッジを出すため、問い合わせを取り直す
    func refreshInquiries() {
        tasks.run { [inquiryListStore] in
            await inquiryListStore.refresh()
        }
    }

    /// 招待リンクを発行して共有シートを開く
    func issueInvitation() {
        guard !state.isProcessing else { return }
        state.isProcessing = true
        tasks.run { [dependencies] in
            let result: Result<CohabitantInvitation, DomainError>
            do {
                result = try await .success(dependencies.cohabitantInvitationClient.issue())
            } catch {
                result = .failure(DomainError.make(error) ?? .other)
            }
            let isSuccess = if case .success = result { true } else { false }
            dependencies.analyticsClient.log(.cohabitantInvitation(.issued(screen: .setting, isSuccess: isSuccess)))
            self.update(.invitationIssued(result))
        }
    }

    func logOut() {
        tasks.run { [dependencies, accountAuthStore] in
            // ルールで本人しか消せないため、サインアウトする前にLive Activityのトークンを消す
            await dependencies.thanksLiveActivityUseCase.prepareForLogOut(now: dependencies.now())
            accountAuthStore.logOut()
            self.update(.processingFinished)
        }
    }

    func deleteAccount() {
        tasks.run { [accountAuthStore] in
            do {
                try await accountAuthStore.deleteAccount()
            } catch {
                // TODO: エラーハンドリング
                print("occurred error: \(error)")
            }
            self.update(.processingFinished)
        }
    }

}

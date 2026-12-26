//
//  Scenario.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// CLI・行動テストの開始時点
public struct Scenario: Sendable {

    /// 一番下に出す画面
    public enum Root: Sendable {

        /// ダッシュボードの「今日の家事」
        case today
        /// 家事メモの編集シートを開く元の画面。編集シートを出した状態から始める
        /// - Parameters:
        ///   - memo: 開く元の画面のメモ。新しく書く場合は`nil`
        ///   - isPremium: プレミアムプランを購読中か
        case memoEdit(memo: HouseworkMemo?, isPremium: Bool)
        /// 家事テンプレートの画面。画面を開いて、編集を始めた状態から始める
        case houseworkTemplate(HouseworkTemplateSetup)

        /// 家事詳細を開く元の画面。家事の一覧にある`houseworkId`の家事の詳細を開いた状態から始める
        case houseworkDetail(houseworkId: String, isPremium: Bool)
        /// 設定画面から開くプロフィール設定
        /// - Parameters:
        ///   - profileImageStoragePath: 登録してあるプロフィール画像の保存先。未登録なら`nil`
        ///   - failsWrites: アカウント・画像の書き込みを失敗させるか
        case profileSetting(profileImageStoragePath: String?, failsWrites: Bool)
        /// いつもの家事の管理画面。購読を始めて、読み込んだ状態から始める
        case frequentHousework(FrequentHouseworkSetup)
        /// 家事の登録シートを開く元の画面。いつもの家事の購読を始めて、シートを閉じた状態から始める
        case registerHousework(RegisterHouseworkSetup)
        /// ありがとうを伝えられる家事の一覧。`isPast`なら過去のありがとう漏れの一覧
        case thanksTargetList(isPast: Bool)
        /// ペイウォールを開く元の画面。ペイウォールを開いた状態から始める
        case paywall(PaywallSetup)
        /// 家事ボード
        case houseworkBoard(HouseworkBoardSetup)
        /// 今日の未完了の家事の一覧
        case incompleteHouseworkList
        /// ダッシュボード。グループを購読し、読み込みを終えた状態から始める
        case dashboard(DashboardSetup)
        /// 設定画面（メニュー）・通知設定。開いた状態から始める
        case setting(SettingScenarioRoot)
        /// お知らせの一覧を開く元の画面（ベル）。起動時の取得を終えた状態から始める
        case announcementList(AnnouncementSetup)
        /// サブスクリプション管理。購入の復元の結果と、契約中のプランを前提で決める
        case subscriptionManagement(PaywallSetup)
        /// ログイン前の説明画面か、アカウント連携の画面
        case auth(AuthScenarioRoot)
        /// 問い合わせの一覧。最初の取得を終えた状態から始める
        case inquiry(InquirySetup)
        /// 招待リンクからグループに参加する画面を開く元の画面。参加の画面を開いた状態から始める
        case cohabitantJoin(CohabitantJoinSetup)
        /// アプリの一番下（RootView）。起動の状態から、どの画面に入るかを決める
        case appLaunch(AppLaunchSetup)
        /// 近くの相手とP2Pで登録する画面を開く元の画面。登録の画面を開いた状態から始める
        case cohabitantRegistration(P2PRegistrationSetup)

    }

    public let name: String
    public let summary: String
    private let root: Root
    /// 今日のテンプレート。未登録のテンプレートの家事も「今日の家事」に並ぶ
    private let template: HouseworkTemplateDay?
    private let items: @Sendable (_ today: Date) -> [HouseworkItem]
    /// サーバーに保存されている家事。画面（`items`）より新しい状態から始めるときだけ渡す
    private let serverItems: (@Sendable (_ today: Date) -> [HouseworkItem])?
    private let writeFailures: Int
    /// 本人が入っているグループのID。エミュレーターではシナリオを始めるたびに変える（`inCohabitant(_:)`）
    public internal(set) var ownCohabitantId = Scenario.cohabitantId

    public init(
        name: String,
        summary: String,
        root: Root = .today,
        template: HouseworkTemplateDay? = nil,
        writeFailures: Int = 0,
        items: @escaping @Sendable (_ today: Date) -> [HouseworkItem] = { _ in [] },
        serverItems: (@Sendable (_ today: Date) -> [HouseworkItem])? = nil
    ) {
        self.name = name
        self.summary = summary
        self.root = root
        self.template = template
        self.writeFailures = writeFailures
        self.items = items
        self.serverItems = serverItems
    }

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

    /// サーバーに保存されている家事。fixtureの初期値とエミュレーターのシードに使う
    func storedItems(today: Date) -> [HouseworkItem] {
        serverItems?(today) ?? items(today)
    }

    /// このシナリオのfixtureと、それを使う`AgentSession`を作る
    /// - Parameter storage: 端末内の保存先。行動テストはテストごとのメモリ上のDB、CLIは一時ファイルのDBを渡す
    @MainActor
    public func makeEnvironment(storage: ScenarioStorage) -> ScenarioEnvironment {
        let serverItems = storedItems(today: Self.startOfToday)
        let backend = FixtureHouseworkBackend(
            items: serverItems,
            now: Self.now,
            callerId: Self.account.id,
            writeFailures: writeFailures
        )
        return makeEnvironment(
            storage: storage,
            clients: .init(houseworkClient: backend.client, houseworkCommandClient: backend.commandClient),
            server: backend,
            serverItemsAtStart: serverItems
        )
    }

    /// 渡した外部依存（Client）で、このシナリオの`AgentSession`を作る
    ///
    /// エミュレーターに向けるときは、本物のClientと、サーバーに保存された家事の読み方・書き込みの待ち方を渡す（ADR-0081）。
    /// 画面の初期状態（`items`）はどの向き先でも同じにする。Firestoreの購読（`HouseworkManager.setupObserver`）は
    /// どの向き先でも始めない。サーバーより古い画面から始めるシナリオがあり、購読すると開始時点で画面が変わってしまうため。
    /// サーバー側だけで起きた変化を画面で確かめるシナリオを足すときに、購読と、環境を手放すときの解除を足す。
    /// 購読の代わりに、`AgentSession.settle()`は書き込みでサーバーの家事が変わったときだけ一覧を取り直す（`ScenarioStoreRefresher`）。
    /// - Parameters:
    ///   - storage: 端末内の保存先
    ///   - clients: 外部依存のClient
    ///   - server: サーバーに保存されている家事を読む先
    ///   - serverItemsAtStart: シナリオを始めた時点のサーバーの家事。ここから変わったら一覧を取り直す
    @MainActor
    public func makeEnvironment(
        storage: ScenarioStorage,
        clients: ScenarioClients,
        server: any ScenarioServer,
        serverItemsAtStart: [HouseworkItem]
    ) -> ScenarioEnvironment {
        let calendar = Self.calendar
        let today = Self.startOfToday
        // 起動時のフェッチは今日以降の分を終えた状態から始める。それより前の家事は、遡ったときに追加でフェッチする
        // （明日以降の家事は、家事詳細で別の日へまわす先にあるかを確かめるのに要る）
        let fetchedRange = today ... Self.now
        let fetchedItems = items(today).filter { $0.indexedDate.value >= today }
        let houseworkManager = HouseworkManager(
            houseworkClient: clients.houseworkClient,
            allItems: fetchedItems,
            fetchedRange: fetchedRange
        )
        let houseworkListStore = HouseworkListStore(
            houseworkClient: clients.houseworkClient,
            houseworkCommandClient: clients.houseworkCommandClient,
            houseworkManager: houseworkManager,
            calendar: calendar,
            now: { Self.now },
            items: StoredAllHouseworkList.makeMultiDateList(items: fetchedItems).value
        )
        let tasks = TaskTracker()
        let profileBackend = makeProfileBackend()
        let lifetime = ScenarioLifetime()
        return ScenarioEnvironment(
            server: server,
            profileBackend: profileBackend,
            storage: storage,
            session: AgentSession(
                root: makeRoot(ScenarioRootDependencies(
                    houseworkListStore: houseworkListStore,
                    houseworkManager: houseworkManager,
                    profileBackend: profileBackend,
                    calendar: calendar,
                    tasks: tasks,
                    lifetime: lifetime
                )),
                houseworkListStore: houseworkListStore,
                tasks: tasks,
                waitForBackend: { [refresher = ScenarioStoreRefresher(
                    server: server,
                    itemsAtStart: serverItemsAtStart,
                    houseworkManager: houseworkManager,
                    calendar: calendar,
                    cohabitantId: ownCohabitantId
                )] in
                    await refresher.refreshIfChanged()
                    await lifetime.settle()
                }
            ),
            lifetime: lifetime
        )
    }

}

public extension Scenario {

    /// 操作している本人
    static let account = Account(id: "own", userName: "たいち", cohabitantId: "fixture-cohabitant")
    /// グループのメンバー（自分とパートナー）
    static let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    /// シナリオの現在日時（2026/1/1 12:00 JST）
    static let now = Date(timeIntervalSince1970: 1_767_236_400)

    /// シナリオの今日（`now`の日の0時）
    static var startOfToday: Date {
        calendar.startOfDay(for: now)
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        calendar.locale = Locale(identifier: "ja_JP")
        return calendar
    }

    static let all: [Scenario] = [
        .empty, .today, .completeFailsOnce, .completedByPartner, .templateRegisteredByPartner, .memoNew, .memoEdit,
        .memoNewPremium, .templateNone, .templateWeekly, .templateOtherEditor, .templateConflict, .houseworkDetail,
        .houseworkDetailCompleted, .houseworkDetailPostponeSameTitle, .houseworkDetailImages, .contribution,
        .contributionPremium, .frequentNone, .frequentRegistered, .frequentLimit, .frequentSaveFailsOnce,
        .frequentLoadFails, .register, .registerFrequentLimit, .registerFailsOnce, .registerFrequentSaveFails,
        .profile, .profileWithImage, .profileSaveFails,
        .thanksToday, .thanksPast, .thanksFailsOnce,
        .paywall, .paywallCancel, .paywallPending, .paywallFails, .paywallRestorable, .paywallLoadFailsOnce,
        .paywallPlanChange,
        .subscriptionManagement, .subscriptionManagementRestoreNotFound, .subscriptionManagementRestoreFails,
        .houseworkBoard, .houseworkBoardPostponeSameTitle, .houseworkBoardWriteFailsOnce, .houseworkBoardTemplate,
        .incompleteHouseworkList,
        .dashboard, .dashboardPremium, .dashboardLoadFailsOnce,
        .announcements, .announcementsEmpty, .announcementsLoadFails,
        .welcome, .welcomeInvited, .welcomeFails,
        .accountLink, .accountLinkRequired, .accountLinkInUse, .accountLinkFails,
        .inquiries, .inquiriesEmpty, .inquiriesSendFails, .inquiriesLoadFailsOnce,
        .setting, .settingAnonymous, .settingPremium, .settingInvitationFails,
        .settingNotification, .settingNotificationLiveActivityOff, .settingNotificationNotDetermined,
        .settingNotificationDenied, .debugMenu, .debugMenuFails,
        .onboarding, .onboardingApple, .onboardingFails,
        .cohabitantJoin, .cohabitantJoinAlreadyMember, .cohabitantJoinExpired, .cohabitantJoinFails,
        .dashboardThanksReceived,
        .launchSignedOut, .launchLoggedIn, .launchNotRegistered, .launchAccountLinkRequired, .launchAccountLoadFails,
        .launchForceUpdate, .launchMaintenance,
        .p2pRegistration, .p2pRegistrationFollower, .p2pRegistrationPartnerCancels, .p2pRegistrationPartnerLeaves,
        .p2pRegistrationSendFails, .p2pRegistrationJoinFails,
    ]

    static func named(_ name: String) -> Scenario? {
        all.first { $0.name == name }
    }

}

private extension Scenario {

    /// 自分のアカウントの保存先。プロフィール設定のシナリオだけ、画像・書き込みの失敗を決める
    func makeProfileBackend() -> FixtureProfileBackend {
        guard case let .profileSetting(profileImageStoragePath, failsWrites) = root else {
            return FixtureProfileBackend(account: Self.account)
        }
        return FixtureProfileBackend(
            account: Self.account.replacingProfileImageStoragePath(profileImageStoragePath),
            failsWrites: failsWrites
        )
    }

    // swiftlint:disable cyclomatic_complexity
    /// シナリオの一番下の画面を作る。画面ごとの作り方は、その画面のシナリオのファイル（`Scenario+Xxx.swift`）に置く
    ///
    /// 画面ごとの作り方へ振り分けるだけなので、画面が増えるほど分岐が増える（循環的複雑度の警告は、この振り分けでは止める）
    @MainActor
    func makeRoot(_ dependencies: ScenarioRootDependencies) -> AgentSession.Root {
        let store = dependencies.houseworkListStore
        let tasks = dependencies.tasks
        let lifetime = dependencies.lifetime
        switch root {
        case .today:
            return makeTodayRoot(dependencies)

        case let .memoEdit(memo, isPremium):
            return makeMemoEditRoot(memo: memo, isPremium: isPremium)

        case let .houseworkTemplate(setup):
            return makeHouseworkTemplateRoot(setup, tasks: tasks)

        case let .houseworkDetail(houseworkId, isPremium):
            return makeHouseworkDetailRoot(houseworkId: houseworkId, isPremium: isPremium, dependencies)

        case let .profileSetting(profileImageStoragePath, _):
            return makeProfileSettingRoot(profileImageStoragePath, backend: dependencies.profileBackend, tasks: tasks)

        case let .frequentHousework(setup):
            return makeFrequentHouseworkRoot(setup, tasks: tasks, lifetime: lifetime)

        case let .registerHousework(setup):
            return makeRegisterHouseworkRoot(setup, store: store, tasks: tasks, lifetime: lifetime)

        case let .thanksTargetList(isPast):
            return makeThanksTargetListRoot(isPast, store: store, manager: dependencies.houseworkManager, tasks: tasks)

        case let .paywall(setup):
            return makePaywallRoot(setup, tasks: tasks)

        case let .houseworkBoard(setup):
            return makeHouseworkBoardRoot(setup, dependencies)

        case .incompleteHouseworkList:
            return makeIncompleteHouseworkListRoot(dependencies)

        case let .dashboard(setup):
            return makeDashboardRoot(setup, dependencies)

        case let .setting(root):
            return makeSettingRoot(root, profileBackend: dependencies.profileBackend, tasks: tasks)

        case let .announcementList(setup):
            return makeAnnouncementRoot(setup, tasks: tasks)

        case let .subscriptionManagement(setup):
            return makeSubscriptionManagementRoot(setup, tasks: tasks)

        case let .auth(root):
            return makeAuthRoot(root, tasks: tasks, lifetime: lifetime)

        case let .inquiry(setup):
            return makeInquiryRoot(setup, tasks: tasks)

        case let .cohabitantJoin(setup):
            return makeCohabitantJoinRoot(setup, tasks: tasks)

        case let .appLaunch(setup):
            return makeAppLaunchRoot(setup, tasks: tasks, lifetime: lifetime)
        case let .cohabitantRegistration(setup):
            return makeCohabitantRegistrationRoot(setup, tasks: tasks)
        }
    }

    // swiftlint:enable cyclomatic_complexity

    @MainActor
    func makeTodayRoot(_ dependencies: ScenarioRootDependencies) -> AgentSession.Root {
        .today(TodayHouseworkViewModel(
            context: .init(now: Self.now, template: template, members: Self.members, account: ownAccount),
            houseworkListStore: dependencies.houseworkListStore,
            calendar: dependencies.calendar,
            tasks: dependencies.tasks
        ))
    }

    @MainActor
    func makeMemoEditRoot(memo: HouseworkMemo?, isPremium: Bool) -> AgentSession.Root {
        let host = FixtureMemoEditHost(memo: memo, isPremium: isPremium)
        host.openMemoEdit()
        return .memoEdit(host)
    }

}

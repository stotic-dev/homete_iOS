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
        /// ダッシュボード。グループを購読し、読み込みを終えた状態から始める
        case dashboard(DashboardSetup)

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

        // グループの購読はどの向き先でもfixture（`FixtureCohabitantBackend`）なので、失敗の注入もfixtureでしか確かめない
        case let .dashboard(setup) where setup.cohabitantLoadFailures > 0:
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
                root: makeRoot(
                    houseworkListStore: houseworkListStore,
                    houseworkManager: houseworkManager,
                    profileBackend: profileBackend,
                    calendar: calendar,
                    tasks: tasks,
                    lifetime: lifetime
                ),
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

    static let empty = Scenario(name: "empty", summary: "今日の家事が無い")

    static let today = Scenario(
        name: "today",
        summary: "今日の家事が3件（洗濯・掃除が未完了、料理が完了済み）",
        items: todayItems
    )

    static let completeFailsOnce = Scenario(
        name: "complete-fails-once",
        summary: "todayと同じ。最初の書き込みだけ失敗する",
        writeFailures: 1,
        items: todayItems
    )

    static let completedByPartner = Scenario(
        name: "completed-by-partner",
        summary: "todayと同じ画面。サーバーでは、洗濯をパートナーが先に完了にしている（画面はまだ未完了のまま）",
        items: todayItems,
        serverItems: { today in
            todayItems(today: today).map { item in
                guard item.id == "laundry" else { return item }
                return item.updateCompleted(
                    at: today,
                    executors: [.init(userId: "partner", percentage: 100, point: item.point)],
                    effort: .normal
                )
            }
        }
    )

    static let templateRegisteredByPartner = Scenario(
        name: "template-registered-by-partner",
        summary: "todayに、未登録のテンプレートの家事（ゴミ出し）を足した画面。サーバーでは、パートナーが別のIDで同じゴミ出しを登録して完了にしている",
        template: trashTemplate,
        items: todayItems,
        serverItems: { today in
            todayItems(today: today) + [
                item(
                    id: "partner-trash",
                    title: "ゴミ出し",
                    point: 5,
                    today: today,
                    createdOrder: 3,
                    state: .completed,
                    executors: [.init(userId: "partner", percentage: 100, point: 5)],
                    templateHouseworkItemId: trashTemplate.items[0].id
                ),
            ]
        }
    )

    static let memoNew = Scenario(
        name: "memo-new",
        summary: "メモの編集シート。メモが無い家事に新しく書く（無料プラン）",
        root: .memoEdit(memo: nil, isPremium: false)
    )

    static let memoEdit = Scenario(
        name: "memo-edit",
        summary: "メモの編集シート。書いてあるメモ（テキストと、チェック済みの牛乳・未チェックの卵）を直す（無料プラン）",
        root: .memoEdit(memo: shoppingMemo, isPremium: false)
    )

    static let memoNewPremium = Scenario(
        name: "memo-new-premium",
        summary: "memo-newと同じ。プレミアムプランを購読中",
        root: .memoEdit(memo: nil, isPremium: true)
    )

    static let profile = Scenario(
        name: "profile",
        summary: "プロフィール設定。ユーザー名は「たいち」、プロフィール画像は未登録",
        root: .profileSetting(profileImageStoragePath: nil, failsWrites: false)
    )

    static let profileWithImage = Scenario(
        name: "profile-with-image",
        summary: "profileと同じ。プロフィール画像を登録してある",
        root: .profileSetting(profileImageStoragePath: registeredProfileImagePath, failsWrites: false)
    )

    static let profileSaveFails = Scenario(
        name: "profile-save-fails",
        summary: "profile-with-imageと同じ。アカウント・画像の書き込みがすべて失敗する",
        root: .profileSetting(profileImageStoragePath: registeredProfileImagePath, failsWrites: true)
    )

    /// プロフィール画像を登録してあるシナリオの、画像の保存先
    static let registeredProfileImagePath = ProfileImage.storagePath(userId: account.id, imageId: "registered")

    static let all: [Scenario] = [
        .empty, .today, .completeFailsOnce, .completedByPartner, .templateRegisteredByPartner, .memoNew, .memoEdit,
        .memoNewPremium, .templateNone, .templateWeekly, .templateOtherEditor, .templateConflict, .houseworkDetail,
        .houseworkDetailCompleted, .houseworkDetailPostponeSameTitle, .houseworkDetailImages, .contribution,
        .contributionPremium, .frequentNone, .frequentRegistered, .frequentLimit, .frequentSaveFailsOnce,
        .frequentLoadFails, .register, .registerFrequentLimit, .registerFailsOnce, .registerFrequentSaveFails,
        .profile, .profileWithImage, .profileSaveFails,
        .thanksToday, .thanksPast, .thanksFailsOnce,
        .dashboard, .dashboardPremium, .dashboardLoadFailsOnce,
    ]

    static func named(_ name: String) -> Scenario? {
        all.first { $0.name == name }
    }

}

private extension Scenario {

    static let shoppingMemo = HouseworkMemo(
        text: "駅前のスーパーで",
        checklist: [
            .init(id: "milk", title: "牛乳", isChecked: true),
            .init(id: "egg", title: "卵", isChecked: false),
        ]
    )

    /// 2026/1/1（木）のテンプレート。ゴミ出しが1件
    static let trashTemplate = HouseworkTemplateDay(
        dayOfWeek: .thursday,
        items: [.init(id: .init(id: "trash"), title: "ゴミ出し", point: 5, updatedAt: .distantPast)]
    )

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

    @MainActor
    func makeRoot(
        houseworkListStore: HouseworkListStore,
        houseworkManager: HouseworkManager,
        profileBackend: FixtureProfileBackend,
        calendar: Calendar,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) -> AgentSession.Root {
        switch root {
        case .today:
            return .today(TodayHouseworkViewModel(
                context: .init(now: Self.now, template: template, members: Self.members, account: ownAccount),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            ))

        case let .memoEdit(memo, isPremium):
            let host = FixtureMemoEditHost(memo: memo, isPremium: isPremium)
            host.openMemoEdit()
            return .memoEdit(host)

        case let .houseworkTemplate(setup):
            return makeHouseworkTemplateRoot(setup, tasks: tasks)

        case let .houseworkDetail(houseworkId, isPremium):
            return makeHouseworkDetailRoot(
                houseworkId: houseworkId,
                isPremium: isPremium,
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            )

        case let .profileSetting(profileImageStoragePath, _):
            let accountStore = AccountStore(
                accountInfoClient: profileBackend.accountInfoClient,
                account: Self.account.replacingProfileImageStoragePath(profileImageStoragePath)
            )
            return .profileSetting(
                ProfileSettingViewModel(
                    accountStore: accountStore,
                    useCase: profileBackend.profileImageUseCase,
                    cropImage: profileBackend.cropImage,
                    tasks: tasks
                ),
                accountStore
            )

        case let .frequentHousework(setup):
            return makeFrequentHouseworkRoot(setup, tasks: tasks, lifetime: lifetime)

        case let .registerHousework(setup):
            return makeRegisterHouseworkRoot(setup, store: houseworkListStore, tasks: tasks, lifetime: lifetime)

        case let .thanksTargetList(isPast):
            return makeThanksTargetListRoot(isPast, store: houseworkListStore, manager: houseworkManager, tasks: tasks)

        case let .dashboard(setup):
            return makeDashboardRoot(
                setup,
                houseworkListStore: houseworkListStore,
                houseworkManager: houseworkManager,
                calendar: calendar,
                tasks: tasks,
                lifetime: lifetime
            )
        }
    }

    static func todayItems(today: Date) -> [HouseworkItem] {
        [
            item(id: "laundry", title: "洗濯", point: 10, today: today, createdOrder: 0),
            item(id: "cleaning", title: "掃除", point: 20, today: today, createdOrder: 1),
            item(
                id: "cooking",
                title: "料理",
                point: 30,
                today: today,
                createdOrder: 2,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 30)]
            ),
        ]
    }

}

extension Scenario {

    /// シナリオの家事。`today`の日の家事として、登録した順（`createdOrder`）に並べる
    static func item(
        id: String,
        title: String,
        point: Int,
        today: Date,
        createdOrder: Int,
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = [],
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: today),
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: .normal,
            executedAt: state == .completed ? today : nil,
            templateHouseworkItemId: templateHouseworkItemId,
            // 登録した順に並ぶよう、作った日時をずらす
            createdAt: today.addingTimeInterval(TimeInterval(createdOrder))
        )
    }

}

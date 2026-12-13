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
        /// 設定画面から開くプロフィール設定
        /// - Parameters:
        ///   - profileImageStoragePath: 登録してあるプロフィール画像の保存先。未登録なら`nil`
        ///   - failsWrites: アカウント・画像の書き込みを失敗させるか
        case profileSetting(profileImageStoragePath: String?, failsWrites: Bool)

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

    /// 外部依存の失敗を注入するか。注入できるのはfixtureだけ
    var injectsFailures: Bool {
        writeFailures > 0
    }

    /// Firebase Storageを使うか。エミュレーターの向き先（`HometeEmulatorSupport`）はStorageを持たないので、fixtureだけで動かす
    var usesStorage: Bool {
        if case .profileSetting = root { true } else { false }
    }

    /// サーバーに保存されている家事。fixtureの初期値とエミュレーターのシードに使う
    func storedItems(today: Date) -> [HouseworkItem] {
        serverItems?(today) ?? items(today)
    }

    /// このシナリオのfixtureと、それを使う`AgentSession`を作る
    /// - Parameter storage: 端末内の保存先。行動テストはテストごとのメモリ上のDB、CLIは一時ファイルのDBを渡す
    @MainActor
    public func makeEnvironment(storage: ScenarioStorage) -> ScenarioEnvironment {
        let calendar = Self.calendar
        let today = calendar.startOfDay(for: Self.now)
        let items = items(today)
        let backend = FixtureHouseworkBackend(
            items: storedItems(today: today),
            now: Self.now,
            callerId: Self.account.id,
            writeFailures: writeFailures
        )
        let client = backend.client
        let houseworkManager = HouseworkManager(
            houseworkClient: client,
            allItems: items,
            fetchedRange: today ... Self.now
        )
        let houseworkListStore = HouseworkListStore(
            houseworkClient: client,
            houseworkCommandClient: backend.commandClient,
            houseworkManager: houseworkManager,
            calendar: calendar,
            now: { Self.now },
            items: StoredAllHouseworkList.makeMultiDateList(items: items).value
        )
        let tasks = TaskTracker()
        let profileBackend = makeProfileBackend()
        return ScenarioEnvironment(
            backend: backend,
            profileBackend: profileBackend,
            storage: storage,
            session: AgentSession(
                root: makeRoot(
                    houseworkListStore: houseworkListStore,
                    profileBackend: profileBackend,
                    calendar: calendar,
                    tasks: tasks
                ),
                houseworkListStore: houseworkListStore,
                tasks: tasks
            )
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
        .memoNewPremium, .profile, .profileWithImage, .profileSaveFails,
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
        profileBackend: FixtureProfileBackend,
        calendar: Calendar,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        switch root {
        case .today:
            return .today(TodayHouseworkViewModel(
                context: .init(now: Self.now, template: template, members: Self.members, account: Self.account),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: tasks
            ))

        case let .memoEdit(memo, isPremium):
            let host = FixtureMemoEditHost(memo: memo, isPremium: isPremium)
            host.openMemoEdit()
            return .memoEdit(host)

        case let .profileSetting(profileImageStoragePath, _):
            let accountStore = AccountStore(
                accountInfoClient: profileBackend.accountInfoClient,
                account: Self.account.replacingProfileImageStoragePath(profileImageStoragePath)
            )
            return .profileSetting(
                ProfileSettingViewModel(
                    accountStore: accountStore,
                    useCase: profileBackend.profileImageUseCase,
                    tasks: tasks
                ),
                accountStore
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

/// シナリオのfixture・端末内の保存先と、それを使う`AgentSession`
public struct ScenarioEnvironment {

    public let backend: FixtureHouseworkBackend
    /// 自分のアカウントとプロフィール画像の保存先
    public let profileBackend: FixtureProfileBackend
    /// 端末内の保存先。環境を手放すまで中身を残す
    public let storage: ScenarioStorage
    public let session: AgentSession

}

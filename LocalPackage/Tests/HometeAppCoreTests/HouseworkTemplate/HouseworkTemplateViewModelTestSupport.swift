//
//  HouseworkTemplateViewModelTestSupport.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain

/// `HouseworkTemplateViewModelTest`で使う、テンプレートの保存先の代わり
///
/// 読み出す内容・書き込みの失敗を決め、書き込み・編集者の登録と削除を記録する。
/// 編集者とバージョンのリスナーへは、テストから`editorsContinuation`・`versionContinuation`で値を流す。
actor FakeHouseworkTemplateBackend {

    var days: [HouseworkTemplateDay]
    var monthlyItems: [HouseworkTemplateMonthlyItem] = []
    /// 書き込みで投げるエラー。`nil`なら成功する
    var updateError: (any Error)?
    /// 作成で投げるエラー。`nil`なら成功する
    var upsertTemplateError: (any Error)?
    /// 編集者の登録で投げるエラー。`nil`なら成功する
    var upsertEditorError: (any Error)?
    /// 書き込んだときに渡されたバージョン
    private(set) var updatedVersions: [Int] = []
    /// 作ったテンプレート
    private(set) var upsertedTemplates: [HouseworkTemplateMeta] = []
    /// 削除した編集者のユーザーID
    private(set) var removedEditorIds: [String] = []
    /// 始めたリスナーのキー
    private(set) var startedListenerKeys: [String] = []

    nonisolated let editorsStream: AsyncStream<[HouseworkTemplateEditor]>
    nonisolated let editorsContinuation: AsyncStream<[HouseworkTemplateEditor]>.Continuation
    nonisolated let versionStream: AsyncStream<Int>
    nonisolated let versionContinuation: AsyncStream<Int>.Continuation

    init(days: [HouseworkTemplateDay]) {
        self.days = days
        (editorsStream, editorsContinuation) = AsyncStream.makeStream()
        (versionStream, versionContinuation) = AsyncStream.makeStream()
    }

    func setDays(_ days: [HouseworkTemplateDay]) {
        self.days = days
    }

    func setUpdateError(_ error: (any Error)?) {
        updateError = error
    }

    func setUpsertTemplateError(_ error: (any Error)?) {
        upsertTemplateError = error
    }

    func setUpsertEditorError(_ error: (any Error)?) {
        upsertEditorError = error
    }

    nonisolated var client: HouseworkTemplateClient {
        HouseworkTemplateClient(
            fetchTemplates: { _ in [.init(templateId: templateTestTemplateId, name: "default")] },
            fetchDays: { _, _ in await self.days },
            upsertTemplate: { meta, _ in try await self.upsertTemplate(meta) },
            fetchMonthlyItems: { _, _ in await self.monthlyItems },
            updateTemplate: { _, _, _, version in try await self.update(version: version) },
            upsertEditor: { _, _, _ in try await self.upsertEditor() },
            removeEditor: { userId, _, _ in await self.removeEditor(userId) },
            addDaysSnapshotListener: { key, _, _ in
                await self.startListener(key)
                return AsyncStream.makeStream().stream
            },
            addMonthlyItemsSnapshotListener: { key, _, _ in
                await self.startListener(key)
                return AsyncStream.makeStream().stream
            },
            addEditorsSnapshotListener: { _, _, _ in self.editorsStream },
            addMetaVersionSnapshotListener: { _, _, _ in self.versionStream }
        )
    }

}

private extension FakeHouseworkTemplateBackend {

    func upsertTemplate(_ meta: HouseworkTemplateMeta) throws {
        if let upsertTemplateError {
            throw upsertTemplateError
        }
        upsertedTemplates.append(meta)
    }

    func update(version: Int) throws {
        if let updateError {
            throw updateError
        }
        updatedVersions.append(version)
    }

    func upsertEditor() throws {
        if let upsertEditorError {
            throw upsertEditorError
        }
    }

    func removeEditor(_ userId: String) {
        removedEditorIds.append(userId)
    }

    func startListener(_ key: String) {
        startedListenerKeys.append(key)
    }

}

// MARK: - 値

let templateTestTemplateId = "template"
/// テストの現在日時（2026/1/1 12:00 JST）
let templateTestNow = Date(timeIntervalSince1970: 1_767_236_400)
let templateTestAccount = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
let templateTestMembers = CohabitantMemberList(
    value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
    ownId: "own"
)

let templateTestLaundry = HouseworkTemplateItem(
    id: .init(id: "laundry"),
    title: "洗濯",
    point: 10,
    updatedAt: templateTestNow
)
let templateTestCleaning = HouseworkTemplateItem(
    id: .init(id: "cleaning"),
    title: "掃除",
    point: 20,
    updatedAt: templateTestNow
)

/// 月曜に洗濯・掃除、木曜に洗濯
let templateTestInitialDays: [HouseworkTemplateDay] = [
    .init(dayOfWeek: .monday, items: [templateTestLaundry, templateTestCleaning]),
    .init(dayOfWeek: .thursday, items: [templateTestLaundry]),
]

/// `templateTestInitialDays`の下書き
let templateTestInitialDraft = HouseworkTemplateDraft(days: [
    .monday: [templateTestLaundry, templateTestCleaning],
    .thursday: [templateTestLaundry],
])

// MARK: - 組み立て

/// テスト対象と、その依存
@MainActor
struct HouseworkTemplateViewModelFixture {

    let viewModel: HouseworkTemplateViewModel
    let listStore: HouseworkTemplateListStore
    let backend: FakeHouseworkTemplateBackend
    let tasks: TaskTracker
    let loggedEvents: TestBox<[AnalyticsEvent]>
    let now: TestBox<Date>

    /// - Parameters:
    ///   - hasTemplate: テンプレートを作ってあるか
    ///   - ids: `makeId`が順に返すID
    init(hasTemplate: Bool = true, ids: [String] = []) {
        let backend = FakeHouseworkTemplateBackend(days: hasTemplate ? templateTestInitialDays : [])
        let listStore = HouseworkTemplateListStore(
            houseworkTemplateClient: backend.client,
            templates: hasTemplate ? [.init(templateId: templateTestTemplateId, name: "default")] : [],
            selectedDays: hasTemplate ? templateTestInitialDays : [],
            selectedTemplateId: hasTemplate ? templateTestTemplateId : nil,
            loadState: .loaded
        )
        let tasks = TaskTracker()
        let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
        let now = TestBox(value: templateTestNow)
        let remainingIds = TestBox(value: ids)
        viewModel = HouseworkTemplateViewModel(
            context: .init(
                account: templateTestAccount,
                members: templateTestMembers,
                isPremium: false,
                isAdsEnabled: true
            ),
            houseworkTemplateListStore: listStore,
            houseworkTemplateClient: backend.client,
            analyticsClient: .init(log: { loggedEvents.value.append($0) }),
            now: { now.value },
            makeId: { remainingIds.value.isEmpty ? "unexpected" : remainingIds.value.removeFirst() },
            tasks: tasks
        )
        self.listStore = listStore
        self.backend = backend
        self.tasks = tasks
        self.loggedEvents = loggedEvents
        self.now = now
    }

    /// 画面を出し、編集を始め終えるまで待つ
    func appear() async {
        viewModel.send(.appeared)
        await settle()
    }

    /// ViewModelが始めた処理と、Storeのリスナーから届いた値の処理が終わるまで待つ
    func settle() async {
        for _ in 0 ..< 3 {
            await tasks.waitUntilIdle()
            for _ in 0 ..< 20 {
                await Task.yield()
            }
        }
    }

}

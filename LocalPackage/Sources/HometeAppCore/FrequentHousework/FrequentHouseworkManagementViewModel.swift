//
//  FrequentHouseworkManagementViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// いつもの家事の管理画面の状態と操作
///
/// iOSの`FrequentHouseworkManagementScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// いつもの家事とカテゴリの正は`FrequentHouseworkStore`（家事登録の「いつもの家事」と共有する）で、ここでは写さずに読む。
/// 追加・編集モーダル（`edit`）・テンプレートからの取り込み（`importer`）・pushで開くカテゴリ管理（`category`）を出すかは、
/// このViewModelを唯一の正にする。モーダルで確定した入力の保存もここで行う。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class FrequentHouseworkManagementViewModel {

    /// 画面の外から決まる値
    public struct Context: Equatable, Sendable {

        /// 書き込むグループ。`nil`なら書き込まない
        public var cohabitantId: String?
        /// プレミアムプランを購読中か。登録できる件数とメモの上限が変わる
        public var isPremium: Bool
        /// テンプレートの曜日の家事（取り込みの候補）
        public var templateDays: [HouseworkTemplateDay]

        public init(cohabitantId: String?, isPremium: Bool, templateDays: [HouseworkTemplateDay]) {
            self.cohabitantId = cohabitantId
            self.isPremium = isPremium
            self.templateDays = templateDays
        }

    }

    public struct State: Equatable, Sendable {

        /// 無料プランの上限を案内しているか
        public var isPresentedLimitAlert: Bool
        /// 上限の案内・件数の表示から開いたペイウォールを出しているか
        public var isPresentedPaywall: Bool
        /// モーダルで確定した内容を書き込んでいる途中か
        public var isSaving: Bool
        /// 書き込みで起きたエラー。表示を閉じたら`nil`
        public var error: DomainError?
        /// 画面を閉じたか。iOSではこれを見て画面を閉じる
        public var isDismissed: Bool

        public init(
            isPresentedLimitAlert: Bool = false,
            isPresentedPaywall: Bool = false,
            isSaving: Bool = false,
            error: DomainError? = nil,
            isDismissed: Bool = false
        ) {
            self.isPresentedLimitAlert = isPresentedLimitAlert
            self.isPresentedPaywall = isPresentedPaywall
            self.isSaving = isSaving
            self.error = error
            self.isDismissed = isDismissed
        }

    }

    public enum Action: Equatable, Sendable {

        /// プラン・グループ・テンプレートが変わった
        case contextChanged(Context)
        case closeTapped
        /// 「追加」を押した。上限に達していなければ追加のモーダルを出す
        case addTapped
        /// 家事を押した。編集のモーダルを出す
        case itemTapped(id: String)
        /// 家事をスワイプで削除した
        case deleteTapped(id: String)
        /// カテゴリの中の家事をドラッグで並べ替えた
        /// - Parameter orderedIds: 並べ替え後の順に並べた、1つのカテゴリの家事ID
        case itemsMoved(orderedIds: [String])
        /// 「カテゴリを管理」を押した。カテゴリ管理をpushで開く
        case manageCategoriesTapped
        /// カテゴリ管理から戻った
        case categoryDismissed
        /// 「テンプレートから取り込む」を押した
        case importTapped
        /// 取り込みのシートを下へスワイプして閉じた
        case importDismissed
        /// 追加・編集のモーダルを下へスワイプして閉じた
        case editDismissed
        /// 件数の表示・上限の案内で「プレミアムプランを見る」を押した
        case upgradeTapped
        case limitAlertDismissed
        case paywallDismissed
        /// 読み込みに失敗した画面で「再読み込み」を押した
        case retryTapped
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case editFinished(FrequentHouseworkEditViewModel.Outcome, FrequentHouseworkEditTarget)
        case importFinished
        case saveFinished(DomainError?)
        /// 削除・並べ替えに失敗した
        case writeFailed(DomainError)

    }

    public private(set) var state = State()
    public private(set) var context: Context
    /// 出している、追加・編集のモーダル
    public private(set) var edit: FrequentHouseworkEditViewModel?
    /// 出している、テンプレートからの取り込みのシート
    public private(set) var importer: FrequentHouseworkImportViewModel?
    /// pushで開いている、カテゴリ管理
    public private(set) var category: FrequentHouseworkCategoryViewModel?

    @ObservationIgnored private let store: FrequentHouseworkStore
    @ObservationIgnored private let makeMemoItemId: @MainActor () -> String
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameters:
    ///   - context: 画面の外から決まる値
    ///   - store: いつもの家事とカテゴリの正。購読はアプリ（ログイン後）が始める
    ///   - makeMemoItemId: メモに追加するチェックリストの項目のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - tasks: 非同期の処理を追跡する
    public init(
        context: Context,
        store: FrequentHouseworkStore,
        makeMemoItemId: @escaping @MainActor () -> String,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.context = context
        self.store = store
        self.makeMemoItemId = makeMemoItemId
        self.tasks = tasks
    }

    /// いつもの家事とカテゴリの初回受信の状態
    public var loadState: ListenerLoadState {
        store.loadState
    }

    /// カテゴリごとに並べた、いつもの家事
    public var sections: [FrequentHouseworkSection] {
        store.context.sections
    }

    /// 無料プランの上限を超えていて、使えない家事のID
    public var unusableItemIds: Set<String> {
        limitPolicy.unusableItemIds(in: store.context)
    }

    /// 登録件数と上限。上限のないプランでは`nil`
    public var limitStatus: FrequentHouseworkLimitStatus? {
        .init(policy: limitPolicy, count: store.context.items.count)
    }

    /// テンプレートから取り込めるか（取り込む家事がないシートを開かせないため）
    public var canImportFromTemplate: Bool {
        context.templateDays.contains { !$0.items.isEmpty }
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension FrequentHouseworkManagementViewModel {

    var limitPolicy: FrequentHouseworkLimitPolicy {
        .init(isPremium: context.isPremium)
    }

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .editFinished(outcome, target):
            closeEdit()
            if case let .confirmed(input) = outcome {
                save(input, target: target)
            }

        case .importFinished:
            closeImporter()

        case let .saveFinished(error):
            state.isSaving = false
            state.error = error

        case let .writeFailed(error):
            state.error = error
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .contextChanged(context):
            changeContext(context)

        case .closeTapped:
            state.isDismissed = true

        case .addTapped:
            tappedAdd()

        case let .itemTapped(id):
            guard edit == nil, let item = store.context.items.first(where: { $0.id == id }) else { return }
            presentEdit(.edit(item))

        case let .deleteTapped(id):
            delete(itemId: id)

        case let .itemsMoved(orderedIds):
            reorder(orderedIds)

        case .manageCategoriesTapped, .categoryDismissed, .importTapped, .importDismissed, .editDismissed:
            handleNavigation(action)

        case .upgradeTapped:
            state.isPresentedLimitAlert = false
            state.isPresentedPaywall = true

        case .limitAlertDismissed:
            state.isPresentedLimitAlert = false

        case .paywallDismissed:
            state.isPresentedPaywall = false

        case .retryTapped:
            retry()

        case .errorDismissed:
            state.error = nil
        }
    }

    /// pushで開く画面・シートの出し入れ
    func handleNavigation(_ action: Action) {
        switch action {
        case .manageCategoriesTapped:
            guard category == nil else { return }
            category = FrequentHouseworkCategoryViewModel(
                store: store,
                cohabitantId: context.cohabitantId,
                tasks: tasks
            )

        case .categoryDismissed:
            category = nil

        case .importTapped:
            guard importer == nil, canImportFromTemplate else { return }
            presentImporter()

        case .importDismissed:
            closeImporter()

        case .editDismissed:
            closeEdit()

        default:
            break
        }
    }

    func changeContext(_ context: Context) {
        self.context = context
        edit?.send(.planChanged(isPremium: context.isPremium))
        importer?.send(.contextChanged(importerContext))
    }

    func tappedAdd() {
        // 読み込み前の空の一覧で判定すると、件数上限や名前の重複をすり抜けてしまう
        guard edit == nil, store.loadState == .loaded else { return }
        guard !limitPolicy.isLimitReached(currentCount: store.context.items.count) else {
            store.logLimitReached(step: .management)
            state.isPresentedLimitAlert = true
            return
        }
        presentEdit(.create)
    }

    func presentEdit(_ target: FrequentHouseworkEditTarget) {
        edit = FrequentHouseworkEditViewModel(
            target: target,
            isPremium: context.isPremium,
            store: store,
            cohabitantId: context.cohabitantId,
            makeMemoItemId: makeMemoItemId,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                self?.update(.editFinished(outcome, target))
            }
        )
    }

    func closeEdit() {
        edit?.close()
        edit = nil
    }

    var importerContext: FrequentHouseworkImportViewModel.Context {
        .init(cohabitantId: context.cohabitantId, isPremium: context.isPremium, templateDays: context.templateDays)
    }

    func presentImporter() {
        importer = FrequentHouseworkImportViewModel(
            context: importerContext,
            store: store,
            tasks: tasks,
            onFinish: { [weak self] _ in
                self?.update(.importFinished)
            }
        )
    }

    func closeImporter() {
        importer?.close()
        importer = nil
    }

    /// モーダルで確定した入力を書き込む
    /// - Note: モーダルを開いている間にリスナーが止まった場合は、古いデータで判定した内容を書き込まない
    func save(_ input: FrequentHouseworkEditInput, target: FrequentHouseworkEditTarget) {
        guard store.loadState == .loaded, let cohabitantId = context.cohabitantId else { return }
        let limitPolicy = limitPolicy
        let memoLimitPolicy = HouseworkMemoLimitPolicy(isPremium: context.isPremium)
        state.isSaving = true
        tasks.run {
            do {
                switch target {
                case .create:
                    try await self.store.add(
                        [input.domainInput],
                        limitPolicy: limitPolicy,
                        memoLimitPolicy: memoLimitPolicy,
                        step: .management,
                        cohabitantId: cohabitantId
                    )

                case let .edit(item):
                    try await self.store.update(
                        itemId: item.id,
                        input: input.domainInput,
                        memoLimitPolicy: memoLimitPolicy,
                        cohabitantId: cohabitantId
                    )
                }
                self.update(.saveFinished(nil))
            } catch {
                self.update(.saveFinished(DomainError.make(error) ?? .other))
            }
        }
    }

    func delete(itemId: String) {
        guard let cohabitantId = context.cohabitantId else { return }
        tasks.run {
            do {
                try await self.store.delete(itemId: itemId, cohabitantId: cohabitantId)
            } catch {
                self.update(.writeFailed(DomainError.make(error) ?? .other))
            }
        }
    }

    func reorder(_ orderedIds: [String]) {
        guard let cohabitantId = context.cohabitantId else { return }
        tasks.run {
            do {
                try await self.store.reorderItems(orderedIds, cohabitantId: cohabitantId)
            } catch {
                self.update(.writeFailed(DomainError.make(error) ?? .other))
            }
        }
    }

    func retry() {
        guard let cohabitantId = context.cohabitantId else { return }
        tasks.run {
            await self.store.startObserving(cohabitantId: cohabitantId)
        }
    }

}

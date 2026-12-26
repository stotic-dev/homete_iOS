//
//  FrequentHouseworkEditViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// いつもの家事の追加・編集モーダルの状態と操作
///
/// iOSの`FrequentHouseworkEditModal`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// モーダルを出すかと、確定した入力の保存は呼び出し側（`FrequentHouseworkManagementViewModel`）が持つ。
/// このViewModelは、入力・確定できるかの判断・閉じ方と、モーダルから作るカテゴリ・メモの編集シート（`memoEdit`）を受け持つ。
/// いつもの家事とカテゴリの正は`FrequentHouseworkStore`で、名前の重複はStoreの今の値で判定する。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class FrequentHouseworkEditViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 新しく追加するか、既にある家事を編集するか
        public var target: FrequentHouseworkEditTarget
        /// 入力中の内容
        public var input: FrequentHouseworkEditInput
        /// このモーダルから追加したカテゴリ
        /// - Note: 追加直後は購読が届くまでStoreに入らないため、選択肢と名前の重複の判定に足す
        public var addedCategories: [FrequentHouseworkCustomCategory]
        /// プレミアムプランを購読中か。メモの編集シートで書ける文字数の上限が変わる
        public var isPremium: Bool
        /// カテゴリを作っている途中か
        public var isCreatingCategory: Bool
        /// カテゴリの作成で起きたエラー。表示を閉じたら`nil`
        public var error: DomainError?

        public init(
            target: FrequentHouseworkEditTarget,
            input: FrequentHouseworkEditInput,
            addedCategories: [FrequentHouseworkCustomCategory] = [],
            isPremium: Bool,
            isCreatingCategory: Bool = false,
            error: DomainError? = nil
        ) {
            self.target = target
            self.input = input
            self.addedCategories = addedCategories
            self.isPremium = isPremium
            self.isCreatingCategory = isCreatingCategory
            self.error = error
        }

        /// 編集中の家事のID。自分自身とは名前の重複を判定しない
        public var editingId: String? {
            switch target {
            case .create:
                nil

            case let .edit(item):
                item.id
            }
        }

    }

    public enum Action: Equatable, Sendable {

        case titleChanged(String)
        case pointChanged(Int)
        /// `nil`はカテゴリを選んでいない（「その他」）
        case categorySelected(String?)
        /// 「メモ」を押した
        case memoTapped
        /// メモの編集シートを下へスワイプして閉じた
        case memoDismissed
        /// 「＋ 新しいカテゴリ」で名前を決定した。作ったカテゴリをそのまま選ぶ
        case newCategoryConfirmed(name: String)
        case confirmTapped
        case closeTapped
        case errorDismissed
        /// 購読の状態が変わった。次に開くメモの編集シートの上限に使う
        case planChanged(isPremium: Bool)

    }

    /// 呼び出し側へ返す結果
    public enum Outcome: Equatable, Sendable {

        /// 確定ボタンを押した。呼び出し側は入力を保存する
        case confirmed(FrequentHouseworkEditInput)
        case cancelled

    }

    enum Message {

        case action(Action)
        /// メモの編集シートが結果を返した
        case memoFinished(HouseworkMemoEditViewModel.Outcome)
        /// カテゴリを作り終えた
        case categoryCreated(FrequentHouseworkCustomCategory)
        case categoryCreationFailed(DomainError)

    }

    public nonisolated let id = UUID()
    public private(set) var state: State
    /// 出している、メモの編集シート
    public private(set) var memoEdit: HouseworkMemoEditViewModel?
    /// 結果を返したか、呼び出し側が提示をやめたか。以降に届いた操作は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let store: FrequentHouseworkStore
    @ObservationIgnored private let cohabitantId: String?
    @ObservationIgnored private let makeMemoItemId: @MainActor () -> String
    @ObservationIgnored private let tasks: TaskTracker
    /// 閉じたら手放す。呼び出し側を握ったままにしないため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameters:
    ///   - target: 新しく追加するか、既にある家事を編集するか。編集なら編集前の内容を入力にする
    ///   - isPremium: プレミアムプランを購読中か
    ///   - store: いつもの家事とカテゴリの正。カテゴリの作成と名前の重複の判定に使う
    ///   - cohabitantId: カテゴリを作るグループ。`nil`ならカテゴリを作らない
    ///   - makeMemoItemId: メモに追加するチェックリストの項目のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - tasks: 非同期の処理を追跡する
    ///   - onFinish: 確定・キャンセルの結果を受け取る。呼び出し側はモーダルを閉じ、確定なら保存する。閉じた後は呼ばず、手放す
    public init(
        target: FrequentHouseworkEditTarget,
        isPremium: Bool,
        store: FrequentHouseworkStore,
        cohabitantId: String?,
        makeMemoItemId: @escaping @MainActor () -> String,
        tasks: TaskTracker,
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        let input: FrequentHouseworkEditInput = switch target {
        case .create:
            .initial

        case let .edit(item):
            .init(item: item, context: store.context)
        }
        state = State(target: target, input: input, isPremium: isPremium)
        self.store = store
        self.cohabitantId = cohabitantId
        self.makeMemoItemId = makeMemoItemId
        self.tasks = tasks
        self.onFinish = onFinish
    }

    /// このモーダルから追加したカテゴリを含めた、判定と表示に使う値
    public var editingContext: FrequentHouseworkContext {
        let context = store.context
        let knownIds = Set(context.customCategories.map(\.id))
        let pendingCategories = state.addedCategories.filter { !knownIds.contains($0.id) }
        guard !pendingCategories.isEmpty else { return context }
        return context.replacingCustomCategories(context.customCategories + pendingCategories)
    }

    /// 確定できるか。名前が空でなく、ほかの家事と重ならないときだけ確定できる
    public var canConfirm: Bool {
        state.input.validation(context: editingContext, editingId: state.editingId).isValid
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 呼び出し側がモーダルを閉じたときに呼ぶ。以降の操作を反映せず、出しているメモの編集シートも閉じる
    public func close() {
        isClosed = true
        onFinish = nil
        closeMemoEdit()
    }

}

private extension FrequentHouseworkEditViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .memoFinished(outcome):
            closeMemoEdit()
            // すべて消したメモも空のまま残す。旧バージョンのアプリによる上書きを防ぐため（ADR-0034）
            if case let .saved(memo) = outcome {
                state.input.memo = memo
            }

        case let .categoryCreated(category):
            state.isCreatingCategory = false
            state.addedCategories.append(category)
            state.input.categoryId = category.id

        case let .categoryCreationFailed(error):
            state.isCreatingCategory = false
            state.error = error
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case let .titleChanged(title):
            state.input.title = title

        case let .pointChanged(point):
            state.input.point = point

        case let .categorySelected(categoryId):
            state.input.categoryId = categoryId

        case .memoTapped:
            guard memoEdit == nil else { return }
            presentMemoEdit()

        case .memoDismissed:
            // 書きかけのメモがあるシートは閉じない（#558）
            guard let memoEdit, memoEdit.state.canDismiss else { return }
            closeMemoEdit()

        case let .newCategoryConfirmed(name):
            createCategory(name: name)

        case .confirmTapped:
            // ボタンの非活性だけに頼らず、確定できない内容はここで捨てる
            guard canConfirm else { return }
            finish(.confirmed(state.input))

        case .closeTapped:
            finish(.cancelled)

        case .errorDismissed:
            state.error = nil

        case let .planChanged(isPremium):
            state.isPremium = isPremium
        }
    }

    func presentMemoEdit() {
        memoEdit = HouseworkMemoEditViewModel(
            memo: state.input.memo,
            isPremium: state.isPremium,
            makeItemId: makeMemoItemId,
            onFinish: { [weak self] outcome in
                self?.update(.memoFinished(outcome))
            }
        )
    }

    func closeMemoEdit() {
        memoEdit?.close()
        memoEdit = nil
    }

    /// カテゴリを追加し、そのまま選択状態にする
    /// - Note: 読み込み前・リスナーが止まった後は名前の重複を判定できないため作らない
    func createCategory(name: String) {
        guard !state.isCreatingCategory,
              editingContext.validateCategoryName(name).isValid,
              store.loadState == .loaded,
              let cohabitantId else { return }
        state.isCreatingCategory = true
        tasks.run {
            do {
                let category = try await self.store.addCategory(name: name, cohabitantId: cohabitantId)
                self.update(.categoryCreated(category))
            } catch {
                self.update(.categoryCreationFailed(DomainError.make(error) ?? .other))
            }
        }
    }

    /// 結果を返す。続けて届いた操作（確定ボタンの連打など）で結果を2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}

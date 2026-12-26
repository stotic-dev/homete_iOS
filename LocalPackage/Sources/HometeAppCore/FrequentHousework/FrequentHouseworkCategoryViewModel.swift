//
//  FrequentHouseworkCategoryViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// いつもの家事のカテゴリ管理画面（管理画面からpushで開く）の状態と操作
///
/// iOSの`FrequentHouseworkCategoryScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 画面をpushしているかは呼び出し側（`FrequentHouseworkManagementViewModel`）が持つ。
/// このViewModelは、名前を入力するアラート・削除の確認と、カテゴリの追加・名前の変更・削除・並べ替えを受け持つ。
/// カテゴリの正は`FrequentHouseworkStore`で、名前の重複はStoreの今の値で判定する。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
@MainActor
@Observable
public final class FrequentHouseworkCategoryViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 名前を入力するアラートで、追加するか名前を変えるか。アラートを出していなければ`nil`
        public var editTarget: FrequentHouseworkCategoryEditTarget?
        /// 名前を入力するアラートに入力中の名前
        public var editingName: String
        /// 削除を確認しているカテゴリ。確認を出していなければ`nil`
        public var deleteTarget: FrequentHouseworkCustomCategory?
        /// 追加・名前の変更を書き込んでいる途中か
        public var isSaving: Bool
        /// 書き込みで起きたエラー。表示を閉じたら`nil`
        public var error: DomainError?

        public init(
            editTarget: FrequentHouseworkCategoryEditTarget? = nil,
            editingName: String = "",
            deleteTarget: FrequentHouseworkCustomCategory? = nil,
            isSaving: Bool = false,
            error: DomainError? = nil
        ) {
            self.editTarget = editTarget
            self.editingName = editingName
            self.deleteTarget = deleteTarget
            self.isSaving = isSaving
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 「カテゴリを追加」を押した。名前を入力するアラートを出す
        case addTapped
        /// カテゴリを押した。名前を変えるアラートを出す
        case categoryTapped(id: String)
        /// 名前を入力するアラートに名前を入力した
        case nameChanged(String)
        /// 名前を入力するアラートで「追加」・「変更」を押した
        /// - Parameter target: アラートが出していた対象。アラートが閉じたことが先に届いても、押した対象で書き込むため
        case nameConfirmed(FrequentHouseworkCategoryEditTarget)
        /// 名前を入力するアラートを閉じた（「キャンセル」を含む）
        case nameAlertDismissed
        /// カテゴリをスワイプで削除しようとした。削除の確認を出す
        case deleteTapped(id: String)
        /// 削除の確認で「削除」を押した
        /// - Parameter category: 確認が出していたカテゴリ。確認が閉じたことが先に届いても、押した対象を消すため
        case deleteConfirmed(FrequentHouseworkCustomCategory)
        /// 削除の確認を閉じた（「キャンセル」を含む）
        case deleteAlertDismissed
        /// カテゴリをドラッグで並べ替えた
        /// - Parameter orderedIds: 並べ替え後の順に並べたカテゴリのID
        case categoriesMoved(orderedIds: [String])
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case saveFinished(DomainError?)
        /// 削除・並べ替えに失敗した
        case writeFailed(DomainError)

    }

    public nonisolated let id = UUID()
    public private(set) var state = State()

    @ObservationIgnored private let store: FrequentHouseworkStore
    @ObservationIgnored private let cohabitantId: String?
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameters:
    ///   - store: カテゴリの正
    ///   - cohabitantId: 書き込むグループ。`nil`なら書き込まない
    ///   - tasks: 非同期の処理を追跡する
    public init(store: FrequentHouseworkStore, cohabitantId: String?, tasks: TaskTracker) {
        self.store = store
        self.cohabitantId = cohabitantId
        self.tasks = tasks
    }

    /// 並び順にそろえたカスタムカテゴリ
    public var customCategories: [FrequentHouseworkCustomCategory] {
        store.context.sortedCustomCategories
    }

    /// 入力中の名前を決定できるか
    public var nameValidation: FrequentHouseworkContext.CategoryNameValidation {
        store.context.validateCategoryName(state.editingName, excludingId: state.editTarget?.editingId)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension FrequentHouseworkCategoryViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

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
        case .addTapped:
            presentEdit(.create)

        case let .categoryTapped(id):
            guard let category = customCategory(id: id) else { return }
            presentEdit(.rename(category))

        case let .nameChanged(name):
            state.editingName = name

        case let .nameConfirmed(target):
            state.editTarget = nil
            save(target, name: state.editingName)

        case .nameAlertDismissed:
            state.editTarget = nil

        case let .deleteTapped(id):
            state.deleteTarget = customCategory(id: id)

        case let .deleteConfirmed(category):
            state.deleteTarget = nil
            delete(category)

        case .deleteAlertDismissed:
            state.deleteTarget = nil

        case let .categoriesMoved(orderedIds):
            reorder(orderedIds)

        case .errorDismissed:
            state.error = nil
        }
    }

    func customCategory(id: String) -> FrequentHouseworkCustomCategory? {
        store.context.customCategories.first { $0.id == id }
    }

    func presentEdit(_ target: FrequentHouseworkCategoryEditTarget) {
        state.editingName = target.initialName
        state.editTarget = target
    }

    /// 追加・名前の変更を書き込む
    /// - Note: 読み込み前・リスナーが止まった後の一覧で判定すると、名前の重複をすり抜けてしまう。
    ///         ボタンの非活性だけに頼らず、決定できない名前はここで捨てる
    func save(_ target: FrequentHouseworkCategoryEditTarget, name: String) {
        guard !state.isSaving,
              store.context.validateCategoryName(name, excludingId: target.editingId).isValid,
              store.loadState == .loaded,
              let cohabitantId else { return }
        state.isSaving = true
        tasks.run {
            do {
                switch target {
                case .create:
                    try await self.store.addCategory(name: name, cohabitantId: cohabitantId)

                case let .rename(category):
                    try await self.store.renameCategory(id: category.id, name: name, cohabitantId: cohabitantId)
                }
                self.update(.saveFinished(nil))
            } catch {
                self.update(.saveFinished(DomainError.make(error) ?? .other))
            }
        }
    }

    func delete(_ category: FrequentHouseworkCustomCategory) {
        guard let cohabitantId else { return }
        tasks.run {
            do {
                try await self.store.deleteCategory(id: category.id, cohabitantId: cohabitantId)
            } catch {
                self.update(.writeFailed(DomainError.make(error) ?? .other))
            }
        }
    }

    func reorder(_ orderedIds: [String]) {
        guard let cohabitantId else { return }
        tasks.run {
            do {
                try await self.store.reorderCategories(orderedIds, cohabitantId: cohabitantId)
            } catch {
                self.update(.writeFailed(DomainError.make(error) ?? .other))
            }
        }
    }

}

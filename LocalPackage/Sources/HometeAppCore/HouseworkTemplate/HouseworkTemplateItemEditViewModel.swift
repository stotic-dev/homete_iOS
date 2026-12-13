//
//  HouseworkTemplateItemEditViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// テンプレートの家事を追加・編集するモーダルの状態と操作
///
/// iOSの`HouseworkTemplateItemEditModalScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// モーダルを出すかと、確定した入力の反映（テンプレートの下書きへの追加・置き換え）は呼び出し側が持つ。
/// このViewModelは、入力・確定できるかの判断・閉じ方と、メモの編集シート（`memoEdit`）を受け持つ。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class HouseworkTemplateItemEditViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 新しく追加するか、既にある家事を編集するか
        public var mode: HouseworkTemplateEditMode
        /// 入力中の内容
        public var input: TemplateItemEditInput
        /// プレミアムプランを購読中か。メモの編集シートで書ける文字数の上限が変わる
        public var isPremium: Bool

        public init(mode: HouseworkTemplateEditMode, input: TemplateItemEditInput, isPremium: Bool) {
            self.mode = mode
            self.input = input
            self.isPremium = isPremium
        }

        /// 確定できるか。すべて入力してあり、編集なら編集前から変わっているときだけ確定できる
        public var canConfirm: Bool {
            input.canConfirm(mode)
        }

    }

    public enum Action: Equatable, Sendable {

        case titleChanged(String)
        /// `nil`はポイントを選んでいない
        case pointChanged(Int?)
        case recurrenceChanged(HouseworkRecurrenceInput)
        /// 「メモ」を押した
        case memoTapped
        /// メモの編集シートを下へスワイプして閉じた
        case memoDismissed
        case confirmTapped
        case closeTapped
        /// 購読の状態が変わった。次に開くメモの編集シートの上限に使う
        case planChanged(isPremium: Bool)

    }

    /// 呼び出し側へ返す結果
    public enum Outcome: Equatable, Sendable {

        /// 確定ボタンを押した。呼び出し側はテンプレートの下書きへ反映する
        case confirmed(TemplateItemEditInput)
        case cancelled

    }

    enum Message {

        case action(Action)
        /// メモの編集シートが結果を返した
        case memoFinished(HouseworkMemoEditViewModel.Outcome)

    }

    public nonisolated let id = UUID()
    public private(set) var state: State
    /// 出している、メモの編集シート
    public private(set) var memoEdit: HouseworkMemoEditViewModel?
    /// 結果を返したか、呼び出し側が提示をやめたか。以降に届いた操作は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let makeMemoItemId: @MainActor () -> String
    /// 閉じたら手放す。iOSの呼び出し側はViewで、`[weak self]`で受け取れず、このViewModelを持つ`@State`ごとクロージャに捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameters:
    ///   - mode: 新しく追加するか、既にある家事を編集するか。編集なら編集前の内容を入力にする
    ///   - newItemId: 新しく追加する家事のID。編集のときは使わない
    ///   - isPremium: プレミアムプランを購読中か
    ///   - makeMemoItemId: メモに追加するチェックリストの項目のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - onFinish: 確定・キャンセルの結果を受け取る。呼び出し側はモーダルを閉じ、確定なら下書きへ反映する。閉じた後は呼ばず、手放す
    public init(
        mode: HouseworkTemplateEditMode,
        newItemId: HouseworkTemplateItem.ItemId,
        isPremium: Bool,
        makeMemoItemId: @escaping @MainActor () -> String,
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        let input: TemplateItemEditInput = switch mode {
        case .create:
            .initial(itemId: newItemId)

        case let .edit(before):
            before
        }
        state = State(mode: mode, input: input, isPremium: isPremium)
        self.makeMemoItemId = makeMemoItemId
        self.onFinish = onFinish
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

private extension HouseworkTemplateItemEditViewModel {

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
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .titleChanged, .pointChanged, .recurrenceChanged:
            editInput(action)

        case .memoTapped:
            guard memoEdit == nil else { return }
            presentMemoEdit()

        case .memoDismissed:
            // 書きかけのメモがあるシートは閉じない（#558）
            guard let memoEdit, memoEdit.state.canDismiss else { return }
            closeMemoEdit()

        case .confirmTapped:
            // ボタンの非活性だけに頼らず、確定できない内容はここで捨てる
            guard state.canConfirm else { return }
            finish(.confirmed(state.input))

        case .closeTapped:
            finish(.cancelled)

        case let .planChanged(isPremium):
            state.isPremium = isPremium
        }
    }

    /// 名前・ポイント・繰り返し方の入力
    func editInput(_ action: Action) {
        switch action {
        case let .titleChanged(title):
            state.input.title = title

        case let .pointChanged(point):
            state.input.point = point

        case let .recurrenceChanged(recurrence):
            state.input.recurrence = recurrence

        default:
            break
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

    /// 結果を返す。続けて届いた操作（確定ボタンの連打など）で結果を2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}

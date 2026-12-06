//
//  HouseworkMemoEditViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事メモの編集シートの状態と操作
///
/// 家事・テンプレート・いつもの家事の各画面から開く共通のシート。iOSの`HouseworkMemoEditScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// シートを出すかは呼び出し側が持ち、保存も呼び出し側が行う。このViewModelは、入力・保存できるかの判断・閉じ方を受け持つ。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集める。
@MainActor
@Observable
public final class HouseworkMemoEditViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 編集中のメモ
        public var draft: HouseworkMemoDraft
        /// プレミアムプランを購読中か。書ける文字数の上限が変わる
        public var isPremium: Bool
        /// 入力した内容を破棄するかの確認を出しているか
        public var isPresentedDiscardConfirm: Bool
        /// 上限の案内から開いたペイウォールを出しているか
        public var isPresentedPaywall: Bool

        public init(
            draft: HouseworkMemoDraft,
            isPremium: Bool,
            isPresentedDiscardConfirm: Bool = false,
            isPresentedPaywall: Bool = false
        ) {
            self.draft = draft
            self.isPremium = isPremium
            self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
            self.isPresentedPaywall = isPresentedPaywall
        }

        public var limitPolicy: HouseworkMemoLimitPolicy {
            .init(isPremium: isPremium)
        }

        /// 保存できるか。編集前から変わっていて、上限を超えていないときだけ保存できる
        public var canSave: Bool {
            draft.canSave(limitPolicy)
        }

        /// 上限を超えていて保存できないか
        public var isOverLimit: Bool {
            draft.isOverLimit(limitPolicy)
        }

        /// チェックリストの項目を追加できるか
        public var canAddItem: Bool {
            draft.canAddItem
        }

        /// プレミアムプランの案内を出すか。無料プランで上限を超えたときだけ出す
        public var showsUpgradeGuide: Bool {
            isOverLimit && limitPolicy == .free
        }

        /// シートを下へスワイプして閉じられるか。書きかけのメモを失わないよう、変更があるときは閉じられない（#558）
        public var canDismiss: Bool {
            !draft.hasChanges
        }

    }

    public enum Action: Equatable, Sendable {

        case textChanged(String)
        /// 「項目を追加」を押した。項目の入力中に改行キーを押したときも同じ
        case itemAddTapped
        case itemTitleChanged(id: HouseworkMemoDraft.Item.ID, title: String)
        case itemRemoveTapped(id: HouseworkMemoDraft.Item.ID)
        case saveTapped
        case closeTapped
        /// 破棄の確認で「破棄する」を押した
        case discardConfirmed
        /// 破棄の確認を、破棄せずに閉じた
        case discardConfirmDismissed
        /// 上限の案内で「プレミアムプランを見る」を押した
        case upgradeTapped
        case paywallDismissed
        /// 購読の状態が変わった。シートの上でプレミアムプランを購読すると、上限がその場で変わる
        case planChanged(isPremium: Bool)

    }

    /// 呼び出し側へ返す結果
    public enum Outcome: Equatable, Sendable {

        /// 保存ボタンで確定した。前後の空白と、名前が空の項目は除いてある
        case saved(HouseworkMemo)
        case cancelled

    }

    enum Message {

        case action(Action)

    }

    public nonisolated let id = UUID()
    public private(set) var state: State
    /// 結果を返したか、呼び出し側が提示をやめたか。以降に届いた操作は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let makeItemId: @MainActor () -> String
    /// 閉じたら手放す。iOSの呼び出し側はViewで、`[weak self]`で受け取れず、このViewModelを持つ`@State`ごとクロージャに捕まえるため。
    /// 持ち続けると、ViewModel → クロージャ → `@State` → ViewModel の循環になる
    @ObservationIgnored private var onFinish: (@MainActor (Outcome) -> Void)?

    /// - Parameters:
    ///   - memo: 編集前のメモ。新しく書く場合は`nil`
    ///   - isPremium: プレミアムプランを購読中か
    ///   - makeItemId: 追加するチェックリストの項目のID。iOSではUUID、CLI・テストでは決まった値にする
    ///   - onFinish: 保存・キャンセルの結果を受け取る。呼び出し側はシートを閉じ、保存なら自分の入力へ反映する。閉じた後は呼ばず、手放す
    public init(
        memo: HouseworkMemo?,
        isPremium: Bool,
        makeItemId: @escaping @MainActor () -> String,
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) {
        state = State(draft: HouseworkMemoDraft(original: memo), isPremium: isPremium)
        self.makeItemId = makeItemId
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 呼び出し側がシートを閉じたときに呼ぶ。以降の操作を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

private extension HouseworkMemoEditViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .textChanged, .itemAddTapped, .itemTitleChanged, .itemRemoveTapped:
            editDraft(action)

        case .saveTapped:
            // ボタンの非活性だけに頼らず、保存できない内容はここで捨てる
            guard state.canSave else { return }
            finish(.saved(state.draft.memo))

        case .closeTapped:
            if state.draft.hasChanges {
                state.isPresentedDiscardConfirm = true
            } else {
                finish(.cancelled)
            }

        case .discardConfirmed:
            state.isPresentedDiscardConfirm = false
            finish(.cancelled)

        case .discardConfirmDismissed:
            state.isPresentedDiscardConfirm = false

        case .upgradeTapped:
            state.isPresentedPaywall = true

        case .paywallDismissed:
            state.isPresentedPaywall = false

        case let .planChanged(isPremium):
            state.isPremium = isPremium
        }
    }

    /// テキスト・チェックリストの入力
    func editDraft(_ action: Action) {
        switch action {
        case let .textChanged(text):
            state.draft.text = text

        case .itemAddTapped:
            state.draft.addItem(id: makeItemId())

        case let .itemTitleChanged(id, title):
            state.draft.updateTitle(title, of: id)

        case let .itemRemoveTapped(id):
            state.draft.removeItem(id: id)

        default:
            break
        }
    }

    /// 結果を返す。続けて届いた操作（保存ボタンの連打など）で結果を2度返さないよう、先に閉じる
    func finish(_ outcome: Outcome) {
        let onFinish = onFinish
        close()
        onFinish?(outcome)
    }

}

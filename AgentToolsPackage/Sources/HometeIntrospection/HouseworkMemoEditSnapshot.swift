//
//  HouseworkMemoEditSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 家事メモのテキストとチェックリスト
public struct HouseworkMemoSnapshot: Codable, Equatable, Sendable {

    public struct Item: Codable, Equatable, Sendable {

        public var id: String
        public var title: String
        public var isChecked: Bool

        public init(id: String, title: String, isChecked: Bool = false) {
            self.id = id
            self.title = title
            self.isChecked = isChecked
        }

    }

    public var text: String
    public var checklist: [Item]

    public init(text: String, checklist: [Item] = []) {
        self.text = text
        self.checklist = checklist
    }

    init(_ memo: HouseworkMemo) {
        self.init(
            text: memo.text,
            checklist: memo.checklist.map { .init(id: $0.id, title: $0.title, isChecked: $0.isChecked) }
        )
    }

}

/// 家事メモの編集シートを開く元の画面（代役）
public struct MemoEditHostSnapshot: Codable, Equatable, Sendable {

    /// 保存されたメモを反映した、開く元の画面のメモ。メモが無ければ`nil`
    public var memo: HouseworkMemoSnapshot?

    public init(memo: HouseworkMemoSnapshot?) {
        self.memo = memo
    }

    @MainActor
    init(_ host: any MemoEditHosting) {
        self.init(memo: host.memo.map(HouseworkMemoSnapshot.init))
    }

}

/// 家事メモの編集シート
public struct HouseworkMemoEditSnapshot: Codable, Equatable, Sendable {

    /// 入力中のメモ（前後の空白や、名前が空の項目を除く前）
    public var draft: HouseworkMemoSnapshot
    /// 前後の空白を除いたテキストと項目名の文字数
    public var characterCount: Int
    /// 書ける文字数の上限。プランで変わる
    public var maxCharacterCount: Int
    public var canSave: Bool
    public var isPremium: Bool
    /// 無料プランで上限を超え、プレミアムプランの案内を出しているか
    public var showsUpgradeGuide: Bool
    public var isPresentedDiscardConfirm: Bool
    public var isPresentedPaywall: Bool

    public init(
        draft: HouseworkMemoSnapshot,
        characterCount: Int,
        maxCharacterCount: Int,
        canSave: Bool,
        isPremium: Bool = false,
        showsUpgradeGuide: Bool = false,
        isPresentedDiscardConfirm: Bool = false,
        isPresentedPaywall: Bool = false
    ) {
        self.draft = draft
        self.characterCount = characterCount
        self.maxCharacterCount = maxCharacterCount
        self.canSave = canSave
        self.isPremium = isPremium
        self.showsUpgradeGuide = showsUpgradeGuide
        self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
        self.isPresentedPaywall = isPresentedPaywall
    }

    @MainActor
    init(_ viewModel: HouseworkMemoEditViewModel) {
        let state = viewModel.state
        self.init(
            draft: .init(
                text: state.draft.text,
                checklist: state.draft.checklist.map { .init(id: $0.id, title: $0.title, isChecked: $0.isChecked) }
            ),
            characterCount: state.draft.memo.characterCount,
            maxCharacterCount: state.limitPolicy.maxCharacterCount,
            canSave: state.canSave,
            isPremium: state.isPremium,
            showsUpgradeGuide: state.showsUpgradeGuide,
            isPresentedDiscardConfirm: state.isPresentedDiscardConfirm,
            isPresentedPaywall: state.isPresentedPaywall
        )
    }

}

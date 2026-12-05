//
//  HouseworkMemoEditScreen.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import HometeUI
import HouseworkMemoFeatureUI
import SwiftUI

/// 家事メモの編集シート
///
/// 家事・テンプレート・いつもの家事の各画面から開く。保存は呼び出し側が行う。
/// プランとペイウォールは呼び出し側から受け取り、`.trackScreenView(.houseworkMemoEdit)`も呼び出し側で付ける
public struct HouseworkMemoEditScreen<Paywall: View>: View {

    @Environment(\.dismiss) var dismiss

    @State var draft: HouseworkMemoDraft
    @State var isShowPaywall = false
    @State var isPresentedDiscardConfirm = false

    let isPremium: Bool
    let onSave: (HouseworkMemo) -> Void
    let paywall: () -> Paywall

    /// - Parameters:
    ///   - memo: 編集前のメモ。新しく書く場合は`nil`
    ///   - isPremium: プレミアムプランを購読中か。書ける文字数の上限が変わる
    ///   - onSave: 保存ボタンで確定したメモを受け取る。シートは閉じてから呼ぶ
    ///   - paywall: 上限の案内からプレミアムプランを見るときに出すペイウォール
    public init(
        memo: HouseworkMemo?,
        isPremium: Bool,
        onSave: @escaping (HouseworkMemo) -> Void,
        @ViewBuilder paywall: @escaping () -> Paywall
    ) {
        _draft = State(initialValue: HouseworkMemoDraft(original: memo))
        self.isPremium = isPremium
        self.onSave = onSave
        self.paywall = paywall
    }

    public var body: some View {
        NavigationStack {
            HouseworkMemoEditView(
                draft: $draft,
                limitPolicy: limitPolicy,
                onTapClose: { tappedCloseButton() },
                onTapSave: { tappedSaveButton() },
                onTapAddItem: { draft.addItem(id: UUID().uuidString) },
                onTapUpgrade: { showPaywall() }
            )
        }
        .presentationDetents([.large])
        // 書きかけのメモをスワイプで閉じて失わないようにする
        .interactiveDismissDisabled(draft.hasChanges)
        .confirmationDialog(
            Text("入力した内容を破棄しますか？", bundle: #bundle),
            isPresented: $isPresentedDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button(.localized("破棄する"), role: .destructive) {
                dismiss()
            }
        }
        .fullScreenCoverOnIOS(
            isPresented: $isShowPaywall,
            content: { paywall() }
        )
    }

}

// MARK: - 表示内容

private extension HouseworkMemoEditScreen {

    var limitPolicy: HouseworkMemoLimitPolicy {
        .init(isPremium: isPremium)
    }

}

// MARK: - プレゼンテーションロジック

private extension HouseworkMemoEditScreen {

    func tappedCloseButton() {
        if draft.hasChanges {
            isPresentedDiscardConfirm = true
        } else {
            dismiss()
        }
    }

    func tappedSaveButton() {
        guard draft.canSave(limitPolicy) else { return }
        let memo = draft.memo
        dismiss()
        onSave(memo)
    }

    func showPaywall() {
        isShowPaywall = true
    }

}

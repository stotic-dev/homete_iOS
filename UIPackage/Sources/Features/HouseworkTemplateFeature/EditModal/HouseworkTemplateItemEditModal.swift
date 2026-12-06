//
//  HouseworkTemplateItemEditModal.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/15.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkMemoFeature
import HouseworkTemplateFeatureUI
import SwiftUI

/// 家事追加・編集モーダル（ハーフモーダル / 新規・編集兼用）
struct HouseworkTemplateItemEditModalScreen: View {

    @Environment(\.dismiss) var dismiss
    @Environment(SubscriptionStore.self) var subscriptionStore

    @State var memoEdit: HouseworkMemoEditViewModel?
    @State var input: TemplateItemEditInput = .initial(UUID())
    @FocusState var isShowingKeyboard: Bool

    let mode: HouseworkTemplateEditMode
    let onConfirm: (TemplateItemEditInput) -> Void

    var body: some View {
        NavigationStack {
            HouseworkTemplateItemEditView(
                input: $input,
                isShowingKeyboard: _isShowingKeyboard,
                mode: mode,
                onTapClose: { dismiss() },
                onTapMemo: { tappedMemo() },
                onTapConfirm: { tappedConfirmButton() }
            )
            .houseworkMemoEditSheet($memoEdit)
            .trackScreenView(.houseworkTemplateEdit)
        }
        .background {
            if isShowingKeyboard {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        tappedBackgroundArea()
                    }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            onAppear()
        }
    }

}

// MARK: - プレゼンテーションロジック

private extension HouseworkTemplateItemEditModalScreen {

    func tappedMemo() {
        memoEdit = .make(memo: input.memo, isPremium: subscriptionStore.isPremium) { outcome in
            memoEdit = nil
            // すべて消したメモも空のまま残す。旧バージョンのアプリによる上書きを防ぐため（ADR-0034）
            if case let .saved(memo) = outcome {
                input.memo = memo
            }
        }
    }

    func onAppear() {
        if case let .edit(before) = mode {
            // 編集時は元の入力値を表示しておく
            input = before
        } else {
            // 新規作成時はテキストフィールドを最初から表示しておく
            isShowingKeyboard = true
        }
    }

    func tappedBackgroundArea() {
        isShowingKeyboard = false
    }

    func tappedConfirmButton() {
        onConfirm(input)
        dismiss()
    }

}

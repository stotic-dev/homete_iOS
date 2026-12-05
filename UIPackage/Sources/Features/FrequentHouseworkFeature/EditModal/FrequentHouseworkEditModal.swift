//
//  FrequentHouseworkEditModal.swift
//  LocalPackage
//

import FrequentHouseworkFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkMemoFeature
import SwiftUI

/// いつもの家事の追加・編集モーダル（ハーフモーダル / 新規・編集兼用）
struct FrequentHouseworkEditModal: View {

    @Environment(\.dismiss) var dismiss
    @Environment(SubscriptionStore.self) var subscriptionStore

    @LoadingState var loadingState
    @CommonError var commonErrorContent

    @State var input: FrequentHouseworkEditInput
    /// このモーダルから追加したカテゴリ
    /// - Note: 追加直後は購読が届くまで`context`に入らないため、選択肢と名前の重複の判定に足す
    @State var addedCategories: [FrequentHouseworkCustomCategory] = []
    @State var memoEdit: HouseworkMemoEditViewModel?

    let target: FrequentHouseworkEditTarget
    let context: FrequentHouseworkContext
    let onConfirm: (FrequentHouseworkEditInput) -> Void
    /// 新しいカテゴリを作る
    /// - Returns: 作ったカテゴリ。作れる状態にない場合は`nil`
    let onCreateCategory: (String) async throws -> FrequentHouseworkCustomCategory?

    var body: some View {
        NavigationStack {
            FrequentHouseworkEditView(
                input: $input,
                target: target,
                context: context,
                addedCategories: addedCategories,
                onTapClose: { dismiss() },
                onTapConfirm: { tappedConfirmButton() },
                onTapMemo: { tappedMemo() },
                onConfirmNewCategory: { confirmedNewCategory(name: $0) }
            )
        }
        .presentationDetents([.medium, .large])
        .houseworkMemoEditSheet($memoEdit)
        .commonError(content: $commonErrorContent)
        .fullScreenLoadingIndicator(loadingState)
        .trackScreenView(.frequentHouseworkEdit)
    }

}

extension FrequentHouseworkEditModal {

    /// 対象に応じた初期値で開く
    init(
        target: FrequentHouseworkEditTarget,
        context: FrequentHouseworkContext,
        onConfirm: @escaping (FrequentHouseworkEditInput) -> Void,
        onCreateCategory: @escaping (String) async throws -> FrequentHouseworkCustomCategory?
    ) {
        let initialInput: FrequentHouseworkEditInput = switch target {
        case .create:
            .initial

        case let .edit(item):
            .init(item: item, context: context)
        }
        self.init(
            input: initialInput,
            target: target,
            context: context,
            onConfirm: onConfirm,
            onCreateCategory: onCreateCategory
        )
    }

}

// MARK: - プレゼンテーションロジック

private extension FrequentHouseworkEditModal {

    func tappedMemo() {
        memoEdit = .make(memo: input.memo, isPremium: subscriptionStore.isPremium) { outcome in
            memoEdit = nil
            // すべて消したメモも空のまま残す。旧バージョンのアプリによる上書きを防ぐため（ADR-0034）
            if case let .saved(memo) = outcome {
                input.memo = memo
            }
        }
    }

    func tappedConfirmButton() {
        onConfirm(input)
        dismiss()
    }

    /// カテゴリを追加し、そのまま選択状態にする
    func confirmedNewCategory(name: String) {
        loadingState.task {
            do {
                guard let createdCategory = try await onCreateCategory(name) else { return }
                addedCategories.append(createdCategory)
                input.categoryId = createdCategory.id
            } catch {
                commonErrorContent = .init(error: error)
            }
        }
    }

}

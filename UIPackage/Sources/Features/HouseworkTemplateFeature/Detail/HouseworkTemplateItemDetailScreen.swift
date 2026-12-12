//
//  HouseworkTemplateItemDetailScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkTemplateFeatureUI
import SwiftUI

/// テンプレートの家事の詳細画面（テンプレートからpushで開く）
struct HouseworkTemplateItemDetailScreen: View {

    @Environment(\.dismiss) var dismiss
    @Environment(\.now) var now
    @Environment(SubscriptionStore.self) var subscriptionStore

    /// 出している、家事の編集モーダル
    @State var itemEdit: HouseworkTemplateItemEditViewModel?
    @State var item: HouseworkTemplateItem

    let recurrence: HouseworkRecurrence
    let onEdit: (TemplateItemEditInput) -> Void
    let onDelete: () -> Void

    var body: some View {
        HouseworkTemplateItemDetailView(
            item: item,
            recurrence: recurrence,
            onTapEdit: { tappedEditButton() },
            onTapDelete: { tappedDeleteButton() }
        )
        .houseworkTemplateItemEditSheet($itemEdit)
        .trackScreenView(.houseworkTemplateDetail)
    }

}

// MARK: - プレゼンテーションロジック

private extension HouseworkTemplateItemDetailScreen {

    func tappedEditButton() {
        itemEdit = .make(
            mode: .edit(before: .init(item: item, recurrence: recurrence)),
            isPremium: subscriptionStore.isPremium
        ) { outcome in
            itemEdit = nil
            if case let .confirmed(input) = outcome {
                onEdited(input)
            }
        }
    }

    func tappedDeleteButton() {
        onDelete()
        dismiss()
    }

    func onEdited(_ editedInput: TemplateItemEditInput) {
        item = .init(
            id: editedInput.itemId,
            title: editedInput.title,
            point: editedInput.point ?? 0,
            updatedAt: now
        )
        onEdit(editedInput)
    }

}

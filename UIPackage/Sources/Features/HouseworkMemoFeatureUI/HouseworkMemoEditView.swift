//
//  HouseworkMemoEditView.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import HometeUI
import SwiftUI

/// 家事メモの編集画面の中身
public struct HouseworkMemoEditView: View {

    @FocusState var focusedField: Field?
    /// スクロール領域の高さ。中身が短くても、余白のタップで入力を終えられるよう画面いっぱいに広げるのに使う
    @State var viewportHeight: CGFloat = .zero

    let draft: HouseworkMemoDraft
    let limitPolicy: HouseworkMemoLimitPolicy
    let onChangeText: (String) -> Void
    let onChangeItemTitle: (HouseworkMemoDraft.Item.ID, String) -> Void
    let onTapRemoveItem: (HouseworkMemoDraft.Item.ID) -> Void
    let onTapClose: () -> Void
    let onTapSave: () -> Void
    let onTapAddItem: () -> Void
    let onTapUpgrade: () -> Void

    enum Field: Hashable {

        case text
        case item(HouseworkMemoDraft.Item.ID)

    }

    public init(
        draft: HouseworkMemoDraft,
        limitPolicy: HouseworkMemoLimitPolicy,
        onChangeText: @escaping (String) -> Void,
        onChangeItemTitle: @escaping (HouseworkMemoDraft.Item.ID, String) -> Void,
        onTapRemoveItem: @escaping (HouseworkMemoDraft.Item.ID) -> Void,
        onTapClose: @escaping () -> Void,
        onTapSave: @escaping () -> Void,
        onTapAddItem: @escaping () -> Void,
        onTapUpgrade: @escaping () -> Void
    ) {
        self.draft = draft
        self.limitPolicy = limitPolicy
        self.onChangeText = onChangeText
        self.onChangeItemTitle = onChangeItemTitle
        self.onTapRemoveItem = onTapRemoveItem
        self.onTapClose = onTapClose
        self.onTapSave = onTapSave
        self.onTapAddItem = onTapAddItem
        self.onTapUpgrade = onTapUpgrade
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .space24) {
                textSection()
                checklistSection()
                limitSection()
            }
            .padding(.horizontal, .space16)
            .padding(.vertical, .space24)
            .frame(maxWidth: .infinity, minHeight: viewportHeight, alignment: .top)
            // 入力欄やボタンの外側（余白）をタップしたら入力を終える
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { endEditing() }
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            viewportHeight = height
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(.localized("メモ"))
        .inlineNavigationBarTitleDisplayMode()
        .leadingToolbarItem {
            NavigationBarButton(label: .close) {
                onTapClose()
            }
        }
        .trailingToolbarItem {
            NavigationBarPrimaryActionButton(systemImage: "checkmark") {
                onTapSave()
            }
            .foregroundStyle(.textOnAccent)
            .disabled(!draft.canSave(limitPolicy))
        }
        .onChange(of: draft.checklist.count) { oldCount, newCount in
            // 追加した項目にすぐ入力できるようにする
            guard newCount > oldCount, let addedItem = draft.checklist.last else { return }
            focusedField = .item(addedItem.id)
        }
    }

}

// MARK: - UI定義

private extension HouseworkMemoEditView {

    func textSection() -> some View {
        SectionCard(.localized("テキスト")) {
            TextField(text: textBinding, axis: .vertical) {
                Text("買う物や手順などを書いておけます", bundle: #bundle)
            }
            .font(with: .body)
            .lineLimit(3 ... 10)
            .focused($focusedField, equals: .text)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        } onTapBackground: {
            endEditing()
        }
    }

    func checklistSection() -> some View {
        SectionCard(.localized("チェックリスト")) {
            ForEach(draft.checklist) { item in
                checklistItemRow(item)
                Divider()
            }
            Button {
                onTapAddItem()
            } label: {
                Label(.localized("項目を追加"), systemImage: "plus")
                    .font(with: .body)
            }
            .disabled(!draft.canAddItem)
        } onTapBackground: {
            endEditing()
        }
    }

    func checklistItemRow(_ item: HouseworkMemoDraft.Item) -> some View {
        HStack(spacing: .space8) {
            Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(.textSecondary)
                .accessibilityHidden(true)
            TextField(text: titleBinding(of: item.id)) {
                Text("項目を入力", bundle: #bundle)
            }
            .font(with: .body)
            .focused($focusedField, equals: .item(item.id))
            .submitLabel(.next)
            .onSubmit {
                onTapAddItem()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                onTapRemoveItem(item.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.textSecondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(deleteAccessibilityLabel(item))
        }
    }

    func limitSection() -> some View {
        VStack(alignment: .trailing, spacing: .space8) {
            Text("\(draft.memo.characterCount) / \(limitPolicy.maxCharacterCount.formatted())文字", bundle: #bundle)
                .font(with: .caption)
                .foregroundStyle(draft.isOverLimit(limitPolicy) ? .textDestructive : .textSecondary)
                .monospacedDigit()
            if draft.isOverLimit(limitPolicy), limitPolicy == .free {
                upgradeGuide()
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    func upgradeGuide() -> some View {
        VStack(alignment: .leading, spacing: .space8) {
            Text("無料プランでは、メモを\(HouseworkMemoLimitPolicy.freeMaxCharacterCount)文字まで書けます", bundle: #bundle)
                .font(with: .boldCaption)
                .foregroundStyle(.textPrimary)
            Text(
                "プレミアムプランなら、\(HouseworkMemoLimitPolicy.premiumMaxCharacterCount.formatted())文字まで書けます。",
                bundle: #bundle
            )
            .font(with: .caption)
            .foregroundStyle(.textSecondary)
            Button(.localized("プレミアムプランを見る")) {
                onTapUpgrade()
            }
            .font(with: .boldCaption)
        }
        .padding(.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(radius: .radius12)
                .fill(.backgroundCard)
        }
    }

    /// 名前が空の項目は「「」を削除」と読まれないようにする
    func deleteAccessibilityLabel(_ item: HouseworkMemoDraft.Item) -> LocalizedStringResource {
        let title = item.title.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? .localized("項目を削除") : .localized("「\(title)」を削除")
    }

    func endEditing() {
        focusedField = nil
    }

    var textBinding: Binding<String> {
        Binding {
            draft.text
        } set: { newValue in
            onChangeText(newValue)
        }
    }

    func titleBinding(of id: HouseworkMemoDraft.Item.ID) -> Binding<String> {
        Binding {
            draft.checklist.first { $0.id == id }?.title ?? ""
        } set: { newValue in
            onChangeItemTitle(id, newValue)
        }
    }

}

#if DEBUG
#Preview("HouseworkMemoEditView_新規") {
    NavigationStack {
        HouseworkMemoEditView(
            draft: .init(original: nil),
            limitPolicy: .free,
            onChangeText: { _ in },
            onChangeItemTitle: { _, _ in },
            onTapRemoveItem: { _ in },
            onTapClose: {},
            onTapSave: {},
            onTapAddItem: {},
            onTapUpgrade: {}
        )
    }
}

#Preview("HouseworkMemoEditView_入力済み") {
    NavigationStack {
        HouseworkMemoEditView(
            draft: .init(original: .init(
                text: "駅前のスーパーで。卵は特売日に",
                checklist: [
                    .init(id: "1", title: "牛乳", isChecked: true),
                    .init(id: "2", title: "卵", isChecked: false),
                    .init(id: "3", title: "食パン", isChecked: false),
                ]
            )),
            limitPolicy: .free,
            onChangeText: { _ in },
            onChangeItemTitle: { _, _ in },
            onTapRemoveItem: { _ in },
            onTapClose: {},
            onTapSave: {},
            onTapAddItem: {},
            onTapUpgrade: {}
        )
    }
}

#Preview("HouseworkMemoEditView_無料プランで上限超過") {
    // 編集前のメモより増えていなければ上限を超えていても保存できるため、新しく書いた状態にする
    var draft = HouseworkMemoDraft(original: nil)
    draft.text = String(repeating: "買い物メモ", count: 41)
    return NavigationStack {
        HouseworkMemoEditView(
            draft: draft,
            limitPolicy: .free,
            onChangeText: { _ in },
            onChangeItemTitle: { _, _ in },
            onTapRemoveItem: { _ in },
            onTapClose: {},
            onTapSave: {},
            onTapAddItem: {},
            onTapUpgrade: {}
        )
    }
}
#endif

//
//  TemplateItemEditInput.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/16.
//

import Foundation

/// モーダルの入出力データ。
public struct TemplateItemEditInput: Equatable, Sendable {

    public var itemId: HouseworkTemplateItem.ItemId
    public var title: String
    /// `nil`はポイント未選択を表す。
    public var point: Int?
    public var recurrence: HouseworkRecurrenceInput
    /// テンプレートから作る家事に引き継ぐメモ。書いていなければ`nil`
    public var memo: HouseworkMemo?

    public init(
        itemId: HouseworkTemplateItem.ItemId,
        title: String,
        point: Int?,
        recurrence: HouseworkRecurrenceInput,
        memo: HouseworkMemo? = nil
    ) {
        self.itemId = itemId
        self.title = title
        self.point = point
        self.recurrence = recurrence
        self.memo = memo
    }

    public static func initial(_ id: UUID) -> Self {
        initial(itemId: .init(uuid: id))
    }

    /// 新しく追加する家事の、何も入力していない状態
    /// - Parameter itemId: 追加する家事のID
    public static func initial(itemId: HouseworkTemplateItem.ItemId) -> Self {
        TemplateItemEditInput(
            itemId: itemId,
            title: "",
            point: nil,
            recurrence: .init(kind: .weekly)
        )
    }

    public var isEmptyTitle: Bool {
        title.isEmpty
    }

    public func canConfirm(_ mode: HouseworkTemplateEditMode) -> Bool {
        // 全ての項目が入力済みであること
        let isAllInputed = !title.trimmingCharacters(in: .whitespaces).isEmpty
            && recurrence.recurrence != nil
            && point != nil

        if case let .edit(before) = mode {
            // 編集モードの場合は、既存の内容から変更が加わっていることも条件に含める
            return hasChanges(from: before) && isAllInputed
        } else {
            return isAllInputed
        }
    }

    public func createTemplate(now: Date) -> HouseworkTemplateItem {
        .init(
            id: itemId,
            title: title,
            point: point ?? 0,
            updatedAt: now,
            memo: memo
        )
    }

}

private extension TemplateItemEditInput {

    /// 保存される内容が既存の内容から変わっているか
    /// - Note: 繰り返し方は選択中の種類の値だけで比べる（種類を切り替えて戻しただけなら変更なしとみなす）
    func hasChanges(from before: Self) -> Bool {
        title != before.title
            || point != before.point
            || recurrence.recurrence != before.recurrence.recurrence
            || memo != before.memo
    }

}

public extension TemplateItemEditInput {

    init(item: HouseworkTemplateItem, recurrence: HouseworkRecurrence) {
        self.init(
            itemId: item.id,
            title: item.title,
            point: item.point,
            recurrence: .init(recurrence: recurrence),
            memo: item.memo
        )
    }

}

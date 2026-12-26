import Foundation

public struct HouseworkTemplateDay: Codable, Sendable, Equatable, Hashable {

    public let dayOfWeek: DayOfWeek
    public let items: [HouseworkTemplateItem]

    public init(dayOfWeek: DayOfWeek, items: [HouseworkTemplateItem]) {
        self.dayOfWeek = dayOfWeek
        self.items = items
    }

    public func applyTemplate(
        registeredItems: [HouseworkItem],
        selectedDate: Date,
        calendar: Calendar,
        uuidGenerator: () -> UUID
    ) -> [HouseworkItem] {
        applyTemplate(
            registeredItems: registeredItems,
            selectedDate: selectedDate,
            calendar: calendar,
            idGenerator: { _ in uuidGenerator().uuidString }
        )
    }

    /// 生成する家事のIDをテンプレートの家事から決定する`applyTemplate`
    ///
    /// 表示のたびに再計算する画面では、`uuidGenerator`版だとIDが毎回変わってViewの同一性が保てないため、
    /// テンプレートの家事から一意なIDを導出したい場合にこちらを使う。
    public func applyTemplate(
        registeredItems: [HouseworkItem],
        selectedDate: Date,
        calendar: Calendar,
        idGenerator: (HouseworkTemplateItem) -> String
    ) -> [HouseworkItem] {
        let incompleteTemplateItems = items.filter { item in
            // 登録されている家事の中で、すでにテンプレートから生成された家事があれば重複しないように弾く
            let isNotDistinct = !registeredItems.contains { $0.templateHouseworkItemId == item.id }
            // テンプレートの家事の更新日付よりも古い日付の場合は表示しない
            let isNotOldTemplateItem = calendar.startOfDay(for: selectedDate) >= calendar
                .startOfDay(for: item.updatedAt)
            return isNotDistinct && isNotOldTemplateItem
        }
        .map {
            HouseworkItem(
                id: idGenerator($0),
                title: $0.title,
                point: $0.point,
                metaData: .init(selectedDate: selectedDate, calendar: calendar),
                templateHouseworkItemId: $0.id,
                memo: $0.memo
            )
        }
        // 別の日へまわした記録は、テンプレートの家事を重複させないための判定にだけ使い、画面には出さない
        return registeredItems.filter { !$0.isPostponedRecord } + incompleteTemplateItems
    }

}

extension HouseworkTemplateItem {

    /// 未登録のテンプレート家事に振るID
    ///
    /// 永続化されていないためFirestore上のIDを持たない。組み立て直すたびにIDが変わらないよう（今日の家事のサマリー・家事ボード）、
    /// テンプレートの家事IDから決定的に導出する。テンプレートは毎週同じ曜日に繰り返されるため、
    /// 発生日を含めないとクイックアクション実行時に前回の発生分と同じFirestoreドキュメントを
    /// 上書きしてしまう。発生日を含めて一意にする。
    func unregisteredItemId(occurrenceDate: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: occurrenceDate)
        let dateSuffix = String(
            format: "%04d%02d%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
        return "template-\(id.id)-\(dateSuffix)"
    }

}

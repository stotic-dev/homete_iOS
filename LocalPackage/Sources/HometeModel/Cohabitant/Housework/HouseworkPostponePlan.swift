//
//  HouseworkPostponePlan.swift
//  LocalPackage
//

import Foundation

/// 未完了の家事を別の日へまわすときに、書き込む家事と結果を決める
///
/// | まわす家事 | まわす先の日 | 書き込む家事 |
/// |---|---|---|
/// | 単発 | — | 同じドキュメントの日付を書き換える |
/// | テンプレート | 同じテンプレートの家事が未完了で出ている | 元の日の記録だけ（まわす先の家事にまとめる） |
/// | テンプレート | それ以外 | 元の日の記録と、まわす先の単発の家事 |
///
/// テンプレートの家事は仮想表示（ADR-0003）なので、元の日に記録を残さないとテンプレートからまた出てしまう。
/// 書き込む家事は1回の`WriteBatch`でまとめて書き、元の日だけ消えてまわす先に無い状態を作らない。
///
/// お願い（`request`）はまわしても残す（ADR-0087）。単発の家事は同じドキュメントなのでそのまま残る。
/// テンプレートの家事は、元の日の記録から外し、まわす先に作る単発の家事へ引き継ぐ。
/// まとめるときは、まとめた先がテンプレートから出している未登録の家事で、お願いが無ければ、お願いを付けて作る。
/// まとめた先が登録済みなら、まとめた先のお願いを残す（お願いが無くても、アプリは更新でお願いを足せないので付けない）。
public struct HouseworkPostponePlan: Equatable, Sendable {

    public enum Outcome: Equatable, Sendable {

        /// 単発の家事として移した
        case moved
        /// まわす先の同じテンプレートの家事にまとめた
        case merged

    }

    /// 書き込む家事
    public let writes: [HouseworkItem]
    public let outcome: Outcome
    /// まわす先にある、同じ名前の家事の名前。確認のアラートに使う。まとめるとき・無いときは`nil`
    public let conflictingTitle: String?

}

public extension HouseworkPostponePlan {

    /// お願い（`request`）も書くか
    ///
    /// テンプレートの家事をまわすときだけ書く（元の日の記録を含むときに当たる）。単発の家事は同じドキュメントの日付を
    /// 書き換えるだけなので、お願いは書かない。手元の古い記録で、同居人がしたお願い・取り下げを巻き戻さないため。
    var writesRequest: Bool {
        writes.contains(where: \.isPostponedRecord)
    }

    /// 添えた画像が、画面に出ない元の日の記録に残るか
    ///
    /// テンプレートの家事をまわすと、まわす先の家事は別IDで作るため画像を引き継がない（ADR-0067）。
    /// 元の日の記録は画面に出ないので、画像は見ることも消すこともできなくなる。確認のアラートで先に伝えるのに使う。
    var leavesImagesBehind: Bool {
        writes.contains { $0.isPostponedRecord && $0.images.hasContent }
    }

}

public extension HouseworkPostponePlan {

    /// - Parameters:
    ///   - target: まわす家事。登録済みの家事なら、リスナーで受け取った最新の記録を渡す
    ///   - isRegistered: まわす家事がFirestoreに登録済みか（テンプレートから出している家事は未登録）
    ///   - destination: まわす先の日
    ///   - storedItems: 登録済みの家事。まわす先の日の家事を探すのに使う
    ///   - templateContext: テンプレート。まわす先の日にテンプレートから出る家事を探すのに使う
    ///   - now: 新しく作るドキュメントの作成日時
    ///   - newItemId: まわす先に単発の家事を作るときのID（作らないときは使わない）
    static func make( // swiftlint:disable:this function_parameter_count
        target: HouseworkItem,
        isRegistered: Bool,
        destination: Date,
        storedItems: StoredAllHouseworkList,
        templateContext: HouseworkTemplateContext,
        now: Date,
        calendar: Calendar,
        newItemId: String
    ) -> Self {
        let metaData = DailyHouseworkMetaData(selectedDate: destination, calendar: calendar)
        let registeredItems = Self.registeredItems(on: metaData.indexedDate.value, storedItems: storedItems)
        // まとめた先の未登録の家事へお願いを引き継ぐときは、そのまま新しいドキュメントとして作るので、
        // 画面がその家事に振るのと同じIDにする（家事ボードの家事と同じドキュメントになるように）
        let destinationItems = Self.items(
            on: metaData.indexedDate.value,
            registeredItems: registeredItems,
            templateContext: templateContext,
            calendar: calendar,
            idGenerator: { $0.unregisteredItemId(occurrenceDate: metaData.indexedDate.value, calendar: calendar) }
        )
        let conflictingTitle = destinationItems.contains { $0.title == target.title && $0.id != target.id }
            ? target.title
            : nil

        guard let templateItemId = target.templateHouseworkItemId else {
            return .init(writes: [target.postponed(to: metaData)], outcome: .moved, conflictingTitle: conflictingTitle)
        }

        let markedTarget = target.markedAsPostponed(to: metaData.indexedDate)
        // テンプレートから出している家事は、まだドキュメントが無いので作成日時を付けて新しく作る
        let originalRecord = isRegistered ? markedTarget : markedTarget.updateCreatedAt(now)
        if let mergeDestination = destinationItems.first(where: {
            $0.templateHouseworkItemId == templateItemId && $0.state == .incomplete
        }) {
            let isUnregistered = !registeredItems.contains { $0.id == mergeDestination.id }
            guard let request = target.request, isUnregistered, mergeDestination.request == nil else {
                return .init(writes: [originalRecord], outcome: .merged, conflictingTitle: nil)
            }
            return .init(
                writes: [originalRecord, mergeDestination.carryingRequest(request, at: now)],
                outcome: .merged,
                conflictingTitle: nil
            )
        }
        return .init(
            writes: [originalRecord, target.makePostponedCopy(id: newItemId, to: metaData, at: now)],
            outcome: .moved,
            conflictingTitle: conflictingTitle
        )
    }

}

private extension HouseworkPostponePlan {

    /// その日の登録済みの家事
    static func registeredItems(on day: Date, storedItems: StoredAllHouseworkList) -> [HouseworkItem] {
        storedItems.value
            .first { $0.metaData.indexedDate.value == day }?
            .items ?? []
    }

    /// その日の家事を、テンプレートから出る家事も含めて返す（元の日に残した記録は含めない）
    /// - Parameter idGenerator: テンプレートから出る未登録の家事のID
    static func items(
        on day: Date,
        registeredItems: [HouseworkItem],
        templateContext: HouseworkTemplateContext,
        calendar: Calendar,
        idGenerator: (HouseworkTemplateItem) -> String
    ) -> [HouseworkItem] {
        guard let template = templateContext.templateOfDay(by: day, calendar: calendar) else {
            return registeredItems.filter { !$0.isPostponedRecord }
        }
        return template.applyTemplate(
            registeredItems: registeredItems,
            selectedDate: day,
            calendar: calendar,
            idGenerator: idGenerator
        )
    }

}

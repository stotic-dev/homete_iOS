//
//  HouseworkPendingChanges.swift
//  LocalPackage
//

import Foundation

/// 応答を待たずに画面に出している、家事の状態の変更（楽観的な更新）
///
/// `HouseworkListStore`は、リスナーで受け取ったサーバーの家事にこの変更を重ねて画面に出す。
/// 変更は操作ごとに、積んだ順に持つ。同じ家事に変更が重なっていれば、後に積んだ変更を出す。
///
/// 変更を外すのは次のとき。外すと、その家事はサーバーの値で出る。
/// - 操作が失敗した。その操作の変更だけを外す（画面が元に戻る）
/// - 関数を呼んでから、サーバーの家事が変わった（反映がリスナーに届いた）。楽観的に出した値と違っても、サーバーの値を正とする
/// - 関数を呼んだ後に、サーバーの家事が楽観的に出した値と同じ内容になった（書き込んでも値が変わらない操作を含む）
/// - 成功の応答から一定の時間がたっても、反映が届いたと分からなかった（`expire`）
///
/// 「同じ内容」は、サーバーが決める値（完了日時・作成日時・ありがとうを送った日時・担当者のポイント）を比べない。
/// 手元で出した値はサーバーの値と一致しないので、比べると途中の値を取りこぼしたときに外れなくなるため。
///
/// 応答が来ただけでは外さない。リスナーの値は、ほかの日の取り直しや同居人の変更でも届くため、
/// 応答の後に届いた値が、その操作の書き込みを含むとは限らないから。ただし、途中のスナップショットが
/// まとめて届いたり、最後の値が元の値と同じだったりすると、反映が届いたと見分けられないことがある。
/// そのまま出し続けると同居人の変更も見えなくなるので、応答から時間がたったら外してサーバーの値を正とする。
///
/// 同じ家事への前の変更が残っている間は、続けて積んだ変更の「呼んだ時点のサーバーの家事」を決めない。
/// 前の操作の分だけ変わったサーバーの値を、後の操作の反映と取り違えて外さないようにするため。
/// 前の変更が外れたときのサーバーの値を、後の変更の基準にする。
///
/// 足す家事（もう一度やる）はサーバーが作る家事のIDが分からないので、同じ日・同じ名前の家事の件数で反映を見る。
/// 呼んだ時点の件数に、先に呼んでまだ反映されていない同じ名前の家事の追加（もう一度やる・未登録の家事の登録）を足し、
/// その件数に届いたら反映が届いたとみなす。いくつかの操作の反映が1つのスナップショットにまとめて届いても、外し漏れないようにするため。
struct HouseworkPendingChanges: Equatable {

    /// 変更を積んだ操作を見分ける番号
    typealias OperationID = Int

    /// 操作で変えた後の家事の出し方
    enum Edit: Equatable {

        /// 一覧の家事（テンプレートから出している、まだ登録されていない家事を含む）を、この家事に置き換える
        case replacing([HouseworkItem])
        /// 新しい家事を足す（もう一度やる）
        ///
        /// サーバーは別のIDで作るので、同じ日に同じ名前の家事が増えたら反映が届いたとみなす
        case inserting(HouseworkItem)

    }

    private var changes: [Change] = []

    var isEmpty: Bool {
        changes.isEmpty
    }

}

// MARK: - 変更の出し入れ

extension HouseworkPendingChanges {

    /// 操作の変更を積む。関数を呼ぶ順番が来るまでは、反映が届いたかを見ない
    mutating func add(_ edit: Edit, for operationId: OperationID) {
        switch edit {
        case let .replacing(items):
            changes += items.map { Change(operationId: operationId, kind: .replacing, item: $0) }

        case let .inserting(item):
            changes.append(Change(operationId: operationId, kind: .inserting, item: item))
        }
    }

    /// 操作の関数を呼んだ
    mutating func markSent(_ operationId: OperationID, server: StoredAllHouseworkList) {
        for index in changes.indices where changes[index].operationId == operationId {
            changes[index].isSent = true
        }
        settle(with: server)
    }

    /// 操作が成功した
    ///
    /// サーバーが決める値（担当者のポイント）は、手元でもサーバーと同じ規則で出しているので、応答では置き換えない。
    /// 違っていても、反映がリスナーに届いたときにサーバーの値で置き換わる。
    /// - Parameter skippedIds: サーバーが何もしなかった家事のID。その家事の変更を外す
    mutating func markSucceeded(
        _ operationId: OperationID,
        server: StoredAllHouseworkList,
        skippedIds: Set<String> = []
    ) {
        changes.removeAll { $0.operationId == operationId && skippedIds.contains($0.item.id) }
        for index in changes.indices where changes[index].operationId == operationId {
            changes[index].isResponded = true
        }
        settle(with: server)
    }

    /// 成功の応答から時間がたっても反映が届いたと分からなかったので、その操作の変更を外してサーバーの値を出す
    ///
    /// 同じ家事への前の変更も外す。後の操作の反映が届いているなら、前の変更を出し続ける理由は無いため
    mutating func expire(_ operationId: OperationID, server: StoredAllHouseworkList) {
        let expiredKeys = changes.filter { $0.operationId == operationId && $0.kind == .replacing }.map(\.key)
        changes.removeAll { change in
            change.operationId == operationId
                || (change.operationId < operationId && change.kind == .replacing && expiredKeys.contains(change.key))
        }
        settle(with: server)
    }

    /// 操作が失敗した。その操作の変更だけを外す
    mutating func markFailed(_ operationId: OperationID, server: StoredAllHouseworkList) {
        changes.removeAll { $0.operationId == operationId }
        settle(with: server)
    }

    /// リスナーでサーバーの家事が届いた
    mutating func receive(_ server: StoredAllHouseworkList) {
        for index in changes.indices where changes[index].isResponded {
            changes[index].hasReceivedAfterResponse = true
        }
        settle(with: server)
    }

    /// 手元で足しただけで、まだサーバーに無い家事か（もう一度やるの仮のID）
    func isInsertedLocally(_ item: HouseworkItem) -> Bool {
        changes.contains { $0.kind == .inserting && $0.item.id == item.id }
    }

    /// サーバーの家事に変更を重ねる
    ///
    /// 置き換える家事はサーバーの並びの位置のまま、一覧に無い家事はその日の後ろに足す。
    /// サーバーも作った順に並べるので、反映が届いても行が動かない。
    func applied(to server: StoredAllHouseworkList) -> StoredAllHouseworkList {
        guard !changes.isEmpty else { return server }

        var days = server.value
        for change in changes {
            let dayIndex = days.firstIndex { $0.metaData.indexedDate == change.item.indexedDate } ?? {
                days.append(.init(items: [], metaData: .init(indexedDate: change.item.indexedDate)))
                return days.endIndex - 1
            }()
            var items = days[dayIndex].items
            if change.kind == .replacing, let index = items.firstIndex(where: { $0.id == change.item.id }) {
                items[index] = change.item
            } else {
                items.append(change.item)
            }
            days[dayIndex] = .init(items: items, metaData: days[dayIndex].metaData)
        }
        return .init(value: days)
    }

}

// MARK: - 反映が届いたかの判定

private extension HouseworkPendingChanges {

    /// 反映が届いた変更を外し、呼んだ変更の基準を決める
    ///
    /// 外すと同じ家事の後の変更が基準を決められるようになり、決めた基準ですぐ外れることもあるので、
    /// 外れるものも基準を決めるものも無くなるまで繰り返す。先に外すのは、反映が届いた前の変更を、
    /// 後の足す家事の見込みの件数に数えないようにするため
    mutating func settle(with server: StoredAllHouseworkList) {
        while true {
            let count = changes.count
            removeSettled(in: server)
            let hasCaptured = captureBaselines(from: server)
            guard changes.count != count || hasCaptured else { return }
        }
    }

    /// 反映が届いた変更を外す
    ///
    /// 同じ家事への後の変更が外れるなら、前の変更もまとめて外す。続けて操作した途中の値が届かず、
    /// 最後の値だけが届いたとき（「やらない」→「未完了に戻す」で、元と同じ値に戻ったなど）、前の変更は
    /// 基準から変わったと分からないまま残ってしまうため
    mutating func removeSettled(in server: StoredAllHouseworkList) {
        let settledIndices = changes.indices.filter { changes[$0].isSettled(in: server) }
        let removedIndices = Set(changes.indices.filter { index in
            settledIndices.contains { settled in
                settled == index
                    || (index < settled && changes[index].kind == .replacing
                        && changes[settled].kind == .replacing && changes[index].key == changes[settled].key)
            }
        })
        changes = changes.indices.filter { !removedIndices.contains($0) }.map { changes[$0] }
    }

    /// 呼んだ変更のうち、同じ家事への前の変更が残っていないものに、今のサーバーの家事を基準として持たせる
    /// - Returns: 基準を決めた変更があったか
    mutating func captureBaselines(from server: StoredAllHouseworkList) -> Bool {
        var hasCaptured = false
        for index in changes.indices where changes[index].isSent && changes[index].baseline == nil {
            let change = changes[index]
            let earlier = changes[..<index]
            switch change.kind {
            case .replacing:
                guard !earlier.contains(where: { $0.kind == .replacing && $0.key == change.key }) else { continue }

                changes[index].baseline = .item(server.item(change.item))
                hasCaptured = true

            case .inserting:
                // 未登録の家事に完了・手伝った人の追加と続けても、サーバーが作るのはその家事の1件なので、IDごとに数える
                let additions = earlier.filter { $0.addsSameTitleItem(as: change, in: server) }
                let pendingAdditions = additions.count { $0.kind == .inserting }
                    + Set(additions.filter { $0.kind == .replacing }.map(\.item.id)).count
                changes[index].baseline = .sameTitleItems(
                    existingIds: server.sameTitleIds(of: change.item),
                    expectedAdditions: pendingAdditions + 1
                )
                hasCaptured = true
            }
        }
        return hasCaptured
    }

}

// MARK: - 型

private extension HouseworkPendingChanges {

    struct Change: Equatable {

        let operationId: OperationID
        let kind: Kind
        /// 画面に出す家事
        var item: HouseworkItem
        /// 関数を呼んだか
        var isSent = false
        /// 成功の応答が来たか
        var isResponded = false
        /// 成功の応答の後に、リスナーから値が届いたか
        var hasReceivedAfterResponse = false
        /// 反映が届いたかを比べる、サーバーの家事。呼ぶ前と、同じ家事への前の変更が残っている間は`nil`
        var baseline: Baseline?

        var key: Key {
            .init(indexedDate: item.indexedDate, id: item.id)
        }

        /// 外してサーバーの値を出してよいか
        ///
        /// 基準を決めた（関数を呼んだ）後に、置き換える家事はサーバーの家事が基準から変わったか、楽観的に出した値と
        /// 同じ内容になったら、足す家事は呼んだ時点に無かった同じ名前の家事が見込んだ件数届いたら外す
        func isSettled(in server: StoredAllHouseworkList) -> Bool {
            switch baseline {
            case nil:
                // 同じ家事への前の変更を待って基準を決めていなくても、成功の応答の後にリスナーから届いた値が
                // 楽観的な値と同じなら外す。応答の前や、応答の時点で持っていた値は、前の操作の反映を待つ前の古い値のことがある
                hasReceivedAfterResponse && kind == .replacing && server.item(item)?.hasSameContent(as: item) == true

            case let .item(serverItem):
                server.item(item) != serverItem || server.item(item)?.hasSameContent(as: item) == true

            case let .sameTitleItems(existingIds, expectedAdditions):
                // 同じ名前の家事が別の日へまわされて減ることもあるので、件数ではなく、呼んだ時点に無かった家事を数える
                server.sameTitleIds(of: item).subtracting(existingIds).count >= expectedAdditions
            }
        }

        /// 反映が届くと、`other`と同じ日・同じ名前の家事がサーバーに1件増えるか
        ///
        /// もう一度やるのほか、未登録の家事（テンプレートから出している家事）を完了・「やらない」にしても、
        /// サーバーがその名前の家事を作るので増える
        func addsSameTitleItem(as other: Change, in server: StoredAllHouseworkList) -> Bool {
            guard item.indexedDate == other.item.indexedDate, item.title == other.item.title else { return false }

            return kind == .inserting || server.item(item) == nil
        }

    }

    struct Key: Equatable {

        let indexedDate: HouseworkIndexedDate
        let id: String

    }

    enum Kind: Equatable {

        case replacing
        case inserting

    }

    /// 反映が届いたかを比べる、サーバーの家事の様子
    enum Baseline: Equatable {

        /// 置き換える家事。一覧に無い（まだ登録されていない）なら`nil`
        case item(HouseworkItem?)
        /// その日の同じ名前の家事のうち、`existingIds`（呼んだ時点にあった家事）に無い家事が
        /// `expectedAdditions`件届いたら、反映が届いたとみなす
        case sameTitleItems(existingIds: Set<String>, expectedAdditions: Int)

    }

}

private extension HouseworkItem {

    /// 操作で決めた内容が同じか。サーバーが決める値（完了日時・作成日時・ありがとうを送った日時・担当者のポイント）は比べない
    func hasSameContent(as other: HouseworkItem) -> Bool {
        id == other.id && indexedDate == other.indexedDate && title == other.title && point == other.point
            && state == other.state && effort == other.effort
            && executors.map(\.userId) == other.executors.map(\.userId)
            && executors.map(\.percentage) == other.executors.map(\.percentage)
            && thanks.mapValues(\.comment) == other.thanks.mapValues(\.comment)
            && templateHouseworkItemId == other.templateHouseworkItemId && memo == other.memo
            && postponedFrom == other.postponedFrom && postponedTo == other.postponedTo
            && images == other.images && request == other.request
    }

}

private extension StoredAllHouseworkList {

    /// その日の、同じ名前の家事のID
    func sameTitleIds(of item: HouseworkItem) -> Set<String> {
        let day = value.first { $0.metaData.indexedDate == item.indexedDate }
        return Set(day?.items.filter { $0.title == item.title }.map(\.id) ?? [])
    }

}

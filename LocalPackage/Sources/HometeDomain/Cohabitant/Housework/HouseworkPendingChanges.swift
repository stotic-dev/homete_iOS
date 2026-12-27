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
/// - 成功の応答の後に、リスナーの値が届いた。サーバーは書き込んでから応答を返すので、応答の後に届く値はその書き込みを含む。
///   書き込んでも値が変わらなかった家事（同じ担当者で手伝った人を保存したなど）は、ここで外れる
///
/// 同じ家事への前の変更が残っている間は、続けて積んだ変更の「呼んだ時点のサーバーの家事」を決めない。
/// 前の操作の分だけ変わったサーバーの値を、後の操作の反映と取り違えて外さないようにするため。
/// 前の変更が外れたときのサーバーの値を、後の変更の基準にする。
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
    /// 違っていても、応答の後に届くリスナーの値で置き換わる。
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

    /// 操作が失敗した。その操作の変更だけを外す
    mutating func markFailed(_ operationId: OperationID, server: StoredAllHouseworkList) {
        changes.removeAll { $0.operationId == operationId }
        settle(with: server)
    }

    /// リスナーでサーバーの家事が届いた
    mutating func receive(_ server: StoredAllHouseworkList) {
        changes.removeAll(where: \.isResponded)
        settle(with: server)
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

    /// 呼んだ変更の基準を決め、反映が届いた変更を外す
    ///
    /// 外すと、同じ家事の後の変更が基準を決められるようになるので、外れるものが無くなるまで繰り返す
    mutating func settle(with server: StoredAllHouseworkList) {
        while true {
            captureBaselines(from: server)
            let count = changes.count
            changes.removeAll { change in
                change.baseline.map { $0 != Baseline(of: change, in: server) } ?? false
            }
            guard changes.count != count else { return }
        }
    }

    /// 呼んだ変更のうち、同じ家事への前の変更が残っていないものに、今のサーバーの家事を基準として持たせる
    mutating func captureBaselines(from server: StoredAllHouseworkList) {
        for index in changes.indices where changes[index].isSent && changes[index].baseline == nil {
            let target = changes[index].target
            guard !changes[..<index].contains(where: { $0.target == target }) else { continue }

            changes[index].baseline = Baseline(of: changes[index], in: server)
        }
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
        /// 反映が届いたかを比べる、サーバーの家事。呼ぶ前と、同じ家事への前の変更が残っている間は`nil`
        var baseline: Baseline?

        var key: Key {
            Key(item)
        }

        /// 前の変更と同じものを変えているかを見る単位
        var target: Target {
            switch kind {
            case .replacing:
                .item(key)

            case .inserting:
                .sameTitle(item.indexedDate, item.title)
            }
        }

    }

    enum Kind: Equatable {

        case replacing
        case inserting

    }

    struct Key: Hashable {

        let indexedDate: HouseworkIndexedDate
        let id: String

        init(_ item: HouseworkItem) {
            indexedDate = item.indexedDate
            id = item.id
        }

    }

    enum Target: Hashable {

        /// 置き換える家事
        case item(Key)
        /// 足す家事と同じ日・同じ名前の家事（サーバーが作る家事のIDは分からないため）
        case sameTitle(HouseworkIndexedDate, String)

    }

    /// 反映が届いたかを比べる、サーバーの家事の様子
    enum Baseline: Equatable {

        /// 置き換える家事。一覧に無い（まだ登録されていない）なら`nil`
        case item(HouseworkItem?)
        /// その日の、同じ名前の家事の件数
        case sameTitleCount(Int)

        init(of change: Change, in server: StoredAllHouseworkList) {
            switch change.kind {
            case .replacing:
                self = .item(server.item(change.item))

            case .inserting:
                let day = server.value.first { $0.metaData.indexedDate == change.item.indexedDate }
                self = .sameTitleCount(day?.items.count { $0.title == change.item.title } ?? 0)
            }
        }

    }

}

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
/// - 関数を呼んだ後に、サーバーの家事が楽観的に出した値と同じになった（書き込んでも値が変わらない操作を含む）
///
/// 応答が来ただけでは外さない。リスナーの値は、ほかの日の取り直しや同居人の変更でも届くため、
/// 応答の後に届いた値が、その操作の書き込みを含むとは限らないから。
///
/// 同じ家事（足す家事なら、同じ日・同じ名前の家事）への前の変更が残っている間は、続けて積んだ変更の
/// 「呼んだ時点のサーバーの家事」を決めない。前の操作の分だけ変わったサーバーの値を、後の操作の反映と取り違えて外さないようにするため。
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
    /// 違っていても、反映がリスナーに届いたときにサーバーの値で置き換わる。
    /// - Parameter skippedIds: サーバーが何もしなかった家事のID。その家事の変更を外す
    mutating func markSucceeded(
        _ operationId: OperationID,
        server: StoredAllHouseworkList,
        skippedIds: Set<String> = []
    ) {
        changes.removeAll { $0.operationId == operationId && skippedIds.contains($0.item.id) }
        settle(with: server)
    }

    /// 操作が失敗した。その操作の変更だけを外す
    mutating func markFailed(_ operationId: OperationID, server: StoredAllHouseworkList) {
        changes.removeAll { $0.operationId == operationId }
        settle(with: server)
    }

    /// リスナーでサーバーの家事が届いた
    mutating func receive(_ server: StoredAllHouseworkList) {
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
            changes.removeAll { $0.isSettled(in: server) }
            guard changes.count != count else { return }
        }
    }

    /// 呼んだ変更のうち、同じものへの前の変更が残っていないものに、今のサーバーの家事を基準として持たせる
    mutating func captureBaselines(from server: StoredAllHouseworkList) {
        for index in changes.indices where changes[index].isSent && changes[index].baseline == nil {
            let change = changes[index]
            guard !changes[..<index].contains(where: { $0.overlaps(change) }) else { continue }

            changes[index].baseline = Baseline(of: change, in: server)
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
        /// 反映が届いたかを比べる、サーバーの家事。呼ぶ前と、同じ家事への前の変更が残っている間は`nil`
        var baseline: Baseline?

        /// 外してサーバーの値を出してよいか
        ///
        /// 基準を決めた（関数を呼んだ）後に、サーバーの家事が基準から変わったか、楽観的に出した値と同じになったら外す
        func isSettled(in server: StoredAllHouseworkList) -> Bool {
            guard let baseline else { return false }
            if baseline != Baseline(of: self, in: server) {
                return true
            }
            return kind == .replacing && server.item(item) == item
        }

        /// 前の変更と同じものを変えているか
        ///
        /// 足す家事はサーバーが作る家事のIDが分からず、同じ日・同じ名前の件数で反映を見るので、
        /// 同じ日・同じ名前の家事への変更とも重なるとみなす（未登録の家事を完了にすると、その名前の件数が増えるため）
        func overlaps(_ other: Change) -> Bool {
            if kind == .replacing, other.kind == .replacing {
                return item.indexedDate == other.item.indexedDate && item.id == other.item.id
            }
            return item.indexedDate == other.item.indexedDate && item.title == other.item.title
        }

    }

    enum Kind: Equatable {

        case replacing
        case inserting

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

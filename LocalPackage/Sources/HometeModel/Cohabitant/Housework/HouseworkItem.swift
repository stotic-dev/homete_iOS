//
//  HouseworkItem.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/09/06.
//

import Foundation

public struct HouseworkItem: Identifiable, Equatable, Sendable, Hashable, Codable {

    public let id: String
    /// 家事の日付情報
    public let indexedDate: HouseworkIndexedDate
    /// 家事のタイトル
    public let title: String
    /// 家事ポイント（頑張り度で上乗せする前）
    public let point: Int
    /// 家事ステータス
    public let state: HouseworkState
    /// 担当者（完了していない家事では空）
    ///
    /// 担当者ごとのポイントは上乗せ後のポイント（`earnedPoint`）を配分したもので、合計は`point`ではなく
    /// `earnedPoint`と一致する。
    public let executors: [HouseworkExecutor]
    /// 頑張り度（完了していない家事では`.normal`）
    public let effort: HouseworkEffort
    /// 実行日時
    public let executedAt: Date?
    /// 紐づくテンプレートの家事ID
    public let templateHouseworkItemId: HouseworkTemplateItem.ItemId?
    /// 届いたありがとう（キーは送った人のユーザID）
    public let thanks: [String: HouseworkThanks]
    /// ドキュメントを作った日時。家事の並び順を固定するのに使う
    ///
    /// 作成日時の記録を始める前に作られた家事と、旧バージョンのアプリが上書きした家事は`nil`（ADR-0026）。
    public let createdAt: Date?
    /// メモ
    ///
    /// 一度もメモを書いていない家事は`nil`。書いたメモを消した家事は空のメモを持つ（ADR-0034）。
    public let memo: HouseworkMemo?
    /// まわす前の日付。別の日へまわした家事に付け、「10/29から」のラベルに使う
    ///
    /// 2回まわしたときは直前の日付にする。まわしていない家事は`nil`。
    public let postponedFrom: HouseworkIndexedDate?
    /// まわした先の日付。テンプレートの家事を別の日へまわしたときに、元の日に残す記録に付ける
    ///
    /// テンプレートの家事は仮想表示（ADR-0003）なので、元の日に記録を残さないとテンプレートからまた出てしまう。
    /// この記録は`notTodo`にして、画面には出さない。
    public let postponedTo: HouseworkIndexedDate?
    /// 添えた画像（並び順どおり）
    ///
    /// 一度も画像を添えていない家事は`nil`。添えた画像をすべて消した家事は空の配列を持つ（ADR-0067）。
    /// 旧バージョンのアプリによる上書きで参照が消えるのを、ルールで「一度持った`images`は残す」と検査するため、
    /// 空の配列と区別して持つ（`memo`と同じ考え方）。
    public let images: [HouseworkImage]? // swiftlint:disable:this discouraged_optional_collection
    /// 同居人へのお願い。お願いしていない家事・取り下げた家事は`nil`（ADR-0087）
    ///
    /// 完了・やらない・未完了に戻す・別の日へまわすでは消さずに残す。書くのはhomete_backendの関数だけ。
    public let request: HouseworkRequest?

    public init(
        id: String,
        indexedDate: HouseworkIndexedDate,
        title: String,
        point: Int,
        state: HouseworkState,
        executors: [HouseworkExecutor],
        effort: HouseworkEffort,
        executedAt: Date?,
        templateHouseworkItemId: HouseworkTemplateItem.ItemId?,
        thanks: [String: HouseworkThanks] = [:],
        createdAt: Date? = nil,
        memo: HouseworkMemo? = nil,
        postponedFrom: HouseworkIndexedDate? = nil,
        postponedTo: HouseworkIndexedDate? = nil,
        images: [HouseworkImage]? = nil, // swiftlint:disable:this discouraged_optional_collection
        request: HouseworkRequest? = nil
    ) {
        self.id = id
        self.indexedDate = indexedDate
        self.title = title
        self.point = point
        self.state = state
        self.executors = executors
        self.effort = effort
        self.executedAt = executedAt
        self.templateHouseworkItemId = templateHouseworkItemId
        self.thanks = thanks
        self.createdAt = createdAt
        self.memo = memo
        self.postponedFrom = postponedFrom
        self.postponedTo = postponedTo
        self.images = images
        self.request = request
    }

    /// 完了にする
    ///
    /// ありがとうは1回の完了に対して届くものなので、前の完了の記録は引き継がない。
    /// 未完了に戻した直後に、まだ完了表示のままだった同居人の端末からありがとうが書き込まれる
    /// こともあるため、未完了に戻すときだけでなく完了にするときにも消す。
    /// - Parameter executors: 担当者。ポイントは`effort`で上乗せした後のポイントを配分したもの
    public func updateCompleted(
        at now: Date,
        executors: [HouseworkExecutor],
        effort: HouseworkEffort
    ) -> Self {
        // 担当者のポイントの合計は、頑張り度で上乗せした後のポイントと一致させる（ADR-0024）。
        // 配分と頑張り度を別々に受け取るため、組み合わせを取り違えたときに開発中に気付けるようにする
        assert(
            executors.reduce(0) { $0 + $1.point } == effort.boostedPoint(point),
            "担当者のポイントの合計が、頑張り度で上乗せした後のポイントと一致しません"
        )
        return .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: .completed,
            executors: executors,
            effort: effort,
            executedAt: now,
            templateHouseworkItemId: templateHouseworkItemId,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// 完了済みの家事の担当者を入れ替える（手伝った人の追加）
    ///
    /// 完了日時・頑張り度・ありがとう・作成日時・メモは変えず、担当者とポイントの配分だけを更新する。
    /// メモを引き継がないと、`setData(merge: false)`の上書きでメモが消える更新になり、
    /// それを拒否するFirestoreルール（`keepsMemo`）に弾かれて保存自体ができない（ADR-0034）。
    /// 完了していない家事は担当者を持たないため、そのまま返す。画面を開いている間に同居人が
    /// 未完了へ戻した場合に、担当者だけが付いた未完了の家事を作らないようにする。
    /// - Parameter executors: 入れ替える担当者。ポイントの合計は入れ替える前の`earnedPoint`と一致させる
    public func updateExecutors(_ executors: [HouseworkExecutor]) -> Self {
        guard state == .completed else { return self }

        // 手伝った人を足しても家事の合計ポイントは変えないため、入れ替える前の合計と一致することを
        // 開発中に気付けるようにする（`updateCompleted`と同じ考え方）
        assert(
            executors.reduce(0) { $0 + $1.point } == earnedPoint,
            "担当者のポイントの合計が、入れ替える前の合計ポイントと一致しません"
        )
        return .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// ありがとうを記録した家事にする
    ///
    /// 関数の応答を待たずに、サーバーが書くありがとうを画面に先に出すのに使う。記録する条件はサーバーと同じで、
    /// 完了済みで、担当者に送る人以外がいるときだけ記録する。送ったことがあればコメントだけを変え、
    /// 最初に送った日時は変えない。
    /// - Returns: 記録しない（完了していない・担当者が送る人だけ・送った家事にコメントなしで送り直した）ときは`nil`
    public func recordingThanks(from senderId: String, comment: String?, at now: Date) -> Self? {
        guard state == .completed, executors.contains(where: { $0.userId != senderId }) else { return nil }

        let sentThanks = thanks[senderId]
        guard sentThanks == nil || comment != nil else { return nil }

        var updatedThanks = thanks
        updatedThanks[senderId] = HouseworkThanks(comment: comment, sentAt: sentThanks?.sentAt ?? now)
        return .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: updatedThanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// 同じ家事をもう一度やったものとして、完了済みの別の家事を作る
    ///
    /// 元の家事の完了記録は残したまま、実施した回数分のポイントを積めるように別IDの家事として作る。
    /// テンプレートIDは、その日にテンプレートから生成された1件の家事であることを表すため引き継がない。
    /// 頑張り度を選ぶ画面を通らないため、頑張り度は「ふつう」にする。
    /// 画像は引き継がない。Storageの実体は家事ごとのフォルダに置き、家事が消えたらフォルダごと消すため、
    /// 別の家事から同じ実体を指すと、元の家事が消えたときに画像が見られなくなる（ADR-0067）。
    public func makeRedone(id: String, at now: Date, executor: String) -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: .completed,
            executorId: executor,
            executedAt: now,
            templateHouseworkItemId: nil,
            createdAt: now,
            memo: memo
        )
    }

    /// 未完了に戻す
    ///
    /// 完了を取り消すので、その完了に届いたありがとうの記録も消す。
    public func updateIncomplete() -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: .incomplete,
            executors: [],
            effort: .normal,
            executedAt: nil,
            templateHouseworkItemId: templateHouseworkItemId,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    public func updateNotTodo() -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: .notTodo,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// 新しくドキュメントを作る家事に、作成日時を付ける
    public func updateCreatedAt(_ now: Date) -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: now,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// 画像を追加できるか。完了済み・「やらない」の家事の画像は閲覧と削除のみ（メモと同じ）
    public var canAddImages: Bool {
        state == .incomplete
    }

    /// メモを編集できるか。完了済み・「やらない」の家事のメモは閲覧のみ
    public var canEditMemo: Bool {
        state == .incomplete
    }

    /// メモを更新する
    /// - Throws: 未完了ではない家事は`HouseworkMemoError.notEditable`、
    ///           文字数・項目数がプランの上限を超えている場合は`HouseworkMemoError.limitExceeded`
    public func updateMemo(_ memo: HouseworkMemo, limitPolicy: HouseworkMemoLimitPolicy) throws -> Self {
        guard canEditMemo else { throw HouseworkMemoError.notEditable }
        try limitPolicy.validate(memo, original: self.memo)
        return .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// 画像を添える
    /// - Parameters:
    ///   - newImages: 添える画像。今ある画像の後ろに並べる
    ///   - policy: 判定に使う、操作している本人のプラン
    /// - Throws: 未完了ではない家事は`HouseworkImageError.notEditable`、
    ///           無料プランなら`HouseworkImageError.premiumRequired`、枚数を超えるなら`HouseworkImageError.limitExceeded`
    public func addingImages(_ newImages: [HouseworkImage], policy: HouseworkImagePolicy) throws -> Self {
        guard canAddImages else { throw HouseworkImageError.notEditable }
        try policy.validateAdding(count: newImages.count, currentCount: images?.count ?? 0)
        return replacingImages((images ?? []) + newImages)
    }

    /// 画像を1枚消す
    ///
    /// 家事の状態に関係なく消せる。写真を残したくない人が、完了した後でも消せるようにするため。
    /// すべて消しても`images`は空の配列として残す（ADR-0067）。
    /// - Parameters:
    ///   - imageId: 消す画像のID
    ///   - policy: 判定に使う、操作している本人のプラン
    ///   - userId: 操作している本人のユーザーID
    /// - Throws: 自分が追加した画像ではなく、プレミアムプランでもないなら`HouseworkImageError.notDeletable`
    public func removingImage(
        _ imageId: HouseworkImage.ID,
        policy: HouseworkImagePolicy,
        userId: String
    ) throws -> Self {
        guard let images, let image = images.first(where: { $0.id == imageId }) else { return self }
        guard policy.canDelete(image, userId: userId) else { throw HouseworkImageError.notDeletable }
        return replacingImages(images.filter { $0.id != imageId })
    }

}

private extension HouseworkItem {

    func replacingImages(_ images: [HouseworkImage]) -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

}

public extension HouseworkItem {

    /// 頑張り度で上乗せした後のポイント。表示にはこちらを使う
    ///
    /// 担当者がいる家事では、担当者のポイントの合計を返す。集計は`executors[].point`を足しているため、
    /// 表示も同じ値から求めて画面ごとに食い違わないようにする。`effort`から計算しないのは、
    /// 保存された`effort`が上乗せ後の配分と対応しなくなる場合があるため（ADR-0024）。
    /// - 旧バージョンのアプリが上書きして`effort`だけが消えた
    /// - 新しいアプリが保存した知らない頑張り度を「ふつう」として読んだ
    var earnedPoint: Int {
        guard !executors.isEmpty else { return effort.boostedPoint(point) }

        return executors.reduce(0) { $0 + $1.point }
    }

    /// 旧バージョンのアプリ向けに保存する実行者のユーザーID（1人目の担当者）
    var executorId: String? {
        executors.first?.userId
    }

    /// 担当者が1人（ポイントを満額配分）で、頑張り度が「ふつう」の家事を作る
    init(
        id: String,
        indexedDate: HouseworkIndexedDate,
        title: String,
        point: Int,
        state: HouseworkState,
        executorId: String?,
        executedAt: Date?,
        templateHouseworkItemId: HouseworkTemplateItem.ItemId?,
        thanks: [String: HouseworkThanks] = [:],
        createdAt: Date? = nil,
        memo: HouseworkMemo? = nil
    ) {
        self.init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executorId.map { [.solo(userId: $0, point: point)] } ?? [],
            effort: .normal,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo
        )
    }

}

// MARK: - 別の日へまわす

public extension HouseworkItem {

    /// 別の日へまわす（単発の家事）
    ///
    /// IDは変えずに日付だけを移すので、メモ・作成日時はそのまま引き継ぐ。
    /// 単発の家事はテンプレートから出ることがないため、元の日に記録を残さなくてよい。
    /// - Parameter metaData: まわす先の日付
    func postponed(to metaData: DailyHouseworkMetaData) -> Self {
        .init(
            id: id,
            indexedDate: metaData.indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: indexedDate,
            postponedTo: nil,
            images: images,
            request: request
        )
    }

    /// テンプレートの家事を別の日へまわしたときに、元の日に残す記録にする
    ///
    /// テンプレートの家事は、その日に同じテンプレートIDの記録が無いと仮想表示で出てしまう（ADR-0003）。
    /// 「やらない」にして`postponedTo`を付け、テンプレートからは出さず、画面にも出さない記録として残す。
    /// お願い（`request`）は外す。まわす先の家事へ引き継ぐため（ADR-0087）。
    func markedAsPostponed(to destination: HouseworkIndexedDate) -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: .notTodo,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: destination,
            images: images,
            request: nil
        )
    }

    /// テンプレートの家事を別の日へまわすときに、まわす先に作る単発の家事
    ///
    /// テンプレートIDは、その日にテンプレートから生成された1件の家事であることを表すため引き継がない
    /// （`makeRedone`と同じ考え方）。メモは引き継ぐ。画像は`makeRedone`と同じ理由で引き継がず、元の日の記録に残る。
    /// お願い（`request`）は引き継ぐ。お願いは別の日へまわしても残すため（ADR-0087）。
    /// - Parameters:
    ///   - metaData: まわす先の日付
    ///   - now: 作成日時
    func makePostponedCopy(id: String, to metaData: DailyHouseworkMetaData, at now: Date) -> Self {
        .init(
            id: id,
            indexedDate: metaData.indexedDate,
            title: title,
            point: point,
            state: .incomplete,
            executors: [],
            effort: .normal,
            executedAt: nil,
            templateHouseworkItemId: nil,
            createdAt: now,
            memo: memo,
            postponedFrom: indexedDate,
            postponedTo: nil,
            request: request
        )
    }

    /// テンプレートの家事をまわす先の同じテンプレートの家事にまとめるときに、まとめた先へお願いを引き継ぐ
    ///
    /// まとめた先はテンプレートから出している未登録の家事なので、作成日時を付けて新しいドキュメントとして作る。
    /// - Parameters:
    ///   - request: 引き継ぐお願い
    ///   - now: 作成日時
    func carryingRequest(_ request: HouseworkRequest, at now: Date) -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: now,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// 別の日へまわしたテンプレートの家事の、元の日に残した記録か。画面には出さない
    var isPostponedRecord: Bool {
        postponedTo != nil
    }

}

// MARK: - Codable

public extension HouseworkItem {

    /// アプリが既存の家事を書き換えるときに書くフィールドの名前
    ///
    /// 家事のドキュメントは、ここに無いフィールド（`expiredAt`）を残したまま、ここにあるフィールドだけを上書きする。
    /// 値が無くてエンコードされなかったフィールドは、書き込むときに消す（`executedAt`を未完了で消すときなど）。
    /// 画像の参照（`images`）は含めない。手元の古い記録から家事を書き換えたときに、同居人が足した・消した画像の参照を
    /// 古い内容に戻さないため。画像の参照は配列への追記・取り除きだけで書く（ADR-0067）。
    /// お願い（`request`）も含めない。homete_backendの関数だけが書くもので、手元の古い記録で同居人がしたお願い・取り下げを
    /// 巻き戻さないため（ADR-0087）。
    static var writtenFieldNames: [String] {
        CodingKeys.allCases.filter { $0 != .images && $0 != .request }.map(\.stringValue)
    }

    /// 家事のドキュメントを新しく作るときに書くフィールドの名前（画像の参照を含む）
    ///
    /// お願い（`request`）は含めない。お願いは通知と一緒にhomete_backendの関数が書く（ADR-0087）。
    static var creationFieldNames: [String] {
        CodingKeys.allCases.filter { $0 != .request }.map(\.stringValue)
    }

    /// テンプレートの家事を別の日へまわすときに書くフィールドの名前（`writtenFieldNames`にお願いを足したもの）
    ///
    /// まわす先に新しく作る家事へお願いを引き継ぎ、元の日に残す記録からはお願いを消すために、お願いも書く。
    /// Firestoreのルールは、作成時にお願いを書くことと、更新でお願いを消すことを許す（ADR-0087）。
    static var templatePostponeFieldNames: [String] {
        CodingKeys.allCases.filter { $0 != .images }.map(\.stringValue)
    }

    internal enum CodingKeys: String, CodingKey, CaseIterable {

        case id
        case indexedDate
        case title
        case point
        case state
        case executors
        case effort
        case executorId
        case executedAt
        case templateHouseworkItemId
        case thanks
        case createdAt
        case memo
        case postponedFrom
        case postponedTo
        case images
        case request

    }

    /// 担当者を複数持てるようにする前・頑張り度を選べるようにする前のドキュメントも読めるようにするデコード
    ///
    /// `executors`が無いドキュメント（旧バージョンのアプリが書いたもの）は、`executorId`の人に
    /// ポイントを満額配分したものとして読む。旧アプリは`setData(merge: false)`で全体を上書きするため、
    /// 新しいアプリが書いた家事でも、旧アプリが更新すると`executors`が消える（ADR-0023）。
    /// `effort`が無いドキュメントも同じ理由で起こり得るため、「ふつう」として読む（ADR-0024）。
    /// ありがとうの記録が導入される前に保存された家事は`thanks`を持たないため、無ければ空として読む（ADR-0025）。
    /// 作成日時の記録を始める前に保存された家事は`createdAt`を持たないため、`nil`として読む（ADR-0026）。
    /// メモを一度も書いていない家事は`memo`を持たないため、`nil`として読む（ADR-0034）。
    /// 別の日へまわしていない家事は`postponedFrom`・`postponedTo`を持たないため、`nil`として読む。
    /// 画像を一度も添えていない家事は`images`を持たないため、`nil`として読む（ADR-0067）。
    /// お願いしていない家事は`request`を持たないため、`nil`として読む（ADR-0087）。
    /// 保持期限（`expiredAt`）はCloud Functionsだけが書くフィールドで、アプリでは読まない。
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let point = try container.decode(Int.self, forKey: .point)
        let executors = try container.decodeIfPresent([HouseworkExecutor].self, forKey: .executors)
        let legacyExecutorId = try container.decodeIfPresent(String.self, forKey: .executorId)

        try self.init(
            id: container.decode(String.self, forKey: .id),
            indexedDate: container.decode(HouseworkIndexedDate.self, forKey: .indexedDate),
            title: container.decode(String.self, forKey: .title),
            point: point,
            state: container.decode(HouseworkState.self, forKey: .state),
            executors: executors ?? legacyExecutorId.map { [.solo(userId: $0, point: point)] } ?? [],
            effort: container.decodeIfPresent(HouseworkEffort.self, forKey: .effort) ?? .normal,
            executedAt: container.decodeIfPresent(Date.self, forKey: .executedAt),
            templateHouseworkItemId: container.decodeIfPresent(
                HouseworkTemplateItem.ItemId.self,
                forKey: .templateHouseworkItemId
            ),
            thanks: container.decodeIfPresent([String: HouseworkThanks].self, forKey: .thanks) ?? [:],
            createdAt: container.decodeIfPresent(Date.self, forKey: .createdAt),
            memo: container.decodeIfPresent(HouseworkMemo.self, forKey: .memo),
            postponedFrom: container.decodeIfPresent(HouseworkIndexedDate.self, forKey: .postponedFrom),
            postponedTo: container.decodeIfPresent(HouseworkIndexedDate.self, forKey: .postponedTo),
            images: container.decodeIfPresent([HouseworkImage].self, forKey: .images),
            request: container.decodeIfPresent(HouseworkRequest.self, forKey: .request)
        )
    }

    /// 旧バージョンのアプリが実行者を読めるよう、`executorId`に1人目の担当者も書く
    ///
    /// 保持期限（`expiredAt`）は書かない。家事の作成時にトリガーが付け、プランやメンバーが変わると
    /// Cloud Functionsが計算し直すため、アプリから書くとFirestoreルールで拒否される。
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(indexedDate, forKey: .indexedDate)
        try container.encode(title, forKey: .title)
        try container.encode(point, forKey: .point)
        try container.encode(state, forKey: .state)
        try container.encode(executors, forKey: .executors)
        try container.encode(effort, forKey: .effort)
        try container.encodeIfPresent(executorId, forKey: .executorId)
        try container.encodeIfPresent(executedAt, forKey: .executedAt)
        try container.encodeIfPresent(templateHouseworkItemId, forKey: .templateHouseworkItemId)
        try container.encode(thanks, forKey: .thanks)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(memo, forKey: .memo)
        try container.encodeIfPresent(postponedFrom, forKey: .postponedFrom)
        try container.encodeIfPresent(postponedTo, forKey: .postponedTo)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encodeIfPresent(request, forKey: .request)
    }

}

public extension HouseworkItem {

    init(
        id: String,
        title: String,
        point: Int,
        metaData: DailyHouseworkMetaData,
        state: HouseworkState = .incomplete,
        executorId: String? = nil,
        executedAt: Date? = nil,
        templateHouseworkItemId: HouseworkTemplateItem.ItemId? = nil,
        thanks: [String: HouseworkThanks] = [:],
        memo: HouseworkMemo? = nil
    ) {
        self.init(
            id: id,
            indexedDate: metaData.indexedDate,
            title: title,
            point: point,
            state: state,
            executorId: executorId,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            memo: memo
        )
    }

}

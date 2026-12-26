//
//  FirestoreService.swift
//

import FirebaseFirestore
import HometeDomain

public final actor FirestoreService {

    public static let shared = FirestoreService()
    private let firestore = Firestore.firestore()
    private var listeners: [String: any FirestoreListenerStorerable] = [:]

    public func fetch<T: Decodable>(predicate: (Firestore) -> Query) async throws -> [T] {
        try await predicate(firestore)
            .getDocuments()
            .documents
            .map { try $0.data(as: T.self) }
    }

    /// クエリに一致するドキュメントを1件ずつデコードし、デコードできないものは飛ばして返す
    ///
    /// `fetch`は1件でもデコードに失敗すると全体が失敗する。別バージョンのアプリが書いた形式の違うドキュメントや
    /// 壊れたドキュメントが混ざっても、ほかのドキュメントまで読めなくならないようにしたいときに使う。
    /// SnapshotListener（`addSnapshotListener`）と同じ扱いにそろえる。
    public func fetchSkippingUndecodable<T: Decodable>(predicate: (Firestore) -> Query) async throws -> [T] {
        try await predicate(firestore)
            .getDocuments()
            .documents
            .compactMapSkippingFailures(
                transform: { try $0.data(as: T.self) },
                onFailure: { document, error in
                    print("skipped undecodable document(path: \(document.reference.path)): \(error)")
                }
            )
    }

    public func fetch<T: Decodable & Sendable>(predicate: (Firestore) -> DocumentReference) async throws -> T {
        try await predicate(firestore).getDocument(as: T.self)
    }

    /// ドキュメントを作成または上書きする
    /// - Note: サーバーへの書き込み完了まで待つ。待たない`setData`はローカルキューに積んだ時点で成功扱いになり、
    ///         セキュリティルールで拒否されても呼び出し元に伝わらない
    ///         （アカウント登録が完了したように見えてFirestoreには何も無い、という状態を作る）
    public func insertOrUpdate(data: some Encodable, predicate: (Firestore) -> DocumentReference) async throws {
        // `setData(from:)`にはasync版が無く、completion付きの同期版に解決されてしまうため、
        // エンコードしてから辞書版のasync `setData`を呼ぶ
        let encoded = try Firestore.Encoder().encode(data)
        try await predicate(firestore).setData(encoded, merge: false)
    }

    /// ドキュメントを作成するか、`fieldNames`のフィールドだけを上書きする
    ///
    /// `fieldNames`に無いフィールドには触れない。Cloud Functionsだけが書くフィールドを残したまま、
    /// アプリが持つフィールドを全体の上書きと同じように書き換えたいときに使う。
    /// `fieldNames`にあってエンコードした値に無いフィールド（`nil`の値）は消す。
    /// - Note: `merge: true`は入れ子のマップまで合わせるため、マップから消したキー（ありがとうなど）が残ってしまう。
    ///         `mergeFields`ならフィールドの値を丸ごと置き換える
    public func insertOrUpdate(
        data: some Encodable,
        fieldNames: [String],
        predicate: (Firestore) -> DocumentReference
    ) async throws {
        let encoded = try Self.encode(data, replacing: fieldNames)
        try await predicate(firestore).setData(encoded, mergeFields: fieldNames)
    }

    /// 1つのフィールドに書く値をエンコードする
    ///
    /// `Firestore.Encoder`はマップになる値しかエンコードできず、文字列・数値などを渡すと
    /// `Top-level String is not allowed`で失敗する。1つのキーのマップに包んでエンコードし、値だけを取り出す
    private static func encodeFieldValue(_ value: some Encodable) throws -> Any {
        let wrapped = try Firestore.Encoder().encode([fieldValueKey: value])
        return wrapped[fieldValueKey] ?? NSNull()
    }

    private static let fieldValueKey = "value"

    /// 既存ドキュメントの1つのフィールドだけを更新する
    ///
    /// ドキュメント全体を上書きしないので、同じドキュメントの別のフィールドを同時に書き換える
    /// ほかの端末の変更を消さない。
    /// - Parameter fieldPath: ドット区切りで入れ子のフィールドも指定できる（例: `thanks.<userId>`）
    public func update(
        fieldPath: String,
        value: some Encodable & Sendable,
        predicate: (Firestore) -> DocumentReference
    ) async throws {
        let encoded = try Self.encodeFieldValue(value)
        try await predicate(firestore).updateData([fieldPath: encoded])
    }

    /// 既存ドキュメントの配列のフィールドに、要素を追記する（すでに同じ要素があれば足さない）
    ///
    /// 配列ごと書き換えないので、ほかの端末が同時に足した要素を消さない。フィールドが無ければ作る。
    public func arrayUnion(
        fieldPath: String,
        elements: [some Encodable & Sendable],
        predicate: (Firestore) -> DocumentReference
    ) async throws {
        let encoded = try elements.map { try Firestore.Encoder().encode($0) }
        try await predicate(firestore).updateData([fieldPath: FieldValue.arrayUnion(encoded)])
    }

    /// 既存ドキュメントの配列のフィールドから、要素を取り除く（ほかの要素には触れない）
    ///
    /// すべての要素を取り除いても、フィールドは空の配列として残る。
    public func arrayRemove(
        fieldPath: String,
        elements: [some Encodable & Sendable],
        predicate: (Firestore) -> DocumentReference
    ) async throws {
        let encoded = try elements.map { try Firestore.Encoder().encode($0) }
        try await predicate(firestore).updateData([fieldPath: FieldValue.arrayRemove(encoded)])
    }

    /// ドキュメントが無ければ`fieldNames`のフィールドで作り、あれば配列のフィールドに要素を追記するだけにする
    ///
    /// 有無の確認と書き込みを1つのトランザクションで行うので、確認した後にほかの端末が作ったドキュメントを上書きしない。
    /// - Note: トランザクションはサーバーで確かめるため、オフラインでは失敗する
    public func insertOrArrayUnion(
        data: some Encodable,
        fieldNames: [String],
        arrayFieldPath: String,
        elements: [some Encodable & Sendable],
        predicate: (Firestore) -> DocumentReference
    ) async throws {
        let reference = predicate(firestore)
        let encodedData = try Self.encode(data, replacing: fieldNames)
        let encodedElements = try elements.map { try Firestore.Encoder().encode($0) }
        try await runTransaction { transaction in
            if try transaction.getDocument(reference).exists {
                transaction.updateData([arrayFieldPath: FieldValue.arrayUnion(encodedElements)], forDocument: reference)
            } else {
                transaction.setData(encodedData, forDocument: reference, mergeFields: fieldNames)
            }
        }
    }

    /// 複数のドキュメントをまとめて作成または上書きする（全件成功か全件失敗のどちらかになる）
    /// - Parameter reference: 書き込む値ごとのドキュメント参照
    public func batchInsertOrUpdate<T: Encodable & Sendable>(
        data: [T],
        reference: (Firestore, T) -> DocumentReference
    ) async throws {
        guard !data.isEmpty else { return }
        let batch = firestore.batch()
        for element in data {
            let encoded = try Firestore.Encoder().encode(element)
            batch.setData(encoded, forDocument: reference(firestore, element), merge: false)
        }
        try await batch.commit()
    }

    /// 複数のドキュメントをまとめて作成するか、`fieldNames`のフィールドだけを上書きする（全件成功か全件失敗のどちらかになる）
    ///
    /// フィールドの扱いは`insertOrUpdate(data:fieldNames:predicate:)`と同じ。
    /// - Parameter reference: 書き込む値ごとのドキュメント参照
    public func batchInsertOrUpdate<T: Encodable & Sendable>(
        data: [T],
        fieldNames: [String],
        reference: (Firestore, T) -> DocumentReference
    ) async throws {
        guard !data.isEmpty else { return }
        let batch = firestore.batch()
        for element in data {
            let encoded = try Self.encode(element, replacing: fieldNames)
            batch.setData(encoded, forDocument: reference(firestore, element), mergeFields: fieldNames)
        }
        try await batch.commit()
    }

    /// 複数の既存ドキュメントの同じフィールドを、同じ値でまとめて更新する（全件成功か全件失敗のどちらかになる）
    ///
    /// `update(fieldPath:value:predicate:)`と同じく、ドキュメントの別のフィールドには触れない。
    /// - Parameter fieldPath: ドット区切りで入れ子のフィールドも指定できる（例: `thanks.<userId>`）
    public func batchUpdate(
        fieldPath: String,
        value: some Encodable & Sendable,
        references: (Firestore) -> [DocumentReference]
    ) async throws {
        let targets = references(firestore)
        guard !targets.isEmpty else { return }
        let encoded = try Self.encodeFieldValue(value)
        let batch = firestore.batch()
        for reference in targets {
            batch.updateData([fieldPath: encoded], forDocument: reference)
        }
        try await batch.commit()
    }

    /// 複数のドキュメントへの書き込みをまとめてコミットし、サーバーに届くまで待つ（全件成功か全件失敗のどちらかになる）
    /// - Note: オフラインではサーバーに届くまで返らない。待ちきれない場面では呼び出し側で上限の時間を決める
    /// - Parameter writes: 書き込みを`WriteBatch`へ積む
    public func commitBatch(_ writes: (Firestore, WriteBatch) -> Void) async throws {
        let batch = firestore.batch()
        writes(firestore, batch)
        try await batch.commit()
    }

    /// 複数のドキュメントへの書き込みをまとめてコミットし、サーバーの応答を待たずに返す（全件成功か全件失敗のどちらかになる）
    ///
    /// 書き込みは端末内に積まれ、オフラインならつながったときに送られる。
    /// 結果を待つ必要がない書き込みで、オフライン時に呼び出し元を止めないために使う。失敗はログに出すだけ
    /// - Parameter writes: 書き込みを`WriteBatch`へ積む
    public func commitBatchWithoutWaitingForServer(_ writes: (Firestore, WriteBatch) -> Void) {
        let batch = firestore.batch()
        writes(firestore, batch)
        batch.commit { error in
            guard let error else { return }
            print("failed to commit batch: \(error)")
        }
    }

    public func delete(predicate: (Firestore) -> DocumentReference) async throws {
        try await predicate(firestore).delete()
    }

    public func addSnapshotListener<Output: Decodable>(
        id: String,
        predicate: (Firestore) -> Query
    ) -> AsyncThrowingStream<[Output], Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(
            of: [Output].self,
            bufferingPolicy: .bufferingNewest(10)
        )
        let listener = predicate(firestore)
            .addSnapshotListener { snapshots, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }

                guard let snapshots else { return }
                let convertedValues = snapshots.documents.compactMapSkippingFailures(
                    transform: { try $0.data(as: Output.self) },
                    onFailure: { document, error in
                        print("skipped undecodable document(path: \(document.reference.path)): \(error)")
                    }
                )
                continuation.yield(convertedValues)
            }

        listeners[id] = FirestoreListener(continuation: continuation, listener: listener)
        return stream
    }

    public func addSnapshotListener<Output: Decodable & Sendable>(
        id: String,
        predicate: (Firestore) -> DocumentReference
    ) -> AsyncThrowingStream<Output?, Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(
            of: Output?.self,
            bufferingPolicy: .bufferingNewest(10)
        )
        let listener = predicate(firestore)
            .addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }

                guard let snapshot, snapshot.exists else {
                    continuation.yield(nil)
                    return
                }
                let value = try? snapshot.data(as: Output.self)
                continuation.yield(value)
            }

        listeners[id] = FirestoreListener(continuation: continuation, listener: listener)
        return stream
    }

    public func removeSnapshotListener(id: String) {
        // 外したリスナーを残すと、IDを使い回さない呼び出し元（世代ごとにIDを変える家事の購読など）で溜まり続ける
        listeners.removeValue(forKey: id)?.remove()
    }

    /// クエリに一致するドキュメントをバッチ削除する
    public func deleteDocuments(predicate: (Firestore) -> Query) async throws {
        let documents = try await predicate(firestore).getDocuments().documents
        guard !documents.isEmpty else { return }
        let batch = firestore.batch()
        for document in documents {
            batch.deleteDocument(document.reference)
        }
        try await batch.commit()
    }

    /// Firestoreトランザクションを実行する（楽観的ロックに使用）
    public func runTransaction(_ updateBlock: @escaping (Transaction) throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            firestore.runTransaction { transaction, errorPointer -> Any? in
                do {
                    try updateBlock(transaction)
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            } completion: { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

}

private extension FirestoreService {

    /// `fieldNames`を上書きする書き込みの値を作る。値が無いフィールドは消す
    ///
    /// `mergeFields`に指定したフィールドがデータに無いとSDKがエラーにするため、消す指定で埋める。
    static func encode(_ data: some Encodable, replacing fieldNames: [String]) throws -> [String: Any] {
        var encoded = try Firestore.Encoder().encode(data)
        for fieldName in fieldNames where encoded[fieldName] == nil {
            encoded[fieldName] = FieldValue.delete()
        }
        return encoded
    }

}

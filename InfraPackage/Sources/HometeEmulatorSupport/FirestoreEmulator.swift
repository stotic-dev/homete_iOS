//
//  FirestoreEmulator.swift
//  InfraPackage
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Firestoreのエミュレーターに書き込むドキュメント
public struct EmulatorDocument: Equatable, Sendable {

    /// ルートからのパス（例: `Cohabitant/xxx/Houseworks/yyy`）
    public let path: String
    public let fields: [String: FirestoreValue]

    public init(path: String, fields: [String: FirestoreValue]) {
        self.path = path
        self.fields = fields
    }

    /// `Encodable`な値をフィールドにして作る（アプリの`Firestore.Encoder`と同じ形）
    public init(path: String, encoding value: some Encodable) throws {
        try self.init(path: path, fields: FirestoreValueEncoder().encodeFields(value))
    }

}

/// FirestoreのエミュレーターのREST API（管理者として呼び、セキュリティルールを飛ばす）
public struct FirestoreEmulator: Sendable {

    private let environment: EmulatorEnvironment
    private let client: EmulatorHTTPClient

    public init(environment: EmulatorEnvironment, session: URLSession = .shared) {
        self.environment = environment
        client = .init(session: session)
    }

    /// ドキュメントをすべて消す
    public func clear() async throws {
        _ = try await client.send(.delete, url("emulator/v1/\(databasePath)/documents"))
    }

    /// ドキュメントを書き込む。同じパスのドキュメントは置き換える
    public func write(_ documents: [EmulatorDocument]) async throws {
        // 1回のコミットで書けるのは500件まで
        for start in stride(from: 0, to: documents.count, by: Self.maxWritesPerCommit) {
            let chunk = documents[start ..< min(start + Self.maxWritesPerCommit, documents.count)]
            let body = CommitRequest(writes: chunk.map { document in
                CommitWrite(update: .init(name: documentName(document.path), fields: document.fields))
            })
            _ = try await client.send(
                .post,
                url("v1/\(databasePath)/documents:commit"),
                json: JSONEncoder().encode(body)
            )
        }
    }

    /// ドキュメントを読む。無ければ`nil`
    public func document(at path: String) async throws -> EmulatorDocument? {
        let (data, statusCode) = try await client.send(
            .get,
            url("v1/\(documentName(path))"),
            allowedStatusCodes: [404]
        )
        guard statusCode != 404 else { return nil }
        let response = try JSONDecoder().decode(DocumentResponse.self, from: data)
        return EmulatorDocument(path: path, fields: response.fields ?? [:])
    }

}

private extension FirestoreEmulator {

    static let maxWritesPerCommit = 500

    var databasePath: String {
        "projects/\(environment.projectId)/databases/(default)"
    }

    func documentName(_ path: String) -> String {
        "\(databasePath)/documents/\(path)"
    }

    func url(_ path: String) -> URL {
        EmulatorHTTPClient.url(host: environment.firestoreHost, path: path)
    }

    struct DocumentResponse: Decodable {

        /// フィールドが無いドキュメントでは省かれる
        let fields: [String: FirestoreValue]? // swiftlint:disable:this discouraged_optional_collection

    }

}

// MARK: - REST APIの本文

private struct CommitRequest: Encodable {

    let writes: [CommitWrite]

}

private struct CommitWrite: Encodable {

    let update: CommitDocument

}

private struct CommitDocument: Encodable {

    let name: String
    let fields: [String: FirestoreValue]

}

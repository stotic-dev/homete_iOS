//
//  AuthEmulator.swift
//  InfraPackage
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Authのエミュレーターに作るユーザー
public struct EmulatorUser: Equatable, Sendable {

    public let uid: String
    public let displayName: String

    public init(uid: String, displayName: String) {
        self.uid = uid
        self.displayName = displayName
    }

}

/// AuthのエミュレーターのREST API（管理者として呼ぶ）
public struct AuthEmulator: Sendable {

    private let environment: EmulatorEnvironment
    private let client: EmulatorHTTPClient

    public init(environment: EmulatorEnvironment, session: URLSession = .shared) {
        self.environment = environment
        client = .init(session: session)
    }

    /// ユーザーをすべて消す
    public func clear() async throws {
        _ = try await client.send(.delete, url("emulator/v1/projects/\(environment.projectId)/accounts"))
    }

    /// uidを指定してユーザーを作る
    public func createUser(_ user: EmulatorUser) async throws {
        let body = CreateUserRequest(localId: user.uid, displayName: user.displayName)
        _ = try await client.send(
            .post,
            url("identitytoolkit.googleapis.com/v1/projects/\(environment.projectId)/accounts"),
            json: JSONEncoder().encode(body)
        )
    }

    /// そのuidのユーザーがいるか
    public func userExists(uid: String) async throws -> Bool {
        try await lookupUserIds(LookupByIdRequest(localId: [uid])).contains(uid)
    }

    /// Appleでサインインしたユーザーのuid。Appleの`sub`で探し、いなければ`nil`
    public func userId(appleSubject: String) async throws -> String? {
        let request = LookupByFederatedIdRequest(federatedUserId: [.init(providerId: "apple.com", rawId: appleSubject)])
        return try await lookupUserIds(request).first
    }

    /// 署名の無いAppleのIDトークンを作る。Authのエミュレーターだけが受け付け、本物のプロジェクトでは使えない
    ///
    /// Sign in with Appleが返すIDトークンのうち、エミュレーターが読む項目だけを入れる（`alg: none`、署名は空）。
    /// - Parameter hashedNonce: Appleに渡す、rawNonceのSHA-256（16進）
    public static func unsignedAppleIDToken(
        subject: String,
        email: String,
        hashedNonce: String,
        issuedAt: Date
    ) -> String {
        let issuedAtSeconds = Int(issuedAt.timeIntervalSince1970)
        let payload = AppleIDTokenPayload(
            iss: "https://appleid.apple.com",
            aud: "taichi.satou.hometekure.dev",
            sub: subject,
            email: email,
            nonce: hashedNonce,
            iat: issuedAtSeconds,
            exp: issuedAtSeconds + 600
        )
        return unsignedJWT(payload)
    }

    /// 署名の無いカスタムトークンを作る。Authのエミュレーターだけが受け付け、本物のプロジェクトでは使えない
    ///
    /// Firebase Admin SDKがエミュレーターに向けて作るものと同じ形にする（`alg: none`、署名は空）。
    public static func unsignedCustomToken(uid: String, issuedAt: Date) -> String {
        let issuedAtSeconds = Int(issuedAt.timeIntervalSince1970)
        let payload = CustomTokenPayload(
            aud: customTokenAudience,
            iat: issuedAtSeconds,
            exp: issuedAtSeconds + 3600,
            iss: emulatorServiceAccount,
            sub: emulatorServiceAccount,
            uid: uid
        )
        return unsignedJWT(payload)
    }

}

private extension AuthEmulator {

    /// Firebase Admin SDKがエミュレーター向けに使うサービスアカウント
    static let emulatorServiceAccount = "firebase-auth-emulator@example.com"
    static let customTokenAudience =
        "https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit"

    func url(_ path: String) -> URL {
        EmulatorHTTPClient.url(host: environment.authHost, path: path)
    }

    func lookupUserIds(_ request: some Encodable) async throws -> [String] {
        let (data, _) = try await client.send(
            .post,
            url("identitytoolkit.googleapis.com/v1/projects/\(environment.projectId)/accounts:lookup"),
            json: JSONEncoder().encode(request)
        )
        // 見つからなければ`users`ごと返らない
        let users = try (JSONSerialization.jsonObject(with: data) as? [String: Any])?["users"] as? [[String: Any]] ?? []
        return users.compactMap { $0["localId"] as? String }
    }

    /// 署名の無いJWT（`alg: none`、署名は空）
    static func unsignedJWT(_ payload: some Encodable) -> String {
        let header = #"{"alg":"none","typ":"JWT"}"#
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // JSONEncoderは失敗しない値（文字列と整数だけ）なので、失敗したら実装の誤り
        guard let payloadData = try? encoder.encode(payload) else {
            preconditionFailure("トークンの中身をJSONにできない")
        }
        return "\(base64URL(Data(header.utf8))).\(base64URL(payloadData))."
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    struct CreateUserRequest: Encodable {

        let localId: String
        let displayName: String

    }

    struct LookupByIdRequest: Encodable {

        let localId: [String]

    }

    struct LookupByFederatedIdRequest: Encodable {

        let federatedUserId: [FederatedUserId]

    }

    struct FederatedUserId: Encodable {

        let providerId: String
        let rawId: String

    }

    struct AppleIDTokenPayload: Encodable {

        let iss: String
        let aud: String
        let sub: String
        let email: String
        let nonce: String
        let iat: Int
        let exp: Int

    }

    struct CustomTokenPayload: Encodable {

        let aud: String
        let iat: Int
        let exp: Int
        let iss: String
        let sub: String
        let uid: String

    }

}

//
//  EmulatorRoundTripTest.swift
//  InfraPackage
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HometeEmulatorSupport
import Testing

/// 起動しているエミュレーターに、REST APIで消去・シードする
///
/// `FIRESTORE_EMULATOR_HOST`が設定されているとき（`firebase emulators:exec`の中など）だけ流す。CIでは流さない（ADR-0081）
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FIRESTORE_EMULATOR_HOST"] != nil), .serialized)
struct EmulatorRoundTripTest {

    private let environment = EmulatorEnvironment.current

    @Test("書いたドキュメントをそのまま読め、消去すると無くなる")
    func writesReadsAndClearsDocuments() async throws {
        // Arrange

        let firestore = FirestoreEmulator(environment: environment)
        try await firestore.clear()
        // 変換（FirestoreValueEncoder）を通さず、Firestoreの値で直接書く。値の種類をひととおり入れる
        let document = EmulatorDocument(
            path: "Cohabitant/round-trip/Houseworks/洗濯",
            fields: [
                "title": .string("洗濯"),
                "point": .integer(10),
                "ratio": .double(0.5),
                "isDone": .boolean(true),
                "createdAt": .timestamp(Date(timeIntervalSince1970: 1_767_236_400)),
                "memo": .null,
                "executors": .array([.map(["userId": .string("own"), "percentage": .integer(100)])]),
                "thanks": .map([:]),
            ]
        )

        // Act

        try await firestore.write([document])
        let written = try await firestore.document(at: document.path)
        try await firestore.clear()
        let cleared = try await firestore.document(at: document.path)

        // Assert

        #expect(written == document)
        #expect(cleared == nil)
    }

    @Test("uidを指定して作ったユーザーに、署名の無いカスタムトークンでサインインできる")
    func signsInWithUnsignedCustomToken() async throws {
        // Arrange

        let auth = AuthEmulator(environment: environment)
        try await auth.clear()
        try await auth.createUser(.init(uid: "own", displayName: "たいち"))
        let token = AuthEmulator.unsignedCustomToken(uid: "own", issuedAt: Date())

        // Act

        let signedInUid = try await signIn(customToken: token)

        // Assert

        #expect(signedInUid == "own")
        try await auth.clear()
    }

}

private extension EmulatorRoundTripTest {

    /// SDKがするのと同じ`signInWithCustomToken`をRESTで呼び、返ったIDトークンのuidを返す
    func signIn(customToken: String) async throws -> String {
        let url = try #require(URL(
            string: "http://\(environment.authHost)/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken"
                + "?key=fake-api-key"
        ))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(SignInRequest(token: customToken, returnSecureToken: true))
        let data = try await send(request)
        let idToken = try JSONDecoder().decode(SignInResponse.self, from: data).idToken
        // エミュレーターのIDトークンは署名の無いJWT。中身の`user_id`がサインインしたuid
        let payload = try #require(idToken.split(separator: ".").dropFirst().first.map(String.init))
        return try JSONDecoder().decode(IDTokenPayload.self, from: decodeBase64URL(payload)).userId
    }

    /// LinuxのFoundationNetworkingにはasync版が無い版があるため、completion版を包む
    func send(_ request: URLRequest) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            URLSession.shared.dataTask(with: request) { data, _, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? URLError(.badServerResponse))
                }
            }
            .resume()
        }
    }

    func decodeBase64URL(_ value: String) throws -> Data {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return try #require(Data(base64Encoded: base64))
    }

}

private struct SignInRequest: Encodable {

    let token: String
    let returnSecureToken: Bool

}

private struct SignInResponse: Decodable {

    let idToken: String

}

private struct IDTokenPayload: Decodable {

    enum CodingKeys: String, CodingKey {

        case userId = "user_id"

    }

    let userId: String

}

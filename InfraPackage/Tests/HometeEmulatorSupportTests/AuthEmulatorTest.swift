//
//  AuthEmulatorTest.swift
//  InfraPackage
//

import Foundation
import HometeEmulatorSupport
import Testing

/// Authのエミュレーターに渡す、署名の無いカスタムトークン
struct AuthEmulatorTest {

    @Test("署名の無いJWT（alg: none）になり、uidと1時間の有効期限を持つ")
    func makesUnsignedCustomToken() throws {
        // Act

        let token = AuthEmulator.unsignedCustomToken(uid: "own", issuedAt: Date(timeIntervalSince1970: 1_767_236_400))

        // Assert

        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        #expect(parts.count == 3)
        let actual = try parts.dropLast().map(decodeBase64URL)
        let expected = [
            #"{"alg":"none","typ":"JWT"}"#,
            #"{"aud":"https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit","#
                + #""exp":1767240000,"iat":1767236400,"#
                + #""iss":"firebase-auth-emulator@example.com","sub":"firebase-auth-emulator@example.com","#
                + #""uid":"own"}"#,
        ]
        #expect(actual == expected)
        #expect(parts.last?.isEmpty == true)
    }

}

private func decodeBase64URL(_ value: String) throws -> String {
    var base64 = value
        .replacingOccurrences(of: "-", with: "+")
        .replacingOccurrences(of: "_", with: "/")
    base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
    let data = try #require(Data(base64Encoded: base64))
    return try #require(String(bytes: data, encoding: .utf8))
}

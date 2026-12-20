//
//  DebugAuthClientTests.swift
//  InfraPackage
//

#if DEBUG
import Foundation
import HometeDomain
import HometeEmulatorClients
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `DebugAuthClient`（Debug構成だけにある）
    @MainActor
    struct DebugAuthClientTests {

        private let client = DebugAuthClient.liveValue

        @Test("リフレッシュトークンの取り消しは、stgのプロジェクトでなければ関数に拒否される")
        func revokeOwnRefreshTokensIsRejectedOutsideStg() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.revokeOwnRefreshTokens()
            }

            // Assert

            // エミュレーターのプロジェクト（demo-homete）はstgではないので、本番と同じく使えない
            #expect(functionsErrorCode(of: error) == .permissionDenied)
        }

        @Test("サインインしていれば、IDトークンを取り直せる")
        func refreshIdTokenWhileSignedIn() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act & Assert

            await #expect(throws: Never.self) {
                try await client.refreshIdToken()
            }
        }

        @Test("サインインしていなければ、IDトークンの取り直しは認証のエラーになる")
        func refreshIdTokenWithoutSignInFails() async throws {
            // Arrange

            _ = EmulatorFirebase.configure()
            try? AccountAuthClient.liveValue.signOut()

            // Act & Assert

            await #expect(throws: DomainError.failAuth) {
                try await client.refreshIdToken()
            }
        }

    }

}
#endif

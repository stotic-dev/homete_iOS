//
//  EmulatorSignInTests.swift
//  hometeEmulatorTests
//

import HometeEmulatorClients
import HometeEmulatorSupport
import Testing

/// ホストアプリのプロセスで、FirebaseAuthがKeychainにサインインを保存できること（ADR-0081）
@MainActor
struct EmulatorSignInTests {

    @Test("Authのエミュレーターに作ったユーザーで、署名の無いカスタムトークンでサインインできる")
    func signInWithUnsignedCustomToken() async throws {
        // Arrange

        let firebase = EmulatorFirebase.configure()
        let auth = AuthEmulator(environment: firebase.environment)
        try await auth.clear()
        try await auth.createUser(EmulatorUser(uid: "own", displayName: "たいち"))

        // Act

        try await firebase.signIn(uid: "own")

        // Assert

        #expect(firebase.currentUserId == "own")
    }

}

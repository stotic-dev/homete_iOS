//
//  AccountAuthClientSessionTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorClients
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `AccountAuthClient`のうち、Appleの認証情報を使わない操作（匿名サインイン・サインアウト・購読・削除）
    @MainActor
    struct AccountAuthClientSessionTests {

        private let client = AccountAuthClient.liveValue
        private let authEmulator = AuthEmulator(environment: .current)

        /// サインイン中のユーザーはプロセスで1つなので、前のテストのユーザーを引き継がずに始める
        init() {
            startSignedOut()
        }

        @Test("匿名でサインインすると、匿名のユーザーがサーバーに作られ、そのユーザーとして入る")
        func signInAnonymouslyCreatesUser() async throws {
            // Arrange

            // サインインしていない状態は、initで作ってある

            // Act

            let actual = try await client.signInAnonymously()

            // Assert

            #expect(actual == AccountAuthResult(id: actual.id, isAnonymous: true))
            #expect(client.currentAuth() == actual)
            #expect(try await authEmulator.userExists(uid: actual.id))
        }

        @Test("サインアウトすると、サインインしているユーザーがいなくなる")
        func signOutClearsCurrentAuth() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            try client.signOut()

            // Assert

            #expect(client.currentAuth() == nil)
        }

        @Test("サインインの状態を購読すると、今の状態と、サインインしたユーザーが届く")
        func listenerReceivesSignIn() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            // AccountListenerStreamはSendableでないが、購読を止めるのはこのテストのMainActorの上だけ
            nonisolated(unsafe) let listener = client.makeListener()
            let recorder = StreamRecorder(listener.values) { listener.stopListening() }
            defer { recorder.cancel() }
            await waitUntil { recorder.values.count == 1 }

            // Act

            try await group.signIn(as: group.own)

            // Assert

            await waitUntil { recorder.values.count == 2 }
            #expect(recorder.values == [nil, AccountAuthResult(id: group.own.id, isAnonymous: false)])
        }

        @Test("アカウントを削除すると、サーバーからユーザーが消え、サインインしていない状態になる")
        func deleteAccountRemovesUser() async throws {
            // Arrange

            let group = try await EmulatorTestGroup.seed(namespace: UUID().uuidString)
            try await group.signIn(as: group.own)

            // Act

            try await client.deleteAccount()

            // Assert

            #expect(client.currentAuth() == nil)
            #expect(try await authEmulator.userExists(uid: group.own.id) == false)
        }

        @Test("サインインしていないときにアカウントを削除すると、認証のエラーになる")
        func deleteAccountWithoutSignInFails() async throws {
            // Arrange

            // サインインしていない状態は、initで作ってある

            // Act & Assert

            await #expect(throws: DomainError.failAuth) {
                try await client.deleteAccount()
            }
        }

        @Test("匿名のユーザーが匿名アカウントの削除の関数を呼ぶと、サーバーからユーザーが消える")
        func deleteAnonymousAccountRemovesUser() async throws {
            // Arrange

            let user = try await client.signInAnonymously()
            // 関数はサーバーのユーザーを消すだけで、SDKには消したユーザーがサインイン中のまま残る。ほかのSuiteに残さない
            defer { try? client.signOut() }

            // Act

            try await client.deleteAnonymousAccount()

            // Assert

            #expect(try await authEmulator.userExists(uid: user.id) == false)
        }

    }

}

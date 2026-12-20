//
//  AccountAuthClientAppleTests.swift
//  InfraPackage
//

import Foundation
import HometeDomain
import HometeEmulatorClients
import HometeEmulatorSupport
import HometeFirebaseClients
import Testing

extension FirebaseClientsEmulatorTests {

    /// `AccountAuthClient`のうち、Sign in with Appleの認証情報を使う操作
    ///
    /// 次は、Authのエミュレーターが本物と違うため確かめない
    /// - Appleのトークンの取り消し（`revokeAppleToken`）: エミュレーターが`accounts:revokeToken`を実装していない（501を返す）
    /// - 別のAppleアカウントでの再認証が`userMismatch`で失敗すること: エミュレーターは別のユーザーの認証情報でも通す
    @MainActor
    struct AccountAuthClientAppleTests {

        private let client = AccountAuthClient.liveValue
        private let authEmulator = AuthEmulator(environment: .current)

        /// サインイン中のユーザーはプロセスで1つなので、前のテストのユーザーを引き継がずに始める
        init() {
            startSignedOut()
        }

        @Test("Appleの認証情報でサインインすると、そのAppleアカウントのユーザーとして入る")
        func signInWithApple() async throws {
            // Arrange

            let apple = AppleCredentialFixture(subject: "\(UUID().uuidString)-apple")

            // Act

            let actual = try await client.signIn(apple.tokenId, apple.rawNonce)

            // Assert

            let userId = try #require(try await authEmulator.userId(appleSubject: apple.subject))
            #expect(actual == AccountAuthResult(id: userId, isAnonymous: false))
        }

        @Test("匿名のユーザーをAppleと連携すると、同じuidのまま匿名でなくなる")
        func linkWithAppleKeepsUserId() async throws {
            // Arrange

            let anonymous = try await client.signInAnonymously()
            let apple = AppleCredentialFixture(subject: "\(UUID().uuidString)-apple")

            // Act

            let actual = try await client.linkWithApple(apple.tokenId, apple.rawNonce)

            // Assert

            #expect(actual == AccountAuthResult(id: anonymous.id, isAnonymous: false))
            #expect(try await authEmulator.userId(appleSubject: apple.subject) == anonymous.id)
        }

        @Test("別のユーザーが使っているAppleアカウントと連携すると、そのアカウントの認証情報付きで失敗する")
        func linkWithAppleUsedByOtherAccountFails() async throws {
            // Arrange

            let subject = "\(UUID().uuidString)-apple"
            let existing = AppleCredentialFixture(subject: subject)
            _ = try await client.signIn(existing.tokenId, existing.rawNonce)
            try client.signOut()
            _ = try await client.signInAnonymously()
            let apple = AppleCredentialFixture(subject: subject)

            // Act

            let error = await #expect(throws: AccountLinkError.self) {
                try await client.linkWithApple(apple.tokenId, apple.rawNonce)
            }

            // Assert

            guard case .credentialAlreadyInUse = error else {
                Issue.record("AccountLinkError.credentialAlreadyInUseにならなかった: \(String(describing: error))")
                return
            }
        }

        @Test("連携の失敗に載ってきた認証情報でサインインし直すと、そのAppleアカウントのユーザーとして入る")
        func signInWithExistingCredential() async throws {
            // Arrange

            let subject = "\(UUID().uuidString)-apple"
            let existing = AppleCredentialFixture(subject: subject)
            let existingUser = try await client.signIn(existing.tokenId, existing.rawNonce)
            try client.signOut()
            _ = try await client.signInAnonymously()
            let apple = AppleCredentialFixture(subject: subject)
            let credential: ExistingAccountCredential
            do {
                _ = try await client.linkWithApple(apple.tokenId, apple.rawNonce)
                Issue.record("連携が失敗しなかった")
                return
            } catch let AccountLinkError.credentialAlreadyInUse(updated) {
                credential = updated
            }

            // Act

            let actual = try await client.signInWithExistingCredential(credential)

            // Assert

            #expect(actual == AccountAuthResult(id: existingUser.id, isAnonymous: false))
        }

        @Test("サインインしているAppleアカウントの認証情報なら、再認証が通る")
        func reauthenticateWithSameAppleAccount() async throws {
            // Arrange

            let subject = "\(UUID().uuidString)-apple"
            let first = AppleCredentialFixture(subject: subject)
            _ = try await client.signIn(first.tokenId, first.rawNonce)
            let again = AppleCredentialFixture(subject: subject)

            // Act & Assert

            await #expect(throws: Never.self) {
                try await client.reauthenticateWithApple(
                    .init(tokenId: again.tokenId, nonce: again.rawNonce, authorizationCode: "unused")
                )
            }
        }

        @Test("Appleでサインインしたユーザーは、匿名アカウントの削除の関数では消せない")
        func deleteAnonymousAccountRejectsAppleUser() async throws {
            // Arrange

            let apple = AppleCredentialFixture(subject: "\(UUID().uuidString)-apple")
            let user = try await client.signIn(apple.tokenId, apple.rawNonce)

            // Act

            let error = await #expect(throws: (any Error).self) {
                try await client.deleteAnonymousAccount()
            }

            // Assert

            #expect(functionsErrorCode(of: error) == .failedPrecondition)
            #expect(try await authEmulator.userExists(uid: user.id))
        }

    }

}

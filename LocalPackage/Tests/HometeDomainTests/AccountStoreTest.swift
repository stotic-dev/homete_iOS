//
//  AccountStoreTest.swift
//  hometeTests
//
//  Created by 佐藤汰一 on 2025/08/09.
//

@testable import HometeDomain
import Testing

@MainActor
struct AccountStoreTest {

    @Test("アカウント情報をロードし、アカウントがある場合はアカウント情報を返す")
    func load() async throws {
        // Arrange
        let inputAccountId = "test"
        let inputAccount = Account(
            id: inputAccountId,
            userName: "testUserName",
            cohabitantId: nil
        )

        try await confirmation(expectedCount: 1) { confirmation in
            let inputAuthResult = AccountAuthResult(id: "test")
            let accountInfoClient = AccountInfoClient(fetch: {
                confirmation()
                #expect($0 == inputAuthResult.id)
                return inputAccount
            })
            let store = AccountStore(accountInfoClient: accountInfoClient)

            // Act
            let actual = try await store.load(inputAuthResult)

            // Assert
            #expect(actual == inputAccount)
        }
    }

    @Test("アカウント情報を再取得し、Firestore上のアカウントでオンメモリの状態を更新する")
    func reload() async throws {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let fetchedAccount = Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "cohabitantId"
        )

        try await confirmation(expectedCount: 1) { confirmation in
            let accountInfoClient = AccountInfoClient(fetch: {
                confirmation()
                #expect($0 == initialAccount.id)
                return fetchedAccount
            })
            let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)

            // Act
            try await store.reload()

            // Assert
            #expect(store.account == fetchedAccount)
        }
    }

    @Test("アカウント情報を再取得し、Firestore上にアカウントが無い場合はaccountNotFoundを投げる")
    func reload_accountNotFoundInFirestore() async {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let accountInfoClient = AccountInfoClient(fetch: { _ in nil })
        let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)

        // Act
        let actual = await #expect(throws: DomainError.self) {
            try await store.reload()
        }

        // Assert
        #expect(actual == .accountNotFound)
    }

    @Test("アカウント情報を保持していない状態で再取得した場合、Firestoreを参照せずaccountNotFoundを投げる")
    func reload_noAccountOnMemory() async {
        // Arrange
        let accountInfoClient = AccountInfoClient(fetch: { _ in
            Issue.record()
            return nil
        })
        let store = AccountStore(accountInfoClient: accountInfoClient)

        // Act
        let actual = await #expect(throws: DomainError.self) {
            try await store.reload()
        }

        // Assert
        #expect(actual == .accountNotFound)
    }

    @Test("グループIDのみを差し替える場合、Firestoreへは書き込まずオンメモリの状態だけ更新する")
    func applyCohabitantId() {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let expectedAccount = Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "joinedCohabitantId"
        )
        let accountInfoClient = AccountInfoClient(insertOrUpdate: { _ in
            Issue.record()
        })
        let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)

        // Act
        store.applyCohabitantId("joinedCohabitantId")

        // Assert
        #expect(store.account == expectedAccount)
    }

    @Test("ユーザー名を変えると、ユーザー名のフィールドだけを書き、オンメモリのアカウントの名前も変える")
    func updateUserName() async throws {
        // Arrange
        let initialAccount = Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "cohabitantId",
            isPremium: true,
            profileImageStoragePath: "Account/testId/ProfileImages/a.jpg"
        )
        let expectedAccount = Account(
            id: "testId",
            userName: "newName",
            cohabitantId: "cohabitantId",
            isPremium: true,
            profileImageStoragePath: "Account/testId/ProfileImages/a.jpg"
        )

        try await confirmation(expectedCount: 1) { confirmation in
            let accountInfoClient = AccountInfoClient(
                insertOrUpdate: { _ in
                    Issue.record("ドキュメント全体は書かない")
                },
                updateUserName: { accountId, userName in
                    confirmation()
                    #expect([accountId, userName] == ["testId", "newName"])
                }
            )
            let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)

            // Act
            try await store.updateUserName(.init(value: "newName"))

            // Assert
            #expect(store.account == expectedAccount)
        }
    }

    @Test("ユーザー名を書いている間に購読でグループが変わっても、オンメモリのアカウントはそのグループのまま名前だけ変える")
    func updateUserName_accountChangedWhileWriting() async throws {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let storeHolder = AccountStoreHolder()
        let accountInfoClient = AccountInfoClient(updateUserName: { _, _ in
            await storeHolder.store?.applyCohabitantId("joinedCohabitantId")
        })
        let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)
        storeHolder.store = store

        // Act
        try await store.updateUserName(.init(value: "newName"))

        // Assert
        #expect(store.account == Account(id: "testId", userName: "newName", cohabitantId: "joinedCohabitantId"))
    }

    @Test("ユーザー名を書いている間に別のアカウントへ切り替わったら、切り替わった先のアカウントには名前を反映しない")
    func updateUserName_signedInAnotherAccountWhileWriting() async throws {
        // Arrange
        let anotherAccount = Account(id: "anotherId", userName: "anotherUser", cohabitantId: "anotherCohabitantId")
        let storeHolder = AccountStoreHolder()
        let accountInfoClient = AccountInfoClient(
            fetch: { _ in anotherAccount },
            updateUserName: { _, _ in
                // 書いている間にサインアウトして、別のアカウントでサインインする
                await storeHolder.store?.clear()
                try await storeHolder.store?.load(.init(id: "anotherId"))
            }
        )
        let store = AccountStore(
            accountInfoClient: accountInfoClient,
            account: Account(id: "testId", userName: "testUser", cohabitantId: "cohabitantId")
        )
        storeHolder.store = store

        // Act
        try await store.updateUserName(.init(value: "newName"))

        // Assert
        #expect(store.account == Account(id: "anotherId", userName: "anotherUser", cohabitantId: "anotherCohabitantId"))
    }

    @Test("書き込んだアカウントのプロフィール画像の保存先だけを差し替え、別のアカウントの保存先は差し替えない")
    func applyProfileImageStoragePath() {
        // Arrange
        let store = AccountStore(account: Account(id: "testId", userName: "testUser", cohabitantId: "cohabitantId"))

        // Act
        store.applyProfileImageStoragePath("Account/anotherId/ProfileImages/b.jpg", accountId: "anotherId")
        store.applyProfileImageStoragePath("Account/testId/ProfileImages/a.jpg", accountId: "testId")

        // Assert
        #expect(store.account == Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "cohabitantId",
            profileImageStoragePath: "Account/testId/ProfileImages/a.jpg"
        ))
    }

    @Test("ユーザー名の書き込みに失敗した場合は、エラーを投げ、オンメモリの状態は変えない")
    func updateUserName_writeFailed() async {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let accountInfoClient = AccountInfoClient(updateUserName: { _, _ in
            throw DomainError.noNetwork
        })
        let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)

        // Act
        let actual = await #expect(throws: DomainError.self) {
            try await store.updateUserName(.init(value: "newName"))
        }

        // Assert
        #expect(actual == .noNetwork)
        #expect(store.account == initialAccount)
    }

    @Test("FCMトークンをログイン中のアカウントに紐づけて保存し、保持しているアカウント情報は変えない")
    func registerFcmToken() async {
        await confirmation(expectedCount: 1) { confirmation in
            // Arrange
            let inputAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
            let accountInfoClient = AccountInfoClient(
                insertOrUpdate: { _ in
                    Issue.record("FCMトークンはAccount本体に書き込まない")
                },
                updateFcmToken: { accountId, fcmToken in
                    confirmation()
                    #expect((accountId, fcmToken) == ("testId", "token"))
                }
            )
            let store = AccountStore(
                accountInfoClient: accountInfoClient,
                account: inputAccount
            )

            // Act
            await store.registerFcmToken("token")

            // Assert
            #expect(store.account == inputAccount)
        }
    }

    @Test("アカウントを保持していない場合はFCMトークンを保存しない")
    func registerFcmTokenWithoutAccount() async {
        // Arrange
        let accountInfoClient = AccountInfoClient(updateFcmToken: { _, _ in
            Issue.record()
        })
        let store = AccountStore(accountInfoClient: accountInfoClient)

        // Act
        await store.registerFcmToken("token")

        // Assert
        #expect(store.account == nil)
    }

    @Test("保持しているアカウント情報をクリアする")
    func clear() {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let store = AccountStore(account: initialAccount)

        // Act
        store.clear()

        // Assert
        #expect(store.account == nil)
    }

    @Test("アカウントの購読を開始すると、サーバー側で更新された内容がオンメモリに反映される")
    func startObservingIfNeededAppliesServerUpdate() async {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let expectedAccount = Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "joinedCohabitantId"
        )
        let (stream, continuation) = AsyncThrowingStream<Account?, Error>.makeStream()
        let accountInfoClient = AccountInfoClient(addSnapshotListener: { _, accountId in
            #expect(accountId == initialAccount.id)
            return stream
        })
        let store = AccountStore(accountInfoClient: accountInfoClient, account: initialAccount)
        let waiter = Task {
            await withCheckedContinuation { continuation in
                ObservationHelper.continuousObservationTracking {
                    store.account
                } onChange: {
                    continuation.resume(returning: ())
                }
            }
        }

        // Act
        await store.startObservingIfNeeded(initialAccount.id)
        continuation.yield(expectedAccount)
        await waiter.value

        // Assert
        #expect(store.account == expectedAccount)
        continuation.finish()
    }

    @Test("購読中はアカウントの購読を重ねて開始しない")
    func startObservingIfNeededIsIdempotent() async {
        // Arrange
        let (stream, continuation) = AsyncThrowingStream<Account?, Error>.makeStream()
        let store = await confirmation(expectedCount: 1) { confirmation in
            let accountInfoClient = AccountInfoClient(addSnapshotListener: { _, _ in
                confirmation()
                return stream
            })
            let store = AccountStore(accountInfoClient: accountInfoClient)
            await store.startObservingIfNeeded("testId")
            return store
        }

        // Act
        await store.startObservingIfNeeded("testId")

        // Assert: 2回目の開始でaddSnapshotListenerが呼ばれない（confirmationの回数で検証）
        continuation.finish()
    }

    @Test("アカウントの購読を停止するとリスナーが解除される")
    func stopObserving() async {
        await confirmation(expectedCount: 1) { confirmation in
            // Arrange
            let (stream, continuation) = AsyncThrowingStream<Account?, Error>.makeStream()
            let accountInfoClient = AccountInfoClient(
                addSnapshotListener: { _, _ in stream },
                removeSnapshotListener: { _ in
                    confirmation()
                }
            )
            let store = AccountStore(accountInfoClient: accountInfoClient)
            await store.startObservingIfNeeded("testId")

            // Act
            await store.stopObserving()

            // Assert: removeSnapshotListenerが呼ばれる（confirmationで検証）
            continuation.finish()
        }
    }

    @Test("購読の準備中に世代が打ち切られた場合は、購読を張らずに解除する")
    func startObservingIfNeededAbortsWhenCancelled() async {
        await confirmation("準備した購読を畳む", expectedCount: 1) { confirmation in
            // Arrange

            let accountInfoClient = AccountInfoClient(
                addSnapshotListener: { _, _ in .init { $0.finish() } },
                removeSnapshotListener: { _ in
                    confirmation()
                }
            )
            let store = AccountStore(accountInfoClient: accountInfoClient)

            // Act: 購読の準備中にサインアウトした状況を、キャンセル済みの世代で走らせて再現する

            let task = Task { await store.startObservingIfNeeded("testId") }
            task.cancel()

            await task.value

            // Assert: removeSnapshotListenerが呼ばれる（confirmationで検証）
        }
    }

}

/// 書き込みの途中で、テスト対象のStoreを操作するために持つ
@MainActor
private final class AccountStoreHolder {

    var store: AccountStore?

}

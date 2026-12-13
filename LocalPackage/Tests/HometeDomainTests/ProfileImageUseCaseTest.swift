//
//  ProfileImageUseCaseTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

struct ProfileImageUseCaseTest {

    private let jpeg = Data([0xFF, 0xD8])
    private let newPath = "Account/own/ProfileImages/new.jpg"
    private let previousPath = "Account/own/ProfileImages/previous.jpg"

    @Test("初めて登録すると、新しい保存先へ上げてからアカウントに紐づけ、その保存先を返す")
    func registerFirstTime() async throws {
        // Arrange

        let operations = TestBox<[Operation]>(value: [])
        let useCase = makeUseCase(operations: operations)

        // Act

        let actual = try await useCase.register(jpeg, for: account(profileImageStoragePath: nil))

        // Assert

        let expected = Result(
            storagePath: newPath,
            operations: [.upload(newPath), .link(accountId: "own", storagePath: newPath)]
        )
        #expect(Result(storagePath: actual, operations: operations.value) == expected)
    }

    @Test("登録済みなら、新しい画像を紐づけた後に前の画像を消す")
    func replace() async throws {
        // Arrange

        let operations = TestBox<[Operation]>(value: [])
        let useCase = makeUseCase(operations: operations)

        // Act

        _ = try await useCase.register(jpeg, for: account(profileImageStoragePath: previousPath))

        // Assert

        let expected: [Operation] = [
            .upload(newPath),
            .link(accountId: "own", storagePath: newPath),
            .delete(previousPath),
        ]
        #expect(operations.value == expected)
    }

    @Test("前の画像を消せなくても、新しい画像は紐づいているので成功にする")
    func replaceWhenDeletingPreviousFails() async throws {
        // Arrange

        let operations = TestBox<[Operation]>(value: [])
        let useCase = makeUseCase(operations: operations, deleteError: DomainError.noNetwork)

        // Act

        let actual = try await useCase.register(jpeg, for: account(profileImageStoragePath: previousPath))

        // Assert

        #expect(actual == newPath)
    }

    @Test("アカウントへの紐づけに失敗したら、上げた画像を消し、前の画像は残す")
    func linkFails() async {
        // Arrange

        let operations = TestBox<[Operation]>(value: [])
        let useCase = makeUseCase(operations: operations, linkError: DomainError.noNetwork)

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await useCase.register(jpeg, for: account(profileImageStoragePath: previousPath))
        }

        // Assert

        let expected: [Operation] = [.upload(newPath), .delete(newPath)]
        #expect(operations.value == expected)
    }

    @Test("画像を上げられなかったら、アカウントにも前の画像にも触れない")
    func uploadFails() async {
        // Arrange

        let operations = TestBox<[Operation]>(value: [])
        let useCase = makeUseCase(operations: operations, uploadError: DomainError.noNetwork)

        // Act

        await #expect(throws: DomainError.noNetwork) {
            try await useCase.register(jpeg, for: account(profileImageStoragePath: previousPath))
        }

        // Assert

        #expect(operations.value.isEmpty)
    }

}

private extension ProfileImageUseCaseTest {

    enum Operation: Equatable {

        case upload(String)
        case link(accountId: String, storagePath: String)
        case delete(String)

    }

    struct Result: Equatable {

        let storagePath: String
        let operations: [Operation]

    }

    func account(profileImageStoragePath: String?) -> Account {
        .init(id: "own", userName: "たいち", cohabitantId: nil, profileImageStoragePath: profileImageStoragePath)
    }

    func makeUseCase(
        operations: TestBox<[Operation]>,
        uploadError: (any Error)? = nil,
        linkError: (any Error)? = nil,
        deleteError: (any Error)? = nil
    ) -> ProfileImageUseCase {
        ProfileImageUseCase(
            accountInfoClient: .init(updateProfileImageStoragePath: { accountId, storagePath in
                if let linkError { throw linkError }
                operations.value.append(.link(accountId: accountId, storagePath: storagePath))
            }),
            imageClient: .init(
                upload: { _, storagePath in
                    if let uploadError { throw uploadError }
                    operations.value.append(.upload(storagePath))
                },
                delete: { storagePath in
                    operations.value.append(.delete(storagePath))
                    if let deleteError { throw deleteError }
                }
            ),
            imageIdGenerator: { "new" }
        )
    }

}

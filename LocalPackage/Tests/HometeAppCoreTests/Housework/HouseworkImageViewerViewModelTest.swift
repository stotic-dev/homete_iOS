//
//  HouseworkImageViewerViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事に添えた画像の拡大表示
@MainActor
struct HouseworkImageViewerViewModelTest {

    private let ownImage = HouseworkImage(
        id: "own-image",
        storagePath: "Cohabitant/cohabitant/Houseworks/laundry/own-image.jpg",
        uploaderId: "own"
    )
    private let partnerImage = HouseworkImage(
        id: "partner-image",
        storagePath: "Cohabitant/cohabitant/Houseworks/laundry/partner-image.jpg",
        uploaderId: "partner"
    )
    private let tasks = TaskTracker()

    @Test("横にスワイプすると、表示する画像を変える")
    func pageChanged() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.pageChanged("partner-image"))

        // Assert

        #expect(viewModel.state == .init(selectedId: "partner-image"))
    }

    @Test("消せる画像で消すボタンを押すと、消す前の確認を出す")
    func deleteTappedPresentsConfirmation() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.deleteTapped("own-image"))

        // Assert

        #expect(viewModel.state == .init(selectedId: "own-image", deletingImage: ownImage))
    }

    @Test("消せない画像では、消す前の確認を出さない")
    func deleteTappedIgnoresNotDeletable() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.deleteTapped("partner-image"))

        // Assert

        #expect(viewModel.state == .init(selectedId: "own-image"))
    }

    @Test("確認で「消す」を押すと、その画像を消す")
    func deleteConfirmedDeletesImage() async {
        // Arrange

        let deleted = TestBox<[HouseworkImage]>(value: [])
        let viewModel = makeViewModel(delete: { deleted.value.append($0) })
        viewModel.send(.deleteTapped("own-image"))

        // Act

        viewModel.send(.deleteConfirmed(ownImage))
        await tasks.waitUntilIdle()

        // Assert

        #expect(deleted.value == [ownImage])
        #expect(viewModel.state == .init(selectedId: "own-image"))
    }

    @Test("確認が閉じたことが先に届いても、確かめた画像を消す")
    func deleteConfirmedAfterDismissed() async {
        // Arrange

        let deleted = TestBox<[HouseworkImage]>(value: [])
        let viewModel = makeViewModel(delete: { deleted.value.append($0) })
        viewModel.send(.deleteTapped("own-image"))
        viewModel.send(.deleteConfirmationDismissed)

        // Act

        viewModel.send(.deleteConfirmed(ownImage))
        await tasks.waitUntilIdle()

        // Assert

        #expect(deleted.value == [ownImage])
    }

    @Test("消せなかった理由が画像の制限なら、画像のアラートを出す")
    func deleteFailedWithImageError() async {
        // Arrange

        let viewModel = makeViewModel(delete: { _ in throw HouseworkImageError.notDeletable })

        // Act

        viewModel.send(.deleteConfirmed(ownImage))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(selectedId: "own-image", imageError: .notDeletable))
    }

    @Test("通信などで消せなかったときは、エラーを出す")
    func deleteFailedWithDomainError() async {
        // Arrange

        let viewModel = makeViewModel(delete: { _ in throw DomainError.noNetwork })

        // Act

        viewModel.send(.deleteConfirmed(ownImage))
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(selectedId: "own-image", error: .noNetwork))
    }

    @Test("消している途中は、閉じるボタンとほかの画像を消す操作を受け付けない", arguments: [
        HouseworkImageViewerViewModel.Action.closeTapped,
        .deleteTapped("own-image"),
    ])
    func ignoresWhileDeleting(action: HouseworkImageViewerViewModel.Action) {
        // Arrange

        var finishCount = 0
        let viewModel = makeViewModel(onFinish: { finishCount += 1 })
        viewModel.send(.deleteConfirmed(ownImage))

        // Act

        viewModel.send(action)

        // Assert

        #expect(viewModel.state == .init(selectedId: "own-image", isDeleting: true))
        #expect(finishCount == 0)
    }

    @Test("見ていた画像が家事から無くなると、残った先頭の画像へ移る")
    func imagesChangedMovesToNext() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.update(.imagesChanged([partnerImage], deletableIds: []))

        // Assert

        #expect(viewModel.state == .init(selectedId: "partner-image"))
        #expect(viewModel.images == [partnerImage])
        #expect(viewModel.deletableIds == [])
    }

    @Test("画像が家事から無くなると、閉じる")
    func imagesChangedToEmptyFinishes() {
        // Arrange

        var finishCount = 0
        let viewModel = makeViewModel(onFinish: { finishCount += 1 })

        // Act

        viewModel.update(.imagesChanged([], deletableIds: []))

        // Assert

        #expect(finishCount == 1)
        #expect(viewModel.isClosed == true)
    }

    @Test("閉じるボタンを押すと、閉じる")
    func closeTappedFinishes() {
        // Arrange

        var finishCount = 0
        let viewModel = makeViewModel(onFinish: { finishCount += 1 })

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(finishCount == 1)
    }

    // MARK: - Helper

    private func makeViewModel(
        delete: @escaping @MainActor (HouseworkImage) async throws -> Void = { _ in },
        onFinish: @escaping @MainActor () -> Void = {}
    ) -> HouseworkImageViewerViewModel {
        HouseworkImageViewerViewModel(
            images: [ownImage, partnerImage],
            initialId: "own-image",
            deletableIds: ["own-image"],
            tasks: tasks,
            delete: delete,
            onFinish: onFinish
        )
    }

}

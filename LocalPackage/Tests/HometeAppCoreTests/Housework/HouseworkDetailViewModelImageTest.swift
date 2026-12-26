//
//  HouseworkDetailViewModelImageTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

/// 家事詳細の画像の欄の操作
@MainActor
struct HouseworkDetailViewModelImageTest {

    private let fixture = HouseworkDetailViewModelFixture()
    /// 自分が添えた画像
    private let ownImage = HouseworkImage(
        id: "own-image",
        storagePath: "Cohabitant/cohabitant/Houseworks/laundry/own-image.jpg",
        uploaderId: "own"
    )
    /// 同居人が添えた画像
    private let partnerImage = HouseworkImage(
        id: "partner-image",
        storagePath: "Cohabitant/cohabitant/Houseworks/laundry/partner-image.jpg",
        uploaderId: "partner"
    )

    @Test("プレミアムプランで追加ボタンからフォトライブラリを選ぶと、フォトライブラリを出す")
    func addTappedPresentsPicker() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(), isPremium: true)

        // Act

        viewModel.image.send(.addTapped(.library))

        // Assert

        let expected = HouseworkDetailImageViewModel.State(item: boardItem(laundry()), pickSource: .library)
        #expect(viewModel.image.state == expected)
    }

    @Test("無料プランでは追加ボタンから選んでもフォトライブラリを出さず、案内を押すとプレミアムプランの案内を出す")
    func freePlanPresentsPaywall() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry())
        viewModel.image.send(.addTapped(.library))

        // Act

        viewModel.image.send(.premiumTapped)

        // Assert

        let expected = HouseworkDetailImageViewModel.State(item: boardItem(laundry()), isPresentedPaywall: true)
        #expect(viewModel.image.state == expected)
    }

    @Test("画像を選ぶと、読み込めた画像に先に作ったIDを順に振って家事に添える")
    func imagesPickedAddsImages() async {
        // Arrange

        let added = TestBox<[ImageCall]>(value: [])
        let viewModel = fixture.makeViewModel(
            item: laundry(),
            storedItems: [laundry()],
            isPremium: true,
            houseworkClient: .init(addImagesHandler: { houseworkId, images, _ in
                added.value.append(.init(houseworkId: houseworkId, images: images))
            })
        )
        viewModel.image.send(.addTapped(.library))
        let png = TestImageData.png()

        // Act

        viewModel.image.send(.imagesPicked([{ nil }, { png }]))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedImage = HouseworkImage(
            id: "image-1",
            storagePath: "Cohabitant/cohabitant/Houseworks/laundry/image-1.jpg",
            uploaderId: "own"
        )
        #expect(added.value == [ImageCall(houseworkId: "laundry", images: [expectedImage])])
        #expect(viewModel.image.state == .init(item: boardItem(laundry())))
    }

    // 画像として読めるかはCoreGraphicsで確かめる。Linuxでは確かめずに渡すので、Appleのプラットフォームだけで流す
    #if canImport(CoreGraphics)
    @Test("画像として読めないデータを選ぶと、何も添えず、読めなかったことを伝える")
    func imagesPickedUnreadable() async {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(), isPremium: true)

        // Act

        viewModel.image.send(.imagesPicked([{ Data("not image".utf8) }]))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailImageViewModel.State(item: boardItem(laundry()), imageError: .unreadable)
        #expect(viewModel.image.state == expected)
    }
    #endif

    @Test("画像を添える書き込みが通信で失敗すると、エラーを出す")
    func imagesPickedNetworkError() async {
        // Arrange

        let viewModel = fixture.makeViewModel(
            item: laundry(),
            storedItems: [laundry()],
            isPremium: true,
            houseworkClient: .init(addImagesHandler: { _, _, _ in throw DomainError.noNetwork })
        )
        let png = TestImageData.png()

        // Act

        viewModel.image.send(.imagesPicked([{ png }]))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkDetailImageViewModel.State(item: boardItem(laundry()), error: .noNetwork)
        #expect(viewModel.image.state == expected)
    }

    @Test("サムネイルを押すと、その画像から、家事の画像と消せる画像を渡して拡大表示を出す")
    func imageTappedPresentsViewer() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(images: [ownImage, partnerImage]))

        // Act

        viewModel.image.send(.imageTapped("partner-image"))

        // Assert

        let viewer = viewModel.image.viewer
        #expect(viewer?.state == .init(selectedId: "partner-image"))
        #expect(viewer?.images == [ownImage, partnerImage])
        #expect(viewer?.deletableIds == ["own-image"])
    }

    @Test("拡大表示を閉じると、拡大表示を手放す")
    func viewerDismissedReleasesViewer() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(images: [ownImage]))
        viewModel.image.send(.imageTapped("own-image"))
        let viewer = viewModel.image.viewer

        // Act

        viewer?.send(.closeTapped)

        // Assert

        #expect(viewModel.image.viewer == nil)
        #expect(viewer?.isClosed == true)
    }

    @Test("詳細のプランが変わると、拡大表示で消せる画像も変わる")
    func contextChangedPropagatesToViewer() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(images: [ownImage, partnerImage]))
        viewModel.image.send(.imageTapped("own-image"))
        var context = viewModel.context
        context.isPremium = true

        // Act

        viewModel.send(.contextChanged(context))

        // Assert

        #expect(viewModel.image.viewer?.deletableIds == ["own-image", "partner-image"])
    }

    @Test("詳細で表示している家事が変わると、画像の欄の家事も変わる")
    func itemChangedPropagates() {
        // Arrange

        let memo = HouseworkMemo(text: "", checklist: [.init(id: "detergent", title: "洗剤", isChecked: false)])
        let viewModel = fixture.makeViewModel(item: laundry(memo: memo))

        // Act

        viewModel.send(.memoChecklistItemToggled("detergent"))

        // Assert

        let toggled = HouseworkMemo(text: "", checklist: [.init(id: "detergent", title: "洗剤", isChecked: true)])
        #expect(viewModel.image.state == .init(item: boardItem(laundry(memo: toggled))))
    }

    @Test("無料プランで消せるのは自分が添えた画像だけ")
    func deletableIdsOnFreePlan() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(images: [ownImage, partnerImage]))

        // Act

        let actual = viewModel.image.deletableIds

        // Assert

        #expect(actual == ["own-image"])
    }

    @Test("拡大表示の画面で消すと、その画像を家事から消す")
    func deleteImageRemovesImage() async throws {
        // Arrange

        let removed = TestBox<[ImageCall]>(value: [])
        let viewModel = fixture.makeViewModel(
            item: laundry(images: [ownImage]),
            houseworkClient: .init(removeImageHandler: { houseworkId, image, _ in
                removed.value.append(.init(houseworkId: houseworkId, images: [image]))
            })
        )

        // Act

        try await viewModel.image.deleteImage(ownImage)

        // Assert

        #expect(removed.value == [ImageCall(houseworkId: "laundry", images: [ownImage])])
    }

    @Test("詳細のプランが変わると、画像の欄のプランも変わる")
    func contextChangedPropagates() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry())
        var context = viewModel.context
        context.isPremium = true

        // Act

        viewModel.send(.contextChanged(context))

        // Assert

        #expect(viewModel.image.context == .init(account: fixture.account, isPremium: true))
    }

    @Test("詳細を閉じると、画像の欄も操作を受け付けない")
    func closePropagates() {
        // Arrange

        let viewModel = fixture.makeViewModel(item: laundry(), isPremium: true)
        viewModel.close()

        // Act

        viewModel.image.send(.addTapped(.library))

        // Assert

        #expect(viewModel.image.state == .init(item: boardItem(laundry())))
    }

}

private extension HouseworkDetailViewModelImageTest {

    struct ImageCall: Equatable {

        let houseworkId: String
        let images: [HouseworkImage]

    }

    func laundry(
        memo: HouseworkMemo? = nil,
        images: [HouseworkImage]? = nil // swiftlint:disable:this discouraged_optional_collection
    ) -> HouseworkItem {
        .makeForTest(
            id: "laundry",
            indexedDate: .previewDate(year: 2026, month: 1, day: 1),
            title: "洗濯",
            point: 10,
            memo: memo,
            images: images
        )
    }

    func boardItem(_ item: HouseworkItem) -> HouseworkBoardItem {
        .init(originalItem: item, isRegistered: true)
    }

}

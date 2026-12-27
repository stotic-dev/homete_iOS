//
//  HouseworkImageFailureBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事詳細の画像の欄・拡大表示で、家事の書き込みに失敗したとき
///
/// 書き込みの失敗の注入はfixtureでしか作れない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .houseworkDetailImagesFailsOnce))
struct HouseworkImageFailureBehaviorTests {

    @Test("選んだ画像を添えるのに失敗すると、画像を選ぶ画面が閉じて、画像を変えずに画像の欄にエラーを出す")
    func pickImagesFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImagesFailsOnce)
        try driver.perform("addImage", ["source": "library"])

        // Act

        try await driver.performAndSettle("pickImages", ["count": "1"])

        // Assert

        var image = initialImage
        image.error = "noNetwork"
        let expected = detailSnapshot(
            image: image,
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "dismissImageError", summary: "画像の欄のエラーのアラートを閉じる"),
            ]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("拡大表示で画像を消すのに失敗すると、消さずに拡大表示に留まってエラーを出す")
    func deleteImageFails() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImagesFailsOnce)
        try driver.perform("openImage", ["id": "own-image"])
        try driver.perform("deleteImage")

        // Act

        try await driver.performAndSettle("confirmDeleteImage")

        // Assert

        var image = initialImage
        image.viewerImageId = "own-image"
        image.error = "noNetwork"
        let expected = detailSnapshot(
            image: image,
            currentScreen: .houseworkImageViewer,
            availableActions: [ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる")]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("拡大表示のエラーを閉じると、同じ画像の拡大表示の操作が並び直す")
    func dismissViewerError() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImagesFailsOnce)
        try driver.perform("openImage", ["id": "own-image"])
        try driver.perform("deleteImage")
        try await driver.performAndSettle("confirmDeleteImage")

        // Act

        try driver.perform("dismissError")

        // Assert

        var image = initialImage
        image.viewerImageId = "own-image"
        let expected = detailSnapshot(
            image: image,
            currentScreen: .houseworkImageViewer,
            availableActions: [
                ActionDescriptor(name: "showImage", summary: "横にスワイプして、表示する画像を変える", arguments: ["id"]),
                ActionDescriptor(name: "deleteImage", summary: "表示している画像の消すボタンを押す（消す前の確認を出す）"),
                ActionDescriptor(name: "close", summary: "拡大表示の閉じるボタンを押す"),
            ]
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// detail-images-fails-onceの、開いたときの画像の欄（プレミアムプランなので同居人の画像も消せる）
    private var initialImage: HouseworkDetailImageSnapshot {
        .init(
            addState: "available",
            images: [.init(id: "own-image", uploaderId: "own"), .init(id: "partner-image", uploaderId: "partner")],
            remainingCount: 8,
            deletableImageIds: ["own-image", "partner-image"]
        )
    }

    /// detail-images-fails-onceの洗濯の詳細
    private func detailSnapshot(
        image: HouseworkDetailImageSnapshot,
        currentScreen: ScreenName,
        availableActions: [ActionDescriptor]
    ) -> AppSnapshot {
        let laundry = HouseworkDetailItemSnapshot(id: "laundry", title: "洗濯", point: 10, state: "incomplete")
        return AppSnapshot(
            currentScreen: currentScreen,
            availableActions: availableActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: image,
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            )
        )
    }

}

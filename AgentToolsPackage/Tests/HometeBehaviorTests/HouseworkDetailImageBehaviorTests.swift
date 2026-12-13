//
//  HouseworkDetailImageBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct HouseworkDetailImageBehaviorTests {

    @Test("フォトライブラリで写真を選ぶと、画像を選ぶ画面が閉じて、選んだ画像を後ろに並べて添える")
    func pickImages() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)
        try driver.perform("addImage", ["source": "library"])

        // Act

        try await driver.performAndSettle("pickImages", ["count": "2"])

        // Assert

        let expected = detailSnapshot(
            image: .init(
                addState: "available",
                images: storedImages + [
                    .init(id: "image-1", uploaderId: "own"),
                    .init(id: "image-2", uploaderId: "own"),
                ],
                remainingCount: 6,
                deletableImageIds: ["image-1", "image-2", "own-image", "partner-image"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("画像を選ぶ画面を選ばずに閉じると、何も添えずに詳細に戻る")
    func cancelPick() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)
        try driver.perform("addImage", ["source": "camera"])

        // Act

        try driver.perform("cancel")

        // Assert

        #expect(driver.snapshot == detailSnapshot(image: initialImage))
    }

    @Test("サムネイルを押すと拡大表示を出し、閉じる操作だけが並ぶ")
    func openImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)

        // Act

        try driver.perform("openImage", ["id": "partner-image"])

        // Assert

        var image = initialImage
        image.viewerImageId = "partner-image"
        let expected = detailSnapshot(
            image: image,
            currentScreen: .houseworkImageViewer,
            availableActions: [ActionDescriptor(name: "close", summary: "拡大表示の閉じるボタンを押す")]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("無料プランで画像の欄の追加ボタンを押すと、ペイウォールを出し、閉じる操作だけが並ぶ")
    func showPremium() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)

        // Act

        try driver.perform("showPremium")

        // Assert

        let laundry = HouseworkDetailItemSnapshot(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "incomplete",
            memo: .init(
                text: "",
                checklist: [
                    .init(id: "detergent", title: "洗剤", isChecked: true),
                    .init(id: "softener", title: "柔軟剤", isChecked: false),
                ]
            )
        )
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [ActionDescriptor(name: "closePaywall", summary: "ペイウォールを閉じる")],
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: .init(addState: "premiumRequired", isPresentedPaywall: true),
                primaryAction: "complete",
                menuActions: ["postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// detail-imagesで添えてある画像
    private let storedImages: [HouseworkDetailImageSnapshot.Image] = [
        .init(id: "own-image", uploaderId: "own"),
        .init(id: "partner-image", uploaderId: "partner"),
    ]

    /// detail-imagesの、開いたときの画像の欄（プレミアムプランなので同居人の画像も消せる）
    private var initialImage: HouseworkDetailImageSnapshot {
        .init(
            addState: "available",
            images: storedImages,
            remainingCount: 8,
            deletableImageIds: ["own-image", "partner-image"]
        )
    }

    /// detail-imagesの洗濯の詳細
    private func detailSnapshot(
        image: HouseworkDetailImageSnapshot,
        currentScreen: ScreenName = .houseworkDetail,
        availableActions: [ActionDescriptor]? = nil // swiftlint:disable:this discouraged_optional_collection
    ) -> AppSnapshot {
        let laundry = HouseworkDetailItemSnapshot(id: "laundry", title: "洗濯", point: 10, state: "incomplete")
        return AppSnapshot(
            currentScreen: currentScreen,
            availableActions: availableActions ?? [
                ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
                ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
                ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
                ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
                ActionDescriptor(
                    name: "addImage",
                    summary: "画像の欄の追加ボタンから選ぶ（source: library・camera。画像を選ぶ画面を出す）",
                    arguments: ["source"]
                ),
                ActionDescriptor(name: "openImage", summary: "画像のサムネイルを押す（拡大表示を出す）", arguments: ["id"]),
                ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
            ],
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: image,
                primaryAction: "complete",
                menuActions: ["postpone", "remove"]
            )
        )
    }

}

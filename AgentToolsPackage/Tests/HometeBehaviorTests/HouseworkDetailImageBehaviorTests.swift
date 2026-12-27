//
//  HouseworkDetailImageBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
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

    @Test("サムネイルを押すと拡大表示を出し、ほかの画像への切り替え・表示している画像を消す・閉じる操作が並ぶ")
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
            availableActions: viewerActions
        )
        #expect(driver.snapshot == expected)
    }

    @Test("拡大表示で消すボタンを押すと、消す前の確認を出す")
    func deleteImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)
        try driver.perform("openImage", ["id": "own-image"])

        // Act

        try driver.perform("deleteImage")

        // Assert

        var image = initialImage
        image.viewerImageId = "own-image"
        image.deletingImageId = "own-image"
        let expected = detailSnapshot(
            image: image,
            currentScreen: .houseworkImageViewer,
            availableActions: [
                ActionDescriptor(name: "confirmDeleteImage", summary: "消す前の確認で「消す」を押す"),
                ActionDescriptor(name: "cancelDeleteImage", summary: "消す前の確認で「キャンセル」を押す"),
            ]
        )
        #expect(driver.snapshot == expected)
    }

    @Test("確認で「消す」を押すと、表示していた画像を家事から消し、残った同居人の画像へ移る")
    func confirmDeleteImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)
        try driver.perform("openImage", ["id": "own-image"])
        try driver.perform("deleteImage")

        // Act

        try await driver.performAndSettle("confirmDeleteImage")

        // Assert

        let actual = try await DeleteResult(snapshot: driver.snapshot, serverItems: driver.serverItems())
        let expected = DeleteResult(
            snapshot: detailSnapshot(
                image: .init(
                    addState: "available",
                    images: [.init(id: "partner-image", uploaderId: "partner")],
                    remainingCount: 9,
                    deletableImageIds: ["partner-image"],
                    viewerImageId: "partner-image"
                ),
                currentScreen: .houseworkImageViewer,
                availableActions: [
                    ActionDescriptor(name: "deleteImage", summary: "表示している画像の消すボタンを押す（消す前の確認を出す）"),
                    ActionDescriptor(name: "close", summary: "拡大表示の閉じるボタンを押す"),
                ]
            ),
            serverItems: [laundryWithPartnerImage]
        )
        #expect(actual == expected)
    }

    @Test("確認で「消す」を押してから消し終えるまでは、全画面の通信中の表示で何も操作できない")
    func deletingImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)
        try driver.perform("openImage", ["id": "own-image"])
        try driver.perform("deleteImage")

        // Act

        try driver.perform("confirmDeleteImage")

        // Assert

        var image = initialImage
        image.viewerImageId = "own-image"
        image.isDeletingImage = true
        let expected = detailSnapshot(image: image, currentScreen: .houseworkImageViewer, availableActions: [])
        #expect(driver.snapshot == expected)
    }

    @Test("確認で「キャンセル」を押すと、消さずに拡大表示へ戻る")
    func cancelDeleteImage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailImages)
        try driver.perform("openImage", ["id": "own-image"])
        try driver.perform("deleteImage")

        // Act

        try driver.perform("cancelDeleteImage")

        // Assert

        var image = initialImage
        image.viewerImageId = "own-image"
        let expected = detailSnapshot(
            image: image,
            currentScreen: .houseworkImageViewer,
            availableActions: viewerActions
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
                menuActions: ["request", "postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// 消した後の画面と、サーバーの家事
    struct DeleteResult: Equatable {

        let snapshot: AppSnapshot
        let serverItems: [HouseworkItem]

    }

    /// 画像が2枚あり、どちらも消せるときの拡大表示の操作
    private let viewerActions = [
        ActionDescriptor(name: "showImage", summary: "横にスワイプして、表示する画像を変える", arguments: ["id"]),
        ActionDescriptor(name: "deleteImage", summary: "表示している画像の消すボタンを押す（消す前の確認を出す）"),
        ActionDescriptor(name: "close", summary: "拡大表示の閉じるボタンを押す"),
    ]

    /// 自分の画像を消した後の、サーバーの洗濯
    private var laundryWithPartnerImage: HouseworkItem {
        let today = Date(timeIntervalSince1970: 1_767_193_200)
        return HouseworkItem(
            id: "laundry",
            indexedDate: .init(value: today),
            title: "洗濯",
            point: 10,
            state: .incomplete,
            executors: [],
            effort: .normal,
            executedAt: nil,
            templateHouseworkItemId: nil,
            createdAt: today,
            images: [.init(
                id: "partner-image",
                storagePath: "Cohabitant/fixture-cohabitant/Houseworks/laundry/partner-image.jpg",
                uploaderId: "partner"
            )]
        )
    }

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
                ActionDescriptor(name: "request", summary: "「お願いする…」を押す（お願いする人を選ぶシートを出す）"),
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
                menuActions: ["request", "postpone", "remove"]
            )
        )
    }

}

//
//  RegisterHouseworkImageBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事の登録シートで、入力中の家事に画像を添える
@MainActor
@Suite(.supported(by: .registerPremium))
struct RegisterHouseworkImageBehaviorTests {

    @Test("フォトライブラリで2枚選ぶと、入力中の家事に選んだ順に画像を添える")
    func pickImages() async throws {
        // Arrange

        let driver = try await manualTabDriver()
        try driver.perform("addImage", ["source": "library"])

        // Act

        try await driver.performAndSettle("pickImages", ["count": "2"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .registerHousework,
            availableActions: [registerSelectTabAction()]
                + registerManualInputActions(imageActions: [registerAddImageAction, registerRemoveImageAction])
                + [registerToggleSaveAsFrequentAction, registerUseHistoryAction, registerCancelAction],
            registerHouseworkHost: .init(),
            registerHousework: .init(
                selectedTab: "manual",
                frequentSections: registerFrequentSections,
                categories: registerCategories,
                input: .init(imageIds: ["id-1", "id-2"], imageAddState: "available"),
                history: [.init(title: "ゴミ出し", point: 5)],
                requestCandidateIds: ["partner"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("サムネイルを押して「外す」を押すと、その画像だけを入力から外す")
    func removeImage() async throws {
        // Arrange

        let driver = try await manualTabDriver()
        try driver.perform("addImage", ["source": "library"])
        try await driver.performAndSettle("pickImages", ["count": "2"])
        try driver.perform("removeImage", ["id": "id-1"])

        // Act

        try driver.perform("confirmRemoveImage")

        // Assert

        let expected = RegisterHouseworkSnapshot(
            selectedTab: "manual",
            frequentSections: registerFrequentSections,
            categories: registerCategories,
            input: .init(imageIds: ["id-2"], imageAddState: "available"),
            history: [.init(title: "ゴミ出し", point: 5)],
            requestCandidateIds: ["partner"]
        )
        #expect(driver.snapshot.registerHousework == expected)
    }

    @Test("画像を添えて登録すると、画像を付けた今日の家事として書き込み、シートを閉じる")
    func registerWithImage() async throws {
        // Arrange

        let driver = try await manualTabDriver()
        try driver.perform("addImage", ["source": "camera"])
        try await driver.performAndSettle("takePhoto")
        try driver.perform("inputTitle", ["title": "窓拭き"])

        // Act

        try await driver.performAndSettle("register")

        // Assert

        let actual = try await RegisterResult(snapshot: driver.snapshot, serverItems: driver.serverItems())
        let expected = RegisterResult(
            snapshot: registerHostSnapshot(lastOutcome: "registered"),
            serverItems: [
                HouseworkItem(
                    id: "id-2",
                    indexedDate: .init(value: today),
                    title: "窓拭き",
                    point: 10,
                    state: .incomplete,
                    executors: [],
                    effort: .normal,
                    executedAt: nil,
                    templateHouseworkItemId: nil,
                    createdAt: now,
                    images: [
                        HouseworkImage(
                            id: "id-1",
                            storagePath: "Cohabitant/fixture-cohabitant/Houseworks/id-2/id-1.jpg",
                            uploaderId: "own"
                        ),
                    ]
                ),
            ]
        )
        #expect(actual == expected)
    }

}

private extension RegisterHouseworkImageBehaviorTests {

    struct RegisterResult: Equatable {

        let snapshot: AppSnapshot
        let serverItems: [HouseworkItem]

    }

    /// シナリオの今日（2026/1/1 0:00 JST）
    var today: Date {
        Date(timeIntervalSince1970: 1_767_193_200)
    }

    /// シナリオの現在日時（2026/1/1 12:00 JST）
    var now: Date {
        Date(timeIntervalSince1970: 1_767_236_400)
    }

    /// 登録シートを開いて「新しく入力」タブにした状態
    func manualTabDriver() async throws -> BehaviorDriver {
        let driver = try await settledFrequentDriver(.registerPremium)
        try await driver.performAndSettle("openRegister")
        try driver.perform("selectTab", ["tab": "manual"])
        return driver
    }

}

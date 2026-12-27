//
//  HouseworkBoardTemplatePostponeBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事ボードで、登録済みのテンプレートの家事を別の日へまわす（ADR-0064・ADR-0087）
@MainActor
struct HouseworkBoardTemplatePostponeBehaviorTests {

    @Test("テンプレートがある日に、お願いして登録済みになったテンプレートの家事を明日へまわすと、今日の一覧から消える")
    func postponeRegisteredTemplateHousework() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardTemplateRequested)

        // Act

        try await driver.performAndSettle("menu", ["id": "bath-today", "action": "postponeToTomorrow"])

        // Assert

        #expect(driver.snapshot.houseworkBoard?.items == [boardLaundry, boardCleaning])
    }

    @Test("まわした先の日には、まわしたテンプレートの家事が単発の家事として1件並ぶ")
    func postponedHouseworkAppearsOnDestination() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardTemplateRequested)
        try await driver.performAndSettle("menu", ["id": "bath-today", "action": "postponeToTomorrow"])

        // Act

        try await driver.performAndSettle("selectDate", ["date": "2026-01-02"])

        // Assert

        // まわした先の家事のIDは、家事の一覧のStoreが書き込むときに振るので、出てきた値を使う
        let actual = driver.snapshot.houseworkBoard?.items
        let movedId = actual?.first?.id ?? ""
        // 明日の家事は、さらに明日へまわすメニューを出さない。パートナーへのお願いはまわした先へ引き継ぐ
        let expected = [
            boardItem(
                movedId,
                title: "風呂掃除",
                point: 15,
                menuActions: ["complete", "remove"],
                date: "2026-01-02",
                requesteeId: "partner"
            ),
        ]
        #expect(actual == expected)
    }

}

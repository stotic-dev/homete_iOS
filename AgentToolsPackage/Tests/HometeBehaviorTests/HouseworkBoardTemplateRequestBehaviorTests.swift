//
//  HouseworkBoardTemplateRequestBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事ボードで、テンプレートから出しているまだ登録していない家事も含めてまとめてお願いする（ADR-0087）
@MainActor
struct HouseworkBoardTemplateRequestBehaviorTests {

    @Test("登録済みの家事とテンプレートの家事をまとめてお願いすると、どちらもパートナーにお願いした家事として並ぶ")
    func bulkRequestWithTemplateHousework() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkBoardTemplate)
        try driver.perform("startSelecting")
        try driver.perform("toggleSelection", ["id": "laundry"])
        try driver.perform("toggleSelection", ["id": "template-bath-20260101"])
        try await driver.performAndSettle("bulk", ["action": "request"])

        // Act

        try await driver.performAndSettle("request")

        // Assert

        // 2人暮らしで、パートナーのほかにお願いし直せる人がいないので、行のメニューにお願いを出さない
        let requestedMenu = ["complete", "postponeToTomorrow", "remove"]
        let expected = [
            boardItem("laundry", title: "洗濯", point: 10, menuActions: requestedMenu, requesteeId: "partner"),
            boardCleaning,
            boardItem(
                "template-bath-20260101",
                title: "風呂掃除",
                point: 15,
                menuActions: requestedMenu,
                requesteeId: "partner"
            ),
        ]
        #expect(driver.snapshot.houseworkBoard?.items == expected)
    }

}

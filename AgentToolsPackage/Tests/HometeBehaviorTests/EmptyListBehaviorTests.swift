//
//  EmptyListBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 並べる家事が無い一覧。並べるものが無いときに出さない操作（完了にする・ありがとうを伝える・メニューなど）を確かめる
@MainActor
@Suite(.supported(by: .houseworkBoardEmpty))
struct EmptyListBehaviorTests {

    @Test("家事が無い家事ボードは、日付・タブ・選択・テンプレート・追加の操作だけが並ぶ")
    func houseworkBoard() async throws {
        // Act

        let driver = try await settledBoardDriver(.houseworkBoardEmpty)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(complete: false, menu: false, openDetail: false),
            houseworkBoard: freePlanBoard(pastIncompleteDates: [], items: [])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("今日の未完了の家事が無い一覧は、何も操作が並ばない")
    func incompleteHouseworkList() async throws {
        // Act

        let driver = try await BehaviorDriver(.incompleteHouseworkListEmpty)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .incompleteHouseworkList,
            availableActions: [],
            incompleteHouseworkList: .init(items: [])
        )
        #expect(driver.snapshot == expected)
    }

    @Test("ありがとうを伝えられる今日の家事が無い一覧は、何も操作が並ばない")
    func thanksToday() async throws {
        // Act

        let driver = try await BehaviorDriver(.thanksTodayEmpty)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .thanksTargetList,
            availableActions: [],
            thanksTargetList: .init(items: [], notSentCount: 0)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("過去のありがとう漏れが無い一覧は、何も操作が並ばない")
    func thanksPast() async throws {
        // Act

        let driver = try await BehaviorDriver(.thanksPastEmpty)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .pastThanksTargetList,
            availableActions: [],
            thanksTargetList: .init(items: [], notSentCount: 0)
        )
        #expect(driver.snapshot == expected)
    }

}

//
//  CohabitantJoinBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 招待リンクからグループに参加する画面。開く元の画面は代役（`FixtureCohabitantJoinHost`）が受け持つ。
/// 招待のClientはfixtureにしか向けていないので、fixtureでしか動かせない（`Scenario.requiresFixture`）
@MainActor
@Suite(.supported(by: .cohabitantJoin))
struct CohabitantJoinBehaviorTests {

    @Test("開くと招待の概要を取得し、招待した人の名前を出して参加を確かめる")
    func start() async throws {
        // Act

        let driver = try await settledJoinDriver(.cohabitantJoin)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: [joinAction] + closeActions,
            cohabitantJoinHost: .init(),
            cohabitantJoin: .init(state: "confirming", inviterName: "はなこ")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("「参加する」を押すと、グループに参加した演出を出し、アカウントにグループのIDを入れる")
    func join() async throws {
        // Arrange

        let driver = try await settledJoinDriver(.cohabitantJoin)

        // Act

        try await driver.performAndSettle("join")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: closeActions,
            cohabitantJoinHost: .init(cohabitantId: "invited-cohabitant"),
            cohabitantJoin: .init(state: "completed")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("参加している途中も、閉じるボタンだけで閉じられる")
    func joinInProgress() async throws {
        // Arrange

        let driver = try await settledJoinDriver(.cohabitantJoin)

        // Act

        try driver.perform("join")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: [closeAction],
            cohabitantJoinHost: .init(),
            cohabitantJoin: .init(state: "processing")
        )
        #expect(driver.snapshot == expected)
        await driver.introspector.settle()
    }

    @Test("自分のグループの招待リンクで参加すると、すでにメンバーであることを出す")
    func joinAlreadyMember() async throws {
        // Arrange

        let driver = try await settledJoinDriver(.cohabitantJoinAlreadyMember)

        // Act

        try await driver.performAndSettle("join")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: closeActions,
            cohabitantJoinHost: .init(cohabitantId: "invited-cohabitant"),
            cohabitantJoin: .init(state: "alreadyMember")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("参加できなければ、理由を出し、アカウントのグループは変えない")
    func joinFails() async throws {
        // Arrange

        let driver = try await settledJoinDriver(.cohabitantJoinFails)

        // Act

        try await driver.performAndSettle("join")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: closeActions,
            cohabitantJoinHost: .init(),
            cohabitantJoin: .init(state: "failed", failure: "alreadyJoined")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("オフラインと分かっていれば、「参加する」を押しても関数を呼ばず、オフラインの失敗を出す")
    func joinOffline() async throws {
        // Arrange

        let driver = try await settledJoinDriver(.cohabitantJoinOffline)

        // Act

        try await driver.performAndSettle("join")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: closeActions,
            cohabitantJoinHost: .init(),
            cohabitantJoin: .init(state: "failed", failure: "offline")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("招待リンクの有効期限が切れていれば、参加ボタンを押す前に失敗を出す")
    func startExpired() async throws {
        // Act

        let driver = try await settledJoinDriver(.cohabitantJoinExpired)

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: closeActions,
            cohabitantJoinHost: .init(),
            cohabitantJoin: .init(state: "failed", failure: "expired")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("閉じると参加の画面を閉じ、招待リンクを開き直せる")
    func close() async throws {
        // Arrange

        let driver = try await settledJoinDriver(.cohabitantJoin)

        // Act

        try await driver.performAndSettle("close")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .cohabitantJoinHost,
            availableActions: [
                ActionDescriptor(name: "openJoin", summary: "招待リンクを開く（グループに参加する画面を出す）"),
            ],
            cohabitantJoinHost: .init()
        )
        #expect(driver.snapshot == expected)
    }

}

private extension CohabitantJoinBehaviorTests {

    var joinAction: ActionDescriptor {
        ActionDescriptor(name: "join", summary: "「参加する」を押す")
    }

    var closeAction: ActionDescriptor {
        ActionDescriptor(name: "close", summary: "閉じる（閉じるボタン・「あとで」・参加を終えたあとのボタン）")
    }

    /// 参加の画面は全画面で出すので、下へスワイプして閉じる操作は無い
    var closeActions: [ActionDescriptor] {
        [closeAction]
    }

    /// iOSでシートが出たときに招待の概要を取得するのと同じく、取得を終えてから始める
    func settledJoinDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

}

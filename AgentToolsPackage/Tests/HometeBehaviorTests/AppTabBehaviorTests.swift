//
//  AppTabBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// ログイン後のタブの画面。起動してホームに入ってから、タブを切り替える・招待リンクから参加する（doc/adr/0086）
@MainActor
@Suite(.supported(by: .launchLoggedIn), .tearsDownScenarios)
struct AppTabBehaviorTests {

    private let notJoinedHome = AppLaunchSnapshot(screen: "home", accountId: "own", isAnonymous: false)
    private let joinedHome = AppLaunchSnapshot(
        screen: "home",
        accountId: "own",
        isAnonymous: false,
        cohabitantId: "invited-cohabitant"
    )
    private let joinActions = [
        ActionDescriptor(name: "join", summary: "「参加する」を押す"),
        ActionDescriptor(name: "close", summary: "閉じる（閉じるボタン・「あとで」・参加を終えたあとのボタン）"),
    ]

    @Test("家事のタブを押すと、家事ボードを出し、家事ボードの操作とタブの操作を並べる")
    func selectHouseworkTab() async throws {
        // Arrange

        let driver = try await settledDriver(.launchLoggedIn)

        // Act

        try await driver.performAndSettle("selectAppTab", ["tab": "homework"])

        // Assert

        var expected = AppSnapshot(
            currentScreen: .houseworkBoard,
            availableActions: boardDefaultActions(complete: false, menu: false, openDetail: false)
                + [AppTabExpectations.selectAppTab, AppTabExpectations.openJoin],
            houseworkBoard: freePlanBoard(pastIncompleteDates: [], items: []),
            appLaunch: .init(screen: "home", accountId: "own", isAnonymous: false, cohabitantId: "fixture-cohabitant")
        )
        expected.appTab = .init(selectedTab: "homework")
        #expect(driver.snapshot == expected)
    }

    @Test("選んでいるタブは、iOSで一番上まで戻す動きをまだ再現しないので、押せない")
    func selectCurrentTabIsRejected() async throws {
        // Arrange

        let driver = try await settledDriver(.launchLoggedIn)

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("selectAppTab", ["tab": "dashboard"])
        }

        // Assert

        #expect(error?.code == .invalidArguments)
    }

    @Test("グループに入っていないホームで招待リンクを開くと、参加画面をタブの画面の上に全画面で出す")
    func openInvitationLink() async throws {
        // Arrange

        let driver = try await settledDriver(.launchNotJoined)

        // Act

        try await driver.performAndSettle("openJoin")

        // Assert

        var expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: joinActions,
            cohabitantJoin: .init(state: "confirming", inviterName: "はなこ"),
            appLaunch: notJoinedHome
        )
        expected.screenStack = [
            ScreenLayer(screen: .launchHome, presentation: .root),
            ScreenLayer(screen: .cohabitantJoin, presentation: .fullScreen),
        ]
        expected.appTab = .init(selectedTab: "dashboard")
        #expect(driver.snapshot == expected)
    }

    @Test("参加すると、参加画面に参加できたことを出し、下のホームの中身をダッシュボードに入れ替える")
    func joinFromInvitationLink() async throws {
        // Arrange

        let driver = try await settledDriver(.launchNotJoined)
        try await driver.performAndSettle("openJoin")

        // Act

        try await driver.performAndSettle("join")

        // Assert

        var expected = AppSnapshot(
            currentScreen: .cohabitantJoin,
            availableActions: [joinActions[1]],
            cohabitantJoin: .init(state: "completed"),
            appLaunch: joinedHome
        )
        expected.screenStack = [
            ScreenLayer(screen: .dashboard, presentation: .root),
            ScreenLayer(screen: .cohabitantJoin, presentation: .fullScreen),
        ]
        expected.appTab = .init(selectedTab: "dashboard")
        #expect(driver.snapshot == expected)
    }

    @Test("参加してから参加画面を閉じると、参加したグループのホームのダッシュボードに戻る")
    func closeAfterJoining() async throws {
        // Arrange

        let driver = try await settledDriver(.launchNotJoined)
        try await driver.performAndSettle("openJoin")
        try await driver.performAndSettle("join")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == AppTabExpectations.homeDashboard(appLaunch: joinedHome))
    }

    @Test("参加せずに参加画面を閉じると、未登録のホームに戻り、同じ招待で参加画面を出し直さない")
    func closeWithoutJoining() async throws {
        // Arrange

        let driver = try await settledDriver(.launchNotJoined)
        try await driver.performAndSettle("openJoin")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        #expect(driver.snapshot == AppTabExpectations.unregisteredHome(appLaunch: notJoinedHome))
    }

}

private extension AppTabBehaviorTests {

    func settledDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

}

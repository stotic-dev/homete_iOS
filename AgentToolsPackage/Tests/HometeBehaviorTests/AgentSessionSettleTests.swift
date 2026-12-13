//
//  AgentSessionSettleTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 外部依存の向き先ごとの待ち方を差し込んだ`settle()`
@MainActor
struct AgentSessionSettleTests {

    @Test("外部依存の反映を待つ処理を1回待ち、その間に始まった処理も終わるまで待つ")
    func settleWaitsForBackendAndTasksStartedMeanwhile() async throws {
        // Arrange

        let environment = Scenario.today.makeEnvironment(storage: .inMemory())
        let backendWait = BackendWaitRecorder()
        let session = AgentSession(
            root: environment.session.root,
            houseworkListStore: environment.session.houseworkListStore,
            tasks: environment.session.tasks,
            waitForBackend: { backendWait.wait() }
        )
        let introspector = AppIntrospector(session: session)
        try introspector.perform(ActionRequest(action: "complete", arguments: ["id": "laundry"]))
        // 反映を待つ間に、書き込みの処理を始める
        backendWait.onWait = {
            try? introspector.perform(ActionRequest(action: "save", arguments: [:]))
        }

        // Act

        await session.settle()

        // Assert

        // 外部依存の待ちが無いfixtureで、保存を押して待ったときと同じ状態になる
        let reference = BehaviorDriver(.today)
        try reference.perform("complete", ["id": "laundry"])
        try await reference.performAndSettle("save")
        #expect(introspector.snapshot() == reference.snapshot)
        #expect(backendWait.count == 1)
    }

}

@MainActor
private final class BackendWaitRecorder {

    var onWait: () -> Void = {}
    private(set) var count = 0

    func wait() {
        count += 1
        onWait()
    }

}

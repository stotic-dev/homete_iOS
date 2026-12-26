//
//  ScenarioTearDownTrait.swift
//  AgentToolsPackage
//

import HometeScenarioSupport
import Testing

/// テストの中で作った`BehaviorDriver`のシナリオを、テストの後に片付ける
///
/// 終わらない購読を始めるシナリオ（いつもの家事など）を使うテストに付ける。テストが失敗・途中で投げても片付ける
struct ScenarioTearDownTrait: TestTrait, SuiteTrait, TestScoping {

    var isRecursive: Bool {
        true
    }

    func provideScope(
        for _: Test,
        testCase: Test.Case?,
        performing function: @Sendable () async throws -> Void
    ) async throws {
        // スイートの単位では何もせず、テストケースごとに片付ける
        guard testCase != nil else {
            try await function()
            return
        }
        try await ScenarioTearDownScope.withRegistry(performing: function)
    }

}

extension Trait where Self == ScenarioTearDownTrait {

    /// テストの中で作った`BehaviorDriver`のシナリオを、テストの後に片付ける
    static var tearsDownScenarios: Self {
        Self()
    }

}

/// `BehaviorDriver`が作ったシナリオの環境を、テストの間だけ覚えておく
enum ScenarioTearDownScope {

    @TaskLocal static var registry: Registry?

    /// 中で作った`BehaviorDriver`のシナリオを、`function`の後に片付ける（投げても片付ける）
    nonisolated(nonsending) static func withRegistry<Result: Sendable>(
        performing function: nonisolated(nonsending) () async throws -> Result
    ) async throws -> Result {
        let registry = await Registry()
        let result: Result
        do {
            result = try await $registry.withValue(registry, operation: function)
        } catch {
            await registry.tearDownAll()
            throw error
        }
        await registry.tearDownAll()
        return result
    }

    @MainActor
    final class Registry {

        private var environments: [ScenarioEnvironment] = []

        func register(_ environment: ScenarioEnvironment) {
            environments.append(environment)
        }

        func tearDownAll() async {
            let registered = environments
            environments = []
            for environment in registered {
                await environment.tearDown()
            }
        }

    }

}

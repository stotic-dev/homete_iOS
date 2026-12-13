//
//  ScenarioBackendTests.swift
//  AgentToolsPackage
//

import HometeScenarioSupport
import Testing

/// シナリオごとに動かせる外部依存の向き先
struct ScenarioBackendTests {

    @Test("書き込みの失敗・テンプレートの保存の競合を注入するシナリオはfixtureだけ、それ以外はfixtureとエミュレーターの両方で動く")
    func supportedBackendsPerScenario() {
        // Act

        let actual = Dictionary(uniqueKeysWithValues: Scenario.all.map { ($0.name, $0.supportedBackends) })

        // Assert

        let expected: [String: [ScenarioBackend]] = [
            "empty": [.fixture, .emulator],
            "today": [.fixture, .emulator],
            "complete-fails-once": [.fixture],
            "completed-by-partner": [.fixture, .emulator],
            "template-registered-by-partner": [.fixture, .emulator],
            "memo-new": [.fixture, .emulator],
            "memo-edit": [.fixture, .emulator],
            "memo-new-premium": [.fixture, .emulator],
            "template-none": [.fixture, .emulator],
            "template-weekly": [.fixture, .emulator],
            "template-other-editor": [.fixture, .emulator],
            "template-conflict": [.fixture],
            "detail": [.fixture, .emulator],
            "detail-completed": [.fixture, .emulator],
            "detail-postpone-same-title": [.fixture, .emulator],
            "detail-images": [.fixture, .emulator],
            "contribution": [.fixture, .emulator],
            "contribution-premium": [.fixture, .emulator],
        ]
        #expect(actual == expected)
    }

}

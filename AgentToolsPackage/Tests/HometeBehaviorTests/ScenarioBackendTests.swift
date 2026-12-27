//
//  ScenarioBackendTests.swift
//  AgentToolsPackage
//

import HometeScenarioSupport
import Testing

/// シナリオごとに動かせる外部依存の向き先
struct ScenarioBackendTests {

    @Test("書き込み・グループの購読の失敗を注入するシナリオと家事テンプレート・いつもの家事・家事登録・プロフィール設定の画面のシナリオはfixtureだけ、それ以外はfixtureとエミュレーターの両方で動く")
    func supportedBackendsPerScenario() {
        // Act

        let actual = Dictionary(uniqueKeysWithValues: Scenario.all.map { ($0.name, $0.supportedBackends) })

        // Assert

        let expected = Self.expectedBackends
        #expect(actual == expected)
    }

    /// シナリオの名前ごとの、動かせる向き先
    static let expectedBackends: [String: [ScenarioBackend]] = [
        "empty": [.fixture, .emulator],
        "today": [.fixture, .emulator],
        "complete-fails-once": [.fixture],
        "completed-by-partner": [.fixture, .emulator],
        "template-registered-by-partner": [.fixture, .emulator],
        "memo-new": [.fixture, .emulator],
        "memo-edit": [.fixture, .emulator],
        "memo-new-premium": [.fixture, .emulator],
        "template-none": [.fixture],
        "template-weekly": [.fixture],
        "template-other-editor": [.fixture],
        "template-conflict": [.fixture],
        "detail": [.fixture, .emulator],
        "detail-completed": [.fixture, .emulator],
        "detail-postpone-same-title": [.fixture, .emulator],
        "detail-thanks-received": [.fixture, .emulator],
        "detail-images": [.fixture, .emulator],
        "detail-requested": [.fixture, .emulator],
        "contribution": [.fixture, .emulator],
        "contribution-premium": [.fixture, .emulator],
        "profile": [.fixture],
        "profile-with-image": [.fixture],
        "profile-save-fails": [.fixture],
        "frequent-none": [.fixture],
        "frequent-registered": [.fixture],
        "frequent-limit": [.fixture],
        "frequent-save-fails-once": [.fixture],
        "frequent-load-fails": [.fixture],
        "register": [.fixture],
        "register-frequent-limit": [.fixture],
        "register-fails-once": [.fixture],
        "register-frequent-save-fails": [.fixture],
        "thanks-today": [.fixture, .emulator],
        "thanks-past": [.fixture, .emulator],
        "thanks-fails-once": [.fixture],
        "paywall": [.fixture],
        "paywall-cancel": [.fixture],
        "paywall-pending": [.fixture],
        "paywall-fails": [.fixture],
        "paywall-restorable": [.fixture],
        "paywall-load-fails-once": [.fixture],
        "paywall-plan-change": [.fixture],
        "subscription-management": [.fixture],
        "subscription-management-restore-not-found": [.fixture],
        "subscription-management-restore-fails": [.fixture],
        "board": [.fixture, .emulator],
        "board-postpone-same-title": [.fixture, .emulator],
        "board-write-fails-once": [.fixture],
        "board-offline": [.fixture, .emulator],
        "board-template": [.fixture, .emulator],
        "board-template-requested": [.fixture, .emulator],
        "incomplete-list": [.fixture, .emulator],
        "dashboard": [.fixture, .emulator],
        "dashboard-premium": [.fixture, .emulator],
        "dashboard-load-fails-once": [.fixture],
        "dashboard-many-incomplete": [.fixture, .emulator],
        "dashboard-write-fails-once": [.fixture],
        "announcements": [.fixture],
        "announcements-empty": [.fixture],
        "announcements-load-fails": [.fixture],
        "welcome": [.fixture],
        "welcome-invited": [.fixture],
        "welcome-fails": [.fixture],
        "account-link": [.fixture],
        "account-link-required": [.fixture],
        "account-link-in-use": [.fixture],
        "account-link-fails": [.fixture],
        "inquiries": [.fixture],
        "inquiries-empty": [.fixture],
        "inquiries-send-fails": [.fixture],
        "inquiries-load-fails-once": [.fixture],
        "setting": [.fixture],
        "setting-anonymous": [.fixture],
        "setting-premium": [.fixture],
        "setting-invitation-fails": [.fixture],
        "setting-notification": [.fixture],
        "setting-notification-live-activity-off": [.fixture],
        "setting-notification-not-determined": [.fixture],
        "setting-notification-denied": [.fixture],
        "debug-menu": [.fixture],
        "debug-menu-fails": [.fixture],
        "onboarding": [.fixture],
        "onboarding-apple": [.fixture],
        "onboarding-fails": [.fixture],
        "join": [.fixture],
        "join-already-member": [.fixture],
        "join-expired": [.fixture],
        "join-fails": [.fixture],
        "dashboard-thanks-received": [.fixture, .emulator],
        "dashboard-requested": [.fixture, .emulator],
        "launch-signed-out": [.fixture],
        "launch-logged-in": [.fixture],
        "launch-not-registered": [.fixture],
        "launch-account-link-required": [.fixture],
        "launch-account-load-fails": [.fixture],
        "launch-force-update": [.fixture],
        "launch-maintenance": [.fixture],
        "detail-fails-once": [.fixture],
        "detail-completed-fails-once": [.fixture],
        "detail-images-fails-once": [.fixture],
        "incomplete-list-fails-once": [.fixture],
        "p2p-registration": [.fixture],
        "p2p-registration-follower": [.fixture],
        "p2p-registration-partner-cancels": [.fixture],
        "p2p-registration-partner-leaves": [.fixture],
        "p2p-registration-send-fails": [.fixture],
        "p2p-registration-join-fails": [.fixture],
        "board-empty": [.fixture, .emulator],
        "incomplete-list-empty": [.fixture, .emulator],
        "thanks-today-empty": [.fixture, .emulator],
        "thanks-past-empty": [.fixture, .emulator],
        "template-load-fails-once": [.fixture],
        "template-save-fails-once": [.fixture],
        "launch-not-joined": [.fixture],
        "launch-thanks-received": [.fixture],
        "register-premium": [.fixture],
    ]

}

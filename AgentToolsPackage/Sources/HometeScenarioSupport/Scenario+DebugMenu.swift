//
//  Scenario+DebugMenu.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let debugMenu = Scenario(
        name: "debug-menu",
        summary: "設定画面のデバッグメニュー（設定からpushで開いた状態）。アプリの評価の記録があり、ありがとうを3回受け取って課金のきっかけを使い済み。ログイン情報を失効させると、トークンの取り直しは失敗する",
        root: .setting(.debugMenu(.init()))
    )

    static let debugMenuFails = Scenario(
        name: "debug-menu-fails",
        summary: "debug-menuと同じ。Live Activityの開始・ログイン情報の失効・退会が失敗する",
        root: .setting(.debugMenu(.init(fails: true)))
    )

}

/// デバッグメニューのシナリオの前提
public struct DebugMenuSetup: Sendable {

    /// Live Activityの開始・ログイン情報の失効・退会が失敗するか
    var fails = false

}

extension Scenario {

    @MainActor
    func makeDebugMenuRoot(_ setup: DebugMenuSetup, tasks: TaskTracker) -> AgentSession.Root {
        let host = FixtureDebugMenuHost(
            setup: setup,
            storage: DebugMenuStorage(now: Self.now),
            now: Self.now,
            tasks: tasks
        )
        host.debugMenu.send(.appeared)
        return .setting(.debugMenu(host))
    }

}

/// デバッグメニューの代役。端末・サーバーに頼んだことを数える
@MainActor
final class FixtureDebugMenuHost: DebugMenuHosting {

    let debugMenu: DebugMenuViewModel
    let now: Date
    var effects: DebugMenuSnapshot.Effects {
        recorder.effects
    }

    private let recorder: DebugMenuEffectRecorder

    /// - Parameter storage: 端末に残るアプリの評価の記録と、メニューから起こしたこと。設定画面から開くときは、開き直しても同じものを使う
    init(setup: DebugMenuSetup, storage: DebugMenuStorage, now: Date, tasks: TaskTracker) {
        self.now = now
        let recorder = storage.recorder
        self.recorder = recorder
        let fails = setup.fails
        let appReviewState = storage.appReviewState
        let appDependencies = AppDependencies(
            houseworkEntryHistoryClient: .init(save: { _ in }),
            appReviewStateClient: .init(load: { appReviewState.value }, save: { appReviewState.value = $0 }),
            screenTutorialStateClient: .init(saveHasSeen: { screen, _ in
                recorder.update { $0.resetScreenTutorials.append(screen.rawValue) }
            }),
            debugAuthClient: .init(
                revokeOwnRefreshTokens: {
                    if fails { throw DomainError.noNetwork }
                    recorder.update { $0.revokedCount += 1 }
                },
                // 失効させた後は、本番と同じくトークンを取り直せない
                refreshIdToken: { throw DomainError.noNetwork }
            ),
            debugLocalDataClient: .init(removeAll: { recorder.update { $0.removedLocalDataCount += 1 } }),
            debugLiveActivityClient: .init(
                start: {
                    if fails { throw DomainError.noNetwork }
                    recorder.update { $0.startedLiveActivityCount += 1 }
                },
                endAll: { recorder.update { $0.endedLiveActivityCount += 1 } }
            )
        )
        debugMenu = DebugMenuViewModel(
            dependencies: .init(
                appDependencies: appDependencies,
                deleteAccount: {
                    if fails { throw DomainError.noNetwork }
                    recorder.update { $0.deletedAccountCount += 1 }
                },
                startRegistrationTutorial: { recorder.update { $0.startedRegistrationTutorialCount += 1 } },
                now: { now }
            ),
            tasks: tasks
        )
    }

    /// 使い始めて5日、ありがとうを3回受け取り、課金のきっかけを使い済みの記録
    nonisolated static func appReviewState(now: Date) -> AppReviewState {
        AppReviewState(
            startedAt: now.addingTimeInterval(-5 * 24 * 60 * 60),
            thanksCountedUntil: now,
            thanksCountedKeysAtMarker: [],
            receivedThanksCount: 3,
            requestedTriggers: [.purchase],
            lastRequestedAt: now.addingTimeInterval(-24 * 60 * 60)
        )
    }

}

/// デバッグメニューが頼んだことを数える
private final class DebugMenuEffectRecorder: @unchecked Sendable {

    private let lock = NSLock()
    private var storage = DebugMenuSnapshot.Effects()

    var effects: DebugMenuSnapshot.Effects {
        lock.withLock { storage }
    }

    func update(_ body: (inout DebugMenuSnapshot.Effects) -> Void) {
        lock.withLock { body(&storage) }
    }

}

/// 端末に残る、アプリの評価の記録と、デバッグメニューから起こしたこと（チュートリアルのリセット・Live Activityなど）
///
/// iOSではUserDefaultsや端末の状態として残り、デバッグメニューを閉じても消えない
final class DebugMenuStorage: @unchecked Sendable {

    fileprivate let appReviewState: AppReviewStateBox
    fileprivate let recorder = DebugMenuEffectRecorder()

    init(now: Date) {
        appReviewState = AppReviewStateBox(FixtureDebugMenuHost.appReviewState(now: now))
    }

}

/// 端末に保存したアプリの評価の記録の代わり
private final class AppReviewStateBox: @unchecked Sendable {

    private let lock = NSLock()
    private var storage: AppReviewState?

    init(_ value: AppReviewState?) {
        storage = value
    }

    var value: AppReviewState? {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }

}

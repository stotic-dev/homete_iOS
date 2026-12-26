//
//  DebugMenuViewModelTest+Helper.swift
//  LocalPackage
//

#if DEBUG
import Foundation
@testable import HometeAppCore
import HometeDomain

extension DebugMenuViewModelTest {

    struct AppReviewCase {

        let trigger: AppReviewTrigger
        let receivedThanksCount: Int
        let startedAt: Date
        let requestedTriggers: Set<AppReviewTrigger>

    }

    struct RevokeCase {

        let refreshesIdToken: Bool
        let revokeFails: Bool
        let refreshFails: Bool
        let expected: DebugMenuViewModel.RevokeResult

    }

}

/// デバッグメニューが起こした副作用を、起きた順に覚える
final class DebugMenuRecorder: @unchecked Sendable {

    enum Event: Equatable {

        case entryHistorySaved(HouseworkHistoryList)
        case appReviewStateSaved(AppReviewState)
        case screenTutorialSaved(ScreenTutorial, hasSeen: Bool)
        case localDataRemoved
        case liveActivityStarted
        case liveActivityEnded
        case accountDeleted
        case registrationTutorialStarted

    }

    private let lock = NSLock()
    private var storage: [Event] = []

    var events: [Event] {
        lock.withLock { storage }
    }

    func record(_ event: Event) {
        lock.withLock { storage.append(event) }
    }

}
#endif

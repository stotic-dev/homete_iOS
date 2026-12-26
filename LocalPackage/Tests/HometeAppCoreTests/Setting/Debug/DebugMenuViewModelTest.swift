//
//  DebugMenuViewModelTest.swift
//  LocalPackage
//

#if DEBUG
import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct DebugMenuViewModelTest {

    let tasks = TaskTracker()
    let recorder = DebugMenuRecorder()
    let now = Date(timeIntervalSince1970: 1_767_236_400)
    let savedAppReviewState = AppReviewState(
        startedAt: Date(timeIntervalSince1970: 1_700_000_000),
        thanksCountedUntil: Date(timeIntervalSince1970: 1_700_000_000),
        thanksCountedKeysAtMarker: [],
        receivedThanksCount: 3,
        requestedTriggers: [.purchase, .thanksCount],
        lastRequestedAt: Date(timeIntervalSince1970: 1_710_000_000)
    )

    // MARK: - 表示

    @Test("画面が出ると、端末に保存したアプリの評価の記録を読む")
    func appeared() {
        // Arrange

        let viewModel = makeViewModel(savedAppReviewState: savedAppReviewState)

        // Act

        viewModel.send(.appeared)

        // Assert

        #expect(viewModel.state == .init(appReviewState: savedAppReviewState))
    }

    @Test("全画面で出す画面のボタンを押すと、その画面を出す", arguments: [
        DebugMenuViewModel.Cover.onboarding, .paywall, .cohabitantRegistration,
    ])
    func coverTapped(cover: DebugMenuViewModel.Cover) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.coverTapped(cover))

        // Assert

        #expect(viewModel.state == .init(cover: cover))
    }

    @Test("全画面で出した画面を閉じると、表示を消す")
    func coverDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.coverTapped(.paywall))

        // Act

        viewModel.send(.coverDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

    // MARK: - チュートリアル

    @Test("グループ登録直後のチュートリアルの表示を押すと、チュートリアルを始める")
    func registrationTutorialTapped() async {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.registrationTutorialTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(recorder.events == [.registrationTutorialStarted])
    }

    @Test("画面ごとのチュートリアルの記録を消すと、どの画面も未読に戻す")
    func resetScreenTutorialsTapped() async {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.resetScreenTutorialsTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(recorder.events == [
            .screenTutorialSaved(.registerHousework, hasSeen: false),
            .screenTutorialSaved(.houseworkTemplate, hasSeen: false),
        ])
    }

    // MARK: - Live Activity

    @Test("Live Activityを開始すると、開始を頼む")
    func startLiveActivity() async {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.startLiveActivityTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(recorder.events == [.liveActivityStarted])
    }

    @Test("Live Activityを開始できなければ、アラートを出す")
    func startLiveActivityFails() async {
        // Arrange

        let viewModel = makeViewModel(liveActivityStartFails: true)

        // Act

        viewModel.send(.startLiveActivityTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(alert: .liveActivityFailed("failed")))
    }

    @Test("表示中のLive Activityを終了すると、すべて終了させる")
    func endLiveActivity() async {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.endLiveActivityTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(recorder.events == [.liveActivityEnded])
    }

    // MARK: - アプリ評価

    @Test("出せる状態にすると、きっかけに合わせて記録を整えて保存する", arguments: [
        AppReviewCase(
            trigger: .purchase,
            receivedThanksCount: 3,
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            requestedTriggers: [.thanksCount]
        ),
        AppReviewCase(
            trigger: .thanksCount,
            receivedThanksCount: 9,
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            requestedTriggers: [.purchase]
        ),
        // 使い始めてから2週間経った扱いにする
        AppReviewCase(
            trigger: .thanksAfterTwoWeeks,
            receivedThanksCount: 0,
            startedAt: Date(timeIntervalSince1970: 1_767_236_400 - 14 * 24 * 60 * 60),
            requestedTriggers: [.purchase, .thanksCount]
        ),
    ])
    func prepareAppReview(testCase: AppReviewCase) {
        // Arrange

        let viewModel = makeViewModel(savedAppReviewState: savedAppReviewState)

        // Act

        viewModel.send(.prepareAppReviewTapped(testCase.trigger))

        // Assert

        let expected = AppReviewState(
            startedAt: testCase.startedAt,
            thanksCountedUntil: Date(timeIntervalSince1970: 1_700_000_000),
            thanksCountedKeysAtMarker: [],
            receivedThanksCount: testCase.receivedThanksCount,
            requestedTriggers: testCase.requestedTriggers,
            lastRequestedAt: nil
        )
        #expect(viewModel.state == .init(appReviewState: expected))
        #expect(recorder.events == [.appReviewStateSaved(expected)])
    }

    @Test("記録をリセットすると、今日から使い始めた記録を保存する")
    func resetAppReview() {
        // Arrange

        let viewModel = makeViewModel(savedAppReviewState: savedAppReviewState)

        // Act

        viewModel.send(.resetAppReviewTapped)

        // Assert

        let expected = AppReviewState(
            startedAt: now,
            thanksCountedUntil: now,
            thanksCountedKeysAtMarker: [],
            receivedThanksCount: 0,
            requestedTriggers: [],
            lastRequestedAt: nil
        )
        #expect(viewModel.state == .init(appReviewState: expected))
        #expect(recorder.events == [.appReviewStateSaved(expected)])
    }

    // MARK: - ログイン情報の失効

    @Test("ログイン情報を失効させると、結果をアラートで出す", arguments: [
        RevokeCase(refreshesIdToken: false, revokeFails: false, refreshFails: false, expected: .revoked),
        RevokeCase(refreshesIdToken: false, revokeFails: true, refreshFails: false, expected: .revokeFailed("failed")),
        RevokeCase(refreshesIdToken: true, revokeFails: false, refreshFails: false, expected: .refreshSucceeded),
        RevokeCase(refreshesIdToken: true, revokeFails: false, refreshFails: true, expected: .refreshFailed),
        RevokeCase(refreshesIdToken: true, revokeFails: true, refreshFails: false, expected: .revokeFailed("failed")),
    ])
    func revoke(testCase: RevokeCase) async {
        // Arrange

        let viewModel = makeViewModel(revokeFails: testCase.revokeFails, refreshFails: testCase.refreshFails)

        // Act

        viewModel.send(testCase.refreshesIdToken ? .revokeAndRefreshTapped : .revokeTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(alert: .revokeResult(testCase.expected)))
    }

    // MARK: - 退会してはじめから試す

    @Test("「退会して、はじめから試す」を押すと、確認のアラートを出す")
    func resetAllDataTapped() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.resetAllDataTapped)

        // Assert

        #expect(viewModel.state == .init(alert: .resetConfirm))
    }

    @Test("確認で「消す」を押すと、退会してから端末のデータを消す")
    func resetConfirmed() async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.resetAllDataTapped)

        // Act

        viewModel.send(.resetConfirmed)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
        #expect(recorder.events == [.accountDeleted, .entryHistorySaved(.init(items: [])), .localDataRemoved])
    }

    @Test("退会できなければ、端末のデータを残してアラートを出す")
    func resetConfirmedFails() async {
        // Arrange

        let viewModel = makeViewModel(deleteAccountFails: true)
        viewModel.send(.resetAllDataTapped)

        // Act

        viewModel.send(.resetConfirmed)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(alert: .resetFailed("failed")))
        #expect(recorder.events == [])
    }

    @Test("アラートを閉じると、表示を消す")
    func alertDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.resetAllDataTapped)

        // Act

        viewModel.send(.alertDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

}

private extension DebugMenuViewModelTest {

    enum TestError: Error {

        case failed

    }

    func makeViewModel(
        savedAppReviewState: AppReviewState? = nil,
        liveActivityStartFails: Bool = false,
        revokeFails: Bool = false,
        refreshFails: Bool = false,
        deleteAccountFails: Bool = false
    ) -> DebugMenuViewModel {
        let recorder = recorder
        let appDependencies = AppDependencies(
            houseworkEntryHistoryClient: .init(save: { recorder.record(.entryHistorySaved($0)) }),
            appReviewStateClient: .init(
                load: { savedAppReviewState },
                save: { recorder.record(.appReviewStateSaved($0)) }
            ),
            screenTutorialStateClient: .init(saveHasSeen: { recorder.record(.screenTutorialSaved($0, hasSeen: $1)) }),
            debugAuthClient: .init(
                revokeOwnRefreshTokens: { if revokeFails { throw TestError.failed } },
                refreshIdToken: { if refreshFails { throw TestError.failed } }
            ),
            debugLocalDataClient: .init(removeAll: { recorder.record(.localDataRemoved) }),
            debugLiveActivityClient: .init(
                start: {
                    if liveActivityStartFails { throw TestError.failed }
                    recorder.record(.liveActivityStarted)
                },
                endAll: { recorder.record(.liveActivityEnded) }
            )
        )
        return DebugMenuViewModel(
            dependencies: .init(
                appDependencies: appDependencies,
                deleteAccount: {
                    if deleteAccountFails { throw TestError.failed }
                    recorder.record(.accountDeleted)
                },
                startRegistrationTutorial: { recorder.record(.registrationTutorialStarted) },
                now: { [now] in now }
            ),
            tasks: tasks
        )
    }

}

#endif

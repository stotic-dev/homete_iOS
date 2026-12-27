//
//  EncouragementCommentViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct EncouragementCommentViewModelTest {

    private let now = Date.previewDate(year: 2026, month: 1, day: 1, hour: 12)
    private let today = Date.previewDate(year: 2026, month: 1, day: 1)
    private let thanksSentAt = Date.previewDate(year: 2026, month: 1, day: 1, hour: 9)
    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    private static let comment = EncouragementComment(text: "今日もおつかれさま", kind: .selfPraise, source: .generated)

    @Test("ホームが出ると、届いたありがとうを出し、出した回として記録する")
    func appearedShowsReceivedThanks() {
        // Arrange

        let saved = TestBox<[ReceivedThanksDisplayRecord]>(value: [])
        let viewModel = makeViewModel(receivedThanksRecord: .init(), savedReceivedThanks: saved)

        // Act

        viewModel.send(.appeared)

        // Assert

        let expected = Display(leadMessage: .encouragement, comment: Self.comment, receivedThanks: receivedThanks)
        #expect(Display(viewModel) == expected)
        #expect(saved.value == [.init(day: today, shownCount: 1)])
    }

    @Test("今日すでに上限まで出していれば、届いたありがとうを出さず、記録も変えない")
    func appearedHidesReceivedThanksOverLimit() {
        // Arrange

        let saved = TestBox<[ReceivedThanksDisplayRecord]>(value: [])
        let viewModel = makeViewModel(
            receivedThanksRecord: .init(day: today, shownCount: ReceivedThanksDisplayRecord.maxShownCount),
            savedReceivedThanks: saved
        )

        // Act

        viewModel.send(.appeared)

        // Assert

        let expected = Display(leadMessage: .encouragement, comment: Self.comment, receivedThanks: nil)
        #expect(Display(viewModel) == expected)
        #expect(saved.value == [])
    }

    @Test("バックグラウンドに入らずに前面に戻った（OSのダイアログを閉じた）だけでは、出した回として数え直さない")
    func becameActiveWithoutBackgroundDoesNotCount() {
        // Arrange

        let saved = TestBox<[ReceivedThanksDisplayRecord]>(value: [])
        let viewModel = makeViewModel(receivedThanksRecord: .init(), savedReceivedThanks: saved)
        viewModel.send(.appeared)

        // Act

        viewModel.send(.becameActive)

        // Assert

        #expect(saved.value == [.init(day: today, shownCount: 1)])
    }

    @Test("バックグラウンドから戻ると、ホームが出たものとして、もう一度出した回として数える")
    func becameActiveAfterBackgroundCountsAgain() {
        // Arrange

        let saved = TestBox<[ReceivedThanksDisplayRecord]>(value: [])
        let viewModel = makeViewModel(receivedThanksRecord: .init(), savedReceivedThanks: saved)
        viewModel.send(.appeared)
        viewModel.send(.enteredBackground)

        // Act

        viewModel.send(.becameActive)

        // Assert

        #expect(saved.value == [.init(day: today, shownCount: 1), .init(day: today, shownCount: 2)])
    }

    @Test("届いたありがとうの×を押すと隠し、隠したことを記録して分析イベントを送る")
    func receivedThanksDismissed() {
        // Arrange

        let saved = TestBox<[ReceivedThanksDisplayRecord]>(value: [])
        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(
            receivedThanksRecord: .init(),
            savedReceivedThanks: saved,
            analyticsClient: .init(log: { events.value.append($0) })
        )
        viewModel.send(.appeared)
        events.value = []

        // Act

        viewModel.send(.receivedThanksDismissed)

        // Assert

        let expected = Display(leadMessage: .encouragement, comment: Self.comment, receivedThanks: nil)
        #expect(Display(viewModel) == expected)
        #expect(saved.value.last == .init(day: today, shownCount: 1, dismissedLatestSentAt: thanksSentAt))
        #expect(events.value == [
            .encouragementComment(.dismissed(kind: .receivedThanks, step: .dashboard)),
            .encouragementComment(.shown(kind: .selfPraise, step: .dashboard)),
        ])
    }

    @Test("ホームが出ると、出しているコメントの種類ごとに分析イベントを送る")
    func appearedLogsShownKinds() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(analyticsClient: .init(log: { events.value.append($0) }))

        // Act

        viewModel.send(.appeared)

        // Assert

        #expect(events.value == [
            .encouragementComment(.shown(kind: .selfPraise, step: .dashboard)),
            .encouragementComment(.shown(kind: .receivedThanks, step: .dashboard)),
        ])
    }

    @Test("今日の家事でお願いされているものがあれば、先頭にあなたへのお願いを出し、出したと分析イベントを送る")
    func appearedWithReceivedRequest_showsReceivedRequest() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let requested = HouseworkItem.makeForTest(
            id: 2,
            indexedDate: today,
            title: "ゴミ出し",
            request: .init(requesteeId: "own", requesterId: "partner", requestedAt: now)
        )
        let viewModel = makeViewModel(
            analyticsClient: .init(log: { events.value.append($0) }),
            additionalItems: [requested]
        )

        // Act

        viewModel.send(.appeared)

        // Assert

        let expected = Display(
            leadMessage: .receivedRequest(.init(houseworkTitles: ["ゴミ出し"], requesterNames: ["はなこ"])),
            comment: Self.comment,
            receivedThanks: receivedThanks
        )
        #expect(Display(viewModel) == expected)
        #expect(events.value == [
            .encouragementComment(.shown(kind: .receivedRequest, step: .dashboard)),
            .encouragementComment(.shown(kind: .receivedThanks, step: .dashboard)),
        ])
    }

    @Test("ねぎらいのコメントを生成している間は、届いたありがとうだけ先に分析イベントを送らない")
    func appearedWaitsForCommentBeforeLogging() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(comment: nil, analyticsClient: .init(log: { events.value.append($0) }))

        // Act

        viewModel.send(.appeared)

        // Assert

        #expect(events.value == [])
    }

    @Test("出すものが変わったと届いても、出しているコメントの種類が同じなら分析イベントを送り直さない")
    func displayChangedWithSameKindsDoesNotLog() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(analyticsClient: .init(log: { events.value.append($0) }))
        viewModel.send(.appeared)
        events.value = []

        // Act

        viewModel.send(.displayChanged)

        // Assert

        #expect(events.value == [])
    }

    @Test("ホームを出したままコメントを生成し終えると、生成したコメントの種類を分析イベントで送る")
    func updateCommentWhileVisibleLogsShown() async {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeGeneratingViewModel(analyticsClient: .init(log: { events.value.append($0) }))
        viewModel.send(.appeared)

        // Act

        await viewModel.updateComment()

        // Assert

        #expect(events.value == [.encouragementComment(.shown(kind: .selfPraise, step: .dashboard))])
    }

    @Test("コメントの生成中にホームから離れると、生成を終えてもコメントは出すが、出したと分析イベントを送らない")
    func updateCommentAfterDisappearedDoesNotLog() async {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeGeneratingViewModel(analyticsClient: .init(log: { events.value.append($0) }))
        viewModel.send(.appeared)
        viewModel.send(.disappeared)

        // Act

        await viewModel.updateComment()

        // Assert

        #expect(viewModel.comment == .init(text: Self.generatedText, kind: .selfPraise, source: .generated))
        #expect(events.value == [])
    }

    @Test("コメントの決め直しがキャンセルされると、生成を終えても出したと分析イベントを送らない")
    func cancelledUpdateCommentDoesNotLog() async {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeGeneratingViewModel(analyticsClient: .init(log: { events.value.append($0) }))
        viewModel.send(.appeared)
        let update = Task {
            await viewModel.updateComment()
        }

        // Act

        update.cancel()
        await update.value

        // Assert

        #expect(events.value == [])
    }

    @Test("ありがとうの促しを押すと、分析イベントを送る")
    func thanksTappedLogs() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(analyticsClient: .init(log: { events.value.append($0) }))

        // Act

        viewModel.send(.thanksTapped)

        // Assert

        #expect(events.value == [.encouragementComment(.tapped(kind: .thanksPrompt, step: .dashboard))])
    }

    @Test("ねぎらいのコメントを評価すると、コメントの種類と評価を分析イベントで送る")
    func commentRatedLogs() {
        // Arrange

        let events = TestBox<[AnalyticsEvent]>(value: [])
        let viewModel = makeViewModel(analyticsClient: .init(log: { events.value.append($0) }))

        // Act

        viewModel.send(.commentRated(.good))

        // Assert

        #expect(events.value == [
            .encouragementComment(.rated(kind: .selfPraise, rating: .good, step: .dashboard)),
        ])
    }

}

private extension EncouragementCommentViewModelTest {

    /// カードに出しているもの
    struct Display: Equatable {

        let leadMessage: DashboardLeadMessage
        let comment: EncouragementComment?
        let receivedThanks: ReceivedThanksSummary?

        init(
            leadMessage: DashboardLeadMessage,
            comment: EncouragementComment?,
            receivedThanks: ReceivedThanksSummary?
        ) {
            self.leadMessage = leadMessage
            self.comment = comment
            self.receivedThanks = receivedThanks
        }

        @MainActor
        init(_ viewModel: EncouragementCommentViewModel) {
            self.init(
                leadMessage: viewModel.leadMessage,
                comment: viewModel.comment,
                receivedThanks: viewModel.shownReceivedThanks
            )
        }

    }

    /// 自分が終えた家事に、はなこさんから今日ありがとうが届いている
    var receivedThanks: ReceivedThanksSummary {
        .init(count: 1, senderNames: ["はなこ"], latestSentAt: thanksSentAt)
    }

    nonisolated static let generatedText = "今日も洗い物と洗濯、おつかれさまです。3日続けて家事をしていて、すてきですね"

    /// 自分が今日終えた家事（ありがとうは届いていない）があり、ねぎらいのコメントを生成して出す
    func makeGeneratingViewModel(analyticsClient: AnalyticsClient) -> EncouragementCommentViewModel {
        let item = HouseworkItem.makeForTest(id: 1, indexedDate: today, state: .completed, executorId: "own")
        let houseworkListStore = HouseworkListStore(items: [
            .init(items: [item], metaData: .init(indexedDate: .init(value: today))),
        ])
        let encouragementCommentStore = EncouragementCommentStore(
            houseworkManager: .init(houseworkClient: .previewValue, allItems: [item], fetchedRange: today ... now),
            encouragementCommentClient: .init { _ in Self.generatedText },
            cacheClient: .previewValue
        )
        return EncouragementCommentViewModel(
            context: .init(now: now, template: nil, members: members, account: account),
            houseworkListStore: houseworkListStore,
            encouragementCommentStore: encouragementCommentStore,
            displayRecordClient: .previewValue,
            analyticsClient: analyticsClient,
            calendar: .japanese
        )
    }

    func makeViewModel(
        comment: EncouragementComment? = Self.comment,
        receivedThanksRecord: ReceivedThanksDisplayRecord = .init(),
        savedReceivedThanks: TestBox<[ReceivedThanksDisplayRecord]> = .init(value: []),
        analyticsClient: AnalyticsClient = .init(),
        additionalItems: [HouseworkItem] = []
    ) -> EncouragementCommentViewModel {
        let item = HouseworkItem.makeForTest(
            id: 1,
            indexedDate: today,
            state: .completed,
            executorId: "own",
            thanks: ["partner": .init(comment: nil, sentAt: thanksSentAt)]
        )
        return EncouragementCommentViewModel(
            context: .init(now: now, template: nil, members: members, account: account),
            houseworkListStore: HouseworkListStore(items: [
                .init(items: [item] + additionalItems, metaData: .init(indexedDate: .init(value: today))),
            ]),
            encouragementCommentStore: .init(comment: comment),
            displayRecordClient: .init(
                loadReceivedThanks: { receivedThanksRecord },
                saveReceivedThanks: { savedReceivedThanks.value.append($0) },
                loadPastThanksPrompt: { .init() },
                savePastThanksPrompt: { _ in }
            ),
            analyticsClient: analyticsClient,
            calendar: .japanese
        )
    }

}

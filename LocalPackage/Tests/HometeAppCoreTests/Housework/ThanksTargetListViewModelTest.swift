//
//  ThanksTargetListViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct ThanksTargetListViewModelTest {

    private let fixture = ThanksTargetListViewModelFixture()

    @Test("今日の一覧には、同居人が今日終えた家事を、まだ送っていない家事から並べる")
    func todaySummary() {
        // Act

        let viewModel = fixture.makeTodayViewModel()

        // Assert

        let expected = ThanksPromptSummary(
            thankableItems: [
                .init(originalItem: fixture.cooking, isRegistered: true),
                .init(originalItem: fixture.laundry, isRegistered: true),
            ],
            notSentCount: 1,
            executorNames: ["はなこ"]
        )
        #expect(viewModel.summary == expected)
    }

    @Test("ハートを押すと、コメントなしでありがとうを書き込み、初めて伝えたので演出を出す")
    func heartTappedSendsThanks() async {
        // Arrange

        let written = TestBox<[ThanksWrite]>(value: [])
        let viewModel = fixture.makeTodayViewModel(commandClient: fixture.recordingCommandClient(written))

        // Act

        viewModel.send(.heartTapped(itemId: "cooking"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(written.value == [.init(houseworkIds: ["cooking"], comment: nil, cohabitantId: "cohabitant")])
        #expect(viewModel.state == .init(thanksFeedbackCount: 1))
    }

    @Test("送った家事と選択モード中は、ハートを押しても書き込まない", arguments: [
        (itemId: "laundry", isSelecting: false),
        (itemId: "cooking", isSelecting: true),
    ])
    func heartTappedIgnored(itemId: String, isSelecting: Bool) async {
        // Arrange

        let written = TestBox<[ThanksWrite]>(value: [])
        let viewModel = fixture.makeTodayViewModel(commandClient: fixture.recordingCommandClient(written))
        viewModel.send(.selectingChanged(isSelecting))

        // Act

        viewModel.send(.heartTapped(itemId: itemId))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(written.value == [])
    }

    @Test("ありがとうを書き込めなかったときは、エラーを出す")
    func heartTappedFailed() async {
        // Arrange

        let viewModel = fixture.makeTodayViewModel(
            commandClient: .init(sendThanks: { _, _, _ in throw DomainError.houseworkChangedByOther })
        )

        // Act

        viewModel.send(.heartTapped(itemId: "cooking"))
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(error: .houseworkChangedByOther))
    }

    @Test("行を押すと、送ったありがとうを入れて、メッセージを添えるシートを出す")
    func rowTappedPresentsThanks() {
        // Arrange

        let viewModel = fixture.makeTodayViewModel()

        // Act

        viewModel.send(.rowTapped(itemId: "laundry"))

        // Assert

        let expected = HouseworkThanksViewModel.State(draft: .init(
            message: "",
            sentThanks: .init(comment: nil, sentAt: Date(timeIntervalSince1970: 1_767_227_400))
        ))
        #expect(viewModel.thanks?.item == .init(originalItem: fixture.laundry, isRegistered: true))
        #expect(viewModel.thanks?.state == expected)
    }

    @Test("シートで初めてありがとうを伝えると、シートを手放し、閉じきるのを待って演出を出す")
    func thanksSentFirst() async {
        // Arrange

        let viewModel = fixture.makeTodayViewModel()
        viewModel.send(.rowTapped(itemId: "cooking"))
        let thanks = viewModel.thanks
        thanks?.send(.messageChanged("ありがとう"))

        // Act

        thanks?.send(.sendTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.thanks == nil)
        #expect(thanks?.isClosed == true)
        #expect(viewModel.state == .init(hasPendingThanksFeedback: true))
    }

    @Test("シートが閉じきると、待っていた演出を出す")
    func thanksDisappearedShowsFeedback() async {
        // Arrange

        let viewModel = fixture.makeTodayViewModel()
        viewModel.send(.rowTapped(itemId: "cooking"))
        viewModel.thanks?.send(.messageChanged("ありがとう"))
        viewModel.thanks?.send(.sendTapped)
        await fixture.tasks.waitUntilIdle()

        // Act

        viewModel.send(.thanksDisappeared)

        // Assert

        #expect(viewModel.state == .init(thanksFeedbackCount: 1))
    }

    @Test("シートを下へスワイプして閉じると、シートを手放す")
    func thanksDismissed() {
        // Arrange

        let viewModel = fixture.makeTodayViewModel()
        viewModel.send(.rowTapped(itemId: "cooking"))
        let thanks = viewModel.thanks

        // Act

        viewModel.send(.thanksDismissed)

        // Assert

        #expect(viewModel.thanks == nil)
        #expect(thanks?.isClosed == true)
    }

    @Test("選択モードで選んだ家事のうち、まだ送っていない家事にまとめてありがとうを書き込み、選択モードを抜ける")
    func bulkThanks() async {
        // Arrange

        let written = TestBox<[ThanksWrite]>(value: [])
        let viewModel = fixture.makeTodayViewModel(commandClient: fixture.recordingCommandClient(written))
        viewModel.send(.selectingChanged(true))
        viewModel.send(.selectionChanged(["cooking", "laundry"]))

        // Act

        viewModel.send(.bulkThanksTapped)
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(written.value == [.init(houseworkIds: ["cooking"], comment: nil, cohabitantId: "cohabitant")])
        #expect(viewModel.state == .init(selectedIDs: ["cooking", "laundry"], thanksFeedbackCount: 1))
    }

    @Test("選択モードでなければ、選ぶ家事を変えられない")
    func selectionChangedIgnoredOutsideSelecting() {
        // Arrange

        let viewModel = fixture.makeTodayViewModel()

        // Act

        viewModel.send(.selectionChanged(["cooking"]))

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("まだ送っていない家事が無ければ、選択モードに入れない")
    func selectingIgnoredWithoutSelectableItems() {
        // Arrange

        let viewModel = fixture.makeTodayViewModel(todayItems: [fixture.laundry])

        // Act

        viewModel.send(.selectingChanged(true))

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("過去の一覧には、昨日から7日前までに同居人が終えた、まだ送っていない家事を並べる")
    func pastSummary() {
        // Act

        let viewModel = fixture.makePastViewModel()

        // Assert

        let expected = PastThanksPromptSummary(
            dailyItems: [.init(
                date: Date(timeIntervalSince1970: 1_767_106_800),
                items: [.init(originalItem: fixture.shopping, isRegistered: true)]
            )],
            notSentCount: 1,
            executorNames: ["はなこ"]
        )
        #expect(viewModel.summary == expected)
    }

    @Test("親が閉じた後にありがとうを書き込み終わっても、演出を出さない")
    func ignoresResultAfterClose() async {
        // Arrange

        let viewModel = fixture.makeTodayViewModel()
        viewModel.send(.heartTapped(itemId: "cooking"))

        // Act

        viewModel.close()
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init())
    }

}

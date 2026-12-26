//
//  RegisterHouseworkViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct RegisterHouseworkViewModelTest {

    // MARK: - 開いた直後

    @Test("いつもの家事が無ければ「新しく入力」タブで開き、繰り返しの初期値を登録する日に合わせる")
    func initialStateWithoutFrequent() {
        // Act

        let viewModel = fixture.makeViewModel()

        // Assert

        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: fixture.initialInput),
            selectedTab: .manual
        )
        #expect(viewModel.state == expected)
    }

    @Test("いつもの家事があれば「いつもの家事」タブで開く")
    func initialStateWithFrequent() {
        // Act

        let viewModel = fixture.makeViewModel(frequentHouseworkContext: fixture.frequentContext)

        // Assert

        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: fixture.initialInput),
            selectedTab: .frequent
        )
        #expect(viewModel.state == expected)
    }

    @Test("開いたら、入力履歴を読む")
    func appearedLoadsHistory() async {
        // Arrange

        let history = HouseworkHistoryList(items: [.init(title: "ゴミ出し", point: 5)])
        let viewModel = fixture.makeViewModel(historyClient: .init(fetch: { history }))

        // Act

        viewModel.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: fixture.initialInput),
            selectedTab: .manual,
            history: history
        )
        #expect(viewModel.state == expected)
    }

    // MARK: - 入力

    @Test("入力履歴の家事を押すと、名前と完了ポイントを入力欄に戻し、その履歴を先頭に移して保存する")
    func historyTapped() async {
        // Arrange

        let saved = TestBox<[HouseworkHistoryList]>(value: [])
        let viewModel = fixture.makeViewModel(historyClient: .init(
            fetch: { .init(items: [.init(title: "ゴミ出し", point: 5), .init(title: "皿洗い", point: 15)]) },
            save: { saved.value.append($0) }
        ))
        viewModel.send(.appeared)
        await fixture.tasks.waitUntilIdle()

        // Act

        viewModel.send(.historyTapped(.init(title: "皿洗い", point: 15)))
        await fixture.tasks.waitUntilIdle()

        // Assert

        let expectedHistory = HouseworkHistoryList(items: [
            .init(title: "皿洗い", point: 15),
            .init(title: "ゴミ出し", point: 5),
        ])
        var input = fixture.initialInput
        input.title = "皿洗い"
        input.point = 15
        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: input),
            selectedTab: .manual,
            history: expectedHistory
        )
        #expect(viewModel.state == expected)
        #expect(saved.value == [expectedHistory])
    }

    @Test("名前を変えて、同じ名前のいつもの家事があると、「いつもの家事に保存する」をオフに戻す")
    func titleDuplicatedTurnsOffSaveAsFrequent() {
        // Arrange

        let viewModel = fixture.makeViewModel(frequentHouseworkContext: fixture.frequentContext)
        viewModel.send(.titleChanged("掃除機"))
        viewModel.send(.savesAsFrequentChanged(true))

        // Act

        viewModel.send(.titleChanged("風呂掃除"))

        // Assert

        var input = fixture.initialInput
        input.title = "風呂掃除"
        let expected = RegisterHouseworkViewModel.State(draft: .init(input: input), selectedTab: .frequent)
        #expect(viewModel.state == expected)
    }

    @Test("テンプレートを読み込めていないときは、繰り返しを変えられない")
    func recurrenceChangedWithoutTemplateIsIgnored() {
        // Arrange

        let viewModel = fixture.makeViewModel(canSetRecurrence: false)

        // Act

        viewModel.send(.recurrenceChanged(.init(kind: .daily)))

        // Assert

        let expected = RegisterHouseworkViewModel.State(draft: .init(input: fixture.initialInput), selectedTab: .manual)
        #expect(viewModel.state == expected)
    }

    @Test("「続けて入力する」を押すと、入力中の家事にIDを振って登録予定に積み、入力欄を初期値に戻す")
    func queueTapped() {
        // Arrange

        let viewModel = fixture.makeViewModel()
        viewModel.send(.titleChanged(" ゴミ出し "))

        // Act

        viewModel.send(.queueTapped)

        // Assert

        var queued = fixture.initialInput
        queued.id = "id-1"
        queued.title = "ゴミ出し"
        let expected = RegisterHouseworkViewModel.State(
            draft: .init(queuedEntries: [queued], input: .initial),
            selectedTab: .manual
        )
        #expect(viewModel.state == expected)
    }

    // MARK: - 閉じる

    @Test("入力していなければ、閉じるボタンでそのまま閉じる")
    func cancelWithoutInput() {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(onFinish: { outcomes.append($0) })

        // Act

        viewModel.send(.cancelTapped)

        // Assert

        #expect(outcomes == [.cancelled])
    }

    @Test("入力していれば、閉じるボタンで破棄の確認を出し、「破棄する」で閉じる")
    func cancelWithInputConfirmsDiscard() {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.titleChanged("ゴミ出し"))
        viewModel.send(.cancelTapped)
        var input = fixture.initialInput
        input.title = "ゴミ出し"
        let expectedConfirmation = RegisterHouseworkViewModel.State(
            draft: .init(input: input),
            selectedTab: .manual,
            presentation: .discardConfirmation
        )
        let stateBeforeConfirm = viewModel.state

        // Act

        viewModel.send(.discardConfirmed)

        // Assert

        #expect(stateBeforeConfirm == expectedConfirmation)
        #expect(outcomes == [.cancelled])
    }

    @Test("上限のアラートで「プレミアムプランを見る」を押した後にアラートが閉じても、ペイウォールを消さない")
    func presentationDismissedKeepsNextPresentation() {
        // Arrange

        let viewModel = fixture.makeViewModel()
        viewModel.send(.frequentLimitTapped)
        viewModel.send(.frequentLimitPaywallTapped)

        // Act

        viewModel.send(.presentationDismissed(.frequentLimitAlert))

        // Assert

        let expected = RegisterHouseworkViewModel.State(
            draft: .init(input: fixture.initialInput),
            selectedTab: .manual,
            presentation: .frequentLimitPaywall
        )
        #expect(viewModel.state == expected)
    }

    // MARK: - メモ・画像

    @Test("メモの編集シートですべて消して保存すると、入力中の家事のメモを「メモなし」に戻す")
    func memoSavedEmpty() {
        // Arrange

        let viewModel = fixture.makeViewModel()
        viewModel.send(.memoTapped)
        viewModel.memoEdit?.send(.textChanged("ネットに入れる"))
        viewModel.memoEdit?.send(.saveTapped)
        viewModel.send(.memoTapped)
        viewModel.memoEdit?.send(.textChanged(""))

        // Act

        viewModel.memoEdit?.send(.saveTapped)

        // Assert

        let expected = RegisterHouseworkViewModel.State(draft: .init(input: fixture.initialInput), selectedTab: .manual)
        #expect(viewModel.state == expected)
        #expect(viewModel.memoEdit == nil)
    }

    @Test("プレミアムプランで画像を選ぶと、読み込めた画像を縮小して順にIDを振り、入力中の家事に添える")
    func imagesPicked() async {
        // Arrange

        let resized = Data("resized".utf8)
        let viewModel = fixture.makeViewModel(
            isPremium: true,
            // 読み込めた画像だけを縮小した結果として返す
            loadImages: { originals in
                var uploads: [HouseworkImageUpload] = []
                for load in originals {
                    guard await load() != nil else { continue }
                    uploads.append(.init(id: "", data: resized))
                }
                return uploads
            }
        )
        viewModel.send(.addImageTapped(.library))

        // Act

        viewModel.send(.imagesPicked([{ nil }, { Data("original".utf8) }]))
        await fixture.tasks.waitUntilIdle()

        // Assert

        // 先に作ったIDは、読み込めた画像に順に振る（読み込めなかった1枚目は飛ばす）
        var input = fixture.initialInput
        input.images = [.init(id: "id-1", data: resized)]
        let expected = RegisterHouseworkViewModel.State(draft: .init(input: input), selectedTab: .manual)
        #expect(viewModel.state == expected)
    }

    @Test("添えた画像を押すと外す確認を出し、「外す」で入力中の家事から外す")
    func imageRemoveConfirmed() async {
        // Arrange

        let viewModel = fixture.makeViewModel(isPremium: true)
        let image = TestImageData.png()
        viewModel.send(.imagesPicked([{ image }]))
        await fixture.tasks.waitUntilIdle()
        viewModel.send(.imageTapped("id-1"))

        // Act

        viewModel.send(.imageRemoveConfirmed("id-1"))

        // Assert

        let expected = RegisterHouseworkViewModel.State(draft: .init(input: fixture.initialInput), selectedTab: .manual)
        #expect(viewModel.state == expected)
    }

    @Test("呼び出し側が閉じた後に登録が終わっても、結果を返さない")
    func ignoresResultAfterClose() async {
        // Arrange

        var outcomes: [RegisterHouseworkViewModel.Outcome] = []
        let viewModel = fixture.makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.titleChanged("ゴミ出し"))
        viewModel.send(.registerTapped)

        // Act

        viewModel.close()
        await fixture.tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [])
    }

    // MARK: - Helper

    private let fixture = RegisterHouseworkViewModelFixture()

}

//
//  RegisterHouseworkViewModelFixture.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain

/// 家事の登録シートのViewModelを、決まったIDと日時で作る
@MainActor
struct RegisterHouseworkViewModelFixture {

    let today = Date.previewDate(year: 2026, month: 1, day: 1)
    let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    /// 自分とパートナーのグループ
    let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    let tasks = TaskTracker()
    /// 作ったIDの数。`id-1`から順に振る
    private let idCount = TestBox(value: 0)
    /// いつもの家事に作ったIDの数。`frequent-1`から順に振る
    private let frequentIdCount = TestBox(value: 0)

    /// 登録する日（`today`）の家事の一覧
    var dailyHouseworkList: DailyHouseworkList {
        .makeInitialValue(selectedDate: today, items: [], calendar: .japanese)
    }

    /// 開いた直後の「新しく入力」タブの入力。繰り返しの初期値は登録する日に合わせる
    var initialInput: RegisterHouseworkDraft.ManualEntry {
        var input = RegisterHouseworkDraft.ManualEntry.initial
        // 2026/1/1は木曜日
        input.recurrenceInput = .init(kind: .none, weekdays: [.thursday], dayOfMonth: 1)
        return input
    }

    /// 登録済みのいつもの家事（風呂掃除）
    var frequentContext: FrequentHouseworkContext {
        .init(items: [.makeForPreview(id: "bath", title: "風呂掃除")])
    }

    static let loadImagesWithoutResizing: @Sendable ([@Sendable () async -> Data?]) async throws
        -> [HouseworkImageUpload] = { originals in
            var uploads: [HouseworkImageUpload] = []
            for load in originals {
                guard let data = await load() else { continue }
                uploads.append(.init(id: "", data: data))
            }
            return uploads
        }

    func makeViewModel(
        frequentHouseworkContext: FrequentHouseworkContext = .init(),
        isPremium: Bool = false,
        canSetRecurrence: Bool = true,
        houseworkClient: HouseworkClient = .previewValue,
        commandClient: HouseworkCommandClient = .previewValue,
        frequentClient: FrequentHouseworkClient = .previewValue,
        historyClient: HouseworkEntryHistoryClient = .init(),
        loadImages: (@Sendable ([@Sendable () async -> Data?]) async throws -> [HouseworkImageUpload])? = nil,
        onFinish: @escaping @MainActor (RegisterHouseworkViewModel.Outcome) -> Void = { _ in }
    ) -> RegisterHouseworkViewModel {
        let idCount = idCount
        let frequentIdCount = frequentIdCount
        let today = today
        return RegisterHouseworkViewModel(
            dailyHouseworkList: dailyHouseworkList,
            step: .dashboard,
            context: .init(
                account: account,
                frequentHouseworkContext: frequentHouseworkContext,
                isPremium: isPremium,
                canSetRecurrence: canSetRecurrence,
                members: members
            ),
            dependencies: .init(
                houseworkListStore: HouseworkListStore(
                    houseworkClient: houseworkClient,
                    houseworkCommandClient: commandClient,
                    calendar: .japanese,
                    now: { today }
                ),
                houseworkTemplateListStore: nil,
                frequentHouseworkStore: FrequentHouseworkStore(
                    frequentHouseworkClient: frequentClient,
                    context: frequentHouseworkContext,
                    loadState: .loaded,
                    now: { today },
                    idGenerator: {
                        frequentIdCount.value += 1
                        return "frequent-\(frequentIdCount.value)"
                    }
                ),
                houseworkEntryHistoryClient: historyClient,
                // 既定では縮小せず、読み込めたデータをそのまま添える
                loadImages: loadImages ?? Self.loadImagesWithoutResizing
            ),
            calendar: .japanese,
            makeId: {
                idCount.value += 1
                return "id-\(idCount.value)"
            },
            now: { today },
            makeMemoItemId: { "memo-item" },
            tasks: tasks,
            onFinish: onFinish
        )
    }

}

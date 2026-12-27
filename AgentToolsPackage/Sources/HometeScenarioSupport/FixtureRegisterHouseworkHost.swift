//
//  FixtureRegisterHouseworkHost.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 家事の登録シートを開く元の画面の代役
///
/// iOSでダッシュボードの「＋」がするのと同じく、今日の家事として登録するシートを出し、登録した・登録せずに閉じたら
/// シートを閉じる。閉じた結果は`lastOutcome`に覚える。いつもの家事・プランは、シートを出す時点の値を渡す。
/// 繰り返しは、家事テンプレートのStoreを渡していないので設定できない（iOSでテンプレートを読み込めていないときと同じ）。
/// 登録予定・家事・画像のIDは`id-1`から、メモの編集シートで追加するチェックリストの項目のIDは`item-1`から順に振る。
@MainActor
public final class FixtureRegisterHouseworkHost: RegisterHouseworkHosting {

    public private(set) var register: RegisterHouseworkViewModel?
    public private(set) var lastOutcome: RegisterHouseworkViewModel.Outcome?

    private let dailyHouseworkList: DailyHouseworkList
    private let isPremium: Bool
    private let houseworkListStore: HouseworkListStore
    private let frequentHouseworkStore: FrequentHouseworkStore
    private let houseworkEntryHistoryClient: HouseworkEntryHistoryClient
    private let tasks: TaskTracker
    private var idCount = 0
    private var memoItemCount = 0

    public init(
        dailyHouseworkList: DailyHouseworkList,
        isPremium: Bool,
        houseworkListStore: HouseworkListStore,
        frequentHouseworkStore: FrequentHouseworkStore,
        houseworkEntryHistoryClient: HouseworkEntryHistoryClient,
        tasks: TaskTracker
    ) {
        self.dailyHouseworkList = dailyHouseworkList
        self.isPremium = isPremium
        self.houseworkListStore = houseworkListStore
        self.frequentHouseworkStore = frequentHouseworkStore
        self.houseworkEntryHistoryClient = houseworkEntryHistoryClient
        self.tasks = tasks
    }

    public func openRegister() {
        guard register == nil else { return }
        lastOutcome = nil
        register = RegisterHouseworkViewModel(
            dailyHouseworkList: dailyHouseworkList,
            step: .dashboard,
            context: .init(
                account: Scenario.account,
                frequentHouseworkContext: frequentHouseworkStore.context,
                isPremium: isPremium,
                canSetRecurrence: false,
                members: Scenario.members
            ),
            dependencies: .init(
                houseworkListStore: houseworkListStore,
                houseworkTemplateListStore: nil,
                frequentHouseworkStore: frequentHouseworkStore,
                houseworkEntryHistoryClient: houseworkEntryHistoryClient,
                loadImages: { try await HouseworkImageUpload.loadForUpload($0) }
            ),
            calendar: Scenario.calendar,
            makeId: { [weak self] in
                self?.makeId() ?? "id"
            },
            now: { Scenario.now },
            makeMemoItemId: { [weak self] in
                self?.makeMemoItemId() ?? "item"
            },
            tasks: tasks,
            onFinish: { [weak self] outcome in
                self?.finishedRegister(outcome)
            }
        )
        // iOSでは、シートを出したときに入力履歴を読む
        register?.send(.appeared)
    }

    public func dismissRegister() {
        register?.close()
        register = nil
    }

    public func pickedImages(count: Int) -> [@Sendable () async -> Data?] {
        let data = FixtureImageData.png
        return (0 ..< count).map { _ in { data } }
    }

}

private extension FixtureRegisterHouseworkHost {

    func makeId() -> String {
        idCount += 1
        return "id-\(idCount)"
    }

    func makeMemoItemId() -> String {
        memoItemCount += 1
        return "item-\(memoItemCount)"
    }

    func finishedRegister(_ outcome: RegisterHouseworkViewModel.Outcome) {
        // 登録シートのViewModelは結果を返したときに自分で閉じている
        register = nil
        lastOutcome = outcome
    }

}

/// 端末内に保存する入力履歴の代わり。シナリオごとに作り直す
actor FixtureHouseworkEntryHistory {

    private(set) var list: HouseworkHistoryList

    init(_ list: HouseworkHistoryList) {
        self.list = list
    }

    nonisolated var client: HouseworkEntryHistoryClient {
        .init(
            fetch: { await self.list },
            save: { list in await self.save(list) }
        )
    }

    private func save(_ list: HouseworkHistoryList) {
        self.list = list
    }

}

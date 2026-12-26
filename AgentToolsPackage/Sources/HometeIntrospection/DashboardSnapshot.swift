//
//  DashboardSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// ダッシュボードの、子の画面（今日の家事・貢献度のサマリー・やり残している家事）以外の状態
public struct DashboardSnapshot: Codable, Equatable, Sendable {

    /// 購読のどれかが失敗したときの`DomainError`の名前。失敗していなければ`nil`
    public var loadFailure: String?
    /// 購読の初回の読み込みを待っているか。待っている間は画面全体に読み込み中を出し、操作できない
    public var isLoading: Bool
    /// 広告と「広告を消す」を出すか
    public var showsAdvertisement: Bool
    /// 家事テンプレートを勧めるバナーを出すか
    public var showsTemplateBanner: Bool
    /// 家事テンプレートの画面を出しているか
    public var isShowingHouseworkTemplate: Bool
    /// 広告を消すためのペイウォールを出しているか
    public var isShowingPaywall: Bool

    public init(
        showsAdvertisement: Bool,
        showsTemplateBanner: Bool,
        loadFailure: String? = nil,
        isLoading: Bool = false,
        isShowingHouseworkTemplate: Bool = false,
        isShowingPaywall: Bool = false
    ) {
        self.loadFailure = loadFailure
        self.isLoading = isLoading
        self.showsAdvertisement = showsAdvertisement
        self.showsTemplateBanner = showsTemplateBanner
        self.isShowingHouseworkTemplate = isShowingHouseworkTemplate
        self.isShowingPaywall = isShowingPaywall
    }

    @MainActor
    init(_ dashboard: DashboardViewModel) {
        self.init(
            showsAdvertisement: dashboard.showsAdvertisement,
            showsTemplateBanner: dashboard.showsTemplateBanner,
            loadFailure: dashboard.state.loadFailure.map(SnapshotName.error),
            isLoading: dashboard.state.isLoading,
            isShowingHouseworkTemplate: dashboard.state.isShowingHouseworkTemplate,
            isShowingPaywall: dashboard.state.isShowingPaywall
        )
    }

}

/// ダッシュボードの「やり残している家事」（昨日以前の未完了の家事）
public struct PastIncompleteHouseworkSnapshot: Codable, Equatable, Sendable {

    public struct Section: Codable, Equatable, Sendable {

        /// 家事の日付（`yyyy-MM-dd`）
        public var date: String
        /// 未完了の家事（表示順）
        public var items: [HouseworkSnapshot]

        public init(date: String, items: [HouseworkSnapshot]) {
            self.date = date
            self.items = items
        }

    }

    /// 日付が新しい順の、日ごとの区切り
    public var sections: [Section]
    /// さらに前の家事の読み込みの状態（`idle`・`loading`・`reachedEnd`）
    public var olderPeriod: String
    /// さらに前の家事を読み込んだ回数
    public var olderPeriodLoadCount: Int

    public init(sections: [Section], olderPeriod: String = "idle", olderPeriodLoadCount: Int = 0) {
        self.sections = sections
        self.olderPeriod = olderPeriod
        self.olderPeriodLoadCount = olderPeriodLoadCount
    }

    @MainActor
    init(_ pastIncomplete: PastIncompleteHouseworkViewModel, calendar: Calendar) {
        self.init(
            sections: pastIncomplete.list.sections.map { section in
                .init(
                    date: SnapshotName.day(section.date, calendar: calendar),
                    items: section.items.map(HouseworkSnapshot.init)
                )
            },
            olderPeriod: SnapshotName.olderPeriod(pastIncomplete.state.olderPeriod),
            olderPeriodLoadCount: pastIncomplete.state.olderPeriodLoadCount
        )
    }

}

extension SnapshotName {

    static func olderPeriod(_ state: PastIncompleteHouseworkViewModel.OlderPeriodState) -> String {
        switch state {
        case .idle:
            "idle"

        case .loading:
            "loading"

        case .reachedEnd:
            "reachedEnd"
        }
    }

}

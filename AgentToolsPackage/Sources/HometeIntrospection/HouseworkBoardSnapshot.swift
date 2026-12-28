//
//  HouseworkBoardSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事ボード・未完了の家事の一覧の行
public struct HouseworkBoardItemSnapshot: Codable, Equatable, Sendable {

    public var id: String
    public var title: String
    public var point: Int
    /// `HouseworkState`の名前（`incomplete`・`completed`・`notTodo`）
    public var state: String
    /// 家事の日（`yyyy-MM-dd`）
    public var date: String
    /// 担当者のユーザーID
    public var executorIds: [String]
    /// 行のメニュー（長押し・その他ボタン）に出す操作（`HouseworkQuickAction`の名前）
    public var menuActions: [String]
    /// お願いされた人のユーザーID。お願いしていなければ`nil`
    public var requesteeId: String?

    public init(
        id: String,
        title: String,
        point: Int,
        state: String,
        date: String,
        executorIds: [String],
        menuActions: [String],
        requesteeId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.point = point
        self.state = state
        self.date = date
        self.executorIds = executorIds
        self.menuActions = menuActions
        self.requesteeId = requesteeId
    }

    init(_ item: HouseworkBoardItem, menuActions: [HouseworkQuickAction], calendar: Calendar) {
        self.init(
            id: item.id,
            title: item.title,
            point: item.originalItem.point,
            state: SnapshotName.houseworkState(item.state),
            date: SnapshotName.day(item.originalItem.indexedDate.value, calendar: calendar),
            executorIds: item.originalItem.executors.map(\.userId),
            menuActions: menuActions.map(SnapshotName.quickAction),
            requesteeId: item.request?.requesteeId
        )
    }

}

/// 家事ボードの画面
public struct HouseworkBoardSnapshot: Codable, Equatable, Sendable {

    /// 選べる日の範囲（両端を含む、`yyyy-MM-dd`）
    public struct DateRange: Codable, Equatable, Sendable {

        public var start: String
        public var end: String

        public init(start: String, end: String) {
            self.start = start
            self.end = end
        }

    }

    /// まとめて完了にできた家事
    public struct BulkCompletion: Codable, Equatable, Sendable {

        public var completedCount: Int
        public var point: Int

        public init(completedCount: Int, point: Int) {
            self.completedCount = completedCount
            self.point = point
        }

    }

    /// 選んでいる日（`yyyy-MM-dd`）
    public var selectedDate: String
    /// 日付の一覧に並ぶ日（`yyyy-MM-dd`）。両端には、選べない日（保存期間の外・先すぎる日）も並ぶ
    public var dates: [String]
    /// 日付の一覧・カレンダーで選べる日の範囲。保存期間の外と、8日先からは選べない
    public var selectableDateRange: DateRange
    /// 日付の一覧の先頭に保存期間の案内（「上限を増やす」）を出しているか
    public var hasStorageLimit: Bool
    /// 未完了の家事が残っている過去の日（`yyyy-MM-dd`）
    public var pastIncompleteDates: [String]
    /// 表示しているタブ（`incomplete`・`completed`）
    public var selectedTab: String
    /// 選んだ日・タブの家事（表示順）
    public var items: [HouseworkBoardItemSnapshot]
    public var isSelecting: Bool
    /// 複数選択で選んでいる家事のID
    public var selectedIds: [String]
    /// 選んだ家事にまとめて行える操作（`HouseworkQuickAction`の名前）
    public var bulkActions: [String]
    /// 出しているシート（`register`・`thanks`・`addHelper`・`datePicker`）。完了にするシートは`houseworkComplete`
    public var sheet: String?
    /// ありがとう・手伝った人のシートで扱う家事のID
    public var sheetHouseworkId: String?
    /// 出している全画面の画面（`houseworkTemplate`・`paywall`）
    public var fullScreen: String?
    /// ペイウォールを出した起点（Analyticsの`PaywallAnalyticsStep`の名前）
    public var paywallStep: String?
    /// 別の日へまわす前の確認のアラートの内容
    public var postponeConfirmation: HouseworkDetailSnapshot.PostponeConfirmation?
    /// 初めてありがとうを伝えた演出を出した回数
    public var thanksFeedbackCount: Int
    /// まとめて完了にしてほめっとがほめた回数と、最後にほめた内容
    public var bulkCompletionCount: Int
    public var lastBulkCompletion: BulkCompletion?
    /// 家事の読み込みに失敗していれば、その`DomainError`の名前
    public var loadFailure: String?
    /// 「再読み込み」で購読を張り直している途中か
    public var isReloading: Bool
    /// ボードか行のクイックアクションで起きた、書き込みの`DomainError`の名前
    public var error: String?

    public init(
        selectedDate: String,
        dates: [String],
        selectableDateRange: DateRange,
        hasStorageLimit: Bool,
        pastIncompleteDates: [String],
        selectedTab: String,
        items: [HouseworkBoardItemSnapshot],
        isSelecting: Bool = false,
        selectedIds: [String] = [],
        bulkActions: [String] = [],
        sheet: String? = nil,
        sheetHouseworkId: String? = nil,
        fullScreen: String? = nil,
        paywallStep: String? = nil,
        postponeConfirmation: HouseworkDetailSnapshot.PostponeConfirmation? = nil,
        thanksFeedbackCount: Int = 0,
        bulkCompletionCount: Int = 0,
        lastBulkCompletion: BulkCompletion? = nil,
        loadFailure: String? = nil,
        isReloading: Bool = false,
        error: String? = nil
    ) {
        self.selectedDate = selectedDate
        self.dates = dates
        self.selectableDateRange = selectableDateRange
        self.hasStorageLimit = hasStorageLimit
        self.pastIncompleteDates = pastIncompleteDates
        self.selectedTab = selectedTab
        self.items = items
        self.isSelecting = isSelecting
        self.selectedIds = selectedIds
        self.bulkActions = bulkActions
        self.sheet = sheet
        self.sheetHouseworkId = sheetHouseworkId
        self.fullScreen = fullScreen
        self.paywallStep = paywallStep
        self.postponeConfirmation = postponeConfirmation
        self.thanksFeedbackCount = thanksFeedbackCount
        self.bulkCompletionCount = bulkCompletionCount
        self.lastBulkCompletion = lastBulkCompletion
        self.loadFailure = loadFailure
        self.isReloading = isReloading
        self.error = error
    }

    @MainActor
    init(_ board: HouseworkBoardViewModel, calendar: Calendar) {
        let state = board.state
        let day = { SnapshotName.day($0, calendar: calendar) }
        self.init(
            selectedDate: day(state.dateList.selectedDate),
            dates: state.dateList.items.map { day($0.date) },
            selectableDateRange: Self.selectableDateRange(state.dateList, calendar: calendar),
            hasStorageLimit: state.dateList.hasStorageLimit,
            pastIncompleteDates: board.pastIncompleteDates.sorted().map(day),
            selectedTab: SnapshotName.houseworkState(state.selectedState),
            items: board.boardList.items(matching: state.selectedState).map {
                HouseworkBoardItemSnapshot($0, menuActions: board.menuActions(for: $0), calendar: calendar)
            },
            isSelecting: state.isSelecting,
            selectedIds: state.selectedIds.sorted(),
            bulkActions: state.isSelecting ? board.selection.availableActions.map(SnapshotName.quickAction) : [],
            sheet: state.sheet.map { SnapshotName.boardSheet($0.kind) },
            sheetHouseworkId: state.sheet.flatMap(Self.sheetHouseworkId),
            fullScreen: state.fullScreen.map(SnapshotName.boardFullScreen),
            paywallStep: state.fullScreen.flatMap(Self.paywallStep),
            postponeConfirmation: board.quickActions.state.postponeConfirmation.map {
                .init(destination: day($0.destination), reason: SnapshotName.postponeReason($0.reason))
            },
            thanksFeedbackCount: state.thanksFeedbackCount,
            bulkCompletionCount: state.bulkCompletionCount,
            lastBulkCompletion: state.lastBulkCompletion.map {
                .init(completedCount: $0.completedCount, point: $0.point)
            },
            loadFailure: board.loadFailure.map(SnapshotName.error),
            isReloading: state.isReloading,
            error: (state.error ?? board.quickActions.state.error).map(SnapshotName.error)
        )
    }

    private static func sheetHouseworkId(_ sheet: HouseworkBoardViewModel.Sheet) -> String? {
        switch sheet {
        case let .thanks(item), let .addHelper(item):
            item.id

        case .register, .datePicker:
            nil
        }
    }

    private static func selectableDateRange(_ dateList: HouseworkDateList, calendar: Calendar) -> DateRange {
        let range = dateList.selectableRange(calendar: calendar)
        return DateRange(
            start: SnapshotName.day(range.lowerBound, calendar: calendar),
            end: SnapshotName.day(range.upperBound, calendar: calendar)
        )
    }

    private static func paywallStep(_ fullScreen: HouseworkBoardViewModel.FullScreen) -> String? {
        guard case let .paywall(step) = fullScreen else { return nil }
        return "\(step)"
    }

}

/// 今日の未完了の家事の一覧の画面
public struct IncompleteHouseworkListSnapshot: Codable, Equatable, Sendable {

    /// 今日の未完了の家事（表示順）
    public var items: [HouseworkBoardItemSnapshot]
    public var postponeConfirmation: HouseworkDetailSnapshot.PostponeConfirmation?
    /// 行のクイックアクションで起きた、書き込みの`DomainError`の名前
    public var error: String?

    public init(
        items: [HouseworkBoardItemSnapshot],
        postponeConfirmation: HouseworkDetailSnapshot.PostponeConfirmation? = nil,
        error: String? = nil
    ) {
        self.items = items
        self.postponeConfirmation = postponeConfirmation
        self.error = error
    }

    @MainActor
    init(_ list: IncompleteHouseworkListViewModel, calendar: Calendar) {
        self.init(
            items: list.summary.incompleteItems.map {
                HouseworkBoardItemSnapshot($0, menuActions: list.menuActions(for: $0), calendar: calendar)
            },
            postponeConfirmation: list.quickActions.state.postponeConfirmation.map {
                .init(
                    destination: SnapshotName.day($0.destination, calendar: calendar),
                    reason: SnapshotName.postponeReason($0.reason)
                )
            },
            error: list.quickActions.state.error.map(SnapshotName.error)
        )
    }

}

extension SnapshotName {

    static let quickActions: [(name: String, action: HouseworkQuickAction)] = [
        ("complete", .complete),
        ("remove", .remove),
        ("sendThanks", .sendThanks),
        ("addHelper", .addHelper),
        ("request", .request),
        ("redo", .redo),
        ("returnToIncomplete", .returnToIncomplete),
        ("postponeToTomorrow", .postponeToTomorrow),
        ("postponeToToday", .postponeToToday),
    ]

    static func quickAction(_ action: HouseworkQuickAction) -> String {
        quickActions.first { $0.action == action }?.name ?? "unknown"
    }

    static func quickAction(named name: String) -> HouseworkQuickAction? {
        quickActions.first { $0.name == name }?.action
    }

    static let boardTabs: [(name: String, state: HouseworkState)] = HouseworkState.pageableCases.map {
        (houseworkState($0), $0)
    }

    static func boardSheet(_ kind: HouseworkBoardViewModel.SheetKind) -> String {
        switch kind {
        case .register:
            "register"

        case .thanks:
            "thanks"

        case .addHelper:
            "addHelper"

        case .datePicker:
            "datePicker"
        }
    }

    static func boardFullScreen(_ fullScreen: HouseworkBoardViewModel.FullScreen) -> String {
        switch fullScreen {
        case .houseworkTemplate:
            "houseworkTemplate"

        case .paywall:
            "paywall"
        }
    }

}

//
//  HouseworkTemplateSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// テンプレートの家事
public struct HouseworkTemplateItemSnapshot: Codable, Equatable, Sendable {

    public var id: String
    public var title: String
    public var point: Int
    /// 書いていなければ`nil`
    public var memo: HouseworkMemoSnapshot?

    public init(id: String, title: String, point: Int, memo: HouseworkMemoSnapshot? = nil) {
        self.id = id
        self.title = title
        self.point = point
        self.memo = memo
    }

    init(_ item: HouseworkTemplateItem) {
        self.init(id: item.id.id, title: item.title, point: item.point, memo: item.memo.map(HouseworkMemoSnapshot.init))
    }

}

/// ある曜日に登録している家事
public struct HouseworkTemplateDaySnapshot: Codable, Equatable, Sendable {

    /// 曜日の名前（`monday`など）
    public var day: String
    public var items: [HouseworkTemplateItemSnapshot]

    public init(day: String, items: [HouseworkTemplateItemSnapshot]) {
        self.day = day
        self.items = items
    }

}

/// 毎月の家事
public struct HouseworkTemplateMonthlySnapshot: Codable, Equatable, Sendable {

    public var dayOfMonth: Int
    public var item: HouseworkTemplateItemSnapshot

    public init(dayOfMonth: Int, item: HouseworkTemplateItemSnapshot) {
        self.dayOfMonth = dayOfMonth
        self.item = item
    }

}

/// 家事の繰り返し方
public struct HouseworkRecurrenceSnapshot: Codable, Equatable, Sendable {

    /// `weekly`（毎週）・`monthly`（毎月）
    public var kind: String
    /// 毎週の曜日の名前（表示順）。毎月なら空
    public var weekdays: [String]
    /// 毎月の日。毎週なら`nil`
    public var dayOfMonth: Int?

    public init(kind: String, weekdays: [String] = [], dayOfMonth: Int? = nil) {
        self.kind = kind
        self.weekdays = weekdays
        self.dayOfMonth = dayOfMonth
    }

    init(_ recurrence: HouseworkRecurrence) {
        switch recurrence {
        case let .weekly(days):
            self.init(kind: "weekly", weekdays: SnapshotName.days(days))

        case let .monthly(.dayOfMonth(day)):
            self.init(kind: "monthly", dayOfMonth: day)
        }
    }

}

/// テンプレートの家事の詳細
public struct HouseworkTemplateDetailSnapshot: Codable, Equatable, Sendable {

    public var item: HouseworkTemplateItemSnapshot
    public var recurrence: HouseworkRecurrenceSnapshot

    public init(item: HouseworkTemplateItemSnapshot, recurrence: HouseworkRecurrenceSnapshot) {
        self.item = item
        self.recurrence = recurrence
    }

}

/// 家事テンプレートの画面
public struct HouseworkTemplateSnapshot: Codable, Equatable, Sendable {

    /// 画面に出す内容（`editing`・`empty`・`loadFailed`）
    public var content: String
    /// 読み込みに失敗していれば、`DomainError`の名前
    public var loadError: String?
    /// 編集中の、曜日ごとの家事（表示順。家事がある曜日だけ）
    public var weekly: [HouseworkTemplateDaySnapshot]
    /// 編集中の、毎月の家事（表示順）
    public var monthly: [HouseworkTemplateMonthlySnapshot]
    public var hasUnsavedChanges: Bool
    /// 保存の楽観ロックに使う、持っているバージョン
    public var version: Int
    /// 同時に編集しているメンバー。名前とプロフィール画像を重ねて出す
    public var activeEditors: [MemberSnapshot]
    /// pushで開いている家事の詳細
    public var detail: HouseworkTemplateDetailSnapshot?
    public var showsAd: Bool
    public var isPresentedConflictAlert: Bool
    public var isPresentedCloseConfirm: Bool
    public var isPresentedResetConfirm: Bool
    public var isPresentedPaywall: Bool
    public var isRetrying: Bool
    /// 保存・作成・読み直しで起きたエラー（`DomainError`の名前）
    public var error: String?
    /// 画面を閉じたか
    public var isDismissed: Bool

    public init(
        content: String,
        loadError: String? = nil,
        weekly: [HouseworkTemplateDaySnapshot] = [],
        monthly: [HouseworkTemplateMonthlySnapshot] = [],
        hasUnsavedChanges: Bool = false,
        version: Int = 0,
        activeEditors: [MemberSnapshot] = [],
        detail: HouseworkTemplateDetailSnapshot? = nil,
        showsAd: Bool = false,
        isPresentedConflictAlert: Bool = false,
        isPresentedCloseConfirm: Bool = false,
        isPresentedResetConfirm: Bool = false,
        isPresentedPaywall: Bool = false,
        isRetrying: Bool = false,
        error: String? = nil,
        isDismissed: Bool = false
    ) {
        self.content = content
        self.loadError = loadError
        self.weekly = weekly
        self.monthly = monthly
        self.hasUnsavedChanges = hasUnsavedChanges
        self.version = version
        self.activeEditors = activeEditors
        self.detail = detail
        self.showsAd = showsAd
        self.isPresentedConflictAlert = isPresentedConflictAlert
        self.isPresentedCloseConfirm = isPresentedCloseConfirm
        self.isPresentedResetConfirm = isPresentedResetConfirm
        self.isPresentedPaywall = isPresentedPaywall
        self.isRetrying = isRetrying
        self.error = error
        self.isDismissed = isDismissed
    }

    @MainActor
    init(_ viewModel: HouseworkTemplateViewModel) {
        let state = viewModel.state
        let draft = state.editingDraft
        let content: String
        var loadError: String?
        switch viewModel.content {
        case let .loadFailed(error):
            content = "loadFailed"
            loadError = SnapshotName.error(error)

        case .editing:
            content = "editing"

        case .empty:
            content = "empty"
        }
        self.init(
            content: content,
            loadError: loadError,
            weekly: DayOfWeek.displayOrdered.compactMap { day in
                let items = draft.items(in: day)
                guard !items.isEmpty else { return nil }
                return .init(day: SnapshotName.day(day), items: items.map(HouseworkTemplateItemSnapshot.init))
            },
            monthly: draft.displayedMonthlyItems.map { monthlyItem in
                let dayOfMonth = switch monthlyItem.rule {
                case let .dayOfMonth(day): day
                }
                return .init(dayOfMonth: dayOfMonth, item: .init(monthlyItem.item))
            },
            hasUnsavedChanges: state.hasUnsavedChanges,
            version: state.editorContext.currentTemplateVersion,
            activeEditors: state.editorContext.currentActiveEditors.map {
                MemberSnapshot(
                    userId: $0.id,
                    userName: $0.userName,
                    profileImageStoragePath: $0.profileImageStoragePath
                )
            },
            detail: state.detail.map { .init(item: .init($0.item), recurrence: .init($0.recurrence)) },
            showsAd: viewModel.showsAd,
            isPresentedConflictAlert: state.isPresentedConflictAlert,
            isPresentedCloseConfirm: state.isPresentedCloseConfirm,
            isPresentedResetConfirm: state.isPresentedResetConfirm,
            isPresentedPaywall: state.isPresentedPaywall,
            isRetrying: state.isRetrying,
            error: state.error.map(SnapshotName.error),
            isDismissed: state.isDismissed
        )
    }

}

/// テンプレートの家事の追加・編集モーダル
public struct HouseworkTemplateItemEditSnapshot: Codable, Equatable, Sendable {

    /// 入力中の繰り返し方
    public struct Recurrence: Codable, Equatable, Sendable {

        /// 種類（`none`・`daily`・`weekly`・`monthly`）
        public var kind: String
        /// 毎週で選んでいる曜日の名前（表示順）
        public var weekdays: [String]
        /// 毎月で選んでいる日
        public var dayOfMonth: Int

        public init(kind: String, dayOfMonth: Int, weekdays: [String] = []) {
            self.kind = kind
            self.weekdays = weekdays
            self.dayOfMonth = dayOfMonth
        }

    }

    /// `create`（追加）・`edit`（編集）
    public var mode: String
    public var itemId: String
    public var title: String
    /// 選んでいなければ`nil`
    public var point: Int?
    public var recurrence: Recurrence
    public var memo: HouseworkMemoSnapshot?
    public var canConfirm: Bool
    public var isPremium: Bool

    public init(
        mode: String,
        itemId: String,
        title: String,
        point: Int?,
        recurrence: Recurrence,
        canConfirm: Bool,
        memo: HouseworkMemoSnapshot? = nil,
        isPremium: Bool = false
    ) {
        self.mode = mode
        self.itemId = itemId
        self.title = title
        self.point = point
        self.recurrence = recurrence
        self.memo = memo
        self.canConfirm = canConfirm
        self.isPremium = isPremium
    }

    @MainActor
    init(_ viewModel: HouseworkTemplateItemEditViewModel) {
        let state = viewModel.state
        let input = state.input
        self.init(
            mode: state.mode == .create ? "create" : "edit",
            itemId: input.itemId.id,
            title: input.title,
            point: input.point,
            recurrence: .init(
                kind: SnapshotName.recurrenceKind(input.recurrence.kind),
                dayOfMonth: input.recurrence.dayOfMonth,
                weekdays: SnapshotName.days(input.recurrence.weekdays)
            ),
            canConfirm: state.canConfirm,
            memo: input.memo.map(HouseworkMemoSnapshot.init),
            isPremium: state.isPremium
        )
    }

}

// MARK: - 値の名前

extension SnapshotName {

    static let dayNames: [(name: String, day: DayOfWeek)] = [
        ("monday", .monday),
        ("tuesday", .tuesday),
        ("wednesday", .wednesday),
        ("thursday", .thursday),
        ("friday", .friday),
        ("saturday", .saturday),
        ("sunday", .sunday),
    ]

    static func day(_ day: DayOfWeek) -> String {
        dayNames.first { $0.day == day }?.name ?? "unknown"
    }

    static func day(named name: String) -> DayOfWeek? {
        dayNames.first { $0.name == name }?.day
    }

    /// 曜日の名前を表示順に並べる
    static func days(_ days: Set<DayOfWeek>) -> [String] {
        DayOfWeek.displayOrdered.filter(days.contains).map(day)
    }

    static let recurrenceKinds: [(name: String, kind: HouseworkRecurrenceInput.Kind)] = [
        ("none", .none),
        ("daily", .daily),
        ("weekly", .weekly),
        ("monthly", .monthly),
    ]

    static func recurrenceKind(_ kind: HouseworkRecurrenceInput.Kind) -> String {
        recurrenceKinds.first { $0.kind == kind }?.name ?? "unknown"
    }

    static func recurrenceKind(named name: String) -> HouseworkRecurrenceInput.Kind? {
        recurrenceKinds.first { $0.name == name }?.kind
    }

}

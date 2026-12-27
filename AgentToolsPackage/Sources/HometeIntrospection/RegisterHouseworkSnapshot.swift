//
//  RegisterHouseworkSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 家事の登録シートを開く元の画面の代役
public struct RegisterHouseworkHostSnapshot: Codable, Equatable, Sendable {

    /// 登録シートが最後に返した結果（`registered`・`cancelled`）。返していなければ`nil`
    public var lastOutcome: String?

    public init(lastOutcome: String? = nil) {
        self.lastOutcome = lastOutcome
    }

    @MainActor
    init(_ host: any RegisterHouseworkHosting) {
        self.init(lastOutcome: host.lastOutcome.map(Self.outcome))
    }

    private static func outcome(_ outcome: RegisterHouseworkViewModel.Outcome) -> String {
        switch outcome {
        case .registered:
            "registered"

        case .cancelled:
            "cancelled"
        }
    }

}

/// 家事の登録シート
public struct RegisterHouseworkSnapshot: Codable, Equatable, Sendable {

    /// 「新しく入力」タブで入力中の家事
    public struct Input: Codable, Equatable, Sendable {

        public var title: String
        public var point: Int
        /// 「いつもの家事に保存する」のカテゴリ。「その他」は`nil`
        public var categoryId: String?
        public var savesAsFrequent: Bool
        /// 「いつもの家事に保存する」をオンにできるか（`available`・`duplicated`・`limitReached`）
        public var saveAsFrequentState: String
        /// 書いていなければ`nil`
        public var memo: HouseworkMemoSnapshot?
        /// 添えた画像のID（添えた順）
        public var imageIds: [String]
        /// 画像の欄の追加ボタンの状態（`available`・`limitReached`・`premiumRequired`・`hidden`）
        public var imageAddState: String

        public init(
            title: String = "",
            point: Int = 10,
            categoryId: String? = nil,
            savesAsFrequent: Bool = false,
            saveAsFrequentState: String = "available",
            memo: HouseworkMemoSnapshot? = nil,
            imageIds: [String] = [],
            imageAddState: String = "premiumRequired"
        ) {
            self.title = title
            self.point = point
            self.categoryId = categoryId
            self.savesAsFrequent = savesAsFrequent
            self.saveAsFrequentState = saveAsFrequentState
            self.memo = memo
            self.imageIds = imageIds
            self.imageAddState = imageAddState
        }

    }

    /// 登録予定リストの家事
    public struct PendingEntry: Codable, Equatable, Sendable {

        /// 取り消すときに渡すID。いつもの家事は`frequent:<家事のID>`、続けて入力した家事は`queued:<ID>`、入力中の家事は`editing`
        public var id: String
        public var title: String
        public var point: Int
        public var savesAsFrequent: Bool

        public init(id: String, title: String, point: Int, savesAsFrequent: Bool = false) {
            self.id = id
            self.title = title
            self.point = point
            self.savesAsFrequent = savesAsFrequent
        }

    }

    /// 入力履歴の家事
    public struct HistoryItem: Codable, Equatable, Sendable {

        public var title: String
        public var point: Int

        public init(title: String, point: Int) {
            self.title = title
            self.point = point
        }

    }

    /// 選んでいるタブ（`frequent`・`manual`）
    public var selectedTab: String
    /// 「いつもの家事」タブに並ぶ家事
    public var frequentSections: [FrequentHouseworkSectionSnapshot]
    public var selectedFrequentItemIds: [String]
    /// 「いつもの家事に保存する」で選べるカテゴリ
    public var categories: [FrequentHouseworkCategorySnapshot]
    public var input: Input
    /// 登録予定リスト（選択中のいつもの家事 → 続けて入力 → 入力中の順）
    public var pendingEntries: [PendingEntry]
    /// 「新しく入力」で以前に入力した家事
    public var history: [HistoryItem]
    /// 「続けて入力する」を押せるか
    public var canQueue: Bool
    /// 登録ボタンを押せるか
    public var canRegister: Bool
    /// お願いする人として選べる同居人のユーザーID
    public var requestCandidateIds: [String]
    /// 選んでいる、お願いする人のユーザーID。お願いしないなら`nil`
    public var requesteeId: String?
    /// 登録シートの上に出しているもの。出していなければ`nil`
    ///
    /// `pendingEntries`・`discardConfirmation`・`frequentLimitAlert`・`frequentSaveFailureAlert`・`requestFailureAlert`・
    /// `frequentLimitPaywall`・`frequentManagement`・`imagePaywall`・`imagePicker`・`imageRemoveConfirmation`
    public var presentation: String?
    public var isProcessing: Bool
    /// 画像を添えられなかった理由。出していなければ`nil`
    public var imageError: String?
    /// 直前の登録が失敗した理由（`noNetwork`など）。出していなければ`nil`
    public var error: String?

    public init(
        selectedTab: String,
        frequentSections: [FrequentHouseworkSectionSnapshot] = [],
        selectedFrequentItemIds: [String] = [],
        categories: [FrequentHouseworkCategorySnapshot] = [],
        input: Input = .init(),
        pendingEntries: [PendingEntry] = [],
        history: [HistoryItem] = [],
        canQueue: Bool = false,
        canRegister: Bool = false,
        requestCandidateIds: [String] = [],
        requesteeId: String? = nil,
        presentation: String? = nil,
        isProcessing: Bool = false,
        imageError: String? = nil,
        error: String? = nil
    ) {
        self.selectedTab = selectedTab
        self.frequentSections = frequentSections
        self.selectedFrequentItemIds = selectedFrequentItemIds
        self.categories = categories
        self.input = input
        self.pendingEntries = pendingEntries
        self.history = history
        self.canQueue = canQueue
        self.canRegister = canRegister
        self.requestCandidateIds = requestCandidateIds
        self.requesteeId = requesteeId
        self.presentation = presentation
        self.isProcessing = isProcessing
        self.imageError = imageError
        self.error = error
    }

    @MainActor
    init(_ viewModel: RegisterHouseworkViewModel) {
        let state = viewModel.state
        let frequentContext = viewModel.context.frequentHouseworkContext
        let unusableIds = viewModel.unusableFrequentItemIds
        self.init(
            selectedTab: state.selectedTab == .frequent ? "frequent" : "manual",
            frequentSections: frequentContext.sections.map { section in
                .init(
                    category: .init(section.category),
                    items: section.items.map { item in
                        .init(
                            id: item.id,
                            title: item.title,
                            point: item.point,
                            isUnusable: unusableIds.contains(item.id),
                            memo: item.memo.map(HouseworkMemoSnapshot.init)
                        )
                    }
                )
            },
            selectedFrequentItemIds: state.draft.selectedFrequentItemIds,
            categories: frequentContext.categories.map(FrequentHouseworkCategorySnapshot.init),
            input: .init(
                title: state.draft.input.title,
                point: state.draft.input.point,
                categoryId: state.draft.input.categoryId,
                savesAsFrequent: state.draft.input.savesAsFrequent,
                saveAsFrequentState: Self.saveAsFrequentState(viewModel.saveAsFrequentState),
                memo: state.draft.input.memo.map(HouseworkMemoSnapshot.init),
                imageIds: state.draft.input.images.map(\.id),
                imageAddState: SnapshotName.imageAddState(viewModel.imageAddState)
            ),
            pendingEntries: viewModel.pendingEntries.map { entry in
                .init(
                    id: Self.pendingEntryId(entry.source),
                    title: entry.title,
                    point: entry.point,
                    savesAsFrequent: entry.savesAsFrequent
                )
            },
            history: state.history.items.map { .init(title: $0.title, point: $0.point) },
            canQueue: state.draft.canQueueCurrentInput,
            canRegister: viewModel.canRegister,
            requestCandidateIds: viewModel.requestCandidates.map(\.id),
            requesteeId: state.requesteeId,
            presentation: state.presentation.map(Self.presentation),
            isProcessing: state.isProcessing,
            imageError: state.imageError.map(SnapshotName.imageError),
            error: state.error.map(SnapshotName.error)
        )
    }

    static func pendingEntryId(_ source: HometeDomain.PendingEntry.Source) -> String {
        switch source {
        case let .frequent(itemId):
            "frequent:\(itemId)"

        case let .queued(entryId):
            "queued:\(entryId)"

        case .editing:
            "editing"
        }
    }

    private static func saveAsFrequentState(_ state: RegisterHouseworkDraft.SaveAsFrequentState) -> String {
        switch state {
        case .available:
            "available"

        case .duplicated:
            "duplicated"

        case .limitReached:
            "limitReached"
        }
    }

    private static func presentation(_ presentation: RegisterHouseworkViewModel.Presentation) -> String {
        switch presentation {
        case .pendingEntries:
            "pendingEntries"

        case .discardConfirmation:
            "discardConfirmation"

        case .frequentLimitAlert:
            "frequentLimitAlert"

        case .frequentSaveFailureAlert:
            "frequentSaveFailureAlert"

        case .requestFailureAlert:
            "requestFailureAlert"

        case .frequentLimitPaywall:
            "frequentLimitPaywall"

        case .frequentManagement:
            "frequentManagement"

        case .imagePaywall:
            "imagePaywall"

        case .imagePicker:
            "imagePicker"

        case .imageRemoveConfirmation:
            "imageRemoveConfirmation"
        }
    }

}

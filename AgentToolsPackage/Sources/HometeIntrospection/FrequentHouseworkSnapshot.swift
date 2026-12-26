//
//  FrequentHouseworkSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// いつもの家事
public struct FrequentHouseworkItemSnapshot: Codable, Equatable, Sendable {

    public var id: String
    public var title: String
    public var point: Int
    /// 無料プランの上限を超えていて、使えないか（「プレミアムプランで使えます」）
    public var isUnusable: Bool
    /// 書いていなければ`nil`
    public var memo: HouseworkMemoSnapshot?

    public init(id: String, title: String, point: Int, isUnusable: Bool = false, memo: HouseworkMemoSnapshot? = nil) {
        self.id = id
        self.title = title
        self.point = point
        self.isUnusable = isUnusable
        self.memo = memo
    }

}

/// 画面に出すカテゴリ
public struct FrequentHouseworkCategorySnapshot: Codable, Equatable, Sendable {

    /// プリセットは`preset.laundry`など、カスタムカテゴリはそのID、「その他」は`uncategorized`
    public var id: String
    /// カスタムカテゴリの名前。プリセットと「その他」は、表示する言語で名前が変わるので出さない（`id`で分かる）
    public var name: String?

    public init(id: String, name: String? = nil) {
        self.id = id
        self.name = name
    }

    init(_ category: FrequentHouseworkCategory) {
        switch category {
        case let .custom(custom):
            self.init(id: custom.id, name: custom.name)

        case .preset, .uncategorized:
            self.init(id: category.id)
        }
    }

}

/// カテゴリごとのいつもの家事
public struct FrequentHouseworkSectionSnapshot: Codable, Equatable, Sendable {

    public var category: FrequentHouseworkCategorySnapshot
    public var items: [FrequentHouseworkItemSnapshot]

    public init(category: FrequentHouseworkCategorySnapshot, items: [FrequentHouseworkItemSnapshot]) {
        self.category = category
        self.items = items
    }

}

/// 無料プランの登録件数と上限
public struct FrequentHouseworkLimitSnapshot: Codable, Equatable, Sendable {

    public var count: Int
    public var limit: Int
    public var isReached: Bool

    public init(count: Int, limit: Int, isReached: Bool) {
        self.count = count
        self.limit = limit
        self.isReached = isReached
    }

}

/// いつもの家事の管理画面
public struct FrequentHouseworkManagementSnapshot: Codable, Equatable, Sendable {

    /// 読み込みの状態（`loading`・`loaded`・`failed`）
    public var loadState: String
    /// 読み込みに失敗していれば、`DomainError`の名前
    public var loadError: String?
    /// カテゴリごとのいつもの家事（表示順。家事があるカテゴリだけ）
    public var sections: [FrequentHouseworkSectionSnapshot]
    /// 無料プランの登録件数と上限。プレミアムプランなら`nil`
    public var limit: FrequentHouseworkLimitSnapshot?
    /// テンプレートから取り込めるか
    public var canImport: Bool
    public var isPresentedLimitAlert: Bool
    public var isPresentedPaywall: Bool
    public var isSaving: Bool
    /// 書き込みで起きたエラー（`DomainError`の名前）
    public var error: String?
    public var isDismissed: Bool
    /// pushで開いているカテゴリ管理
    public var category: FrequentHouseworkCategoryListSnapshot?
    /// 出している追加・編集のモーダル
    public var edit: FrequentHouseworkEditSnapshot?
    /// 出しているテンプレートからの取り込みのシート
    public var importer: FrequentHouseworkImportSnapshot?

    public init(
        loadState: String,
        loadError: String? = nil,
        sections: [FrequentHouseworkSectionSnapshot] = [],
        limit: FrequentHouseworkLimitSnapshot? = nil,
        canImport: Bool = false,
        isPresentedLimitAlert: Bool = false,
        isPresentedPaywall: Bool = false,
        isSaving: Bool = false,
        error: String? = nil,
        isDismissed: Bool = false,
        category: FrequentHouseworkCategoryListSnapshot? = nil,
        edit: FrequentHouseworkEditSnapshot? = nil,
        importer: FrequentHouseworkImportSnapshot? = nil
    ) {
        self.loadState = loadState
        self.loadError = loadError
        self.sections = sections
        self.limit = limit
        self.canImport = canImport
        self.isPresentedLimitAlert = isPresentedLimitAlert
        self.isPresentedPaywall = isPresentedPaywall
        self.isSaving = isSaving
        self.error = error
        self.isDismissed = isDismissed
        self.category = category
        self.edit = edit
        self.importer = importer
    }

    @MainActor
    init(_ viewModel: FrequentHouseworkManagementViewModel) {
        let state = viewModel.state
        let (loadState, loadError) = Self.loadState(viewModel.loadState)
        let unusableIds = viewModel.unusableItemIds
        self.init(
            loadState: loadState,
            loadError: loadError,
            sections: viewModel.sections.map { section in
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
            limit: viewModel.limitStatus.map { .init(count: $0.count, limit: $0.limit, isReached: $0.isReached) },
            canImport: viewModel.canImportFromTemplate,
            isPresentedLimitAlert: state.isPresentedLimitAlert,
            isPresentedPaywall: state.isPresentedPaywall,
            isSaving: state.isSaving,
            error: state.error.map(SnapshotName.error),
            isDismissed: state.isDismissed,
            category: viewModel.category.map(FrequentHouseworkCategoryListSnapshot.init),
            edit: viewModel.edit.map(FrequentHouseworkEditSnapshot.init),
            importer: viewModel.importer.map(FrequentHouseworkImportSnapshot.init)
        )
    }

    static func loadState(_ loadState: ListenerLoadState) -> (String, String?) {
        switch loadState {
        case .loading:
            ("loading", nil)

        case .loaded:
            ("loaded", nil)

        case let .failed(error):
            ("failed", SnapshotName.error(error))
        }
    }

}

/// カテゴリ管理（管理画面からpushで開く）
public struct FrequentHouseworkCategoryListSnapshot: Codable, Equatable, Sendable {

    /// カスタムカテゴリ（並び順）
    public var categories: [FrequentHouseworkCategorySnapshot]
    /// 名前を入力するアラートで、追加するか（`create`）名前を変えるか（`rename`）。出していなければ`nil`
    public var nameAlert: String?
    /// 名前を変えるカテゴリのID
    public var renamingId: String?
    /// 名前を入力するアラートに入力中の名前。アラートを出していなければ`nil`
    public var editingName: String?
    /// 入力中の名前を決定できるか（`valid`・`emptyName`・`duplicatedName`）。アラートを出していなければ`nil`
    public var nameValidation: String?
    /// 削除を確認しているカテゴリのID
    public var deletingId: String?
    public var isSaving: Bool
    public var error: String?

    public init(
        categories: [FrequentHouseworkCategorySnapshot],
        nameAlert: String? = nil,
        renamingId: String? = nil,
        editingName: String? = nil,
        nameValidation: String? = nil,
        deletingId: String? = nil,
        isSaving: Bool = false,
        error: String? = nil
    ) {
        self.categories = categories
        self.nameAlert = nameAlert
        self.renamingId = renamingId
        self.editingName = editingName
        self.nameValidation = nameValidation
        self.deletingId = deletingId
        self.isSaving = isSaving
        self.error = error
    }

    @MainActor
    init(_ viewModel: FrequentHouseworkCategoryViewModel) {
        let state = viewModel.state
        let nameAlert: String?
        let renamingId: String?
        switch state.editTarget {
        case .none:
            nameAlert = nil
            renamingId = nil

        case .create:
            nameAlert = "create"
            renamingId = nil

        case let .rename(category):
            nameAlert = "rename"
            renamingId = category.id
        }
        let validation = switch viewModel.nameValidation {
        case .valid: "valid"
        case .emptyName: "emptyName"
        case .duplicatedName: "duplicatedName"
        }
        self.init(
            categories: viewModel.customCategories.map { .init(id: $0.id, name: $0.name) },
            nameAlert: nameAlert,
            renamingId: renamingId,
            editingName: nameAlert == nil ? nil : state.editingName,
            nameValidation: nameAlert == nil ? nil : validation,
            deletingId: state.deleteTarget?.id,
            isSaving: state.isSaving,
            error: state.error.map(SnapshotName.error)
        )
    }

}

/// いつもの家事の追加・編集のモーダル
public struct FrequentHouseworkEditSnapshot: Codable, Equatable, Sendable {

    /// `create`（追加）・`edit`（編集）
    public var mode: String
    /// 編集している家事のID。追加なら`nil`
    public var editingId: String?
    public var title: String
    public var point: Int
    /// 選んでいるカテゴリのID。「その他」なら`nil`
    public var categoryId: String?
    /// 選べるカテゴリ（このモーダルから作ったカテゴリを含む）
    public var categories: [FrequentHouseworkCategorySnapshot]
    public var canConfirm: Bool
    /// 書いていなければ`nil`
    public var memo: HouseworkMemoSnapshot?
    public var isCreatingCategory: Bool
    public var error: String?

    public init(
        mode: String,
        editingId: String?,
        title: String,
        point: Int,
        categoryId: String?,
        categories: [FrequentHouseworkCategorySnapshot],
        canConfirm: Bool,
        memo: HouseworkMemoSnapshot? = nil,
        isCreatingCategory: Bool = false,
        error: String? = nil
    ) {
        self.mode = mode
        self.editingId = editingId
        self.title = title
        self.point = point
        self.categoryId = categoryId
        self.categories = categories
        self.canConfirm = canConfirm
        self.memo = memo
        self.isCreatingCategory = isCreatingCategory
        self.error = error
    }

    @MainActor
    init(_ viewModel: FrequentHouseworkEditViewModel) {
        let state = viewModel.state
        let mode = switch state.target {
        case .create: "create"
        case .edit: "edit"
        }
        self.init(
            mode: mode,
            editingId: state.editingId,
            title: state.input.title,
            point: state.input.point,
            categoryId: state.input.categoryId,
            categories: viewModel.editingContext.categories.map(FrequentHouseworkCategorySnapshot.init),
            canConfirm: viewModel.canConfirm,
            memo: state.input.memo.map(HouseworkMemoSnapshot.init),
            isCreatingCategory: state.isCreatingCategory,
            error: state.error.map(SnapshotName.error)
        )
    }

}

/// テンプレートから取り込む候補
public struct FrequentHouseworkImportCandidateSnapshot: Codable, Equatable, Sendable {

    public var title: String
    public var point: Int
    /// 登録済みか。登録済みの候補は選べず、選んだ状態で出す
    public var isAlreadyRegistered: Bool
    /// 選んだ状態で出しているか
    public var isChecked: Bool

    public init(title: String, point: Int, isAlreadyRegistered: Bool, isChecked: Bool) {
        self.title = title
        self.point = point
        self.isAlreadyRegistered = isAlreadyRegistered
        self.isChecked = isChecked
    }

}

/// テンプレートからの取り込みのシート
public struct FrequentHouseworkImportSnapshot: Codable, Equatable, Sendable {

    public var candidates: [FrequentHouseworkImportCandidateSnapshot]
    /// 取り込む件数
    public var importCount: Int
    public var isPresentedLimitAlert: Bool
    public var isPresentedPaywall: Bool
    public var isImporting: Bool
    public var error: String?

    public init(
        candidates: [FrequentHouseworkImportCandidateSnapshot],
        importCount: Int = 0,
        isPresentedLimitAlert: Bool = false,
        isPresentedPaywall: Bool = false,
        isImporting: Bool = false,
        error: String? = nil
    ) {
        self.candidates = candidates
        self.importCount = importCount
        self.isPresentedLimitAlert = isPresentedLimitAlert
        self.isPresentedPaywall = isPresentedPaywall
        self.isImporting = isImporting
        self.error = error
    }

    @MainActor
    init(_ viewModel: FrequentHouseworkImportViewModel) {
        let state = viewModel.state
        let checkedTitles = viewModel.checkedTitles
        self.init(
            candidates: viewModel.candidates.map { candidate in
                .init(
                    title: candidate.title,
                    point: candidate.point,
                    isAlreadyRegistered: candidate.isAlreadyRegistered,
                    isChecked: checkedTitles.contains(candidate.title)
                )
            },
            importCount: state.selection.selectedCount,
            isPresentedLimitAlert: state.isPresentedLimitAlert,
            isPresentedPaywall: state.isPresentedPaywall,
            isImporting: state.isImporting,
            error: state.error.map(SnapshotName.error)
        )
    }

}

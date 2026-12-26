//
//  AppIntrospector+FrequentHousework.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

// MARK: - いつもの家事の管理画面

extension AppIntrospector {

    static let frequentHouseworkActionNames: Set<String> = [
        "retry", "add", "openHousework", "delete", "moveItems", "manageCategories", "import", "showPremium",
        "closeAlert", "addCategory", "renameCategory", "deleteCategory", "moveCategories", "inputName",
        "confirmName", "cancelName", "confirmDelete", "cancelDelete", "inputTitle", "selectPoint", "selectCategory",
        "createCategory", "confirm", "toggleCandidate",
    ]

    func frequentHouseworkScreen(_ management: FrequentHouseworkManagementViewModel) -> ScreenName {
        if let edit = management.edit {
            return edit.memoEdit == nil ? .frequentHouseworkEdit : .houseworkMemoEdit
        }
        if management.importer != nil {
            return .frequentHouseworkImport
        }
        return management.category == nil ? .frequentHouseworkManagement : .frequentHouseworkCategory
    }

    func frequentHouseworkSnapshot(
        _ management: FrequentHouseworkManagementViewModel,
        actions: [ActionDescriptor]
    ) -> AppSnapshot {
        AppSnapshot(
            currentScreen: frequentHouseworkScreen(management),
            availableActions: actions,
            houseworkMemoEdit: management.edit?.memoEdit.map(HouseworkMemoEditSnapshot.init),
            frequentHousework: FrequentHouseworkManagementSnapshot(management)
        )
    }

    func frequentHouseworkActions(_ management: FrequentHouseworkManagementViewModel) -> [AvailableAction] {
        let state = management.state
        // 閉じた画面は操作できない
        guard !state.isDismissed else { return [] }
        // ペイウォールは全画面で出るので、閉じるまで後ろの画面の操作はできない
        if state.isPresentedPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    management.send(.paywallDismissed)
                },
            ]
        }
        if let edit = management.edit {
            if let memoEdit = edit.memoEdit {
                return memoEditActions(memoEdit) { edit.send(.memoDismissed) }
            }
            return frequentEditActions(edit, management: management)
        }
        if let importer = management.importer {
            return frequentImportActions(importer, management: management)
        }
        let alertActions = frequentManagementAlertActions(management)
        if !alertActions.isEmpty {
            return alertActions
        }
        if let category = management.category {
            return frequentCategoryActions(category, management: management)
        }
        return frequentManagementActions(management)
    }

}

// MARK: - 管理画面

private extension AppIntrospector {

    /// 出ているアラートの操作。アラートを出していなければ空
    func frequentManagementAlertActions(_ management: FrequentHouseworkManagementViewModel) -> [AvailableAction] {
        let state = management.state
        if state.isPresentedLimitAlert {
            return [
                AvailableAction("showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す") { _ in
                    management.send(.upgradeTapped)
                },
                AvailableAction("closeAlert", summary: "上限の案内で「閉じる」を押す") { _ in
                    management.send(.limitAlertDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    management.send(.errorDismissed)
                },
            ]
        }
        return []
    }

    func frequentManagementActions(_ management: FrequentHouseworkManagementViewModel) -> [AvailableAction] {
        var actions: [AvailableAction] = switch management.loadState {
        case .loading:
            []

        case .failed:
            [
                AvailableAction("retry", summary: "「再読み込み」を押す") { _ in
                    management.send(.retryTapped)
                },
            ]

        case .loaded:
            frequentLoadedActions(management)
        }
        actions.append(AvailableAction("close", summary: "閉じるボタンを押す") { _ in
            management.send(.closeTapped)
        })
        return actions
    }

    /// 読み込んだ後に出る、追加・その他の操作と、一覧の家事の操作
    func frequentLoadedActions(_ management: FrequentHouseworkManagementViewModel) -> [AvailableAction] {
        var actions = [
            AvailableAction("add", summary: "「追加」を押す（上限に達していなければ追加のモーダルを出す）") { _ in
                management.send(.addTapped)
            },
            AvailableAction("manageCategories", summary: "「⋯」の「カテゴリを管理」を押す（カテゴリ管理を開く）") { _ in
                management.send(.manageCategoriesTapped)
            },
        ]
        if management.canImportFromTemplate {
            actions.append(AvailableAction("import", summary: "「テンプレートから取り込む」を押す（取り込みのシートを出す）") { _ in
                management.send(.importTapped)
            })
        }
        let sections = management.sections
        guard !sections.isEmpty else { return actions }
        let itemIds = Set(sections.flatMap(\.items).map(\.id))
        actions += [
            AvailableAction(
                "openHousework",
                summary: "家事を押す（編集のモーダルを出す）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                try management.send(.itemTapped(id: Self.frequentId(arguments, in: itemIds, kind: "家事")))
            },
            AvailableAction(
                "delete",
                summary: "家事をスワイプで削除する",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                try management.send(.deleteTapped(id: Self.frequentId(arguments, in: itemIds, kind: "家事")))
            },
            AvailableAction(
                "moveItems",
                summary: "1つのカテゴリの家事をドラッグで並べ替える（並べ替え後の順に、そのカテゴリの全部の家事のIDをカンマ区切りで）",
                arguments: ["ids"]
            ) { arguments throws(IntrospectionError) in
                let groups = sections.map { $0.items.map(\.id) }
                try management.send(.itemsMoved(orderedIds: Self.orderedIds(arguments, inOneOf: groups)))
            },
        ]
        if management.limitStatus != nil {
            actions.append(AvailableAction("showPremium", summary: "件数の表示で「上限を増やす」を押す（ペイウォールを出す）") { _ in
                management.send(.upgradeTapped)
            })
        }
        return actions
    }

}

// MARK: - カテゴリ管理

private extension AppIntrospector {

    func frequentCategoryActions(
        _ category: FrequentHouseworkCategoryViewModel,
        management: FrequentHouseworkManagementViewModel
    ) -> [AvailableAction] {
        let state = category.state
        if let editTarget = state.editTarget {
            var actions = [
                AvailableAction("inputName", summary: "カテゴリの名前を入力する（入力欄の内容を置き換える）", arguments: ["name"]) { arguments in
                    category.send(.nameChanged(arguments["name", default: ""]))
                },
            ]
            if category.nameValidation.isValid {
                actions.append(AvailableAction("confirmName", summary: "名前のアラートで「追加」・「変更」を押す") { _ in
                    category.send(.nameConfirmed(editTarget))
                })
            }
            actions.append(AvailableAction("cancelName", summary: "名前のアラートで「キャンセル」を押す") { _ in
                category.send(.nameAlertDismissed)
            })
            return actions
        }
        if let deleteTarget = state.deleteTarget {
            return [
                AvailableAction("confirmDelete", summary: "削除の確認で「削除」を押す") { _ in
                    category.send(.deleteConfirmed(deleteTarget))
                },
                AvailableAction("cancelDelete", summary: "削除の確認で「キャンセル」を押す") { _ in
                    category.send(.deleteAlertDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    category.send(.errorDismissed)
                },
            ]
        }
        return frequentCategoryListActions(category, management: management)
    }

    func frequentCategoryListActions(
        _ category: FrequentHouseworkCategoryViewModel,
        management: FrequentHouseworkManagementViewModel
    ) -> [AvailableAction] {
        var actions = [
            AvailableAction("addCategory", summary: "「カテゴリを追加」を押す（名前のアラートを出す）") { _ in
                category.send(.addTapped)
            },
        ]
        let categoryIds = category.customCategories.map(\.id)
        if !categoryIds.isEmpty {
            let idSet = Set(categoryIds)
            actions += [
                AvailableAction(
                    "renameCategory",
                    summary: "カテゴリを押す（名前の変更のアラートを出す）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    try category.send(.categoryTapped(id: Self.frequentId(arguments, in: idSet, kind: "カテゴリ")))
                },
                AvailableAction(
                    "deleteCategory",
                    summary: "カテゴリをスワイプで削除する（削除の確認を出す）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    try category.send(.deleteTapped(id: Self.frequentId(arguments, in: idSet, kind: "カテゴリ")))
                },
                AvailableAction(
                    "moveCategories",
                    summary: "カテゴリをドラッグで並べ替える（並べ替え後の順に、全部のカテゴリのIDをカンマ区切りで）",
                    arguments: ["ids"]
                ) { arguments throws(IntrospectionError) in
                    try category.send(.categoriesMoved(orderedIds: Self.orderedIds(arguments, inOneOf: [categoryIds])))
                },
            ]
        }
        actions.append(AvailableAction("back", summary: "戻るボタンを押す（管理画面へ戻る）") { _ in
            management.send(.categoryDismissed)
        })
        return actions
    }

}

@MainActor
public extension AgentSession.Root {

    /// いつもの家事の管理画面
    static func frequentHousework(_ management: FrequentHouseworkManagementViewModel) -> Self {
        Self(
            screen: { $0.frequentHouseworkScreen(management) },
            snapshot: { $0.frequentHouseworkSnapshot(management, actions: $1) },
            actions: { $0.frequentHouseworkActions(management) }
        )
    }

}

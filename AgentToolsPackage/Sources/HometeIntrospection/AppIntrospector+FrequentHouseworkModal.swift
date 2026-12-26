//
//  AppIntrospector+FrequentHouseworkModal.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

// MARK: - 追加・編集のモーダル

extension AppIntrospector {

    func frequentEditActions(
        _ edit: FrequentHouseworkEditViewModel,
        management: FrequentHouseworkManagementViewModel
    ) -> [AvailableAction] {
        if edit.state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    edit.send(.errorDismissed)
                },
            ]
        }
        var actions = frequentEditInputActions(edit)
        actions.append(AvailableAction("openMemo", summary: "「メモ」を押す（メモの編集シートを出す）") { _ in
            edit.send(.memoTapped)
        })
        if edit.canConfirm {
            actions.append(AvailableAction("confirm", summary: "確定ボタンを押す（モーダルを閉じて書き込む）") { _ in
                edit.send(.confirmTapped)
            })
        }
        actions += [
            AvailableAction("close", summary: "閉じるボタンを押す（入力を破棄して閉じる）") { _ in
                edit.send(.closeTapped)
            },
            AvailableAction("dismiss", summary: "モーダルを下へスワイプして閉じる") { _ in
                management.send(.editDismissed)
            },
        ]
        return actions
    }

    /// 家事名・ポイント・カテゴリの入力と、新しいカテゴリ
    func frequentEditInputActions(_ edit: FrequentHouseworkEditViewModel) -> [AvailableAction] {
        let categoryIds = Set(edit.editingContext.categories.map(\.id))
        return [
            AvailableAction("inputTitle", summary: "家事名を入力する（入力欄の内容を置き換える）", arguments: ["title"]) { arguments in
                edit.send(.titleChanged(arguments["title", default: ""]))
            },
            AvailableAction(
                "selectPoint",
                summary: "ポイントを選ぶ（1〜100）",
                arguments: ["point"]
            ) { arguments throws(IntrospectionError) in
                guard let point = Int(arguments["point", default: ""]), (1 ... 100).contains(point) else {
                    throw IntrospectionError(code: .invalidArguments, message: "point は 1〜100 の整数です")
                }
                edit.send(.pointChanged(point))
            },
            AvailableAction(
                "selectCategory",
                summary: "カテゴリを選ぶ（カテゴリのID。「その他」は uncategorized）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = try Self.frequentId(arguments, in: categoryIds, kind: "カテゴリ")
                edit.send(.categorySelected(id == FrequentHouseworkCategory.uncategorized.id ? nil : id))
            },
            AvailableAction(
                "createCategory",
                summary: "「＋ 新しいカテゴリ」で名前を決定する（作ったカテゴリを選ぶ。空・同じ名前のカテゴリがある名前は決定できない）",
                arguments: ["name"]
            ) { arguments in
                edit.send(.newCategoryConfirmed(name: arguments["name", default: ""]))
            },
        ]
    }

}

// MARK: - テンプレートからの取り込み

extension AppIntrospector {

    func frequentImportActions(
        _ importer: FrequentHouseworkImportViewModel,
        management: FrequentHouseworkManagementViewModel
    ) -> [AvailableAction] {
        let alertActions = frequentImportAlertActions(importer)
        if !alertActions.isEmpty {
            return alertActions
        }
        return frequentImportListActions(importer, management: management)
    }

    /// 出ているペイウォール・アラートの操作。出していなければ空
    private func frequentImportAlertActions(_ importer: FrequentHouseworkImportViewModel) -> [AvailableAction] {
        let state = importer.state
        if state.isPresentedPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    importer.send(.paywallDismissed)
                },
            ]
        }
        if state.isPresentedLimitAlert {
            return [
                AvailableAction("showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す") { _ in
                    importer.send(.upgradeTapped)
                },
                AvailableAction("closeAlert", summary: "上限の案内で「閉じる」を押す") { _ in
                    importer.send(.limitAlertDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    importer.send(.errorDismissed)
                },
            ]
        }
        return []
    }

    private func frequentImportListActions(
        _ importer: FrequentHouseworkImportViewModel,
        management: FrequentHouseworkManagementViewModel
    ) -> [AvailableAction] {
        let state = importer.state
        var actions: [AvailableAction] = []
        // 登録済みの候補は押せない
        let selectableTitles = Set(importer.candidates.filter { !$0.isAlreadyRegistered }.map(\.title))
        if !selectableTitles.isEmpty {
            actions.append(AvailableAction(
                "toggleCandidate",
                summary: "候補を押す（選ぶ・選ぶのをやめる）",
                arguments: ["title"]
            ) { arguments throws(IntrospectionError) in
                try importer.send(.candidateTapped(title: Self.frequentId(
                    arguments,
                    in: selectableTitles,
                    kind: "選べる候補",
                    key: "title"
                )))
            })
        }
        // 取り込むボタンは、選んだ候補があるときだけ押せる
        if state.selection.selectedCount > 0 {
            actions.append(AvailableAction("import", summary: "取り込むボタンを押す") { _ in
                importer.send(.importTapped)
            })
        }
        actions += [
            AvailableAction("close", summary: "閉じるボタンを押す") { _ in
                importer.send(.closeTapped)
            },
            AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                management.send(.importDismissed)
            },
        ]
        return actions
    }

}

// MARK: - 引数

extension AppIntrospector {

    static func frequentId(
        _ arguments: [String: String],
        in ids: Set<String>,
        kind: String,
        key: String = "id"
    ) throws(IntrospectionError) -> String {
        let id = arguments[key, default: ""]
        guard ids.contains(id) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "\(key) \(id) の\(kind)はありません（\(ids.sorted().joined(separator: "・"))）"
            )
        }
        return id
    }

    /// カンマ区切りのIDを、並べ替えられる1つのまとまり（カテゴリの家事・全部のカテゴリ）の並べ替えとして読む
    static func orderedIds(
        _ arguments: [String: String],
        inOneOf groups: [[String]]
    ) throws(IntrospectionError) -> [String] {
        let ids = arguments["ids", default: ""]
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard groups.contains(where: { Set($0) == Set(ids) && $0.count == ids.count }) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "ids は、並べ替えるまとまりの全部のIDを1回ずつ並べてください（"
                    + groups.map { $0.joined(separator: ",") }.joined(separator: " / ") + "）"
            )
        }
        return ids
    }

}

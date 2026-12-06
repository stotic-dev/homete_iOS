//
//  AppIntrospector+HouseworkTemplate.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - 家事テンプレートの画面

extension AppIntrospector {

    static let houseworkTemplateActionNames: Set<String> = [
        "retry", "createTemplate", "openHousework", "addHousework", "editHousework", "deleteFromDay",
        "deleteMonthly", "moveToDay", "reset", "removeAds", "edit", "delete", "back", "inputTitle", "selectPoint",
        "selectRecurrence", "toggleWeekday", "selectDayOfMonth", "confirm", "confirmClose", "cancelClose",
        "confirmReset", "cancelReset",
    ]

    func houseworkTemplateScreen(_ template: HouseworkTemplateViewModel) -> ScreenName {
        if let itemEdit = template.itemEdit {
            return itemEdit.memoEdit == nil ? .houseworkTemplateItemEdit : .houseworkMemoEdit
        }
        return template.state.detail == nil ? .houseworkTemplate : .houseworkTemplateDetail
    }

    func houseworkTemplateSnapshot(_ template: HouseworkTemplateViewModel, actions: [ActionDescriptor]) -> AppSnapshot {
        AppSnapshot(
            currentScreen: houseworkTemplateScreen(template),
            availableActions: actions,
            houseworkMemoEdit: template.itemEdit?.memoEdit.map(HouseworkMemoEditSnapshot.init),
            houseworkTemplate: HouseworkTemplateSnapshot(template),
            houseworkTemplateItemEdit: template.itemEdit.map(HouseworkTemplateItemEditSnapshot.init)
        )
    }

    func houseworkTemplateActions(_ template: HouseworkTemplateViewModel) -> [AvailableAction] {
        let state = template.state
        // 閉じた画面は操作できない
        guard !state.isDismissed else { return [] }
        // ペイウォールは全画面で出るので、閉じるまで後ろの画面の操作はできない
        if state.isPresentedPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    template.send(.paywallDismissed)
                },
            ]
        }
        if let itemEdit = template.itemEdit {
            if let memoEdit = itemEdit.memoEdit {
                return memoEditActions(memoEdit, host: TemplateItemMemoEditHost(itemEdit: itemEdit))
            }
            return templateItemEditActions(itemEdit, template: template)
        }
        let alertActions = templateAlertActions(template)
        if !alertActions.isEmpty {
            return alertActions
        }
        if state.detail != nil {
            return templateDetailActions(template)
        }
        return templateListActions(template)
    }

}

// MARK: - 一覧

private extension AppIntrospector {

    func templateListActions(_ template: HouseworkTemplateViewModel) -> [AvailableAction] {
        var actions: [AvailableAction] = switch template.content {
        case .loadFailed:
            [
                AvailableAction("retry", summary: "「再読み込み」を押す") { _ in
                    template.send(.retryTapped)
                },
            ]

        case .empty:
            [
                AvailableAction("createTemplate", summary: "「テンプレートを作る」を押す") { _ in
                    template.send(.createTemplateTapped)
                },
            ]

        case let .editing(hasUnsavedChanges):
            templateEditingActions(template, hasUnsavedChanges: hasUnsavedChanges)
        }
        actions.append(AvailableAction("close", summary: "閉じるボタンを押す（未保存の変更があれば確認を出す）") { _ in
            template.send(.closeTapped)
        })
        if template.showsAd {
            actions.append(AvailableAction("removeAds", summary: "広告の「広告を消す」を押す（ペイウォールを出す）") { _ in
                template.send(.removeAdsTapped)
            })
        }
        return actions
    }

    func templateEditingActions(_ template: HouseworkTemplateViewModel, hasUnsavedChanges: Bool) -> [AvailableAction] {
        let draft = template.state.editingDraft
        let weeklyIds = Set(DayOfWeek.allCases.flatMap { draft.items(in: $0) }.map(\.id.id))
        let monthlyIds = Set(draft.displayedMonthlyItems.map(\.id.id))
        var actions = [
            AvailableAction("addHousework", summary: "「家事を追加」を押す（追加のモーダルを出す）") { _ in
                template.send(.addTapped)
            },
        ]
        if !weeklyIds.isEmpty || !monthlyIds.isEmpty {
            let allIds = weeklyIds.union(monthlyIds)
            actions += [
                AvailableAction(
                    "openHousework",
                    summary: "家事を押す（詳細を開く）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    try template.send(.itemTapped(Self.templateItemId(arguments, in: allIds)))
                },
                AvailableAction(
                    "editHousework",
                    summary: "家事のメニューで「編集」を押す（編集のモーダルを出す）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    try template.send(.editTapped(Self.templateItemId(arguments, in: allIds)))
                },
            ]
        }
        actions += templateWeeklyActions(template, weeklyIds: weeklyIds)
        if !monthlyIds.isEmpty {
            actions.append(AvailableAction(
                "deleteMonthly",
                summary: "毎月の家事のメニューで「削除」を押す",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                try template.send(.deleteTapped(Self.templateItemId(arguments, in: monthlyIds), day: nil))
            })
        }
        // 「元に戻す」は未保存の変更があるときだけ出て、保存ボタンは未保存の変更があるときだけ押せる
        if hasUnsavedChanges {
            actions += [
                AvailableAction("reset", summary: "「元に戻す」を押す（戻すかの確認を出す）") { _ in
                    template.send(.resetTapped)
                },
                AvailableAction("save", summary: "保存ボタンを押す") { _ in
                    template.send(.saveTapped)
                },
            ]
        }
        return actions
    }

    /// 曜日の家事の削除とドラッグ
    func templateWeeklyActions(_ template: HouseworkTemplateViewModel, weeklyIds: Set<String>) -> [AvailableAction] {
        guard !weeklyIds.isEmpty else { return [] }
        return [
            AvailableAction(
                "deleteFromDay",
                summary: "曜日の家事のメニューで「削除」を押す（その曜日からだけ外す）",
                arguments: ["id", "day"]
            ) { arguments throws(IntrospectionError) in
                let id = try Self.templateItemId(arguments, in: weeklyIds)
                try template.send(.deleteTapped(id, day: Self.dayOfWeek(arguments)))
            },
            AvailableAction(
                "moveToDay",
                summary: "曜日の家事を別の曜日へドラッグする（その曜日にも登録する）",
                arguments: ["id", "day"]
            ) { arguments throws(IntrospectionError) in
                let id = try Self.templateItemId(arguments, in: weeklyIds)
                try template.send(.itemDropped(id, day: Self.dayOfWeek(arguments)))
            },
        ]
    }

    /// 出ているアラートの操作。アラートを出していなければ空
    func templateAlertActions(_ template: HouseworkTemplateViewModel) -> [AvailableAction] {
        let state = template.state
        if state.isPresentedConflictAlert {
            return [
                AvailableAction("confirmDiscard", summary: "競合の確認で「破棄」を押す（最新の内容を読み直す）") { _ in
                    template.send(.conflictDiscardConfirmed)
                },
                AvailableAction("cancelDiscard", summary: "競合の確認で「キャンセル」を押す") { _ in
                    template.send(.conflictAlertDismissed)
                },
            ]
        }
        if state.isPresentedCloseConfirm {
            return [
                AvailableAction("confirmClose", summary: "閉じるかの確認で「閉じる」を押す（変更を破棄して閉じる）") { _ in
                    template.send(.closeConfirmed)
                },
                AvailableAction("cancelClose", summary: "閉じるかの確認で「キャンセル」を押す") { _ in
                    template.send(.closeConfirmDismissed)
                },
            ]
        }
        if state.isPresentedResetConfirm {
            return [
                AvailableAction("confirmReset", summary: "戻すかの確認で「戻す」を押す") { _ in
                    template.send(.resetConfirmed)
                },
                AvailableAction("cancelReset", summary: "戻すかの確認で「キャンセル」を押す") { _ in
                    template.send(.resetConfirmDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    template.send(.errorDismissed)
                },
            ]
        }
        return []
    }

}

// MARK: - 詳細・追加と編集のモーダル

private extension AppIntrospector {

    func templateDetailActions(_ template: HouseworkTemplateViewModel) -> [AvailableAction] {
        [
            AvailableAction("edit", summary: "「編集」を押す（編集のモーダルを出す）") { _ in
                template.send(.detailEditTapped)
            },
            AvailableAction("delete", summary: "「削除」を押す（家事ごと消して詳細を閉じる）") { _ in
                template.send(.detailDeleteTapped)
            },
            AvailableAction("back", summary: "戻るボタンを押す（一覧へ戻る）") { _ in
                template.send(.detailDismissed)
            },
        ]
    }

    func templateItemEditActions(
        _ itemEdit: HouseworkTemplateItemEditViewModel,
        template: HouseworkTemplateViewModel
    ) -> [AvailableAction] {
        var actions = templateItemInputActions(itemEdit)
        actions.append(AvailableAction("openMemo", summary: "「メモ」を押す（メモの編集シートを出す）") { _ in
            itemEdit.send(.memoTapped)
        })
        if itemEdit.state.canConfirm {
            actions.append(AvailableAction("confirm", summary: "確定ボタンを押す") { _ in
                itemEdit.send(.confirmTapped)
            })
        }
        actions += [
            AvailableAction("close", summary: "閉じるボタンを押す（入力を破棄して閉じる）") { _ in
                itemEdit.send(.closeTapped)
            },
            AvailableAction("dismiss", summary: "モーダルを下へスワイプして閉じる") { _ in
                template.send(.itemEditDismissed)
            },
        ]
        return actions
    }

    /// 家事名・ポイント・繰り返し方の入力
    func templateItemInputActions(_ itemEdit: HouseworkTemplateItemEditViewModel) -> [AvailableAction] {
        let actions = [
            AvailableAction("inputTitle", summary: "家事名を入力する（入力欄の内容を置き換える）", arguments: ["title"]) { arguments in
                itemEdit.send(.titleChanged(arguments["title", default: ""]))
            },
            AvailableAction(
                "selectPoint",
                summary: "ポイントを選ぶ（1〜100）",
                arguments: ["point"]
            ) { arguments throws(IntrospectionError) in
                guard let point = Int(arguments["point", default: ""]), (1 ... 100).contains(point) else {
                    throw IntrospectionError(code: .invalidArguments, message: "point は 1〜100 の整数です")
                }
                itemEdit.send(.pointChanged(point))
            },
            AvailableAction(
                "selectRecurrence",
                summary: "繰り返し方の種類を選ぶ（daily・weekly・monthly）",
                arguments: ["kind"]
            ) { arguments throws(IntrospectionError) in
                // テンプレートの家事では「くり返さない」は選べない
                let kind = SnapshotName.recurrenceKind(named: arguments["kind", default: ""])
                guard let kind, kind != .none else {
                    throw IntrospectionError(code: .invalidArguments, message: "kind は daily・weekly・monthly のどれかです")
                }
                var recurrence = itemEdit.state.input.recurrence
                recurrence.kind = kind
                itemEdit.send(.recurrenceChanged(recurrence))
            },
        ]
        return actions + templateRecurrenceDetailActions(itemEdit)
    }

    /// 毎週なら曜日、毎月なら日の選択
    func templateRecurrenceDetailActions(_ itemEdit: HouseworkTemplateItemEditViewModel) -> [AvailableAction] {
        switch itemEdit.state.input.recurrence.kind {
        case .weekly:
            [AvailableAction(
                "toggleWeekday",
                summary: "曜日の選択を切り替える",
                arguments: ["day"]
            ) { arguments throws(IntrospectionError) in
                let day = try Self.dayOfWeek(arguments)
                var recurrence = itemEdit.state.input.recurrence
                if recurrence.weekdays.contains(day) {
                    recurrence.weekdays.remove(day)
                } else {
                    recurrence.weekdays.insert(day)
                }
                itemEdit.send(.recurrenceChanged(recurrence))
            }]

        case .monthly:
            [AvailableAction(
                "selectDayOfMonth",
                summary: "毎月の日を選ぶ（1〜31）",
                arguments: ["day"]
            ) { arguments throws(IntrospectionError) in
                guard let day = Int(arguments["day", default: ""]), (1 ... 31).contains(day) else {
                    throw IntrospectionError(code: .invalidArguments, message: "day は 1〜31 の整数です")
                }
                var recurrence = itemEdit.state.input.recurrence
                recurrence.dayOfMonth = day
                itemEdit.send(.recurrenceChanged(recurrence))
            }]

        case .none, .daily:
            []
        }
    }

}

// MARK: - 引数

private extension AppIntrospector {

    static func templateItemId(
        _ arguments: [String: String],
        in itemIds: Set<String>
    ) throws(IntrospectionError) -> HouseworkTemplateItem.ItemId {
        let id = arguments["id", default: ""]
        guard itemIds.contains(id) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "id \(id) の家事はありません（\(itemIds.sorted().joined(separator: "・"))）"
            )
        }
        return .init(id: id)
    }

    static func dayOfWeek(_ arguments: [String: String]) throws(IntrospectionError) -> DayOfWeek {
        guard let day = SnapshotName.day(named: arguments["day", default: ""]) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "day は \(SnapshotName.dayNames.map(\.name).joined(separator: "・")) のどれかです"
            )
        }
        return day
    }

}

// MARK: - メモの編集シート

/// テンプレートの家事の追加・編集モーダルを、メモの編集シートを開く元の画面として扱う
///
/// メモの編集シートの操作（`memoEditActions`）を、ほかの画面と同じものにするため
@MainActor
private final class TemplateItemMemoEditHost: MemoEditHosting {

    let itemEdit: HouseworkTemplateItemEditViewModel

    init(itemEdit: HouseworkTemplateItemEditViewModel) {
        self.itemEdit = itemEdit
    }

    var memo: HouseworkMemo? {
        itemEdit.state.input.memo
    }

    var memoEdit: HouseworkMemoEditViewModel? {
        itemEdit.memoEdit
    }

    func openMemoEdit() {
        itemEdit.send(.memoTapped)
    }

    func dismissMemoEdit() {
        itemEdit.send(.memoDismissed)
    }

}

//
//  AppIntrospector+HouseworkAddHelper.swift
//  AgentToolsPackage
//

import HometeAppCore

extension AppIntrospector {

    /// 手伝った人を足すシートの操作
    ///
    /// 保存している途中は全画面の通信中の表示で、何も操作できない
    /// - Parameter dismiss: シートを下へスワイプして閉じたことを、シートを出している親へ伝える
    func addHelperActions(
        _ addHelper: HouseworkAddHelperViewModel,
        dismiss: @escaping @MainActor () -> Void
    ) -> [AvailableAction] {
        let state = addHelper.state
        if state.isSaving {
            return []
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    addHelper.send(.errorDismissed)
                },
            ]
        }
        var actions = [
            AvailableAction(
                "toggleMember",
                summary: "担当者の選択を切り替える（もともとの担当者は外せない）",
                arguments: ["userId"]
            ) { arguments in
                addHelper.send(.memberToggled(userId: arguments["userId", default: ""]))
            },
        ]
        if addHelper.canSave {
            actions.append(AvailableAction("save", summary: "保存ボタンを押す") { _ in
                addHelper.send(.saveTapped)
            })
        }
        actions += [
            AvailableAction("close", summary: "閉じるボタンを押す") { _ in
                addHelper.send(.closeTapped)
            },
            AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                dismiss()
            },
        ]
        return actions
    }

}

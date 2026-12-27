//
//  AppIntrospector+HouseworkRequest.swift
//  AgentToolsPackage
//

import HometeAppCore

extension AppIntrospector {

    /// 家事をお願いする人を選ぶシートの操作
    ///
    /// お願いしている途中は全画面の通信中の表示で、何も操作できない
    /// - Parameter dismiss: シートを下へスワイプして閉じたことを、シートを出している親へ伝える
    func requestActions(
        _ request: HouseworkRequestViewModel,
        dismiss: @escaping @MainActor () -> Void
    ) -> [AvailableAction] {
        let state = request.state
        if state.isSaving {
            return []
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    request.send(.errorDismissed)
                },
            ]
        }
        var actions = [
            AvailableAction(
                "selectMember",
                summary: "お願いする人を選ぶ（userIdはselectableMemberIdsのどれか）",
                arguments: ["userId"]
            ) { arguments in
                request.send(.memberSelected(userId: arguments["userId", default: ""]))
            },
        ]
        if request.canRequest {
            actions.append(AvailableAction("request", summary: "お願いするボタンを押す") { _ in
                request.send(.requestTapped)
            })
        }
        actions += [
            AvailableAction("close", summary: "閉じるボタンを押す") { _ in
                request.send(.closeTapped)
            },
            AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                dismiss()
            },
        ]
        return actions
    }

}

//
//  AppIntrospector+MemoEdit.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 家事メモの編集シートの操作
extension AppIntrospector {

    /// メモの編集シートを開く元の代役と、シートの操作
    func memoEditHostActions(_ host: any MemoEditHosting) -> [AvailableAction] {
        guard let memoEdit = host.memoEdit else {
            return [
                AvailableAction("openMemo", summary: "「メモ」を押す（メモの編集シートを出す）") { _ in
                    host.openMemoEdit()
                },
            ]
        }
        return memoEditActions(memoEdit) { host.dismissMemoEdit() }
    }

    /// - Parameter dismiss: シートを下へスワイプして閉じたことを、シートを出している親へ伝える
    func memoEditActions(
        _ memoEdit: HouseworkMemoEditViewModel,
        dismiss: @escaping @MainActor () -> Void
    ) -> [AvailableAction] {
        let state = memoEdit.state
        // ペイウォールは全画面で出るので、閉じるまでシートの操作はできない
        if state.isPresentedPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    memoEdit.send(.paywallDismissed)
                },
            ]
        }
        if state.isPresentedDiscardConfirm {
            return [
                AvailableAction("confirmDiscard", summary: "破棄の確認で「破棄する」を押す") { _ in
                    memoEdit.send(.discardConfirmed)
                },
                AvailableAction("cancelDiscard", summary: "破棄の確認を、破棄せずに閉じる") { _ in
                    memoEdit.send(.discardConfirmDismissed)
                },
            ]
        }
        return memoInputActions(memoEdit) + memoClosingActions(memoEdit, dismiss: dismiss)
    }

    /// テキスト・チェックリストの入力と、上限の案内
    func memoInputActions(_ memoEdit: HouseworkMemoEditViewModel) -> [AvailableAction] {
        let state = memoEdit.state
        var actions = [
            AvailableAction("inputText", summary: "テキストを入力する（入力欄の内容を置き換える）", arguments: ["text"]) { arguments in
                memoEdit.send(.textChanged(arguments["text", default: ""]))
            },
        ]
        if state.canAddItem {
            actions.append(AvailableAction("addItem", summary: "「項目を追加」を押す（空の項目を末尾に足す）") { _ in
                memoEdit.send(.itemAddTapped)
            })
        }
        if !state.draft.checklist.isEmpty {
            let itemIds = Set(state.draft.checklist.map(\.id))
            actions += [
                AvailableAction(
                    "editItem",
                    summary: "チェックリストの項目名を入力する",
                    arguments: ["id", "title"]
                ) { arguments throws(IntrospectionError) in
                    let id = try Self.checklistItemId(arguments, in: itemIds)
                    memoEdit.send(.itemTitleChanged(id: id, title: arguments["title", default: ""]))
                },
                AvailableAction(
                    "removeItem",
                    summary: "チェックリストの項目を削除する",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    let id = try Self.checklistItemId(arguments, in: itemIds)
                    memoEdit.send(.itemRemoveTapped(id: id))
                },
            ]
        }
        if state.showsUpgradeGuide {
            actions.append(AvailableAction("showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す") { _ in
                memoEdit.send(.upgradeTapped)
            })
        }
        return actions
    }

    /// 保存・閉じる
    func memoClosingActions(
        _ memoEdit: HouseworkMemoEditViewModel,
        dismiss: @escaping @MainActor () -> Void
    ) -> [AvailableAction] {
        let state = memoEdit.state
        var actions: [AvailableAction] = []
        if state.canSave {
            actions.append(AvailableAction("save", summary: "保存ボタンを押す") { _ in
                memoEdit.send(.saveTapped)
            })
        }
        actions.append(AvailableAction("close", summary: "閉じるボタンを押す（変更があれば破棄の確認を出す）") { _ in
            memoEdit.send(.closeTapped)
        })
        if state.canDismiss {
            actions.append(AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                dismiss()
            })
        }
        return actions
    }

}

@MainActor
public extension AgentSession.Root {

    /// 家事メモの編集シートを開く元の画面
    static func memoEdit(_ host: any MemoEditHosting) -> Self {
        Self(
            screen: { _ in host.memoEdit == nil ? .memoEditHost : .houseworkMemoEdit },
            snapshot: { introspector, actions in
                AppSnapshot(
                    currentScreen: introspector.currentScreen,
                    availableActions: actions,
                    memoEditHost: MemoEditHostSnapshot(host),
                    houseworkMemoEdit: host.memoEdit.map(HouseworkMemoEditSnapshot.init)
                )
            },
            actions: { $0.memoEditHostActions(host) }
        )
    }

}

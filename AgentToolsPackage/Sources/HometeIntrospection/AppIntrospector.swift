//
//  AppIntrospector.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 今の画面・状態・実行できる操作をJSONにし、JSONの操作を一番上の画面（と、それを出している親）のViewModelへ渡す
///
/// 業務ロジックや画面の分岐はここに書かず、ViewModelに任せる。iOSの画面で押せない・出ていない操作は並べない。
@MainActor
public final class AppIntrospector {

    public let session: AgentSession

    public init(session: AgentSession) {
        self.session = session
    }

    public func snapshot() -> AppSnapshot {
        let actions = availableActions().map(\.descriptor)
        switch session.root {
        case let .today(today):
            return AppSnapshot(
                currentScreen: currentScreen,
                availableActions: actions,
                todayHousework: TodayHouseworkSnapshot(today.summary),
                houseworkComplete: today.completion.map(HouseworkCompleteSnapshot.init)
            )

        case let .memoEdit(host):
            return AppSnapshot(
                currentScreen: currentScreen,
                availableActions: actions,
                memoEditHost: MemoEditHostSnapshot(host),
                houseworkMemoEdit: host.memoEdit.map(HouseworkMemoEditSnapshot.init)
            )

        case let .houseworkTemplate(template):
            return houseworkTemplateSnapshot(template, actions: actions)

        case let .houseworkDetail(host):
            return houseworkDetailSnapshot(host, availableActions: actions)

        case let .contribution(summary, calendar):
            return AppSnapshot(
                currentScreen: currentScreen,
                availableActions: actions,
                contributionSummary: ContributionSummarySnapshot(summary),
                contributionAnalytics: summary.analytics.map { ContributionAnalyticsSnapshot($0, calendar: calendar) }
            )

        case let .profileSetting(profileSetting, accountStore):
            return AppSnapshot(
                currentScreen: currentScreen,
                availableActions: actions,
                profileSetting: ProfileSettingSnapshot(profileSetting, accountStore: accountStore)
            )
        }
    }

    /// 操作を実行する。非同期の処理の完了は待たないので、結果を見るときは`settle()`を待つ
    public func perform(_ request: ActionRequest) throws(IntrospectionError) {
        guard let action = availableActions().first(where: { $0.descriptor.name == request.action }) else {
            if Self.allActionNames.union(Self.houseworkTemplateActionNames).contains(request.action) {
                throw IntrospectionError(
                    code: .actionNotAvailable,
                    message: "\(request.action) は今の画面（\(currentScreen.rawValue)）では実行できません"
                )
            }
            throw IntrospectionError(code: .unknownAction, message: "\(request.action) という操作はありません")
        }
        let expected = Set(action.descriptor.arguments)
        let actual = Set(request.arguments.keys)
        guard expected == actual else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "\(request.action) の引数は \(action.descriptor.arguments) です（受け取った引数: \(actual.sorted())）"
            )
        }
        try action.run(request.arguments)
    }

    /// ViewModelが始めた非同期の処理がすべて終わるまで待つ
    public func settle() async {
        await session.settle()
    }

}

/// 画面ごとの操作を別のファイル（`AppIntrospector+HouseworkTemplate.swift`など）にも書くため、モジュール内に開く
extension AppIntrospector {

    struct AvailableAction {

        let descriptor: ActionDescriptor
        let run: @MainActor ([String: String]) throws(IntrospectionError) -> Void

        init(
            _ name: String,
            summary: String,
            arguments: [String] = [],
            run: @escaping @MainActor ([String: String]) throws(IntrospectionError) -> Void
        ) {
            descriptor = ActionDescriptor(name: name, summary: summary, arguments: arguments)
            self.run = run
        }

    }

    static let allActionNames: Set<String> = Set([
        "complete", "selectEffort", "toggleMember", "save", "close", "dismiss", "finishPraise", "dismissError",
        "openMemo", "inputText", "addItem", "editItem", "removeItem", "confirmDiscard", "cancelDiscard",
        "showPremium", "closePaywall", "inputUserName", "pickImage", "pickUnreadableImage",
        "showAnalytics", "selectPeriodType", "showPreviousPeriod", "showNextPeriod", "showLatestAchievedPeriod",
        "removeAds", "back",
    ]).union(houseworkDetailActionNames)

    var currentScreen: ScreenName {
        switch session.root {
        case let .today(today):
            today.completion == nil ? .todayHousework : .houseworkComplete

        case let .memoEdit(host):
            host.memoEdit == nil ? .memoEditHost : .houseworkMemoEdit

        case let .houseworkTemplate(template):
            houseworkTemplateScreen(template)

        case let .houseworkDetail(host):
            houseworkDetailScreen(host)

        case let .contribution(summary, _):
            summary.analytics == nil ? .contributionSummary : .contributionAnalytics

        case .profileSetting:
            .profileSetting
        }
    }

    func availableActions() -> [AvailableAction] {
        switch session.root {
        case let .today(today):
            guard let completion = today.completion else {
                return todayActions(today)
            }
            return completionActions(completion) { today.send(.completionDismissed) }

        case let .memoEdit(host):
            guard let memoEdit = host.memoEdit else {
                return [
                    AvailableAction("openMemo", summary: "「メモ」を押す（メモの編集シートを出す）") { _ in
                        host.openMemoEdit()
                    },
                ]
            }
            return memoEditActions(memoEdit) { host.dismissMemoEdit() }

        case let .houseworkDetail(host):
            return houseworkDetailActions(host)

        case let .houseworkTemplate(template):
            return houseworkTemplateActions(template)

        case let .contribution(summary, _):
            return contributionActions(summary)

        case let .profileSetting(profileSetting, _):
            return profileSettingActions(profileSetting)
        }
    }

    func todayActions(_ today: TodayHouseworkViewModel) -> [AvailableAction] {
        // 「完了にする」は、今日の未完了の家事があるときだけ押せる
        guard !today.summary.incompleteItems.isEmpty else { return [] }
        return [
            AvailableAction("complete", summary: "家事の「完了にする」を押す（完了にするシートを出す）", arguments: ["id"]) { arguments in
                today.send(.completeTapped(itemId: arguments["id", default: ""]))
            },
        ]
    }

    /// - Parameter dismiss: シートを下へスワイプして閉じたことを、シートを出している親へ伝える
    func completionActions(
        _ completion: HouseworkCompleteViewModel,
        dismiss: @escaping @MainActor () -> Void
    ) -> [AvailableAction] {
        let state = completion.state
        var actions: [AvailableAction] = []
        if state.isEditable {
            actions += [
                AvailableAction(
                    "selectEffort",
                    summary: "頑張り度を選ぶ（normal・hard・veryHard）",
                    arguments: ["effort"]
                ) { arguments throws(IntrospectionError) in
                    guard let effort = SnapshotName.effort(named: arguments["effort", default: ""]) else {
                        throw IntrospectionError(
                            code: .invalidArguments,
                            message: "effort は normal・hard・veryHard のどれかです"
                        )
                    }
                    completion.send(.effortSelected(effort))
                },
                AvailableAction("toggleMember", summary: "担当者の選択を切り替える", arguments: ["userId"]) { arguments in
                    completion.send(.memberToggled(userId: arguments["userId", default: ""]))
                },
            ]
        }
        if state.canComplete {
            actions.append(AvailableAction("save", summary: "完了ボタンを押す") { _ in
                completion.send(.completeTapped)
            })
        }
        if state.canClose {
            actions.append(AvailableAction("close", summary: "閉じるボタンを押す") { _ in
                completion.send(.closeTapped)
            })
        }
        if state.canDismiss {
            actions.append(AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
                dismiss()
            })
        }
        if state.isPraising {
            actions.append(AvailableAction("finishPraise", summary: "ほめる演出を見せ終える") { _ in
                completion.send(.praiseFinished)
            })
        }
        if state.error != nil {
            actions.append(AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                completion.send(.errorDismissed)
            })
        }
        return actions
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

    func profileSettingActions(_ profileSetting: ProfileSettingViewModel) -> [AvailableAction] {
        let state = profileSetting.state
        // シートを閉じた後は何もできない
        guard !state.isFinished else { return [] }
        // 破棄の確認はアラートなので、ほかの操作はできない
        if state.isPresentedDiscardConfirm {
            return [
                AvailableAction("confirmDiscard", summary: "破棄の確認で「破棄して閉じる」を押す") { _ in
                    profileSetting.send(.discardConfirmed)
                },
                AvailableAction("cancelDiscard", summary: "破棄の確認で「編集を続ける」を押す") { _ in
                    profileSetting.send(.discardConfirmDismissed)
                },
            ]
        }
        // ユーザー名の入力欄は、保存している途中も入力できる
        var actions = [
            AvailableAction(
                "inputUserName",
                summary: "ユーザー名を入力する（入力欄の内容を置き換える）",
                arguments: ["name"]
            ) { arguments in
                profileSetting.send(.userNameChanged(arguments["name", default: ""]))
            },
        ]
        if state.canSaveUserName {
            actions.append(AvailableAction("save", summary: "右上の✓を押してユーザー名を保存する（保存できたらシートを閉じる）") { _ in
                profileSetting.send(.saveTapped)
            })
        }
        if state.canPickImage {
            actions += [
                AvailableAction("pickImage", summary: "「プロフィール画像を変更」から写真を選ぶ") { _ in
                    profileSetting.send(.imagePicked(.init { Self.pickedJPEG }))
                },
                AvailableAction(
                    "pickUnreadableImage",
                    summary: "「プロフィール画像を変更」から、読み込めない写真（iCloudから取り寄せられないなど）を選ぶ"
                ) { _ in
                    profileSetting.send(.imagePicked(.init { throw ProfileSettingError.imageUnreadable }))
                },
            ]
        }
        if state.canClose {
            actions += [
                AvailableAction("close", summary: "左上の閉じるボタンを押す（変更があれば破棄の確認を出す）") { _ in
                    profileSetting.send(.closeTapped)
                },
                AvailableAction("dismiss", summary: "シートを下へスワイプする（変更があれば閉じずに破棄の確認を出す）") { _ in
                    // 変更が無ければ、スワイプでそのまま閉じる。閉じるボタンと同じ結果になる
                    profileSetting.send(state.canDismissInteractively ? .closeTapped : .dismissAttempted)
                },
            ]
        }
        if state.error != nil {
            actions.append(AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                profileSetting.send(.errorDismissed)
            })
        }
        return actions
    }

    /// 写真を選んだときに、縮小・圧縮した結果として渡すJPEG。中身は確かめないので、JPEGの先頭の印だけにする
    nonisolated static let pickedJPEG = Data([0xFF, 0xD8, 0xFF, 0xD9])

    static func checklistItemId(
        _ arguments: [String: String],
        in itemIds: Set<String>
    ) throws(IntrospectionError) -> String {
        let id = arguments["id", default: ""]
        guard itemIds.contains(id) else {
            throw IntrospectionError(
                code: .invalidArguments,
                message: "id \(id) の項目はありません（\(itemIds.sorted().joined(separator: "・"))）"
            )
        }
        return id
    }

}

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

        case let .profileSetting(profileSetting, accountStore):
            return AppSnapshot(
                currentScreen: currentScreen,
                availableActions: actions,
                profileSetting: ProfileSettingSnapshot(profileSetting, accountStore: accountStore)
            )

        case let .frequentHousework(management):
            return frequentHouseworkSnapshot(management, actions: actions)

        case let .registerHousework(host):
            return registerHouseworkSnapshot(host, actions: actions)

        case let .thanksTargetList(list, calendar):
            return thanksTargetListSnapshot(list, calendar: calendar)

        case let .paywall(host):
            return paywallSnapshot(host, actions: actions)

        case let .houseworkBoard(board, calendar):
            return houseworkBoardSnapshot(board, calendar: calendar, actions: actions)

        case let .incompleteHouseworkList(list, calendar):
            return incompleteHouseworkListSnapshot(list, calendar: calendar, actions: actions)

        case let .dashboard(dashboard, calendar):
            return dashboardSnapshot(dashboard, calendar: calendar, actions: actions)

        case let .setting(root):
            return settingSnapshot(root, actions: actions)

        case let .announcementList(host):
            return announcementSnapshot(host, actions: actions)

        case let .subscriptionManagement(host):
            return subscriptionManagementSnapshot(host, actions: actions)

        case let .auth(root):
            return authSnapshot(root, actions: actions)

        case let .inquiry(host):
            return inquirySnapshot(host, actions: actions)

        case let .cohabitantJoin(host):
            return cohabitantJoinSnapshot(host, actions: actions)
        }
    }

    /// 操作を実行する。非同期の処理の完了は待たないので、結果を見るときは`settle()`を待つ
    public func perform(_ request: ActionRequest) throws(IntrospectionError) {
        guard let action = availableActions().first(where: { $0.descriptor.name == request.action }) else {
            let knownNames = Self.allActionNames
                .union(Self.houseworkTemplateActionNames)
                .union(Self.frequentHouseworkActionNames)
                .union(Self.registerHouseworkActionNames)
                .union(Self.thanksTargetListActionNames)
                .union(Self.paywallActionNames)
                .union(Self.houseworkBoardActionNames)
                .union(Self.dashboardActionNames)
                .union(Self.encouragementActionNames)
                .union(Self.settingActionNames)
                .union(Self.debugMenuActionNames)
                .union(Self.announcementActionNames)
                .union(Self.inquiryActionNames)
                .union(Self.subscriptionManagementActionNames)
                .union(Self.cohabitantJoinActionNames)
            if knownNames.contains(request.action) {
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
        // シートの中で送って閉じたときは、送り終わってから閉じきる（iOSの`onDismiss`）
        switch session.root {
        case let .thanksTargetList(list, _):
            thanksSheetDisappearedIfNeeded(list)

        default:
            break
        }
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
        "showPremium", "closePaywall", "inputUserName", "pickImage", "pickUnreadableImage", "zoomCrop", "moveCrop",
        "confirmCrop",
        "cancelCrop",
        "showAnalytics", "selectPeriodType", "showPreviousPeriod", "showNextPeriod", "showLatestAchievedPeriod",
        "removeAds", "back",
    ]).union(houseworkDetailActionNames).union(authActionNames).union(onboardingActionNames)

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

        case let .profileSetting(profileSetting, _):
            profileSetting.state.cropping == nil ? .profileSetting : .profileImageCrop

        case let .frequentHousework(management):
            frequentHouseworkScreen(management)

        case let .registerHousework(host):
            registerHouseworkScreen(host)

        case let .thanksTargetList(list, _):
            thanksTargetListScreen(list)

        case let .paywall(host):
            paywallScreen(host)

        case let .houseworkBoard(board, _):
            houseworkBoardScreen(board)

        case let .incompleteHouseworkList(list, _):
            list.completion == nil ? .incompleteHouseworkList : .houseworkComplete

        case let .dashboard(dashboard, _):
            dashboardScreen(dashboard)

        case let .setting(root):
            settingScreen(root)

        case let .announcementList(host):
            announcementScreen(host)

        case let .subscriptionManagement(host):
            subscriptionManagementScreen(host)

        case let .auth(root):
            authScreen(root)

        case let .inquiry(host):
            inquiryScreen(host)

        case let .cohabitantJoin(host):
            cohabitantJoinScreen(host)
        }
    }

    func availableActions() -> [AvailableAction] {
        switch session.root {
        case let .today(today):
            todayRootActions(today)

        case let .memoEdit(host):
            memoEditHostActions(host)

        case let .houseworkDetail(host):
            houseworkDetailActions(host)

        case let .houseworkTemplate(template):
            houseworkTemplateActions(template)

        case let .profileSetting(profileSetting, _):
            profileSettingActions(profileSetting)

        case let .frequentHousework(management):
            frequentHouseworkActions(management)

        case let .registerHousework(host):
            registerHouseworkActions(host)

        case let .thanksTargetList(list, _):
            thanksTargetListActions(list)

        case let .paywall(host):
            paywallHostActions(host)

        case let .houseworkBoard(board, calendar):
            houseworkBoardActions(board, calendar: calendar)

        case let .incompleteHouseworkList(list, _):
            incompleteHouseworkListActions(list)

        case let .dashboard(dashboard, _):
            dashboardActions(dashboard)

        case let .setting(root):
            settingActions(root)

        case let .announcementList(host):
            announcementActions(host)

        case let .subscriptionManagement(host):
            subscriptionManagementActions(host)

        case let .auth(root):
            authActions(root)

        case let .inquiry(host):
            inquiryActions(host)

        case let .cohabitantJoin(host):
            cohabitantJoinActions(host)
        }
    }

    /// 今日の家事と、そこから出す完了にするシートの操作
    func todayRootActions(_ today: TodayHouseworkViewModel) -> [AvailableAction] {
        guard let completion = today.completion else {
            return todayActions(today)
        }
        return completionActions(completion) { today.send(.completionDismissed) }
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

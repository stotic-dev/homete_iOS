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
    private let lifecycles = ScreenLifecycleTracker()

    public init(session: AgentSession) {
        self.session = session
        // 始めたときに見えている画面へ、iOSで画面が出たときと同じく`appeared`を送る
        syncLifecycles()
    }

    public func snapshot() -> AppSnapshot {
        session.root.snapshot(self, availableActions().map(\.descriptor))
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
                .union(Self.cohabitantRegistrationActionNames)
                .union(Self.appTabActionNames)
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
        syncLifecycles()
    }

    /// ViewModelが始めた非同期の処理がすべて終わるまで待つ
    public func settle() async {
        // 処理が終わって見えている画面が変わり（参加して閉じた・読み込み終えてホームに入ったなど）、出入りを送った先が
        // また処理を始めたら、それも待つ。出入りは見えているものが変わったときしか送らないので、繰り返しは止まる
        repeat {
            await session.settle()
            // シートの中で送って閉じたときは、送り終わってから閉じきる（iOSの`onDismiss`）
            session.root.didSettle?(self)
        } while syncLifecycles()
    }

    /// 見えている画面を前と比べ、見えなくなったものに`disappeared`、見えるようになったものに`appeared`を送る（doc/adr/0086）
    @discardableResult
    private func syncLifecycles() -> Bool {
        lifecycles.update(session.root.visibleLifecycles?(self) ?? [])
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
        session.root.screen(self)
    }

    func availableActions() -> [AvailableAction] {
        session.root.actions(self)
    }

    /// 今日の家事と、そこから出す完了にするシート・エラーのアラートの操作
    func todayRootActions(
        _ today: TodayHouseworkViewModel,
        quickActions: HouseworkQuickActionViewModel
    ) -> [AvailableAction] {
        if let completion = today.completion {
            return completionActions(completion) { today.send(.completionDismissed) }
        }
        return quickActionModalActions(quickActions) ?? todayActions(today)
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
        // 完了を押した後も、iOSではスワイプで閉じられる
        actions.append(AvailableAction("dismiss", summary: "シートを下へスワイプして閉じる") { _ in
            dismiss()
        })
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

@MainActor
public extension AgentSession.Root {

    /// ダッシュボードの「今日の家事」
    /// - Parameter quickActions: エラーのアラートを出す、行のクイックアクション。iOSではダッシュボードが持つ
    static func today(_ today: TodayHouseworkViewModel, quickActions: HouseworkQuickActionViewModel) -> Self {
        Self(
            screen: { _ in today.completion == nil ? .todayHousework : .houseworkComplete },
            snapshot: { introspector, actions in
                AppSnapshot(
                    currentScreen: introspector.currentScreen,
                    availableActions: actions,
                    todayHousework: TodayHouseworkSnapshot(today.summary, error: quickActions.state.error),
                    houseworkComplete: today.completion.map(HouseworkCompleteSnapshot.init)
                )
            },
            actions: { $0.todayRootActions(today, quickActions: quickActions) }
        )
    }

}

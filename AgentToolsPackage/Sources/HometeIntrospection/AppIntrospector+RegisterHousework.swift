//
//  AppIntrospector+RegisterHousework.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - 家事の登録シート

extension AppIntrospector {

    static let registerHouseworkActionNames: Set<String> = [
        "openRegister", "selectTab", "toggleFrequent", "manageFrequent", "inputTitle", "selectPoint",
        "toggleSaveAsFrequent", "showFrequentLimit", "selectCategory", "useHistory", "queue", "showPending",
        "removePending", "register", "cancel", "confirmDiscard", "cancelDiscard", "showPremium", "closeAlert",
        "closePaywall", "closeManagement", "close", "dismiss", "dismissError", "openMemo", "addImage", "removeImage",
        "pickImages", "takePhoto", "confirmRemoveImage", "cancelRemoveImage", "closeImageAlert", "selectRequestee",
    ]

    func registerHouseworkScreen(_ host: any RegisterHouseworkHosting) -> ScreenName {
        guard let register = host.register else { return .registerHouseworkHost }
        return register.memoEdit == nil ? .registerHousework : .houseworkMemoEdit
    }

    func registerHouseworkSnapshot(_ host: any RegisterHouseworkHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        AppSnapshot(
            currentScreen: registerHouseworkScreen(host),
            availableActions: actions,
            houseworkMemoEdit: host.register?.memoEdit.map(HouseworkMemoEditSnapshot.init),
            registerHouseworkHost: RegisterHouseworkHostSnapshot(host),
            registerHousework: host.register.map(RegisterHouseworkSnapshot.init)
        )
    }

    func registerHouseworkActions(_ host: any RegisterHouseworkHosting) -> [AvailableAction] {
        guard let register = host.register else {
            return [
                AvailableAction("openRegister", summary: "「＋」を押す（家事の登録シートを出す）") { _ in
                    host.openRegister()
                },
            ]
        }
        if let memoEdit = register.memoEdit {
            return memoEditActions(memoEdit) { register.send(.memoDismissed) }
        }
        let state = register.state
        // 登録・画像の読み込みの途中は、全画面の通信中の表示で操作できない
        guard !state.isProcessing else { return [] }
        if let presentation = state.presentation {
            return registerPresentationActions(presentation, register: register, host: host)
        }
        if state.imageError != nil {
            return [
                AvailableAction("closeImageAlert", summary: "画像を追加できなかったことを伝えるアラートを閉じる") { _ in
                    register.send(.imageErrorDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    register.send(.errorDismissed)
                },
            ]
        }
        return registerSheetActions(register, host: host)
    }

}

// MARK: - 登録シートの上に出したもの

private extension AppIntrospector {

    func registerPresentationActions(
        _ presentation: RegisterHouseworkViewModel.Presentation,
        register: RegisterHouseworkViewModel,
        host: any RegisterHouseworkHosting
    ) -> [AvailableAction] {
        let dismissed: @MainActor () -> Void = { register.send(.presentationDismissed(presentation)) }
        switch presentation {
        case .pendingEntries:
            let ids = Set(register.pendingEntries.map { RegisterHouseworkSnapshot.pendingEntryId($0.source) })
            let close = AvailableAction("close", summary: "登録予定の一覧を閉じる") { _ in dismissed() }
            // 最後の1件を取り消すと一覧は空のまま残る。消す行が無いので、閉じる操作だけを並べる
            guard !ids.isEmpty else { return [close] }
            return [
                AvailableAction(
                    "removePending",
                    summary: "登録予定の一覧で、家事を取り消す（pendingEntriesのid）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    let id = try Self.frequentId(arguments, in: ids, kind: "登録予定の家事")
                    guard let entry = register.pendingEntries.first(where: {
                        RegisterHouseworkSnapshot.pendingEntryId($0.source) == id
                    }) else { return }
                    register.send(.pendingEntryRemoved(entry))
                },
                close,
            ]

        case .discardConfirmation:
            return [
                AvailableAction("confirmDiscard", summary: "破棄の確認で「破棄する」を押す") { _ in
                    register.send(.discardConfirmed)
                },
                AvailableAction("cancelDiscard", summary: "破棄の確認で「入力を続ける」を押す") { _ in dismissed() },
            ]

        case .frequentLimitAlert:
            return [
                AvailableAction("showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す") { _ in
                    register.send(.frequentLimitPaywallTapped)
                },
                AvailableAction("closeAlert", summary: "上限の案内で「閉じる」を押す") { _ in dismissed() },
            ]

        case .frequentSaveFailureAlert:
            return [
                AvailableAction("closeAlert", summary: "いつもの家事に保存できなかったことを伝えるアラートで「OK」を押す") { _ in
                    register.send(.frequentSaveFailureConfirmed)
                },
            ]

        case let .requestFailureAlert(alsoFrequentSaveFailed):
            return [AvailableAction("closeAlert", summary: "お願いできなかったことを伝えるアラートで「OK」を押す") { _ in
                register.send(.requestFailureConfirmed(alsoFrequentSaveFailed: alsoFrequentSaveFailed))
            }]

        case .frequentLimitPaywall, .imagePaywall:
            return [AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in dismissed() }]

        case .frequentManagement:
            return [AvailableAction("closeManagement", summary: "いつもの家事の管理画面を閉じる") { _ in dismissed() }]

        case .imagePicker, .imageRemoveConfirmation:
            return registerImagePresentationActions(presentation, register: register, host: host)
        }
    }

}

// MARK: - 登録シート

private extension AppIntrospector {

    func registerSheetActions(
        _ register: RegisterHouseworkViewModel,
        host: any RegisterHouseworkHosting
    ) -> [AvailableAction] {
        var actions = [
            AvailableAction(
                "selectTab",
                summary: "タブを選ぶ（frequent: いつもの家事・manual: 新しく入力）",
                arguments: ["tab"]
            ) { arguments throws(IntrospectionError) in
                switch arguments["tab", default: ""] {
                case "frequent":
                    register.send(.tabSelected(.frequent))

                case "manual":
                    register.send(.tabSelected(.manual))

                default:
                    throw IntrospectionError(code: .invalidArguments, message: "tab は frequent・manual のどちらかです")
                }
            },
        ]
        switch register.state.selectedTab {
        case .frequent:
            actions += registerFrequentTabActions(register)

        case .manual:
            actions += registerManualTabActions(register)
        }
        if let selectRequestee = registerSelectRequesteeAction(register) {
            actions.append(selectRequestee)
        }
        if !register.pendingEntries.isEmpty {
            actions.append(AvailableAction("showPending", summary: "登録予定のボタンを押す（登録予定の一覧を出す）") { _ in
                register.send(.pendingEntriesTapped)
            })
        }
        if register.canRegister {
            actions.append(AvailableAction("register", summary: "登録ボタンを押す（登録予定をまとめて登録する）") { _ in
                register.send(.registerTapped)
            })
        }
        actions.append(AvailableAction("cancel", summary: "閉じるボタンを押す（入力していれば破棄の確認を出す）") { _ in
            register.send(.cancelTapped)
        })
        // 入力していると、下へのスワイプでは閉じられない
        if !register.state.draft.hasInput {
            actions.append(AvailableAction("dismiss", summary: "登録シートを下へスワイプして閉じる") { _ in
                host.dismissRegister()
            })
        }
        return actions
    }

    /// お願いする人を選ぶ操作
    /// - Note: iOSでは、お願いの対象になる家事（その日の家事）が登録予定にあって、お願いできる同居人がいるときだけ、
    ///   お願いする人を選ぶボタンが浮かぶ（くり返す家事だけのときは出さない）
    func registerSelectRequesteeAction(_ register: RegisterHouseworkViewModel) -> AvailableAction? {
        guard register.canSelectRequestee else { return nil }
        let candidateIds = Set(register.requestCandidates.map(\.id))

        return AvailableAction(
            "selectRequestee",
            summary: "お願いする人を選ぶ（userIdはrequestCandidateIdsのどれか。空ならお願いしない。くり返す家事はお願いしない）",
            arguments: ["userId"]
        ) { arguments throws(IntrospectionError) in
            let userId = arguments["userId", default: ""]
            guard userId.isEmpty || candidateIds.contains(userId) else {
                throw IntrospectionError(code: .invalidArguments, message: "userId は requestCandidateIds のどれかか、空です")
            }
            register.send(.requesteeSelected(userId.isEmpty ? nil : userId))
        }
    }

    func registerFrequentTabActions(_ register: RegisterHouseworkViewModel) -> [AvailableAction] {
        let unusableIds = register.unusableFrequentItemIds
        let usableIds = Set(register.context.frequentHouseworkContext.items.map(\.id)).subtracting(unusableIds)
        var actions: [AvailableAction] = []
        if !usableIds.isEmpty {
            actions.append(AvailableAction(
                "toggleFrequent",
                summary: "いつもの家事を押して選択を切り替える（プレミアムプランでしか使えない家事は押せない）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                try register.send(.frequentItemToggled(Self.frequentId(arguments, in: usableIds, kind: "いつもの家事")))
            })
        }
        actions.append(AvailableAction("manageFrequent", summary: "いつもの家事の管理ボタンを押す（管理画面を出す）") { _ in
            register.send(.manageFrequentTapped)
        })
        return actions
    }

    func registerManualTabActions(_ register: RegisterHouseworkViewModel) -> [AvailableAction] {
        var actions = [
            AvailableAction("inputTitle", summary: "家事名を入力する（入力欄の内容を置き換える）", arguments: ["title"]) { arguments in
                register.send(.titleChanged(arguments["title", default: ""]))
            },
            AvailableAction(
                "selectPoint",
                summary: "ポイントを選ぶ（1〜100）",
                arguments: ["point"]
            ) { arguments throws(IntrospectionError) in
                guard let point = Int(arguments["point", default: ""]), (1 ... 100).contains(point) else {
                    throw IntrospectionError(code: .invalidArguments, message: "point は 1〜100 の整数です")
                }
                register.send(.pointChanged(point))
            },
            AvailableAction("openMemo", summary: "「メモ」を押す（メモの編集シートを出す）") { _ in
                register.send(.memoTapped)
            },
        ]
        actions += registerImageActions(register)
        actions += registerSaveAsFrequentActions(register)
        if !register.state.history.items.isEmpty {
            let titles = Set(register.state.history.items.map(\.title))
            actions.append(AvailableAction(
                "useHistory",
                summary: "入力履歴の家事を押す（名前と完了ポイントを入力欄に戻す。historyのtitle）",
                arguments: ["title"]
            ) { arguments throws(IntrospectionError) in
                let title = try Self.frequentId(arguments, in: titles, kind: "入力履歴の家事", key: "title")
                guard let item = register.state.history.items.first(where: { $0.title == title }) else { return }
                register.send(.historyTapped(item))
            })
        }
        if register.state.draft.canQueueCurrentInput {
            actions.append(AvailableAction("queue", summary: "「続けて入力する」を押す（入力中の家事を登録予定に積む）") { _ in
                register.send(.queueTapped)
            })
        }
        return actions
    }

    /// 「いつもの家事に保存する」の欄。同じ名前のいつもの家事があるときは押せない
    func registerSaveAsFrequentActions(_ register: RegisterHouseworkViewModel) -> [AvailableAction] {
        let input = register.state.draft.input
        switch register.saveAsFrequentState {
        case .available:
            var actions = [
                AvailableAction("toggleSaveAsFrequent", summary: "「いつもの家事に保存する」を切り替える") { _ in
                    register.send(.savesAsFrequentChanged(!input.savesAsFrequent))
                },
            ]
            // カテゴリは、いつもの家事に保存するときだけ選べる
            if input.savesAsFrequent {
                let categoryIds = Set(register.context.frequentHouseworkContext.categories.map(\.id))
                actions.append(AvailableAction(
                    "selectCategory",
                    summary: "いつもの家事に保存するカテゴリを選ぶ（categoriesのid。「その他」は uncategorized）",
                    arguments: ["id"]
                ) { arguments throws(IntrospectionError) in
                    let id = try Self.frequentId(arguments, in: categoryIds, kind: "カテゴリ")
                    register.send(.categoryChanged(id == FrequentHouseworkCategory.uncategorized.id ? nil : id))
                })
            }
            return actions

        case .duplicated:
            return []

        case .limitReached:
            return [
                AvailableAction("showFrequentLimit", summary: "「いつもの家事に保存する」を押す（無料プランの上限の案内を出す）") { _ in
                    register.send(.frequentLimitTapped)
                },
            ]
        }
    }

}

@MainActor
public extension AgentSession.Root {

    /// 家事の登録シートを開く元の画面
    static func registerHousework(_ host: any RegisterHouseworkHosting) -> Self {
        Self(
            screen: { $0.registerHouseworkScreen(host) },
            snapshot: { $0.registerHouseworkSnapshot(host, actions: $1) },
            actions: { $0.registerHouseworkActions(host) }
        )
    }

}

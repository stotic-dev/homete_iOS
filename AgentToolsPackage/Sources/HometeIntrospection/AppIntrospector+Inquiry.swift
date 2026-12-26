//
//  AppIntrospector+Inquiry.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 問い合わせの一覧・作成・詳細の操作
extension AppIntrospector {

    static let inquiryActionNames: Set<String> = [
        "create", "openInquiry", "loadMore", "refresh", "retry",
        "selectCategory", "inputBody", "submit", "close", "discard", "cancelDiscard", "closeAlert",
        "loadOlder", "back",
    ]

    func inquirySnapshot(_ host: any InquiryHosting, actions: [ActionDescriptor]) -> AppSnapshot {
        let detail = host.details.last.map {
            InquiryDetailSnapshot(inquiryId: $0.inquiryId, viewModel: $0.viewModel, depth: host.details.count)
        }
        return AppSnapshot(
            currentScreen: currentScreen,
            availableActions: actions,
            inquiryList: InquiryListSnapshot(host.list),
            inquiryCreation: host.list.creation.map(InquiryCreationSnapshot.init),
            inquiryDetail: detail
        )
    }

    func inquiryScreen(_ host: any InquiryHosting) -> ScreenName {
        if host.list.creation != nil {
            return .inquiryCreation
        }
        return host.details.isEmpty ? .inquiryList : .inquiryDetail
    }

    func inquiryActions(_ host: any InquiryHosting) -> [AvailableAction] {
        if let creation = host.list.creation {
            return inquiryCreationActions(creation)
        }
        if let detail = host.details.last?.viewModel {
            return inquiryDetailActions(detail, host: host)
        }
        return inquiryListActions(host.list)
    }

}

private extension AppIntrospector {

    /// iOSと同じく、作成ボタン（ナビゲーションバー）はどの状態でも押せる。
    /// 一覧（または空の画面）を出しているときは引っ張って取り直せ、一度も取得できていないうちに失敗したときは再読み込みを押せる
    func inquiryListActions(_ list: InquiryListViewModel) -> [AvailableAction] {
        let state = list.state.list
        var actions = [
            AvailableAction("create", summary: "作成ボタンを押す（問い合わせを作るシートを出す）") { _ in
                list.send(.createTapped)
            },
        ]
        if !state.inquiries.isEmpty {
            let ids = state.inquiries.map(\.id)
            actions.append(AvailableAction(
                "openInquiry",
                summary: "問い合わせを押す（id は inquiryList.inquiries のどれか）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard ids.contains(id) else {
                    throw IntrospectionError(code: .invalidArguments, message: "id は \(ids) のどれかです")
                }
                list.send(.inquiryTapped(id: id))
            })
            if state.hasMore {
                actions.append(AvailableAction("loadMore", summary: "一覧の末尾まで表示する（次のページを読み込む）") { _ in
                    list.send(.endReached)
                })
            }
        }
        if !state.inquiries.isEmpty || state.hasLoaded {
            actions.append(AvailableAction("refresh", summary: "一覧を下へ引っ張って取り直す") { _ in
                list.send(.retryTapped)
            })
        } else if state.loadFailure != nil {
            actions.append(AvailableAction("retry", summary: "「再読み込み」を押す") { _ in list.send(.retryTapped) })
        }
        return actions
    }

    func inquiryCreationActions(_ creation: InquiryCreationViewModel) -> [AvailableAction] {
        let state = creation.state
        if state.submission.failure != nil {
            return [AvailableAction("closeAlert", summary: "送れなかったときのアラートで「OK」を押す") { _ in
                creation.send(.failureDismissed)
            }]
        }
        if state.isPresentedDiscardConfirm {
            return [
                AvailableAction("discard", summary: "破棄の確認で「破棄する」を押す") { _ in creation.send(.discardConfirmed) },
                AvailableAction("cancelDiscard", summary: "破棄の確認を閉じる") { _ in
                    creation.send(.discardConfirmDismissed)
                },
            ]
        }
        let categories = InquiryCategory.allCases.map(\.rawValue)
        var actions = [
            AvailableAction(
                "selectCategory",
                summary: "種類を選ぶ（category は \(categories.joined(separator: "・"))）",
                arguments: ["category"]
            ) { arguments throws(IntrospectionError) in
                guard let category = InquiryCategory(rawValue: arguments["category", default: ""]) else {
                    throw IntrospectionError(code: .invalidArguments, message: "category は \(categories) のどれかです")
                }
                creation.send(.categorySelected(category))
            },
            AvailableAction("inputBody", summary: "本文を書く（body は書いた後の本文全体）", arguments: ["body"]) { arguments in
                creation.send(.bodyChanged(arguments["body", default: ""]))
            },
        ]
        // 送信中は、入力欄は触れるが、送信ボタンは通信中の表示に替わり、閉じるボタンは押せない
        guard !state.submission.isSending else { return actions }
        if creation.canSubmit {
            actions.append(AvailableAction("submit", summary: "送信ボタンを押す") { _ in creation.send(.submitTapped) })
        }
        actions.append(AvailableAction("close", summary: "閉じるボタンを押す（入力していれば破棄の確認を出す）") { _ in
            creation.send(.closeTapped)
        })
        return actions
    }

    /// iOSと同じく、戻るボタンはどの状態でも押せる。送れなかったときのアラートは、ほかの操作を止める
    func inquiryDetailActions(_ detail: InquiryDetailViewModel, host: any InquiryHosting) -> [AvailableAction] {
        let state = detail.state
        if state.submission.failure != nil {
            return [AvailableAction("closeAlert", summary: "送れなかったときのアラートで「OK」を押す") { _ in
                detail.send(.failureDismissed)
            }]
        }
        let back = AvailableAction("back", summary: "戻るボタンを押す") { _ in host.popDetail() }
        guard state.detail.inquiry != nil else {
            // 読み込み中・見つからないときは戻るだけ。取得に失敗したときは再読み込みも押せる
            guard let failure = state.detail.loadFailure, failure != .notFound else { return [back] }
            return [AvailableAction("retry", summary: "「再読み込み」を押す") { _ in detail.send(.retryTapped) }, back]
        }
        return inquiryMessageActions(detail) + [
            AvailableAction("refresh", summary: "下へ引っ張って取り直す") { _ in detail.send(.retryTapped) },
            back,
        ]
    }

    /// 問い合わせを出しているときの、入力欄と「さらに読み込む」
    func inquiryMessageActions(_ detail: InquiryDetailViewModel) -> [AvailableAction] {
        let state = detail.state
        var actions = [
            AvailableAction("inputBody", summary: "入力欄に本文を書く（body は書いた後の本文全体）", arguments: ["body"]) { arguments in
                detail.send(.messageChanged(arguments["body", default: ""]))
            },
        ]
        // 送信中は、送信ボタンが通信中の表示に替わる
        if state.submission.canSubmit, !state.submission.isSending {
            actions.append(AvailableAction("submit", summary: "送信ボタンを押す") { _ in detail.send(.submitTapped) })
        }
        if state.detail.hasOlderMessages, !state.detail.isLoadingOlder {
            actions.append(AvailableAction("loadOlder", summary: "「さらに読み込む」を押す") { _ in
                detail.send(.loadOlderTapped)
            })
        }
        return actions
    }

}

@MainActor
public extension AgentSession.Root {

    /// 問い合わせの一覧（設定からpushで開いた状態）と、そこから積んだ詳細
    static func inquiry(_ host: any InquiryHosting) -> Self {
        Self(
            screen: { $0.inquiryScreen(host) },
            snapshot: { $0.inquirySnapshot(host, actions: $1) },
            actions: { $0.inquiryActions(host) },
            // 作成のシートを出している間は押せない。詳細を開いている間は、詳細の戻る操作を詳細の画面が並べる
            canGoBack: { _ in host.list.creation == nil && host.details.isEmpty }
        )
    }

}

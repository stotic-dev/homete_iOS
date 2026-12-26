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

    func inquiryListActions(_ list: InquiryListViewModel) -> [AvailableAction] {
        let state = list.state.list
        // 一度も取得できていないうちに失敗したときは、再読み込みのボタンだけを出す
        if !state.hasLoaded {
            guard state.loadFailure != nil, !state.isRefreshing else { return [] }
            return [AvailableAction("retry", summary: "「再読み込み」を押す") { _ in list.send(.retryTapped) }]
        }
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
        }
        if state.nextCursor != nil {
            actions.append(AvailableAction("loadMore", summary: "一覧の末尾まで表示する（次のページを読み込む）") { _ in
                list.send(.endReached)
            })
        }
        actions.append(AvailableAction("refresh", summary: "一覧を下へ引っ張って取り直す") { _ in
            list.send(.retryTapped)
        })
        return actions
    }

    func inquiryCreationActions(_ creation: InquiryCreationViewModel) -> [AvailableAction] {
        let state = creation.state
        if state.submission.isSending {
            return []
        }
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
        if creation.canSubmit {
            actions.append(AvailableAction("submit", summary: "送信ボタンを押す") { _ in creation.send(.submitTapped) })
        }
        actions.append(AvailableAction("close", summary: "閉じるボタンを押す（入力していれば破棄の確認を出す）") { _ in
            creation.send(.closeTapped)
        })
        return actions
    }

    func inquiryDetailActions(_ detail: InquiryDetailViewModel, host: any InquiryHosting) -> [AvailableAction] {
        let state = detail.state
        if state.submission.isSending || state.detail.isLoading {
            return []
        }
        if state.submission.failure != nil {
            return [AvailableAction("closeAlert", summary: "送れなかったときのアラートで「OK」を押す") { _ in
                detail.send(.failureDismissed)
            }]
        }
        // 一度も取得できていないうちに失敗したときは、再読み込みのボタンと戻るだけを出す
        if state.detail.inquiry == nil {
            return [
                AvailableAction("retry", summary: "「再読み込み」を押す") { _ in detail.send(.retryTapped) },
                AvailableAction("back", summary: "戻るボタンを押す") { _ in host.popDetail() },
            ]
        }
        var actions = [
            AvailableAction("inputBody", summary: "入力欄に本文を書く（body は書いた後の本文全体）", arguments: ["body"]) { arguments in
                detail.send(.messageChanged(arguments["body", default: ""]))
            },
        ]
        if state.submission.canSubmit {
            actions.append(AvailableAction("submit", summary: "送信ボタンを押す") { _ in detail.send(.submitTapped) })
        }
        if state.detail.olderCursor != nil {
            actions.append(AvailableAction("loadOlder", summary: "「さらに読み込む」を押す") { _ in
                detail.send(.loadOlderTapped)
            })
        }
        actions += [
            AvailableAction("refresh", summary: "下へ引っ張って取り直す") { _ in detail.send(.retryTapped) },
            AvailableAction("back", summary: "戻るボタンを押す") { _ in host.popDetail() },
        ]
        return actions
    }

}

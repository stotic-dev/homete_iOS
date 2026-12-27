//
//  Scenario+Inquiry.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let inquiries = Scenario(
        name: "inquiries",
        summary: "問い合わせの一覧（設定からpushで開いた状態）。運営の返信が未読の不具合の報告 `bug-report` と、返信の無い使い方の質問 `usage` がある",
        root: .inquiry(.init())
    )

    static let inquiriesEmpty = Scenario(
        name: "inquiries-empty",
        summary: "問い合わせの一覧。問い合わせがまだ1件も無い",
        root: .inquiry(.init(isEmpty: true))
    )

    static let inquiriesSendFails = Scenario(
        name: "inquiries-send-fails",
        summary: "inquiriesと同じ。問い合わせの作成とメッセージの送信が、送信頻度の上限で失敗する",
        root: .inquiry(.init(sendFails: true))
    )

    static let inquiriesOffline = Scenario(
        name: "inquiries-offline",
        summary: "inquiriesと同じ。端末がオフラインと分かっているが、問い合わせの取得は通る（取得の後に経路が切れた）",
        root: .inquiry(.init()),
        isOffline: true
    )

    static let inquiriesLoadFailsOnce = Scenario(
        name: "inquiries-load-fails-once",
        summary: "inquiriesと同じ。最初の一覧の取得だけ失敗し、読み込みに失敗した画面から始まる",
        root: .inquiry(.init(listFailures: 1))
    )

}

/// 問い合わせのシナリオの前提
public struct InquirySetup: Equatable, Sendable {

    /// 問い合わせが1件も無いか
    var isEmpty = false
    /// 作成・メッセージの送信が失敗するか
    var sendFails = false
    /// 最初に失敗させる一覧の取得の回数
    var listFailures = 0

}

extension Scenario {

    /// 問い合わせの一覧を一番下の画面にし、最初の取得を終えた（または失敗した）状態から始める
    @MainActor
    func makeInquiryRoot(_ setup: InquirySetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixtureInquiryBackend(setup: setup)
        let host = FixtureInquiryHost(
            inquiryClient: backend.client,
            networkStatusClient: networkStatusClient,
            tasks: tasks
        )
        host.list.send(.appeared)
        return .inquiry(host)
    }

}

/// 問い合わせの一覧の代役。詳細を開くと、設定画面のナビゲーションの代わりに自分へ積む
@MainActor
final class FixtureInquiryHost: InquiryHosting {

    let list: InquiryListViewModel
    var details: [(inquiryId: String, viewModel: InquiryDetailViewModel)] {
        stack.details
    }

    private let stack = DetailStack()

    init(inquiryClient: InquiryClient, networkStatusClient: NetworkStatusClient, tasks: TaskTracker) {
        let inquiryListStore = InquiryListStore(inquiryClient: inquiryClient)
        let requestIds = RequestIdSequence()
        let stack = stack
        list = InquiryListViewModel(
            inquiryListStore: inquiryListStore,
            makeCreationStore: {
                InquiryCreationStore(inquiryClient: inquiryClient, makeRequestId: { requestIds.next() })
            },
            openDetail: { inquiryId in
                let detail = InquiryDetailViewModel(
                    store: InquiryDetailStore(
                        inquiryId: inquiryId,
                        inquiryClient: inquiryClient,
                        networkStatusClient: networkStatusClient,
                        makeRequestId: { requestIds.next() },
                        onUpdate: { inquiryListStore.apply($0) }
                    ),
                    tasks: tasks
                )
                stack.details.append((inquiryId, detail))
                // iOSでは、積んだ画面が出たときに送る
                detail.send(.appeared)
            },
            tasks: tasks
        )
    }

    func popDetail() {
        stack.details.removeLast()
        // 一覧に戻ると、iOSでは一覧が出たときに取り直す
        list.send(.appeared)
    }

}

/// 積んだ問い合わせの詳細。iOSの設定画面のナビゲーションの代わり
@MainActor
private final class DetailStack {

    var details: [(inquiryId: String, viewModel: InquiryDetailViewModel)] = []

}

/// 送信に使うリクエストID。`request-1`から順に振る。設定画面からpushで開くときも使う
final class RequestIdSequence: @unchecked Sendable {

    private let lock = NSLock()
    private var count = 0

    func next() -> String {
        lock.withLock {
            count += 1
            return "request-\(count)"
        }
    }

}

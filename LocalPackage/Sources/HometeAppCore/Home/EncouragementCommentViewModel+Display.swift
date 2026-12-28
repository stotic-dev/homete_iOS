//
//  EncouragementCommentViewModel+Display.swift
//  LocalPackage
//

import Foundation
import HometeDomain

// MARK: - カードに出すものの組み立てと、出した回数の記録

extension EncouragementCommentViewModel {

    var receivedRequest: ReceivedRequestSummary {
        .make(
            storedAllItems: houseworkListStore.items,
            members: context.members,
            ownUserId: context.account.id,
            now: context.now,
            calendar: calendar
        )
    }

    var thanksPrompt: ThanksPromptSummary {
        .make(
            storedAllItems: houseworkListStore.items,
            members: context.members,
            ownUserId: context.account.id,
            now: context.now,
            calendar: calendar
        )
    }

    var pastThanksPrompt: PastThanksPromptSummary {
        .make(
            storedAllItems: houseworkListStore.items,
            members: context.members,
            ownUserId: context.account.id,
            now: context.now,
            calendar: calendar
        )
    }

    var receivedThanks: ReceivedThanksSummary {
        .make(
            storedAllItems: houseworkListStore.items,
            members: context.members,
            ownUserId: context.account.id,
            now: context.now,
            calendar: calendar
        )
    }

    /// 今日の家事の件数。ダッシュボードの今日の家事サマリーと同じく、テンプレートの未登録分も数える
    var todayTotalCount: Int {
        TodayHouseworkSummary.make(
            storedAllItems: houseworkListStore.items,
            template: context.template,
            now: context.now,
            calendar: calendar
        )
        .allItems
        .count
    }

    func isReceivedThanksShown(_ receivedThanks: ReceivedThanksSummary) -> Bool {
        receivedThanksRecord
            .reconciled(with: receivedThanks, now: context.now, calendar: calendar)
            .canShow(receivedThanks, isCountedInCurrentAppearance: receivedThanksCountedAppearance == appearance)
    }

    /// 出していれば、ホームが出た回ごとに1回だけ数え、出しているコメントの種類が変わっていれば分析イベントを送る
    func applyDisplay() {
        guard isVisible else { return }
        let receivedThanks = receivedThanks
        if isReceivedThanksShown(receivedThanks), receivedThanksCountedAppearance != appearance {
            var record = receivedThanksRecord.reconciled(with: receivedThanks, now: context.now, calendar: calendar)
            record.recordShown()
            saveReceivedThanksRecord(record)
            receivedThanksCountedAppearance = appearance
        }
        if leadMessage.isPastThanksPrompt, pastThanksPromptCountedAppearance != appearance {
            var record = pastThanksPromptRecord.reconciled(now: context.now, calendar: calendar)
            record.recordShown()
            pastThanksPromptRecord = record
            displayRecordClient.savePastThanksPrompt(record)
            pastThanksPromptCountedAppearance = appearance
        }
        logShownKindsIfChanged()
    }

    /// カードのボタンの操作
    func handleCardAction(_ action: Action) {
        switch action {
        case .thanksTapped:
            analyticsClient.log(.encouragementComment(.tapped(kind: .thanksPrompt, step: .dashboard)))

        case .pastThanksTapped:
            analyticsClient.log(.encouragementComment(.tapped(kind: .pastThanksPrompt, step: .dashboard)))

        case .receivedThanksDismissed:
            dismissReceivedThanks()

        case let .commentRated(rating):
            guard let comment else { return }
            analyticsClient.log(
                .encouragementComment(.rated(kind: Self.analyticsKind(of: comment), rating: rating, step: .dashboard))
            )

        default:
            break
        }
    }

    func dismissReceivedThanks() {
        analyticsClient.log(.encouragementComment(.dismissed(kind: .receivedThanks, step: .dashboard)))
        let receivedThanks = receivedThanks
        var record = receivedThanksRecord.reconciled(with: receivedThanks, now: context.now, calendar: calendar)
        record.dismiss(receivedThanks)
        saveReceivedThanksRecord(record)
        // 閉じた後に新しいありがとうが届いて出し直すときは、その回をあらためて数える
        receivedThanksCountedAppearance = nil
        logShownKindsIfChanged()
    }

    /// カードに出しているコメントの種類
    func shownKinds(
        leadMessage: DashboardLeadMessage,
        isReceivedThanksShown: Bool
    ) -> [EncouragementCommentAnalyticsKind] {
        var kinds: [EncouragementCommentAnalyticsKind] = []
        switch leadMessage {
        case .receivedRequest:
            kinds.append(.receivedRequest)

        case .thanksPrompt:
            kinds.append(.thanksPrompt)

        case .pastThanksPrompt:
            kinds.append(.pastThanksPrompt)

        case .encouragement:
            if let comment {
                kinds.append(Self.analyticsKind(of: comment))
            }
        }
        if isReceivedThanksShown {
            kinds.append(.receivedThanks)
        }
        return kinds
    }

    static func analyticsKind(of comment: EncouragementComment) -> EncouragementCommentAnalyticsKind {
        switch comment.kind {
        case .selfPraise:
            .selfPraise

        case .neutral:
            .neutral
        }
    }

}

private extension EncouragementCommentViewModel {

    func saveReceivedThanksRecord(_ record: ReceivedThanksDisplayRecord) {
        receivedThanksRecord = record
        displayRecordClient.saveReceivedThanks(record)
    }

    /// 出しているコメントの種類が、最後に送ったものから変わっていれば送る
    ///
    /// ねぎらいを出すときに、生成を待つ間に届いたありがとうだけ先に送ると、生成後にもう一度送って二重に数えてしまうため、
    /// ねぎらいが決まってからまとめて送る
    func logShownKindsIfChanged() {
        let leadMessage = leadMessage
        guard leadMessage != .encouragement || comment != nil else { return }

        let kinds = shownKinds(leadMessage: leadMessage, isReceivedThanksShown: isReceivedThanksShown(receivedThanks))
        guard needsLogShownKinds || kinds != loggedShownKinds else { return }
        loggedShownKinds = kinds
        needsLogShownKinds = false
        for kind in kinds {
            analyticsClient.log(.encouragementComment(.shown(kind: kind, step: .dashboard)))
        }
    }

}

extension DashboardLeadMessage {

    var isPastThanksPrompt: Bool {
        if case .pastThanksPrompt = self { true } else { false }
    }

}

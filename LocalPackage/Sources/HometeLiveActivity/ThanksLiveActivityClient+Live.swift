//
//  ThanksLiveActivityClient+Live.swift
//  LocalPackage
//

#if os(iOS)
import ActivityKit
import Foundation
import HometeDomain

public extension ThanksLiveActivityClient {

    /// ActivityKitを使うlive実装
    /// - Note: push-to-startのトークン（`pushToStartTokenUpdates`）はiOS 17.2から。17.2未満の端末は受け取れない端末として扱う
    static let liveValue = ThanksLiveActivityClient(
        isSupported: {
            if #available(iOS 17.2, *) {
                return true
            }
            return false
        },
        areActivitiesEnabled: {
            ActivityAuthorizationInfo().areActivitiesEnabled
        },
        pushToStartTokens: {
            guard #available(iOS 17.2, *) else {
                return AsyncStream { $0.finish() }
            }
            return AsyncStream { continuation in
                // 起動し直した後に今のトークンが流れてこなくても登録できるよう、先に今の値を流す
                if let token = Activity<ThanksReminderAttributes>.pushToStartToken {
                    continuation.yield(token.hexString)
                }
                let task = Task {
                    for await token in Activity<ThanksReminderAttributes>.pushToStartTokenUpdates {
                        continuation.yield(token.hexString)
                    }
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        },
        updateTokens: {
            AsyncStream { continuation in
                let task = Task {
                    await withTaskGroup(of: Void.self) { group in
                        // 起動前に開始されていたものと、この後に開始されるもの（push-to-startを含む）の両方を見る
                        var observedIds = Set<String>()
                        // `Activity`はSendableでないため、タスクへはIDだけを渡して中で引き直す
                        for activity in Activity<ThanksReminderAttributes>.activities
                            where observedIds.insert(activity.id).inserted {
                            let id = activity.id
                            group.addTask { await observeUpdateTokens(ofActivityId: id, continuation: continuation) }
                        }
                        for await activity in Activity<ThanksReminderAttributes>.activityUpdates
                            where observedIds.insert(activity.id).inserted {
                            let id = activity.id
                            group.addTask { await observeUpdateTokens(ofActivityId: id, continuation: continuation) }
                        }
                    }
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        },
        activities: {
            Activity<ThanksReminderAttributes>.activities
                .filter { $0.activityState == .active || $0.activityState == .stale }
                .map(\.snapshot)
        },
        update: { id, progress in
            guard let activity = activity(id: id) else { return }
            await activity.update(
                ActivityContent(state: ThanksReminderAttributes.ContentState(progress: progress), staleDate: nil)
            )
        },
        end: { id, progress, dismissal in
            guard let activity = activity(id: id) else { return }
            let content = progress.map {
                ActivityContent(state: ThanksReminderAttributes.ContentState(progress: $0), staleDate: nil)
            }
            let policy: ActivityUIDismissalPolicy = switch dismissal {
            case .immediate:
                .immediate

            case let .after(date):
                .after(date)
            }
            await activity.end(content, dismissalPolicy: policy)
        }
    )

}

private func activity(id: String) -> Activity<ThanksReminderAttributes>? {
    Activity<ThanksReminderAttributes>.activities.first { $0.id == id }
}

private func observeUpdateTokens(
    ofActivityId id: String,
    continuation: AsyncStream<ThanksLiveActivityUpdateToken>.Continuation
) async {
    guard let activity = activity(id: id) else { return }
    for await token in activity.pushTokenUpdates {
        continuation.yield(.init(activity: activity.snapshot, token: token.hexString))
    }
}

private extension Activity<ThanksReminderAttributes> {

    var snapshot: ThanksLiveActivitySnapshot {
        .init(id: id, day: attributes.day, progress: content.state.progress)
    }

}

private extension Data {

    /// APNsのトークンの表し方（16進の小文字）。サーバーはこの文字列をそのままFCMの`liveActivityToken`に渡す
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }

}
#endif

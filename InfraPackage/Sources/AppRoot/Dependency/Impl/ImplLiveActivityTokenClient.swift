//
//  ImplLiveActivityTokenClient.swift
//

import FirebaseFirestore
import HometeDomain
import HometeFirebaseClients
#if canImport(UIKit)
import UIKit
#endif

extension LiveActivityTokenClient {

    /// `Account/{uid}/Private/liveActivity`への保存・削除
    /// - Note: フィールド名・型はhomete_backendのルールと`docs/api.md`に合わせる。
    ///         ルールで本人にも読み取りを開いていないため、読み返さずに`merge`で書く。
    ///         保存できたかで「受け取れる端末」かを決めるため、どれもサーバーに届くまで待つ（上限の時間はUseCaseが決める）
    static let liveValue = LiveActivityTokenClient { accountId, token in
        try await FirestoreService.shared.commitBatch { firestore, batch in
            batch.setData(
                [Field.pushToStartToken: token, Field.updatedAt: FieldValue.serverTimestamp()],
                forDocument: firestore.accountLiveActivityTokenRef(accountId: accountId),
                merge: true
            )
        }
    } saveUpdateToken: { accountId, token in
        // push-to-startで開始されたときは、OSがアプリをバックグラウンドで短い時間だけ起こしてトークンを渡す。
        // 書き込みを送りきる前にサスペンドされないよう、届くまでの実行時間を確保する
        try await withBackgroundTask(named: "SaveLiveActivityUpdateToken") {
            try await FirestoreService.shared.commitBatch { firestore, batch in
                batch.setData(
                    [Field.updateToken: token, Field.updatedAt: FieldValue.serverTimestamp()],
                    forDocument: firestore.accountLiveActivityTokenRef(accountId: accountId),
                    merge: true
                )
            }
        }
    } deleteUpdateToken: { accountId in
        // ドキュメントが無いときに`updatedAt`だけのドキュメントを作らないよう、mergeではなくupdateで消す。
        // ドキュメントが無ければ失敗するが、消すものが無いので問題ない
        try await FirestoreService.shared.commitBatch { firestore, batch in
            batch.updateData(
                [Field.updateToken: FieldValue.delete(), Field.updatedAt: FieldValue.serverTimestamp()],
                forDocument: firestore.accountLiveActivityTokenRef(accountId: accountId)
            )
        }
    } delete: { accountId in
        try await FirestoreService.shared.delete {
            $0.accountLiveActivityTokenRef(accountId: accountId)
        }
    }

}

private enum Field {

    static let pushToStartToken = "pushToStartToken"
    static let updateToken = "updateToken"
    static let updatedAt = "updatedAt"

}

/// 処理が終わるまで、バックグラウンドでの実行時間をOSに求める
private func withBackgroundTask(
    named name: String,
    operation: @Sendable () async throws -> Void
) async throws {
    #if canImport(UIKit)
    let assertion = await BackgroundTaskAssertion.begin(named: name)
    do {
        try await operation()
    } catch {
        await assertion.end()
        throw error
    }
    await assertion.end()
    #else
    try await operation()
    #endif
}

#if canImport(UIKit)
/// `UIApplication.beginBackgroundTask`を1回だけ終えられるように包む
@MainActor
private final class BackgroundTaskAssertion {

    private var identifier: UIBackgroundTaskIdentifier = .invalid

    static func begin(named name: String) -> BackgroundTaskAssertion {
        let assertion = BackgroundTaskAssertion()
        assertion.identifier = UIApplication.shared.beginBackgroundTask(withName: name) {
            // 時間切れになったら、OSに終了させられないよう自分で終える
            assertion.end()
        }
        return assertion
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }

}
#endif

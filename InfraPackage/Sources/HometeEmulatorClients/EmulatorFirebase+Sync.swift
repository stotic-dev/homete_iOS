//
//  EmulatorFirebase+Sync.swift
//  InfraPackage
//

import FirebaseFirestore

public extension EmulatorFirebase {

    /// Firestoreへの書き込みがサーバーに届き、購読（SnapshotListener）への反映が落ち着くまで待つ
    ///
    /// 次の順に待つ（ADR-0081の「購読の反映の待ち方」）。
    /// 1. 端末に積んだ書き込みがサーバーに届くまで（`waitForPendingWrites`）
    /// 2. 購読がすべてサーバーと同じ状態になったと知らせる`snapshotsInSync`が来るまで
    /// 3. その後`quietPeriod`のあいだ、`snapshotsInSync`が来なくなるまで。
    ///    Functionsが書いたドキュメントは、関数が返った後に30〜100ミリ秒ほどで購読に届くので、その分を待つ
    ///
    /// `timeout`を過ぎたら、落ち着いていなくても返る。
    func waitForSync(quietPeriod: Duration = .milliseconds(300), timeout: Duration = .seconds(5)) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        let firestore = Firestore.firestore()
        // 書き込みが拒否されても、それを受け取るのは書いた側の処理なので、ここでは待つだけにする
        try? await firestore.waitForPendingWrites()

        let state = SyncState()
        let registration = firestore.addSnapshotsInSyncListener {
            MainActor.assumeIsolated {
                state.lastSyncedAt = clock.now
            }
        }
        defer { registration.remove() }

        while clock.now < deadline {
            if let lastSyncedAt = state.lastSyncedAt, lastSyncedAt.duration(to: clock.now) >= quietPeriod {
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

}

/// `snapshotsInSync`を最後に受け取った時刻
@MainActor
private final class SyncState {

    var lastSyncedAt: ContinuousClock.Instant?

}

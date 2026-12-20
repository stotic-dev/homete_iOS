//
//  EmulatorWaiting.swift
//  InfraPackage
//

import FirebaseFirestore
import Foundation
import Testing

/// 購読（SnapshotListener）から届いた値を順にためる
///
/// 届くのはエミュレーターから非同期で、いつ・何回届くかは決まらない。テストでは`waitUntil`で、
/// 最後に届いた値が期待どおりになるまで待ってから比べる。
///
/// 購読は自然には終わらないので、作ったらすぐ`defer { recorder.cancel() }`で畳む。途中でthrowしても、
/// 値を受け取るTaskと、Firestoreのリスナー（`removeListener`）の両方が終わる
@MainActor
final class StreamRecorder<Element: Sendable> {

    typealias RemoveListener = @MainActor @Sendable () async -> Void

    private(set) var values: [Element] = []
    private(set) var failure: (any Error)?
    private var task: Task<Void, Never>?
    private var removeListener: RemoveListener?

    init(_ stream: AsyncThrowingStream<Element, any Error>, removeListener: @escaping RemoveListener) {
        self.removeListener = removeListener
        task = Task {
            do {
                for try await value in stream {
                    self.values.append(value)
                }
            } catch {
                self.failure = error
            }
        }
    }

    init(_ stream: AsyncStream<Element>, removeListener: @escaping RemoveListener) {
        self.removeListener = removeListener
        task = Task {
            for await value in stream {
                self.values.append(value)
            }
        }
    }

    var last: Element? {
        values.last
    }

    /// 値を受け取るTaskを止め、Firestoreのリスナーを外す。2回目からは何もしない
    ///
    /// `defer`から呼べるよう同期にしている。リスナーを外す処理（`FirestoreService`のactor）は待たずに流す
    func cancel() {
        task?.cancel()
        task = nil
        guard let removeListener else { return }
        self.removeListener = nil
        Task {
            await removeListener()
        }
    }

}

/// 条件が満たされるまで、上限つきで待つ（ADR-0081）
///
/// 上限を過ぎても満たされなければ、そのまま返る。その後の`#expect`が失敗して、何が違ったかを出す。
@MainActor
func waitUntil(timeout: Duration = .seconds(10), _ condition: () async throws -> Bool) async rethrows {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while clock.now < deadline {
        if try await condition() {
            return
        }
        try? await Task.sleep(for: .milliseconds(50))
    }
}

/// Firestoreのエラーの種類。Firestoreのエラーでなければ`nil`
func firestoreErrorCode(of error: (any Error)?) -> FirestoreErrorCode.Code? {
    guard let error = error as NSError?, error.domain == FirestoreErrorDomain else { return nil }
    return FirestoreErrorCode.Code(rawValue: error.code)
}

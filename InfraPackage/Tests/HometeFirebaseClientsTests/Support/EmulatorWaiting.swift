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
@MainActor
final class StreamRecorder<Element: Sendable> {

    private(set) var values: [Element] = []
    private(set) var failure: (any Error)?
    private var task: Task<Void, Never>?

    init(_ stream: AsyncThrowingStream<Element, any Error>) {
        task = Task { [weak self] in
            do {
                for try await value in stream {
                    self?.values.append(value)
                }
            } catch {
                self?.failure = error
            }
        }
    }

    init(_ stream: AsyncStream<Element>) {
        task = Task { [weak self] in
            for await value in stream {
                self?.values.append(value)
            }
        }
    }

    var last: Element? {
        values.last
    }

    func cancel() {
        task?.cancel()
        task = nil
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

//
//  AgeRangeClient+Live.swift
//

#if os(iOS)
import DeclaredAgeRange
import HometeDomain
import UIKit

public extension AgeRangeClient {

    /// - Note: `isEligibleForAgeFeatures`がiOS 26.2から、`requiredRegulatoryFeatures`が26.4からのため、版で次のように分ける
    ///         - 26.4以上: 2つの判定をそのまま返す
    ///         - 26.2〜26.3: 法令の判定はできないので、`isEligibleForAgeFeatures`だけで決まるよう、法令は求めているとみなす
    ///         - 26.2未満: どちらも`false`にして求めない
    static let liveValue: AgeRangeClient = .init(
        isEligibleForAgeFeatures: { await isEligibleForAgeFeatures() },
        isDeclaredAgeRangeRequired: { await isDeclaredAgeRangeRequired() },
        requestAgeRange: { await requestAgeRangeOnMain(ageGates: $0) }
    )

}

private extension AgeRangeClient {

    static func isEligibleForAgeFeatures() async -> Bool {
        guard #available(iOS 26.2, *) else { return false }
        do {
            return try await AgeRangeService.shared.isEligibleForAgeFeatures
        } catch {
            print("[AgeRange] isEligibleForAgeFeatures error: \(error)")
            return false
        }
    }

    static func isDeclaredAgeRangeRequired() async -> Bool {
        if #available(iOS 26.4, *) {
            do {
                return try await AgeRangeService.shared.requiredRegulatoryFeatures
                    .contains(.declaredAgeRangeRequired)
            } catch {
                print("[AgeRange] requiredRegulatoryFeatures error: \(error)")
                return false
            }
        }
        if #available(iOS 26.2, *) {
            return true
        }
        return false
    }

    @MainActor
    static func requestAgeRangeOnMain(ageGates: [Int]) async {
        guard #available(iOS 26.2, *),
              let threshold1 = ageGates.first,
              let viewController = topViewController() else { return }
        let rest = ageGates.dropFirst()
        do {
            _ = try await AgeRangeService.shared.requestAgeRange(
                ageGates: threshold1,
                rest.first,
                rest.dropFirst().first,
                in: viewController
            )
        } catch {
            print("[AgeRange] requestAgeRange error: \(error)")
        }
    }

    /// シートを出す画面。シートの上に重ねられるよう、表示中のモーダルのいちばん上を返す
    @MainActor
    static func topViewController() -> UIViewController? {
        var viewController = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController
        while let presented = viewController?.presentedViewController {
            viewController = presented
        }
        return viewController
    }

}
#endif

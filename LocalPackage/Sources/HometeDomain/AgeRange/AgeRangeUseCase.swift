//
//  AgeRangeUseCase.swift
//  LocalPackage
//

/// 年齢確認の法令（カリフォルニア州 AB 1043 など）の対象の利用者にだけ、年齢区分の共有を求めるUseCase
/// - Note: 年齢で変わる機能は無いため、受け取った年齢区分は保存も送信もしない。
///         アプリ独自の「求めた」記録も持たない。設定から共有し直したときに、次の着地で受け取り直せるようにするため。
///         共有済みなら、OSはシートを出さずに結果を返す
public final class AgeRangeUseCase: Sendable {

    /// 区切りにする年齢（13・16・18歳）
    private static let ageGates = [13, 16, 18]

    private let client: AgeRangeClient

    public init(client: AgeRangeClient) {
        self.client = client
    }

    /// 年齢に応じた機能の対象で、かつ法令が年齢区分を求めている利用者にだけ、共有を求める
    public func requestIfRequired() async {
        guard await client.isEligibleForAgeFeatures(),
              await client.isDeclaredAgeRangeRequired() else { return }

        await client.requestAgeRange(Self.ageGates)
    }

}

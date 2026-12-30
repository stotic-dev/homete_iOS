//
//  AgeRangeUseCase.swift
//  LocalPackage
//

/// 年齢確認の法令（カリフォルニア州 AB 1043 など）の対象の利用者にだけ、年齢区分の共有を求めるUseCase
/// - Note: 年齢で変わる機能は無いため、受け取った年齢区分は保存も送信もしない。
///         アプリ独自の「求めた」記録も持たない。設定から共有し直したときに、次の起動で受け取り直せるようにするため。
///         共有済みなら、OSはシートを出さずに結果を返す
public actor AgeRangeUseCase {

    /// 区切りにする年齢（13・16・18歳）
    private static let ageGates = [13, 16, 18]

    private let client: AgeRangeClient
    /// 起動してから最初に求めた処理。起動ごとに1回だけ求めるため、また他の画面が終わるのを待てるように持つ
    private var launchRequest: Task<Void, Never>?

    public init(client: AgeRangeClient) {
        self.client = client
    }

    /// 対象の利用者にだけ、年齢区分の共有を求める。起動ごとに1回だけで、2回目からは1回目が終わるのを待つだけ
    public func requestOnceIfRequired() async {
        await launchRequestTask().value
    }

    /// 起動時に求めた処理が終わる（シートが閉じる）まで待つ
    /// - Note: 他のダイアログ・シートを年齢区分のシートと重ねないために使う。
    ///         起動時の呼び出しより先に来ても重ならないよう、まだ始まっていなければここで始めてから待つ
    public func waitUntilLaunchRequestFinished() async {
        await launchRequestTask().value
    }

}

private extension AgeRangeUseCase {

    /// 起動してから最初に始めた処理を返す。まだなら始める
    func launchRequestTask() -> Task<Void, Never> {
        if let launchRequest {
            return launchRequest
        }
        let request = Task { [client] in
            await Self.requestIfRequired(client: client)
        }
        launchRequest = request
        return request
    }

    /// 年齢に応じた機能の対象で、かつ法令が年齢区分を求めている利用者にだけ、共有を求める
    static func requestIfRequired(client: AgeRangeClient) async {
        guard await client.isEligibleForAgeFeatures(),
              await client.isDeclaredAgeRangeRequired() else { return }

        await client.requestAgeRange(ageGates)
    }

}

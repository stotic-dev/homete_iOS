//
//  ScenarioIdSequence.swift
//  AgentToolsPackage
//

/// シナリオのセッションのあいだ通しで振るID（`item-1`、`item-2`…）
///
/// pushで開く画面は開くたびに作り直すので、IDの数え方を画面に持たせると、開き直したときに保存済みと同じIDを振ってしまう。
/// iOSは開くたびに新しいUUIDを振るので重ならない。CLIでも重ならないよう、セッション（`ScenarioRootDependencies`）の寿命で持つ
@MainActor
public final class ScenarioIdSequence {

    private let prefix: String
    private var count = 0

    public init(prefix: String) {
        self.prefix = prefix
    }

    public func next() -> String {
        count += 1
        return "\(prefix)-\(count)"
    }

}

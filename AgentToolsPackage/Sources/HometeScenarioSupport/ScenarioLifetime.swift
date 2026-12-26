//
//  ScenarioLifetime.swift
//  AgentToolsPackage
//

/// シナリオの環境を手放すときに片付けるもの
///
/// 終わらない購読（Storeが`for await`で回し続けるタスク）は、iOSではログアウトなどで止める。
/// シナリオの環境ではそれが起きないので、組み立てたときに止め方をここへ登録し、`ScenarioEnvironment.tearDown()`で呼ぶ
@MainActor
final class ScenarioLifetime {

    /// いつもの家事の保存先。いつもの家事を使うシナリオだけ持つ
    var frequentHouseworkBackend: FixtureFrequentHouseworkBackend?
    private var tearDowns: [@MainActor () async -> Void] = []
    private var settleWaits: [@MainActor () async -> Void] = []

    /// 操作のあと、画面が落ち着くまでに待つ処理を足す（`AgentSession.settle()`が呼ぶ）
    ///
    /// Storeが`TaskTracker`の外で進める反映（バックグラウンドの集計など）を待つのに使う
    func onSettle(_ wait: @escaping @MainActor () async -> Void) {
        settleWaits.append(wait)
    }

    /// 足した、落ち着くまでに待つ処理を順に待つ
    func settle() async {
        for wait in settleWaits {
            await wait()
        }
    }

    /// 環境を手放すときにする後片付けを足す。足した順に呼ぶ
    func onTearDown(_ action: @escaping @MainActor () async -> Void) {
        tearDowns.append(action)
    }

    /// 足した後片付けを順に呼ぶ。2回目からは何もしない
    func tearDown() async {
        let actions = tearDowns
        tearDowns = []
        for action in actions {
            await action()
        }
    }

}

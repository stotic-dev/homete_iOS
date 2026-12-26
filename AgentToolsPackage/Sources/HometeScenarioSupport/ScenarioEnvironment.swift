//
//  ScenarioEnvironment.swift
//  AgentToolsPackage
//

import HometeDomain
import HometeIntrospection

/// シナリオの外部依存・端末内の保存先と、それを使う`AgentSession`
public struct ScenarioEnvironment {

    /// サーバーに保存されている家事を読む先（fixtureか、エミュレーター）
    public let server: any ScenarioServer
    /// 自分のアカウントとプロフィール画像の保存先（fixtureだけ）
    public let profileBackend: FixtureProfileBackend
    /// 端末内の保存先。環境を手放すまで中身を残す
    public let storage: ScenarioStorage
    public let session: AgentSession
    let lifetime: ScenarioLifetime

    /// いつもの家事の保存先。いつもの家事を使うシナリオだけ持つ（行動テストが購読の解除を確かめるのに使う）
    @MainActor
    public var frequentHouseworkBackend: FixtureFrequentHouseworkBackend? {
        lifetime.frequentHouseworkBackend
    }

    /// シナリオが始めた終わらない購読を止める。CLIの終了時と、行動テストの後始末（`BehaviorDriver.tearDown()`）で呼ぶ
    @MainActor
    public func tearDown() async {
        await lifetime.tearDown()
    }

}

/// シナリオの`AgentSession`が使う外部依存のClient
public struct ScenarioClients: Sendable {

    public let houseworkClient: HouseworkClient
    public let houseworkCommandClient: HouseworkCommandClient

    public init(houseworkClient: HouseworkClient, houseworkCommandClient: HouseworkCommandClient) {
        self.houseworkClient = houseworkClient
        self.houseworkCommandClient = houseworkCommandClient
    }

}

/// サーバーに保存されている家事を読む先
///
/// 行動テストが、操作の結果としてサーバーに書かれた家事を確かめるのに使う。
/// fixtureは手元に持っている家事を、エミュレーターはサーバーから読んだ家事を返す。
public protocol ScenarioServer: Sendable {

    /// サーバーに保存されている、グループの家事
    func houseworkItems() async throws -> [HouseworkItem]

    /// 端末から書いた家事がサーバーに届くまで待つ
    @MainActor
    func waitForSync() async

}

public extension ScenarioServer {

    /// サーバーへ同期的に書く向き先（fixture）は、待たない
    @MainActor
    func waitForSync() async {}

}

extension FixtureHouseworkBackend: ScenarioServer {

    public func houseworkItems() async throws -> [HouseworkItem] {
        items
    }

}

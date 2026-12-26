//
//  ScenarioRootDependencies.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// シナリオの一番下の画面を作るのに使う、シナリオの環境で1つずつ作るもの
@MainActor
struct ScenarioRootDependencies {

    let houseworkListStore: HouseworkListStore
    let houseworkManager: HouseworkManager
    /// 自分のアカウントの保存先
    let profileBackend: FixtureProfileBackend
    let calendar: Calendar
    let tasks: TaskTracker
    /// シナリオの終わりに止める購読を登録する先
    let lifetime: ScenarioLifetime

}

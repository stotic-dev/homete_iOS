//
//  BehaviorDriver.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing
#if HOMETE_EMULATOR_TESTS
import HometeEmulatorClients
import HometeScenarioEmulator
#endif
#if HOMETE_EMULATOR_TESTS && os(macOS)
import HometeKeychainShim
#endif

/// CLIと同じ`AppIntrospector`を通して、シナリオのアプリを操作する
///
/// 外部依存の向き先は環境変数`HOMETE_BACKEND`で選ぶ（ADR-0081）。既定はfixture。
/// `emulator`は、`HOMETE_EMULATOR_TESTS`を定義したビルドで動かせる。iOSシミュレーターのホストアプリ（hometeEmulator.xcodeproj）と、
/// macOSの`make test-behavior BACKEND=emulator`（Keychainの差し替えを`DYLD_INSERT_LIBRARIES`で読み込む）。
@MainActor
struct BehaviorDriver {

    let introspector: AppIntrospector
    /// テストが終わるまで、端末内の保存先を残す
    private let environment: ScenarioEnvironment
    private let backend = ScenarioBackend.current
    /// シナリオを始めた実際の時刻。エミュレーターのFunctionsが書く時刻の範囲を確かめるのに使う
    private let startedAt = Date.now

    init(_ scenario: Scenario) async throws {
        switch backend {
        case .fixture:
            environment = scenario.makeEnvironment(storage: .inMemory())

        case .emulator:
            #if HOMETE_EMULATOR_TESTS
            #if os(macOS)
            // 差し替わっていないと、FirebaseAuthがログインキーチェーンへ書きにいき、-34018で失敗するか許可のダイアログが出る
            guard HometeKeychainShimIsInterposed() else {
                throw BehaviorBackendError.keychainShimNotLoaded
            }
            #endif
            environment = try await scenario.makeEmulatorEnvironment(
                storage: .inMemory(),
                firebase: EmulatorFirebase.configure()
            )
            #else
            throw BehaviorBackendError.emulatorUnavailable
            #endif
        }
        introspector = AppIntrospector(session: environment.session)
        ScenarioTearDownScope.registry?.register(environment)
    }

    /// いつもの家事の保存先。いつもの家事を使うシナリオだけ持つ。購読の解除を確かめるのに使う
    var frequentHouseworkBackend: FixtureFrequentHouseworkBackend? {
        environment.frequentHouseworkBackend
    }

    /// シナリオが始めた終わらない購読を止める。`.tearsDownScenarios`を付けたテストでは、テストの後に自動で呼ぶ
    func tearDown() async {
        await environment.tearDown()
    }

    var profileBackend: FixtureProfileBackend {
        environment.profileBackend
    }

    /// サーバーに保存されている家事（fixtureなら手元の家事、エミュレーターならFirestoreから読んだ家事）
    func serverItems() async throws -> [HouseworkItem] {
        try await environment.server.houseworkItems()
    }

    /// サーバーが自分の時計で決める日時（完了日時など）の期待値
    ///
    /// fixtureはシナリオの現在日時で書くので`fixture`を返す。エミュレーターのFunctionsは実際の時刻で書くので、
    /// サーバーの値（`actual`）がシナリオを始めてから今までの間にあれば、その値を返す。範囲の外なら、
    /// 期待値を範囲の始まりにして比較を失敗させる
    func expectedServerTime(_ actual: Date?, fixture: Date) -> Date {
        switch backend {
        case .fixture:
            return fixture

        case .emulator:
            guard let actual, (startedAt ... Date.now).contains(actual) else { return startedAt }
            return actual
        }
    }

    var snapshot: AppSnapshot {
        introspector.snapshot()
    }

    /// 操作を実行する。非同期の処理は待たない
    func perform(_ action: String, _ arguments: [String: String] = [:]) throws {
        try introspector.perform(ActionRequest(action: action, arguments: arguments))
    }

    /// 操作を実行し、非同期の処理が終わるまで待つ
    func performAndSettle(_ action: String, _ arguments: [String: String] = [:]) async throws {
        try perform(action, arguments)
        await introspector.settle()
    }

}

extension ScenarioBackend {

    /// 行動テストを動かす向き先。環境変数`HOMETE_BACKEND`（`fixture`・`emulator`）で選び、既定はfixture
    static var current: ScenarioBackend {
        ProcessInfo.processInfo.environment["HOMETE_BACKEND"].flatMap(ScenarioBackend.init(rawValue:)) ?? .fixture
    }

}

enum BehaviorBackendError: Error {

    /// エミュレーター版は、iOSシミュレーターのホストアプリ（`make test-behavior-simulator`）か
    /// macOS（`make test-behavior BACKEND=emulator`）でしか動かせない
    case emulatorUnavailable
    /// macOSでエミュレーターに向けるのに、Keychainの差し替えが読み込まれていない（`make test-behavior BACKEND=emulator`で流す）
    case keychainShimNotLoaded

}

extension Trait where Self == ConditionTrait {

    /// いまの向き先（`HOMETE_BACKEND`）で、シナリオを動かせるときだけ流す
    ///
    /// 失敗を注入するシナリオはfixtureでしか動かせないので、エミュレーターに向けたときは飛ばす
    static func supported(by scenario: Scenario) -> Self {
        .enabled(if: scenario.supports(.current), "シナリオ\(scenario.name)は\(ScenarioBackend.current.rawValue)では動かせない")
    }

}

/// 「今日の家事」で実行できる操作
func todayActions(hasIncomplete: Bool) -> [ActionDescriptor] {
    guard hasIncomplete else { return [] }
    return [ActionDescriptor(name: "complete", summary: "家事の「完了にする」を押す（完了にするシートを出す）", arguments: ["id"])]
}

/// 完了にするシートで実行できる操作
func completionActions(completed: Bool = false, hasError: Bool = false) -> [ActionDescriptor] {
    var actions: [ActionDescriptor] = []
    if !completed {
        actions += [
            ActionDescriptor(name: "selectEffort", summary: "頑張り度を選ぶ（normal・hard・veryHard）", arguments: ["effort"]),
            ActionDescriptor(name: "toggleMember", summary: "担当者の選択を切り替える", arguments: ["userId"]),
            ActionDescriptor(name: "save", summary: "完了ボタンを押す"),
            ActionDescriptor(name: "close", summary: "閉じるボタンを押す"),
        ]
    }
    actions.append(ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"))
    if completed {
        actions.append(ActionDescriptor(name: "finishPraise", summary: "ほめる演出を見せ終える"))
    }
    if hasError {
        actions.append(ActionDescriptor(name: "dismissError", summary: "エラーのアラートを閉じる"))
    }
    return actions
}

/// メモの編集シートを開く元の画面（代役）で実行できる操作
let memoEditHostActions = [ActionDescriptor(name: "openMemo", summary: "「メモ」を押す（メモの編集シートを出す）")]

/// メモの編集シートで、確認・ペイウォールを出していないときに実行できる操作
/// - Parameters:
///   - hasItems: チェックリストに項目があるか
///   - canSave: 保存できるか（変更があり、上限を超えていない）
///   - hasChanges: 編集前から変わっているか。変わっていれば下へのスワイプで閉じられない
///   - showsUpgradeGuide: 無料プランで上限を超えているか
func memoEditActions(
    hasItems: Bool = false,
    canSave: Bool = false,
    hasChanges: Bool = false,
    showsUpgradeGuide: Bool = false
) -> [ActionDescriptor] {
    var actions = [
        ActionDescriptor(name: "inputText", summary: "テキストを入力する（入力欄の内容を置き換える）", arguments: ["text"]),
        ActionDescriptor(name: "addItem", summary: "「項目を追加」を押す（空の項目を末尾に足す）"),
    ]
    if hasItems {
        actions += [
            ActionDescriptor(name: "editItem", summary: "チェックリストの項目名を入力する", arguments: ["id", "title"]),
            ActionDescriptor(name: "removeItem", summary: "チェックリストの項目を削除する", arguments: ["id"]),
        ]
    }
    if showsUpgradeGuide {
        actions.append(ActionDescriptor(name: "showPremium", summary: "上限の案内で「プレミアムプランを見る」を押す"))
    }
    if canSave {
        actions.append(ActionDescriptor(name: "save", summary: "保存ボタンを押す"))
    }
    actions.append(ActionDescriptor(name: "close", summary: "閉じるボタンを押す（変更があれば破棄の確認を出す）"))
    if !hasChanges {
        actions.append(ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"))
    }
    return actions
}

/// メモの編集シートで、破棄の確認を出しているときに実行できる操作
let discardConfirmActions = [
    ActionDescriptor(name: "confirmDiscard", summary: "破棄の確認で「破棄する」を押す"),
    ActionDescriptor(name: "cancelDiscard", summary: "破棄の確認を、破棄せずに閉じる"),
]

// swift-tools-version: 6.2

import PackageDescription

// MARK: - Package

// AIエージェントがシミュレーターを起動せずにアプリの振る舞いを確かめるための道具を置く。
// HometeAppCoreのViewModelの状態と操作をJSONで公開し、CLIと行動テストから同じ入口で動かす（doc/adr/0072）。
// CLIと行動テストはホスト（macOS・Linux）で動かす。UIPackageには依存せず、InfraPackageは端末内の保存先（HometePersistence）と
// エミュレーターのREST APIの道具（HometeEmulatorSupport）だけを使う（doc/adr/0080・0081）。
// エミュレーター版の行動テストはiOSシミュレーターのホストアプリ（hometeEmulator.xcodeproj）でも動かすので、iOS向けにもビルドできるようにする。
// Firebase SDKを使うエミュレーターの部分（HometeScenarioEmulator）はLinuxではビルドしない（doc/adr/0081）
let package = Package(
    name: "AgentToolsPackage",
    platforms: [.iOS(.v17), .macOS(.v26)],
    products: [
        .library(name: "HometeIntrospection", targets: ["HometeIntrospection"]),
        .library(name: "HometeScenarioSupport", targets: ["HometeScenarioSupport"]),
        .executable(name: "homete-cli", targets: ["HometeCLI"]),
    ] + emulatorProducts(),
    dependencies: [
        .package(path: "../ProjectTools"),
        .package(path: "../LocalPackage"),
        .package(path: "../InfraPackage"),
    ] + keychainShimPackage(),
    targets: [
        // 今の画面・状態・実行できる操作をJSONにし、JSONの操作をViewModelのActionへ渡す。
        // 業務ロジックや画面の分岐はここに書かず、ViewModelに任せる
        .target(
            name: "HometeIntrospection",
            dependencies: [
                localPackage("HometeAppCore"),
                localPackage("HometeDomain"),
            ],
            plugins: lintPlugins()
        ),
        // シナリオごとに独立した保存先を作る。端末内の保存は本物（HometePersistence）を使い、
        // Firestoreなどはfixtureにして、成功・失敗を外部依存の境界で制御する。
        // エミュレーターで動かすときのシードも、同じシナリオの定義から作る（HometeEmulatorSupport、ADR-0081）
        .target(
            name: "HometeScenarioSupport",
            dependencies: [
                "HometeIntrospection",
                infraPackage("HometePersistence"),
                infraPackage("HometeEmulatorSupport"),
                localPackage("HometeAppCore"),
                localPackage("HometeDomain"),
            ],
            plugins: lintPlugins()
        ),
        // 標準入力の1行ごとのコマンドを受け、標準出力へJSONを1行ずつ返す。診断は標準エラー出力へ出す
        .executableTarget(
            name: "HometeCLI",
            dependencies: [
                "HometeIntrospection",
                "HometeScenarioSupport",
            ] + macOSEmulatorDependencies(),
            plugins: lintPlugins()
        ),
        // Introspection・ViewModelを通した行動テストと、CLIのプロセスのJSONの入出力のテスト
        .testTarget(
            name: "HometeBehaviorTests",
            dependencies: [
                "HometeIntrospection",
                "HometeScenarioSupport",
                localPackage("HometeAppCore"),
                localPackage("HometeDomain"),
                infraPackage("HometePersistence"),
                infraPackage("HometeEmulatorSupport"),
                // CLIのプロセスを起動するテストのため、実行ファイルを先にビルドさせる
                "HometeCLI",
            ] + macOSEmulatorDependencies(),
            swiftSettings: macOSEmulatorTestSettings(),
            plugins: lintPlugins()
        ),
    ] + emulatorTargets()
)

// MARK: - エミュレーター（Firebase SDK）

// シナリオをFirebase Emulator Suiteに向けて始める部分。Firebase SDKはLinuxでビルドできず、
// `.when(platforms:)`では依存の解決から外れないため、Linuxではプロダクトもターゲットも書かない（doc/adr/0080・0081）
func emulatorProducts() -> [Product] {
    #if os(Linux)
    []
    #else
    [.library(name: "HometeScenarioEmulator", targets: ["HometeScenarioEmulator"])]
    #endif
}

func emulatorTargets() -> [Target] {
    #if os(Linux)
    []
    #else
    [
        .target(
            name: "HometeScenarioEmulator",
            dependencies: [
                "HometeScenarioSupport",
                infraPackage("HometeEmulatorClients"),
                localPackage("HometeDomain"),
            ],
            plugins: lintPlugins()
        ),
    ]
    #endif
}

// MARK: - macOSでエミュレーターに向ける（CLI・swift test）

/// FirebaseAuthのKeychainをプロセスの中のメモリに置き換えるCのライブラリ（KeychainShim、doc/adr/0081）。
/// 署名していないmacOSのプロセスでは、FirebaseAuthのKeychainへの保存が-34018で失敗するため。
/// dyldのinterposeは起動時に読み込まれる動的ライブラリでしか効かないので、別のパッケージの`.dynamic`のプロダクトにしている。
/// LinuxにはSecurityもFirebase SDKも無いので、パッケージごと書かない
func keychainShimPackage() -> [Package.Dependency] {
    #if os(Linux)
    []
    #else
    [.package(path: "KeychainShim")]
    #endif
}

/// CLIと行動テストをmacOSでエミュレーターに向けるための依存。iOS（シミュレーターのホストアプリ）は自分のKeychainで動くので要らない
///
/// CLIの実行ファイルは差し替えをリンクするだけで効く。テストバンドルは起動の後に読み込まれるので、リンクしても効かず、
/// `make test-behavior BACKEND=emulator`が`DYLD_INSERT_LIBRARIES`で読み込ませる
func macOSEmulatorDependencies() -> [Target.Dependency] {
    #if os(Linux)
    []
    #else
    [
        .target(name: "HometeScenarioEmulator", condition: .when(platforms: [.macOS])),
        .product(name: "HometeKeychainShim", package: "KeychainShim", condition: .when(platforms: [.macOS])),
    ]
    #endif
}

/// 行動テストのエミュレーター版（`HOMETE_EMULATOR_TESTS`）を、macOSの`swift test`でもビルドする。
/// iOSシミュレーターのホストアプリ（hometeEmulator.xcodeproj）は、同じ名前の条件を自分で定義している
func macOSEmulatorTestSettings() -> [SwiftSetting] {
    #if os(Linux)
    []
    #else
    [.define("HOMETE_EMULATOR_TESTS", .when(platforms: [.macOS]))]
    #endif
}

// MARK: - Helpers

/// SwiftLintのプラグイン。SwiftLintのartifactbundleはLinux向けがx86_64しか無いため、arm64のLinux（Apple SiliconのDockerなど）では外す。
/// lintはmacOSのビルドで流れる
func lintPlugins() -> [Target.PluginUsage] {
    #if os(Linux) && arch(arm64)
    []
    #else
    [.plugin(name: "SwiftLintPlugin", package: "ProjectTools")]
    #endif
}

func localPackage(_ name: String) -> Target.Dependency {
    .product(name: name, package: "LocalPackage")
}

func infraPackage(_ name: String) -> Target.Dependency {
    .product(name: name, package: "InfraPackage")
}

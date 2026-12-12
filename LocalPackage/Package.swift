// swift-tools-version: 6.2

import PackageDescription

// MARK: - Package

// SwiftUI・UIKitで描くモジュールはUIPackageに置き、ここにはSwiftUIに依存しないモジュールとユニットテストだけを置く。
// CLI・行動テスト（AgentToolsPackage）からも使うため、AppleのUIフレームワークはimportしない（doc/adr/0071）
let package = Package(
    name: "LocalPackage",
    defaultLocalization: "ja",
    platforms: [.iOS(.v17), .macOS(.v26)],
    products: [
        lib("HometeModel"),
        lib("HometeDomain"),
        lib("HometeAppCore"),
    ] + appleOnlyProducts(),
    dependencies: [
        .package(path: "../ProjectTools"),
    ],
    targets: [

        // MARK: Core Targets

        // UIが使う値型のドメインモデル。Store・UseCase・Clientは置かない（doc/adr/0063）
        .target(
            name: "HometeModel",
            resources: [localizableStrings()],
            plugins: lintPlugins()
        ),
        .target(
            name: "HometeDomain",
            dependencies: ["HometeModel"],
            resources: [localizableStrings()],
            plugins: lintPlugins()
        ),
        // 画面単位の状態と操作（Feature固有のStore・ViewModel）。iOSのUIとCLI・行動テストが同じものを使う（doc/adr/0072）
        .target(
            name: "HometeAppCore",
            dependencies: ["HometeDomain"],
            plugins: lintPlugins()
        ),

        // MARK: Test Targets

        .testTarget(
            name: "HometeModelTests",
            dependencies: ["HometeModel"],
            plugins: lintPlugins()
        ),
        .testTarget(
            name: "HometeAppCoreTests",
            dependencies: ["HometeAppCore"],
            plugins: lintPlugins()
        ),
        .testTarget(
            name: "HometeDomainTests",
            dependencies: ["HometeDomain"],
            plugins: lintPlugins()
        ),
    ] + appleOnlyTargets()
)

// MARK: - Appleのプラットフォームだけのモジュール

// UserNotifications・ActivityKit・AppIntentsを使うため、Linux（CIの行動テスト）ではビルドしない（doc/adr/0080）。
// CLI・行動テストはHometeModel・HometeDomain・HometeAppCoreだけを使う
func appleOnlyProducts() -> [Product] {
    #if os(Linux)
    []
    #else
    [
        lib("HometeLocalNotification"),
        lib("HometeLiveActivity"),
        lib("HometeAppIntents"),
    ]
    #endif
}

func appleOnlyTargets() -> [Target] {
    #if os(Linux)
    []
    #else
    [
        // Notification Service Extensionからも使うため、Firebaseなど重い依存を持たせない
        .target(
            name: "HometeLocalNotification",
            dependencies: ["HometeDomain"],
            plugins: lintPlugins()
        ),
        // アプリ本体とWidget Extensionで共有するLive Activityの型。拡張からも使うため、Firebaseなど重い依存を持たせない。
        // ActivityKitはmacOSでもimportできるが`ActivityAttributes`が使えないため、中身は`#if os(iOS)`で囲む
        .target(
            name: "HometeLiveActivity",
            dependencies: ["HometeDomain"],
            plugins: lintPlugins()
        ),
        // Siri・Spotlight・ショートカットAppから実行するApp Intent。Firebaseの実装はアプリから受け取るため、
        // HometeInfrastructureに依存させない。結果をSwiftUIで描くIntentはUIPackageのHometeAppIntentsUIに置く
        .target(
            name: "HometeAppIntents",
            dependencies: ["HometeDomain", "HometeAppCore"],
            resources: [localizableStrings()],
            plugins: lintPlugins()
        ),

        // MARK: Test Targets

        .testTarget(
            name: "HometeAppIntentsTests",
            dependencies: ["HometeAppIntents"],
            plugins: lintPlugins()
        ),
    ]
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

/// 画面に出す文言のString Catalog。キーは日本語の文言そのもので、英語などの訳はXcodeの「Generate Translation」で入れる
func localizableStrings() -> Resource {
    .process("Localizable.xcstrings")
}

func lib(_ name: String) -> Product {
    .library(name: name, targets: [name])
}

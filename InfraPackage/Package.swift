// swift-tools-version: 6.2

import PackageDescription

// MARK: - Package

// Firebase・AdMob・RevenueCat・GRDBなど重い外部依存を持つモジュールだけを置く。
// LocalPackageのユニットテストがこれらを解決・ビルドしなくて済むよう、パッケージを分けている（ADR-0046）
#if os(Linux)
// Linux（CLI・行動テストのCI）では端末内の保存先と、エミュレーターのREST APIの道具だけを使う。Firebase・広告・RevenueCat・UIPackageはLinuxでビルドできず、
// `.when(platforms:)`では依存の解決から外れないため、`.package`もターゲットも書かない（ADR-0080）
let package = Package(
    name: "InfraPackage",
    products: [
        lib("HometePersistence"),
        lib("HometeEmulatorSupport")
    ],
    dependencies: [
        .package(path: "../ProjectTools"),
        .package(path: "../LocalPackage"),
        grdbPackage()
    ],
    targets: persistenceTargets() + emulatorSupportTargets()
)
#else
let package = Package(
    name: "InfraPackage",
    defaultLocalization: "ja",
    platforms: [.iOS(.v17), .macOS(.v26)],
    products: [
        lib("HometePersistence"),
        lib("HometeEmulatorSupport"),
        lib("HometeFirebaseClients"),
        lib("HometeEmulatorClients"),
        lib("HometeInfrastructure"),
        lib("AppRoot")
    ],
    dependencies: [
        .package(path: "../ProjectTools"),
        .package(path: "../LocalPackage"),
        .package(path: "../UIPackage"),
        .package(url: "https://github.com/firebase/firebase-ios-sdk", from: "13.0.1"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git", from: "13.3.0"),
        .package(
            url: "https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git",
            from: "3.0.0"
        ),
        .package(url: "https://github.com/RevenueCat/purchases-ios-spm.git", from: "5.81.2"),
        grdbPackage(),
    ],
    targets: persistenceTargets() + emulatorSupportTargets() + [
        // Firestore・Functions（とAuth）を使うClientの実装。AppRootを通さず、CLI・行動テストからエミュレーターに向けて使えるよう、
        // 広告・RevenueCat・UIPackageに依存させない（ADR-0081）
        .target(
            name: "HometeFirebaseClients",
            dependencies: [
                localPackage("HometeDomain"),
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFunctions", package: "firebase-ios-sdk")
            ],
            plugins: lintPlugins()
        ),
        // HometeFirebaseClientsのClientを、Firebase Emulator Suiteに向けて使うための構成（`demo-homete`・App Check・サインイン・
        // 反映の待ち方）。iOSシミュレーターの行動テストとmacOSのCLIから使う。アプリ本体からは使わない（ADR-0081）
        .target(
            name: "HometeEmulatorClients",
            dependencies: [
                "HometeEmulatorSupport",
                "HometeFirebaseClients",
                localPackage("HometeDomain"),
                .product(name: "FirebaseAppCheck", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFunctions", package: "firebase-ios-sdk")
            ],
            plugins: lintPlugins()
        ),
        // HometeFirebaseClientsのClientを、Firebase Emulator Suiteに向けて本物のSDK・ルール・Functionsで確かめる。
        // macOSの`make test-emulator-clients`だけで流し、CIには載せない（ADR-0081）
        .testTarget(
            name: "HometeFirebaseClientsTests",
            dependencies: [
                "HometeEmulatorClients",
                "HometeEmulatorSupport",
                "HometeFirebaseClients",
                localPackage("HometeDomain"),
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFunctions", package: "firebase-ios-sdk")
            ],
            plugins: lintPlugins()
        ),
        .target(
            name: "HometeInfrastructure",
            dependencies: [
                .product(name: "HometeDomain", package: "LocalPackage"),
                .product(name: "FirebaseAppCheck", package: "firebase-ios-sdk"),
                .product(name: "FirebaseMessaging", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAnalytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseCrashlytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseRemoteConfig", package: "firebase-ios-sdk"),
                .product(name: "FirebaseStorage", package: "firebase-ios-sdk"),
                .product(name: "GoogleMobileAds", package: "swift-package-manager-google-mobile-ads", condition: .when(platforms: [.iOS])),
                .product(
                    name: "GoogleUserMessagingPlatform",
                    package: "swift-package-manager-google-user-messaging-platform",
                    condition: .when(platforms: [.iOS])
                ),
                .product(name: "RevenueCat", package: "purchases-ios-spm", condition: .when(platforms: [.iOS]))
            ],
            resources: [localizableStrings()],
            plugins: lintPlugins()
        ),
        .target(
            name: "AppRoot",
            dependencies: [
                "HometeFirebaseClients",
                "HometeInfrastructure",
                "HometePersistence",
                localPackage("HometeDomain"),
                localPackage("HometeAppCore"),
                uiPackage("HometeDomainUI"),
                uiPackage("HometeUI"),
                uiPackage("AuthFeature"),
                uiPackage("SettingFeature"),
                uiPackage("HomeFeature"),
                uiPackage("HomeFeatureUI"),
                uiPackage("CohabitantRegistrationFeature"),
                uiPackage("HouseworkFeature"),
                uiPackage("HouseworkFeatureUI"),
                uiPackage("HouseworkTemplateFeature"),
                uiPackage("ContributionFeature"),
                uiPackage("FrequentHouseworkFeature"),
                uiPackage("PaywallFeature"),
                localPackage("HometeLocalNotification"),
                localPackage("HometeLiveActivity"),
                localPackage("HometeAppIntents"),
                uiPackage("HometeAppIntentsUI")
            ],
            resources: [localizableStrings()],
            plugins: lintPlugins()
        )
    ]
)

#endif

// MARK: - 端末内の保存先（iOS・macOS・Linuxで共通）

func grdbPackage() -> Package.Dependency {
    .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0")
}

/// 端末内の保存先（GRDB・UserDefaults）。Firebaseなどに依存させず、CLI・行動テストからも本物を使えるようにする（ADR-0080）
func persistenceTargets() -> [Target] {
    [
        .target(
            name: "HometePersistence",
            dependencies: [
                localPackage("HometeDomain"),
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            plugins: lintPlugins()
        ),
        .testTarget(
            name: "HometePersistenceTests",
            dependencies: [
                "HometePersistence",
                localPackage("HometeDomain")
            ],
            plugins: lintPlugins()
        )
    ]
}

// MARK: - エミュレーターのREST API（iOS・macOS・Linuxで共通）

/// Firebase Emulator Suiteのシード・消去（REST API）と、Codable → Firestoreの値の変換。
/// Firebase SDKに依存させず、Linuxでもビルドしてテストできるようにする（ADR-0081）
func emulatorSupportTargets() -> [Target] {
    [
        .target(
            name: "HometeEmulatorSupport",
            plugins: lintPlugins()
        ),
        .testTarget(
            name: "HometeEmulatorSupportTests",
            dependencies: ["HometeEmulatorSupport"],
            plugins: lintPlugins()
        )
    ]
}

// MARK: - Helpers

/// SwiftLintのartifactbundleはLinux向けがx86_64だけなので、arm64のLinux（手元のDocker）では外す
func lintPlugins() -> [Target.PluginUsage] {
    #if os(Linux) && arch(arm64)
    []
    #else
    [.plugin(name: "SwiftLintPlugin", package: "ProjectTools")]
    #endif
}

func uiPackage(_ name: String) -> Target.Dependency {
    .product(name: name, package: "UIPackage")
}

func localPackage(_ name: String) -> Target.Dependency {
    .product(name: name, package: "LocalPackage")
}

/// 画面に出す文言のString Catalog。キーは日本語の文言そのもので、英語などの訳はXcodeの「Generate Translation」で入れる
func localizableStrings() -> Resource {
    .process("Localizable.xcstrings")
}

func lib(_ name: String) -> Product {
    .library(name: name, targets: [name])
}

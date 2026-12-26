// swift-tools-version: 6.2

import PackageDescription

/// CLI（homete-cli）と`swift test`でFirebase Emulator Suiteに向けるとき、FirebaseAuth・App Checkが使うKeychainを
/// プロセスの中のメモリに置き換える（doc/adr/0081）。
///
/// 署名していないmacOSのプロセスでは、FirebaseAuthのKeychainへの保存が-34018で失敗するため、
/// `SecItemAdd`・`SecItemCopyMatching`・`SecItemUpdate`・`SecItemDelete`を、汎用パスワードの項目だけ差し替える。
/// 差し替えはdyldのinterpose（`__DATA,__interpose`）で、起動時に読み込まれる動的ライブラリにあるときだけ効く。
/// 実行ファイルに静的にリンクすると効かないので、別のパッケージにして`.dynamic`のプロダクトにしている。
/// macOSの開発用の道具からだけ使う。アプリ・iOS・Linuxには入れない
let package = Package(
    name: "KeychainShim",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "HometeKeychainShim", type: .dynamic, targets: ["HometeKeychainShim"]),
    ],
    targets: [
        .target(
            name: "HometeKeychainShim",
            linkerSettings: [.linkedFramework("Security"), .linkedFramework("CoreFoundation")]
        ),
        // 差し替え後の関数を直接呼んで、SecItem*の意味どおりにメモリへ保存するかを確かめる。
        // テストバンドルは起動の後に読み込まれるので、ここではinterposeは効かない
        .testTarget(
            name: "HometeKeychainShimTests",
            dependencies: ["HometeKeychainShim"]
        ),
    ]
)

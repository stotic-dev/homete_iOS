//
//  HometeEmulatorHostApp.swift
//  hometeEmulatorHost
//

import SwiftUI

/// Firebase Emulator Suiteに向けた行動テスト専用のホストアプリ（ADR-0081）
///
/// FirebaseAuthはサインインをKeychainに保存するので、ホストアプリのないテストでは`-34018`で失敗する。
/// テストをこのアプリのプロセスの中で動かして、アプリと同じKeychainの経路を通す。
/// アプリ自体は何もせず、Firebaseの構成もテスト側（`EmulatorFirebase.configure`）で行う。
@main
struct HometeEmulatorHostApp: App {

    var body: some Scene {
        WindowGroup {
            Text("hometeEmulatorHost")
        }
    }

}

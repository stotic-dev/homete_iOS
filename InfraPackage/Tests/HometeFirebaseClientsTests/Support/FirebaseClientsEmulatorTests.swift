//
//  FirebaseClientsEmulatorTests.swift
//  InfraPackage
//

import Foundation
import Testing

/// エミュレーターに向けて、HometeFirebaseClientsのClientを確かめるテストの親（ADR-0081）
///
/// Clientごとのテストは、この中にSuiteとして入れる。
/// - `make test-emulator-clients`がエミュレーターのホストを渡したときだけ流す。CIでは流さない
/// - FirebaseAuthのサインイン中のユーザーと`FirestoreService.shared`はプロセスに1つなので、全部を1件ずつ流す
/// - データはテストごとの名前空間（`EmulatorTestGroup`）で分けるので、エミュレーターの中身は消さない
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FIRESTORE_EMULATOR_HOST"] != nil), .serialized)
@MainActor
enum FirebaseClientsEmulatorTests {}

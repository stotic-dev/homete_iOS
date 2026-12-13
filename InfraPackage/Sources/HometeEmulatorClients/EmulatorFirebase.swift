//
//  EmulatorFirebase.swift
//  InfraPackage
//

import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import HometeDomain
import HometeEmulatorSupport
import HometeFirebaseClients

/// Firebase Emulator Suiteに向けたFirebase（ADR-0081）
///
/// `demo-homete`の`FirebaseApp`を作り、Auth・Firestore・Functionsをエミュレーターへ向ける。
/// `HometeFirebaseClients`の本物のClient（`liveValue`）は、これを構成した後に使う。
/// iOSシミュレーターの行動テスト（ホストアプリ）とmacOSのCLIの両方から使う。
@MainActor
public final class EmulatorFirebase {

    /// 向いているエミュレーター
    public let environment: EmulatorEnvironment

    private init(environment: EmulatorEnvironment) {
        self.environment = environment
    }

    /// エミュレーターに向けて`FirebaseApp`を構成する
    ///
    /// Firebaseはプロセスで1回しか構成できないので、2回目からは最初に作ったものを返す。
    /// - Precondition: 本物の`FirebaseApp`（`GoogleService-Info.plist`）をまだ構成していないこと。
    ///   2回目の呼び出しでは、最初と同じ向き先を渡すこと
    public static func configure(environment: EmulatorEnvironment = .current) -> EmulatorFirebase {
        if let configured {
            precondition(configured.environment == environment, "エミュレーターの向き先は、プロセスの途中で変えられない")
            return configured
        }
        precondition(FirebaseApp.app() == nil, "本物のFirebaseAppを構成した後には、エミュレーターに向けられない")

        // App Checkのプロバイダは`FirebaseApp.configure`の前に設定する。後からでは付かない
        AppCheck.setAppCheckProviderFactory(EmulatorAppCheckProviderFactory())
        FirebaseApp.configure(options: makeOptions(projectId: environment.projectId))

        let auth = EmulatorHost(environment.authHost)
        Auth.auth().useEmulator(withHost: auth.host, port: auth.port)

        let firestoreHost = EmulatorHost(environment.firestoreHost)
        let settings = Firestore.firestore().settings
        settings.host = firestoreHost.description
        settings.isSSLEnabled = false
        // 端末に残ると、前に流したシナリオのドキュメントが混ざる。シナリオごとにエミュレーターを消すので、メモリにだけ持つ
        settings.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = settings

        let functions = EmulatorHost(environment.functionsHost)
        Functions.functions(region: FunctionsRegion.homete).useEmulator(withHost: functions.host, port: functions.port)

        let firebase = EmulatorFirebase(environment: environment)
        configured = firebase
        return firebase
    }

    /// Authのエミュレーターのユーザーとしてサインインする
    ///
    /// 署名の無いカスタムトークン（`AuthEmulator.unsignedCustomToken`）を使う。ユーザーは先に`AuthEmulator`で作っておく。
    /// すでに別のユーザーでサインインしていれば、サインアウトしてから入る
    public func signIn(uid: String) async throws {
        if Auth.auth().currentUser != nil {
            try Auth.auth().signOut()
        }
        let token = AuthEmulator.unsignedCustomToken(uid: uid, issuedAt: .now)
        _ = try await Auth.auth().signIn(withCustomToken: token)
    }

    /// サインインしているユーザーのuid
    public var currentUserId: String? {
        Auth.auth().currentUser?.uid
    }

    /// エミュレーターに向けた`HouseworkClient`
    public var houseworkClient: HouseworkClient {
        .liveValue
    }

    /// エミュレーターに向けた`HouseworkCommandClient`
    public var houseworkCommandClient: HouseworkCommandClient {
        .liveValue
    }

    /// サーバー（エミュレーター）に保存されている、グループの家事
    ///
    /// 端末内のキャッシュを通さずに読む。書き込みや関数の結果がサーバーに届いたかを確かめるときに使う
    public func houseworkItems(cohabitantId: String) async throws -> [HouseworkItem] {
        try await Firestore.firestore()
            .houseworkListRef(id: cohabitantId)
            .getDocuments(source: .server)
            .documents
            .map { try $0.data(as: HouseworkItem.self) }
    }

}

private extension EmulatorFirebase {

    static var configured: EmulatorFirebase?

    /// エミュレーターにだけ通じる`FirebaseOptions`。値は本物のプロジェクトにつながらない形だけのもの
    static func makeOptions(projectId: String) -> FirebaseOptions {
        let options = FirebaseOptions(googleAppID: "1:123456789:ios:0123456789abcdef", gcmSenderID: "123456789")
        options.projectID = projectId
        // Authは空のキーを受け付けないので、形だけのキーを入れる。エミュレーターは中身を見ない
        options.apiKey = "AIzaFakeKeyForEmulatorOnly000000000000"
        return options
    }

}

/// エミュレーターの`ホスト:ポート`
struct EmulatorHost: CustomStringConvertible {

    let host: String
    let port: Int

    /// - Precondition: `ホスト:ポート`の形であること（`EmulatorEnvironment`の既定値と同じ形）
    init(_ hostAndPort: String) {
        guard let separator = hostAndPort.lastIndex(of: ":"),
              let port = Int(hostAndPort[hostAndPort.index(after: separator)...]) else {
            preconditionFailure("エミュレーターのホストは`ホスト:ポート`で渡す: \(hostAndPort)")
        }
        host = String(hostAndPort[..<separator])
        self.port = port
    }

    var description: String {
        "\(host):\(port)"
    }

}

//
//  CohabitantRegistrationSessionLoader.swift
//  LocalPackage
//

import HometeDomain
import HometeDomainUI
import SwiftUI

/// 張ったセッションで`CohabitantRegistrationStore`を1つだけ作るView
/// - Note: Storeの生成手順はEnvironmentから受け取るため、表示したときに作る
struct CohabitantRegistrationSessionLoader: View {

    @Environment(\.cohabitantRegistrationStoreFactory) var storeFactory

    @State var store: CohabitantRegistrationStore?

    let connection: any P2PSessionConnection

    var body: some View {
        ZStack {
            if let store {
                CohabitantRegistrationSession(store: store, connection: connection)
            }
        }
        .onAppear {
            makeStoreIfNeeded()
        }
    }

}

private extension CohabitantRegistrationSessionLoader {

    func makeStoreIfNeeded() {
        guard store == nil else { return }
        store = storeFactory.make(connection.myPeerID, P2PRegistrationMessageSender(connection: connection))
    }

}

/// `CohabitantRegistrationStore`の生成方法
/// - Note: セッションを張るまで生成できないため、依存を束ねた生成手順だけを上位から渡す。
///         デバッグ画面はここを差し替えてグループへの参加を止める
struct CohabitantRegistrationStoreFactory {

    let make: @MainActor (
        _ myPeerID: CohabitantRegistrationPeerID,
        _ messageSender: any CohabitantRegistrationMessageSender
    ) -> CohabitantRegistrationStore

}

extension EnvironmentValues {

    @Entry var cohabitantRegistrationStoreFactory = CohabitantRegistrationStoreFactory { myPeerID, messageSender in
        CohabitantRegistrationStore(myPeerID: myPeerID, messageSender: messageSender)
    }

}

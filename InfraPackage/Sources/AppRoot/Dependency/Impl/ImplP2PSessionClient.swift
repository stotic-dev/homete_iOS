//
//  ImplP2PSessionClient.swift
//

import Foundation
import HometeDomain
import HometeInfrastructure

extension P2PSessionClient {

    static let liveValue = P2PSessionClient { userName in
        MultipeerP2PSessionConnection(userName: userName, userDefaults: .standard)
    }

}

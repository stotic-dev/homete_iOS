//
//  P2PEnvironments.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/30.
//

import HometeDomain
import SwiftUI

extension EnvironmentValues {

    @Entry var connectedPeers: Set<CohabitantRegistrationPeerID> = []
    @Entry var p2pSessionReceiveData: P2PSessionReceiveData?

}

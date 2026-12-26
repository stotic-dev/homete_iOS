//
//  P2PSessionReceiveData.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/27.
//

import Foundation
import HometeDomain

struct P2PSessionReceiveData: Equatable, Identifiable {

    let id: UUID
    let sender: CohabitantRegistrationPeerID
    let body: Data

}

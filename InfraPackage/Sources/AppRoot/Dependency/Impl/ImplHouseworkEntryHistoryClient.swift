//
//  ImplHouseworkEntryHistoryClient.swift
//  LocalPackage
//

import HometeDomain
import HometeDomainUI
import HometePersistence

extension HouseworkEntryHistoryClient {

    static let liveValue = HouseworkEntryHistoryClient(
        fetch: {
            try await HouseworkEntryHistoryService.fetch()
        },
        save: { list in
            try await HouseworkEntryHistoryService.save(list)
        }
    )

}

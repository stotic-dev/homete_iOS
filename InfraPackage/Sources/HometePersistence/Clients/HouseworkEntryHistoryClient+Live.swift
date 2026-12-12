//
//  HouseworkEntryHistoryClient+Live.swift
//  InfraPackage
//

import HometeDomain

public extension HouseworkEntryHistoryClient {

    static let liveValue = HouseworkEntryHistoryClient(
        fetch: {
            try await HouseworkEntryHistoryService.fetch()
        },
        save: { list in
            try await HouseworkEntryHistoryService.save(list)
        }
    )

}

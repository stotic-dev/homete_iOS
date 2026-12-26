//
//  ThanksWrite.swift
//  LocalPackage
//

/// ありがとうの書き込み（`HouseworkCommandClient.sendThanks`）の呼び出し
struct ThanksWrite: Equatable {

    let houseworkIds: [String]
    let comment: String?
    let cohabitantId: String

}

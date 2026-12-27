//
//  ImplHouseworkCommandClient.swift
//

import FirebaseFunctions
import Foundation
import HometeDomain

public extension HouseworkCommandClient {

    /// homete_backendの「家事の状態を変える操作」の関数を呼ぶ（リクエストの形はhomete_backendの`docs/api.md`）
    static let liveValue = HouseworkCommandClient { commands, cohabitantId in
        let response = try await call("completehouseworks", parameters: [
            "cohabitantId": cohabitantId,
            "items": commands.map(\.parameters),
        ])
        return try makeCompletionResults(from: response, houseworkIds: commands.map(\.item.id))
    } sendThanks: { houseworkIds, comment, cohabitantId in
        let response = try await call("sendhouseworkthanks", parameters: [
            "cohabitantId": cohabitantId,
            "items": houseworkIds.map { houseworkId in
                var item: [String: Any] = ["houseworkId": houseworkId]
                if let comment {
                    item["comment"] = comment
                }
                return item
            },
        ])
        return try makeThanksResults(from: response, houseworkIds: houseworkIds)
    } redo: { houseworkId, cohabitantId in
        try await call("redohousework", parameters: ["cohabitantId": cohabitantId, "houseworkId": houseworkId])
    } addHelpers: { houseworkId, executors, cohabitantId in
        let response = try await call("addhouseworkhelpers", parameters: [
            "cohabitantId": cohabitantId,
            "houseworkId": houseworkId,
            "executors": executors.map(\.parameters),
        ])
        guard let executors = (response as? [String: Any]).flatMap({ makeExecutors(from: $0["executors"]) }) else {
            throw DomainError.other
        }
        return executors
    } returnToIncomplete: { houseworkIds, cohabitantId in
        try await call("returnhouseworktoincomplete", parameters: [
            "cohabitantId": cohabitantId,
            "items": houseworkIds.map { ["houseworkId": $0] },
        ])
    } skip: { commands, cohabitantId in
        try await call("skiphousework", parameters: [
            "cohabitantId": cohabitantId,
            "items": commands.map(\.parameters),
        ])
    } request: { commands, requesteeId, cohabitantId in
        try await call("requesthouseworks", parameters: [
            "cohabitantId": cohabitantId,
            "items": commands.map(\.parameters),
            "requesteeId": requesteeId,
        ])
    } withdrawRequest: { houseworkIds, cohabitantId in
        try await call("withdrawhouseworkrequests", parameters: [
            "cohabitantId": cohabitantId,
            "items": houseworkIds.map { ["houseworkId": $0] },
        ])
    }

}

private extension HouseworkCommandClient {

    @discardableResult
    static func call(_ name: String, parameters: [String: Any]) async throws -> Any {
        do {
            return try await FunctionsService.call(name, parameters: parameters).data
        } catch {
            throw convert(error)
        }
    }

    /// `completehouseworks`のレスポンスから、家事ごとにサーバーが決めた担当者を取り出す（`houseworkIds`と同じ順）
    static func makeCompletionResults(from data: Any, houseworkIds: [String]) throws -> [HouseworkCompletionResult] {
        guard let response = data as? [String: Any],
              let items = response["items"] as? [[String: Any]] else {
            throw DomainError.other
        }
        let executorsById = Dictionary(
            items.compactMap { item -> (String, [HouseworkExecutor])? in
                guard let houseworkId = item["houseworkId"] as? String,
                      let executors = makeExecutors(from: item["executors"]) else { return nil }
                return (houseworkId, executors)
            },
            uniquingKeysWith: { first, _ in first }
        )
        return try houseworkIds.map { houseworkId in
            guard let executors = executorsById[houseworkId] else { throw DomainError.other }
            return .init(houseworkId: houseworkId, executors: executors)
        }
    }

    /// レスポンスの担当者（`{userId, percentage, point}`の配列）を読む。形が違えば`nil`
    static func makeExecutors(from value: Any?) -> [HouseworkExecutor]? {
        guard let values = value as? [[String: Any]] else { return nil }
        let executors = values.compactMap { value -> HouseworkExecutor? in
            guard let userId = value["userId"] as? String,
                  let percentage = (value["percentage"] as? NSNumber)?.intValue,
                  let point = (value["point"] as? NSNumber)?.intValue else { return nil }
            return .init(userId: userId, percentage: percentage, point: point)
        }
        return executors.count == values.count ? executors : nil
    }

    static func makeThanksResults(from data: Any, houseworkIds: [String]) throws -> [HouseworkThanksCommandResult] {
        guard let response = data as? [String: Any],
              let items = response["items"] as? [[String: Any]] else {
            throw DomainError.other
        }
        let resultsById = Dictionary(
            items.compactMap { item -> (String, HouseworkThanksCommandResult)? in
                guard let houseworkId = item["houseworkId"] as? String,
                      let rawResult = item["result"] as? String,
                      let result = HouseworkThanksCommandResult(rawValue: rawResult) else { return nil }
                return (houseworkId, result)
            },
            uniquingKeysWith: { first, _ in first }
        )
        return try houseworkIds.map { houseworkId in
            guard let result = resultsById[houseworkId] else { throw DomainError.other }
            return result
        }
    }

    /// Functionsのエラーをドメインのエラーに変換する
    ///
    /// サーバーに届かなかったと言い切れるとき（オフライン・接続できない）だけ`DomainError.noNetwork`にして、画面で通信のエラーを出す。
    /// タイムアウトはサーバーで書けている可能性があるため、通信のエラーにはせず元のエラーのまま返す。
    /// 家事の状態が操作の前提と合わないとき（`failed-precondition`）は、`details`の理由のコードで
    /// 「登録済み」と「同居人が先に変更した」に分ける（`DomainError.houseworkPreconditionFailed`）。
    static func convert(_ error: any Error) -> any Error {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return unreachableURLErrorCodes.contains(nsError.code) ? DomainError.noNetwork : error
        }
        guard nsError.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: nsError.code) else { return error }

        switch code {
        case .unavailable:
            return DomainError.noNetwork

        case .failedPrecondition:
            let details = nsError.userInfo[FunctionsErrorDetailsKey] as? [String: Any]
            return DomainError.houseworkPreconditionFailed(
                serverCode: details?[HouseworkErrorCode.serverCodeKey] as? String,
                message: nsError.localizedDescription
            )

        case .unauthenticated:
            return DomainError.failAuth

        default:
            return error
        }
    }

    /// リクエストがサーバーに届いていないと言い切れる`NSURLErrorDomain`のコード（途中で切れた`networkConnectionLost`は届いている可能性があるため含めない）
    static let unreachableURLErrorCodes: Set<Int> = [
        NSURLErrorNotConnectedToInternet,
        NSURLErrorCannotFindHost,
        NSURLErrorCannotConnectToHost,
        NSURLErrorDataNotAllowed,
        NSURLErrorInternationalRoamingOff,
    ]

}

private extension HouseworkCompletionCommand {

    var parameters: [String: Any] {
        var parameters: [String: Any] = [
            "houseworkId": item.id,
            "effort": effort.rawValue,
            "expectedState": expectedState.parameter,
        ]
        // 省くと、サーバーが呼び出した人だけを担当者にして満額を配分する
        if let executors {
            parameters["executors"] = executors.map(\.parameters)
        }
        if !comment.isEmpty {
            parameters["comment"] = comment
        }
        if !isRegistered {
            parameters["housework"] = item.newHouseworkParameters
        }
        return parameters
    }

}

private extension HouseworkSkipCommand {

    var parameters: [String: Any] {
        var parameters: [String: Any] = [
            "houseworkId": item.id,
            "expectedState": expectedState.parameter,
        ]
        if !isRegistered {
            parameters["housework"] = item.newHouseworkParameters
        }
        return parameters
    }

}

private extension HouseworkRequestCommand {

    var parameters: [String: Any] {
        var parameters: [String: Any] = ["houseworkId": item.id]
        if !isRegistered {
            parameters["housework"] = item.newHouseworkParameters
        }
        return parameters
    }

}

private extension HouseworkState {

    /// `expectedState`に送る値
    var parameter: String {
        switch self {
        case .incomplete:
            "incomplete"

        case .completed:
            "completed"

        case .notTodo:
            "notTodo"
        }
    }

}

private extension HouseworkExecutorShare {

    /// `point`は送らず、サーバーに計算させる
    var parameters: [String: Any] {
        ["userId": userId, "percentage": percentage]
    }

}

private extension HouseworkItem {

    /// まだドキュメントの無い家事の内容（`NewHousework`）
    var newHouseworkParameters: [String: Any] {
        var parameters: [String: Any] = [
            // UNIX時間（秒）。Firestoreに書いている値（その日の0:00）をそのまま送る
            "indexedDate": indexedDate.value.timeIntervalSince1970,
            "title": title,
            "point": point,
        ]
        if let templateHouseworkItemId {
            parameters["templateHouseworkItemId"] = templateHouseworkItemId.id
        }
        if let memo {
            parameters["memo"] = [
                "text": memo.text,
                "checklist": memo.checklist.map { ["id": $0.id, "title": $0.title, "isChecked": $0.isChecked] },
            ]
        }
        return parameters
    }

}

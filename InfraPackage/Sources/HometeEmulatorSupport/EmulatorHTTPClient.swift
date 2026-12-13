//
//  EmulatorHTTPClient.swift
//  InfraPackage
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// エミュレーターのREST APIの呼び出しに失敗した
public enum EmulatorRequestError: Error, Equatable {

    /// 2xx以外が返った
    case unexpectedStatus(code: Int, body: String)
    /// HTTPの応答ではなかった
    case invalidResponse

}

/// エミュレーターのREST APIを呼ぶ
///
/// 管理者として呼ぶ（`Authorization: Bearer owner`）。Firestoreはセキュリティルールを飛ばし、Authはuidを指定してユーザーを作れる。
struct EmulatorHTTPClient {

    enum Method: String {

        case get = "GET"
        case post = "POST"
        case delete = "DELETE"

    }

    let session: URLSession

    /// - Parameters:
    ///   - body: JSONの本文
    ///   - allowedStatusCodes: 2xxのほかに、エラーにしないステータスコード
    /// - Returns: 応答の本文と、HTTPのステータスコード
    func send(
        _ method: Method,
        _ url: URL,
        json body: Data? = nil,
        allowedStatusCodes: Set<Int> = []
    ) async throws -> (data: Data, statusCode: Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        let (data, response) = try await data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw EmulatorRequestError.invalidResponse
        }
        guard (200 ..< 300).contains(response.statusCode) || allowedStatusCodes.contains(response.statusCode) else {
            throw EmulatorRequestError.unexpectedStatus(
                code: response.statusCode,
                body: String(bytes: data, encoding: .utf8) ?? ""
            )
        }
        return (data, response.statusCode)
    }

}

extension EmulatorHTTPClient {

    /// `ホスト:ポート`とパスからURLを作る。パスには日本語などが入りうるので、URLComponentsでエンコードする
    static func url(host: String, path: String, query: [URLQueryItem] = []) -> URL {
        var components = URLComponents()
        components.scheme = "http"
        let parts = host.split(separator: ":", maxSplits: 1).map(String.init)
        components.host = parts.first
        components.port = parts.count == 2 ? Int(parts[1]) : nil
        components.path = "/" + path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else {
            preconditionFailure("エミュレーターのURLを作れない: \(host)/\(path)")
        }
        return url
    }

}

private extension EmulatorHTTPClient {

    /// LinuxのFoundationNetworkingには`data(for:)`のasync版が無い版があるため、completion版を包む
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data, let response {
                    continuation.resume(returning: (data, response))
                } else {
                    continuation.resume(throwing: EmulatorRequestError.invalidResponse)
                }
            }
            .resume()
        }
    }

}

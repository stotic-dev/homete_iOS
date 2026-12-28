//
//  ActionDescriptor.swift
//  AgentToolsPackage
//

public struct ActionDescriptor: Codable, Equatable, Sendable {

    /// `ActionRequest.action`に渡す名前
    public var name: String
    /// 必要な引数の名前。値はすべて文字列で渡す
    public var arguments: [String]
    public var summary: String

    public init(name: String, summary: String, arguments: [String] = []) {
        self.name = name
        self.arguments = arguments
        self.summary = summary
    }

}

//
//  CLIProcessTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeIntrospection
import Testing

/// `homete-cli`のプロセスの、標準入力・標準出力のJSONの入出力
struct CLIProcessTests {

    @Test("標準入力のコマンドごとに、標準出力へ1行ずつJSONを返し、受け付けられない操作もJSONで返す")
    func roundTrip() throws {
        // Arrange

        let input = """
        do {"action":"complete","arguments":{"id":"laundry"}}
        do {"action":"unknown"}
        quit

        """

        // Act

        let lines = try runCLI(arguments: ["--scenario", "today"], input: input)

        // Assert

        let responses = try lines.map { try JSONDecoder().decode(CLIResponse.self, from: Data($0.utf8)) }
        let expected = [
            CLIResponse(snapshot: AppSnapshot(
                currentScreen: .houseworkComplete,
                availableActions: completionActions(),
                todayHousework: .init(
                    incomplete: [
                        .init(id: "cleaning", title: "掃除", point: 20),
                        .init(id: "laundry", title: "洗濯", point: 10),
                    ],
                    completedCount: 1,
                    totalCount: 3
                ),
                houseworkComplete: .init(
                    houseworkId: "laundry",
                    title: "洗濯",
                    effort: "normal",
                    selectableMembers: [.own, .partner],
                    executors: [.init(userId: "own", percentage: 100)],
                    totalPoint: 10
                )
            )),
            CLIResponse(error: .init(code: .unknownAction, message: "unknown という操作はありません")),
        ]
        #expect(responses == expected)
    }

    @Test("sendは非同期の処理を待たずに返し、応答の前に次の操作を送れる")
    func sendReturnsBeforeResponse() throws {
        // Arrange

        let input = """
        do {"action":"complete","arguments":{"id":"laundry"}}
        send {"action":"save"}
        do {"action":"finishPraise"}
        quit

        """

        // Act

        let lines = try runCLI(arguments: ["--scenario", "today"], input: input)

        // Assert

        let responses = try lines.map { try JSONDecoder().decode(CLIResponse.self, from: Data($0.utf8)) }
        let completion = HouseworkCompleteSnapshot(
            houseworkId: "laundry",
            title: "洗濯",
            effort: "normal",
            selectableMembers: [.own, .partner],
            executors: [.init(userId: "own", percentage: 100)],
            totalPoint: 10
        )
        let completing = HouseworkCompleteSnapshot(
            houseworkId: "laundry",
            title: "洗濯",
            effort: "normal",
            selectableMembers: [.own, .partner],
            executors: [.init(userId: "own", percentage: 100)],
            totalPoint: 10,
            isCompleting: true,
            completedPoint: 10
        )
        let expected = [
            CLIResponse(snapshot: AppSnapshot(
                currentScreen: .houseworkComplete,
                availableActions: completionActions(),
                todayHousework: .init(incomplete: [cleaning, laundry], completedCount: 1, totalCount: 3),
                houseworkComplete: completion
            )),
            // 応答を待っている。一覧へ楽観的に反映するのは、書き込みの処理が動き出してから
            CLIResponse(snapshot: AppSnapshot(
                currentScreen: .houseworkComplete,
                availableActions: completionActions(completed: true),
                todayHousework: .init(incomplete: [cleaning, laundry], completedCount: 1, totalCount: 3),
                houseworkComplete: completing
            )),
            CLIResponse(snapshot: AppSnapshot(
                currentScreen: .todayHousework,
                availableActions: todayActions(hasIncomplete: true),
                todayHousework: .init(incomplete: [cleaning], completedCount: 2, totalCount: 3)
            )),
        ]
        #expect(responses == expected)
    }

    // MARK: - Helper

    private let cleaning = HouseworkSnapshot(id: "cleaning", title: "掃除", point: 20)
    private let laundry = HouseworkSnapshot(id: "laundry", title: "洗濯", point: 10)

    /// ビルドした`homete-cli`を起動し、標準出力の行を返す
    private func runCLI(arguments: [String], input: String) throws -> [String] {
        let process = Process()
        process.executableURL = Self.productsDirectory.appendingPathComponent("homete-cli")
        process.arguments = arguments
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        // 診断は読まない。パイプに溜めるとバッファがあふれてCLIが止まるため捨てる
        process.standardError = FileHandle.nullDevice
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(bytes: data, encoding: .utf8) ?? ""
        return output.split(separator: "\n").map(String.init)
    }

    /// `swift test`がビルドした成果物のディレクトリ
    ///
    /// テストバンドル（`.xctest`）と`homete-cli`は同じディレクトリに置かれるので、そこから辿る。
    /// `--scratch-path`を付けて流したときも同じ場所になる
    /// - Note: Linuxではテストのランナーが実行ファイルで、`Bundle(for:)`はそのディレクトリの1つ上を指す。
    ///         `Bundle.main`がランナーの置かれたディレクトリ（`homete-cli`と同じ場所）を指すので、そちらを使う
    private static var productsDirectory: URL {
        #if os(Linux)
        Bundle.main.bundleURL
        #else
        Bundle(for: TestBundleMarker.self).bundleURL.deletingLastPathComponent()
        #endif
    }

}

/// テストバンドルを`Bundle(for:)`で引くためのクラス
private final class TestBundleMarker {}

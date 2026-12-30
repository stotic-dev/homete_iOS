//
//  HometeCLI.swift
//  AgentToolsPackage
//

import Foundation
import HometeIntrospection
import HometeScenarioSupport
#if canImport(HometeScenarioEmulator)
import HometeEmulatorClients
import HometeKeychainShim
import HometeScenarioEmulator
#endif

/// HometeAppCoreのViewModelを、シミュレーターを起動せずに動かすCLI（doc/tech/agent-cli.md）
@main
enum HometeCLI {

    @MainActor
    static func main() async {
        // Storeなどが`print`で出す診断を標準エラー出力へ回し、標準出力はJSONだけにする
        standardOutput = FileHandle(fileDescriptor: dup(STDOUT_FILENO), closeOnDealloc: true)
        dup2(STDERR_FILENO, STDOUT_FILENO)

        var arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.contains("--help") || arguments.contains("-h") {
            printToStandardError(usage)
            return
        }
        if arguments.first == "scenarios" {
            output(CLIResponse(scenarios: scenarioSummaries))
            return
        }

        let scenarioName = takeOption("--scenario", from: &arguments) ?? Scenario.today.name
        let backendName = takeOption("--backend", from: &arguments) ?? ScenarioBackend.fixture.rawValue
        guard arguments.isEmpty else {
            printToStandardError("不明な引数: \(arguments.joined(separator: " "))\n\n\(usage)")
            exit(64)
        }
        guard let scenario = Scenario.named(scenarioName) else {
            let names = Scenario.all.map(\.name).joined(separator: ", ")
            printToStandardError("シナリオ \(scenarioName) はありません（\(names)）")
            exit(64)
        }
        guard let backend = ScenarioBackend(rawValue: backendName) else {
            let names = ScenarioBackend.allCases.map(\.rawValue).joined(separator: ", ")
            printToStandardError("向き先 \(backendName) はありません（\(names)）")
            exit(64)
        }
        guard scenario.supports(backend) else {
            let names = scenario.supportedBackends.map(\.rawValue).joined(separator: ", ")
            printToStandardError("シナリオ \(scenario.name) は \(backend.rawValue) では動かせません（動かせる向き先: \(names)）")
            exit(64)
        }

        let environment = await makeEnvironment(scenario: scenario, backend: backend)
        let introspector = AppIntrospector(session: environment.session)
        await introspector.settle()
        printToStandardError(
            "scenario: \(scenario.name)・backend: \(backend.rawValue)（コマンド: ls / do <JSON> / scenarios / quit）"
        )

        // 標準入力の読み込みはMainActorの外で待ち、MainActorを占有しない
        for await line in standardInputLines() {
            let command = line.trimmingCharacters(in: .whitespaces)
            if command.isEmpty { continue }
            if command == "quit" || command == "exit" { break }
            let response = await handle(command, introspector: introspector)
            output(response)
        }
        await environment.tearDown()
    }

}

private extension HometeCLI {

    /// JSONを書き出す、元の標準出力
    @MainActor static var standardOutput = FileHandle.standardOutput

    static let usage = """
    使い方: homete-cli [--scenario <名前>] [--backend fixture|emulator]
           homete-cli scenarios

    --backend emulator は、Firebase Emulator Suite（make emulator-start）に向けて、本物のClientで動かします（macOSだけ）。
    シナリオを始めるたびに、エミュレーターの中身を消してシードを入れ直します。

    標準入力から1行に1つのコマンドを受け取り、標準出力へ1行に1つのJSONを返します。
      ls             今の画面・状態・実行できる操作を出す
      do <JSON>      操作を実行し、非同期の処理が終わった後の状態を出す
                     例: do {"action":"complete","arguments":{"id":"laundry"}}
      scenarios      選べるシナリオを出す
      quit           終了する
    """

    static var scenarioSummaries: [CLIResponse.ScenarioSummary] {
        Scenario.all.map { .init(name: $0.name, summary: $0.summary) }
    }

    /// `--name 値`を引数から取り出す。無ければnil
    static func takeOption(_ name: String, from arguments: inout [String]) -> String? {
        guard let index = arguments.firstIndex(of: name) else { return nil }
        guard arguments.indices.contains(index + 1) else {
            printToStandardError("\(name) に値を指定してください")
            exit(64)
        }
        let value = arguments[index + 1]
        arguments.removeSubrange(index ... (index + 1))
        return value
    }

    @MainActor
    static func makeEnvironment(scenario: Scenario, backend: ScenarioBackend) async -> ScenarioEnvironment {
        switch backend {
        case .fixture:
            scenario.makeEnvironment(storage: makeStorage())

        case .emulator:
            await makeEmulatorEnvironment(scenario: scenario)
        }
    }

    /// シナリオをFirebase Emulator Suiteに向けて始める（ADR-0081）
    @MainActor
    static func makeEmulatorEnvironment(scenario: Scenario) async -> ScenarioEnvironment {
        #if canImport(HometeScenarioEmulator)
        // 差し替わっていないと、FirebaseAuthがログインキーチェーンへ書きにいき、-34018で失敗するか許可のダイアログが出る
        guard HometeKeychainShimIsInterposed() else {
            printToStandardError(
                "Keychainの差し替え（libHometeKeychainShim.dylib）が読み込まれていません。make run-cli BACKEND=emulator で起動してください"
            )
            exit(1)
        }
        let firebase = EmulatorFirebase.configure()
        let environment = firebase.environment
        printToStandardError("エミュレーター: \(environment.projectId)（Firestore \(environment.firestoreHost)）")
        do {
            return try await scenario.makeEmulatorEnvironment(storage: makeStorage(), firebase: firebase)
        } catch {
            printToStandardError("エミュレーターでシナリオを始められません。make emulator-start で起動しているか確かめてください: \(error)")
            exit(1)
        }
        #else
        printToStandardError("--backend emulator はmacOSでだけ使えます")
        exit(64)
        #endif
    }

    /// 一時ディレクトリにDBのファイルを作り、`sqlite3`で見られるようにパスを出す。終了すると消える
    static func makeStorage() -> ScenarioStorage {
        do {
            let storage = try ScenarioStorage.temporaryFile()
            if let databaseURL = storage.databaseURL {
                printToStandardError("端末内のDB: \(databaseURL.path)（終了すると消える）")
            }
            return storage
        } catch {
            printToStandardError("端末内の保存先を作れません: \(error)")
            exit(1)
        }
    }

    @MainActor
    static func handle(_ command: String, introspector: AppIntrospector) async -> CLIResponse {
        let (verb, rest) = split(command)
        switch verb {
        case "ls":
            return CLIResponse(snapshot: introspector.snapshot())

        case "do", "send":
            let request: ActionRequest
            do {
                request = try JSONDecoder().decode(ActionRequest.self, from: Data(rest.utf8))
            } catch {
                return CLIResponse(error: .init(code: .invalidRequest, message: "操作のJSONを読めません: \(rest)"))
            }
            do {
                try introspector.perform(request)
            } catch {
                return CLIResponse(error: error)
            }
            // `send`は非同期の処理を待たずに返す。応答の前に次の操作を送る（ほめる演出を見せ終えるなど）ときに使う
            if verb == "do" {
                await introspector.settle()
            }
            return CLIResponse(snapshot: introspector.snapshot())

        case "scenarios":
            return CLIResponse(scenarios: scenarioSummaries)

        default:
            return CLIResponse(error: .init(code: .invalidRequest, message: "不明なコマンド: \(verb)"))
        }
    }

    static func split(_ command: String) -> (verb: String, rest: String) {
        guard let space = command.firstIndex(of: " ") else { return (command, "") }
        return (String(command[..<space]), String(command[command.index(after: space)...]))
    }

    static func standardInputLines() -> AsyncStream<String> {
        AsyncStream { continuation in
            Thread.detachNewThread {
                while let line = readLine() {
                    continuation.yield(line)
                }
                continuation.finish()
            }
        }
    }

    @MainActor
    static func output(_ response: CLIResponse) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        do {
            let data = try encoder.encode(response)
            standardOutput.write(data + Data("\n".utf8))
        } catch {
            printToStandardError("JSONにできませんでした: \(error)")
        }
    }

    static func printToStandardError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

}

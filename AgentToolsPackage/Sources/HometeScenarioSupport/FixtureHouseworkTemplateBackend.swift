//
//  FixtureHouseworkTemplateBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// シナリオごとに独立した、家事テンプレートの保存先
///
/// `HouseworkTemplateClient`の境界で、テンプレート・曜日の家事・毎月の家事・バージョン・編集中のメンバーを手元に持つ。
/// Firestoreと同じく、リスナーは始めたときに今の値を流し、書き込みのたびに新しい値を流す。
/// 保存はバージョンの楽観ロックで、渡されたバージョンが今のバージョンと違えば`HouseworkTemplateError.versionConflict`を投げる。
/// テンプレートの一覧の取得・保存は、決めた回数だけ通信の失敗（`DomainError.noNetwork`）にできる。
/// プロセスごと・シナリオごとに作り直すので、起動をまたいで残らない。
public actor FixtureHouseworkTemplateBackend {

    /// 自分が最初に保存しようとしたときに、先に他のメンバーが保存する内容
    public struct PartnerSave: Sendable {

        /// 他のメンバーが保存した後の曜日の家事
        public var days: [HouseworkTemplateDay]

        public init(days: [HouseworkTemplateDay]) {
            self.days = days
        }

    }

    private var templates: [HouseworkTemplateMeta]
    private var days: [HouseworkTemplateDay]
    private var monthlyItems: [HouseworkTemplateMonthlyItem]
    private var version: Int
    private var editors: [HouseworkTemplateEditor]
    private var pendingPartnerSave: PartnerSave?
    private var remainingLoadFailures: Int
    private var remainingSaveFailures: Int

    private var templatesContinuations: [String: AsyncStream<[HouseworkTemplateMeta]>.Continuation] = [:]
    private var daysContinuations: [String: AsyncStream<[HouseworkTemplateDay]>.Continuation] = [:]
    private var monthlyItemsContinuations: [String: AsyncStream<[HouseworkTemplateMonthlyItem]>.Continuation] = [:]
    private var editorsContinuations: [String: AsyncStream<[HouseworkTemplateEditor]>.Continuation] = [:]
    private var versionContinuations: [String: AsyncStream<Int>.Continuation] = [:]

    /// - Parameters:
    ///   - templates: 作ってあるテンプレート。無ければ空
    ///   - days: 曜日の家事
    ///   - monthlyItems: 毎月の家事
    ///   - version: 今のバージョン
    ///   - editors: 編集中のメンバー
    ///   - partnerSave: 自分が最初に保存しようとしたときに、先に他のメンバーが保存する内容。`nil`なら他のメンバーは保存しない
    ///   - loadFailures: 最初から数えて、テンプレートの一覧の取得を失敗させる回数
    ///   - saveFailures: 最初から数えて、テンプレートの保存を失敗させる回数
    public init(
        templates: [HouseworkTemplateMeta],
        days: [HouseworkTemplateDay],
        monthlyItems: [HouseworkTemplateMonthlyItem],
        version: Int,
        editors: [HouseworkTemplateEditor],
        partnerSave: PartnerSave?,
        loadFailures: Int = 0,
        saveFailures: Int = 0
    ) {
        self.templates = templates
        self.days = days
        self.monthlyItems = monthlyItems
        self.version = version
        self.editors = editors
        pendingPartnerSave = partnerSave
        remainingLoadFailures = loadFailures
        remainingSaveFailures = saveFailures
    }

    /// この保存先を使う`HouseworkTemplateClient`
    public nonisolated var client: HouseworkTemplateClient {
        HouseworkTemplateClient(
            fetchTemplates: { _ in try await self.fetchTemplates() },
            fetchDays: { _, _ in await self.days },
            upsertTemplate: { meta, _ in await self.upsertTemplate(meta) },
            fetchMonthlyItems: { _, _ in await self.monthlyItems },
            updateTemplate: { update, _, _, version in try await self.update(update, version: version) },
            upsertEditor: { editor, _, _ in await self.upsertEditor(editor) },
            removeEditor: { userId, _, _ in await self.removeEditor(userId) },
            addDaysSnapshotListener: { key, _, _ in await self.addDaysListener(key) },
            addMonthlyItemsSnapshotListener: { key, _, _ in await self.addMonthlyItemsListener(key) },
            addTemplatesSnapshotListener: { key, _ in await self.addTemplatesListener(key) },
            addEditorsSnapshotListener: { key, _, _ in await self.addEditorsListener(key) },
            addMetaVersionSnapshotListener: { key, _, _ in await self.addVersionListener(key) },
            removeListener: { key in await self.removeListener(key) }
        )
    }

}

// MARK: - 読み込み

private extension FixtureHouseworkTemplateBackend {

    func fetchTemplates() throws -> [HouseworkTemplateMeta] {
        if remainingLoadFailures > 0 {
            remainingLoadFailures -= 1
            throw DomainError.noNetwork
        }
        return templates
    }

}

// MARK: - 書き込み

private extension FixtureHouseworkTemplateBackend {

    func upsertTemplate(_ meta: HouseworkTemplateMeta) {
        templates.removeAll { $0.templateId == meta.templateId }
        templates.append(meta)
        // 本番と同じく、作ったテンプレートのバージョンは0から始める
        version = 0
        templatesContinuations.values.forEach { $0.yield(templates) }
    }

    func update(_ update: HouseworkTemplateUpdate, version expectedVersion: Int) throws {
        if remainingSaveFailures > 0 {
            remainingSaveFailures -= 1
            throw DomainError.noNetwork
        }
        if let partnerSave = pendingPartnerSave {
            // 自分より先に他のメンバーが保存したので、自分の保存はバージョンの競合になる
            pendingPartnerSave = nil
            days = partnerSave.days
            advanceVersion()
            throw HouseworkTemplateError.versionConflict
        }
        guard expectedVersion == version else {
            throw HouseworkTemplateError.versionConflict
        }
        for day in update.days {
            days.removeAll { $0.dayOfWeek == day.dayOfWeek }
            days.append(day)
        }
        let deletedIds = Set(update.deletedMonthlyItemIds)
        monthlyItems.removeAll { deletedIds.contains($0.id) }
        for item in update.upsertedMonthlyItems {
            monthlyItems.removeAll { $0.id == item.id }
            monthlyItems.append(item)
        }
        advanceVersion()
    }

    func advanceVersion() {
        version += 1
        daysContinuations.values.forEach { $0.yield(days) }
        monthlyItemsContinuations.values.forEach { $0.yield(monthlyItems) }
        versionContinuations.values.forEach { $0.yield(version) }
    }

    func upsertEditor(_ editor: HouseworkTemplateEditor) {
        editors.removeAll { $0.userId == editor.userId }
        editors.append(editor)
        editorsContinuations.values.forEach { $0.yield(editors) }
    }

    func removeEditor(_ userId: String) {
        editors.removeAll { $0.userId == userId }
        editorsContinuations.values.forEach { $0.yield(editors) }
    }

}

// MARK: - リスナー

private extension FixtureHouseworkTemplateBackend {

    func addTemplatesListener(_ key: String) -> AsyncStream<[HouseworkTemplateMeta]> {
        let (stream, continuation) = AsyncStream<[HouseworkTemplateMeta]>.makeStream()
        templatesContinuations[key] = continuation
        continuation.yield(templates)
        return stream
    }

    func addDaysListener(_ key: String) -> AsyncStream<[HouseworkTemplateDay]> {
        let (stream, continuation) = AsyncStream<[HouseworkTemplateDay]>.makeStream()
        daysContinuations[key] = continuation
        continuation.yield(days)
        return stream
    }

    func addMonthlyItemsListener(_ key: String) -> AsyncStream<[HouseworkTemplateMonthlyItem]> {
        let (stream, continuation) = AsyncStream<[HouseworkTemplateMonthlyItem]>.makeStream()
        monthlyItemsContinuations[key] = continuation
        continuation.yield(monthlyItems)
        return stream
    }

    func addEditorsListener(_ key: String) -> AsyncStream<[HouseworkTemplateEditor]> {
        let (stream, continuation) = AsyncStream<[HouseworkTemplateEditor]>.makeStream()
        editorsContinuations[key] = continuation
        continuation.yield(editors)
        return stream
    }

    func addVersionListener(_ key: String) -> AsyncStream<Int> {
        let (stream, continuation) = AsyncStream<Int>.makeStream()
        versionContinuations[key] = continuation
        continuation.yield(version)
        return stream
    }

    func removeListener(_ key: String) {
        templatesContinuations.removeValue(forKey: key)?.finish()
        daysContinuations.removeValue(forKey: key)?.finish()
        monthlyItemsContinuations.removeValue(forKey: key)?.finish()
        editorsContinuations.removeValue(forKey: key)?.finish()
        versionContinuations.removeValue(forKey: key)?.finish()
    }

}

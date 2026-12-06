//
//  HouseworkTemplateViewModel+Editing.swift
//  LocalPackage
//

import Foundation
import HometeDomain

// MARK: - 下書きの編集・保存

extension HouseworkTemplateViewModel {

    /// 下書きの削除・曜日の追加・元に戻す
    func handleEditing(_ action: Action) {
        switch action {
        case let .deleteTapped(itemId, day):
            state.editingDraft.removeItem(itemId, from: day)

        case .detailDeleteTapped:
            guard let detail = state.detail else { return }
            state.editingDraft.removeItem(detail.item.id, from: nil)
            state.detail = nil

        case let .itemDropped(itemId, day):
            state.editingDraft.addDay(to: itemId, destination: day, now: now())

        case .resetTapped:
            state.isPresentedResetConfirm = true

        case .resetConfirmed:
            state.isPresentedResetConfirm = false
            guard let initialDraft = state.initialDraft else { return }
            state.editingDraft = initialDraft

        case .resetConfirmDismissed:
            state.isPresentedResetConfirm = false

        default:
            break
        }
    }

    /// 保存・テンプレートの作成・競合の解決
    func handleSaving(_ action: Action) {
        switch action {
        case .saveTapped:
            guard let templateId = houseworkTemplateListStore.selectedTemplateId,
                  let cohabitantId = context.account.cohabitantId else { return }
            save(templateId: templateId, cohabitantId: cohabitantId)

        case .createTemplateTapped:
            guard let cohabitantId = context.account.cohabitantId else { return }
            createTemplate(cohabitantId: cohabitantId)

        case .conflictDiscardConfirmed:
            state.isPresentedConflictAlert = false
            guard let initialDraft = state.initialDraft else { return }
            // 競合したら、最新のテンプレートの内容に戻して編集内容は破棄する
            state.editingDraft = initialDraft
            // 下書きを最新の内容に追従させたタイミングで初めて楽観ロックのバージョンを進める
            state.editorContext = state.editorContext.applyEditors(editStore.currentVersion)

        case .conflictAlertDismissed:
            state.isPresentedConflictAlert = false

        default:
            break
        }
    }

    /// Storeが持つ、今のテンプレートの内容
    var currentTemplateDraft: HouseworkTemplateDraft {
        HouseworkTemplateDraft.make(
            houseworkTemplateListStore.selectedDays,
            monthlyItems: houseworkTemplateListStore.monthlyItems
        )
    }

    /// 編集・詳細に渡す家事の繰り返し方
    /// - Note: 表示中の家事は必ずどこかに登録されているため、見つからないのは表示直後に削除された場合だけ
    func recurrence(for itemId: HouseworkTemplateItem.ItemId) -> HouseworkRecurrence {
        state.editingDraft.recurrence(for: itemId) ?? .weekly([])
    }

    /// 同時に編集しているメンバーを、今の時刻で選び直す
    func applyActiveEditors() {
        state.editorContext = state.editorContext.applyEditors(
            editors: editStore.editors,
            members: context.members,
            now: now()
        )
    }

    /// 下書きを置き換える。比較元が変わって未保存の変更が残るなら、競合として確認を出す
    func replaceDrafts(initial: HouseworkTemplateDraft, editing: HouseworkTemplateDraft? = nil) {
        let previousInitialDraft = state.initialDraft
        state.initialDraft = initial
        if let editing {
            state.editingDraft = editing
        }
        if previousInitialDraft != initial, state.hasUnsavedChanges {
            state.isPresentedConflictAlert = true
        }
    }

    func presentItemEdit(mode: HouseworkTemplateEditMode, purpose: ItemEditPurpose) {
        guard itemEdit == nil else { return }
        itemEdit = HouseworkTemplateItemEditViewModel(
            mode: mode,
            newItemId: .init(id: makeId()),
            isPremium: context.isPremium,
            makeMemoItemId: makeId,
            onFinish: { [weak self] outcome in
                self?.update(.itemEditFinished(outcome, purpose))
            }
        )
    }

    /// 追加・編集モーダルで確定した内容を下書きへ反映する
    func applyItemEdit(_ input: TemplateItemEditInput, purpose: ItemEditPurpose) {
        if purpose == .editFromDetail, let detail = state.detail {
            state.detail = .init(
                item: .init(id: input.itemId, title: input.title, point: input.point ?? 0, updatedAt: now()),
                recurrence: detail.recurrence
            )
        }
        guard let recurrence = input.recurrence.recurrence else { return }
        let item = input.createTemplate(now: now())
        switch purpose {
        case .create:
            state.editingDraft.addItem(item, recurrence: recurrence)

        case .edit, .editFromDetail:
            state.editingDraft.replaceItem(item, recurrence: recurrence)
        }
    }

    /// 最新を読み直した結果を下書きへ反映する
    func applyReloadedTemplate() {
        // 未保存の変更が残っている場合は、競合の確認で解決されるまでバージョンを進めない
        // （先にバージョンを進めてしまうと、確認を「キャンセル」した後の保存で楽観ロックが素通りしてしまうため）
        let hasUnresolvedConflict = state.hasUnsavedChanges
        let latestDraft = currentTemplateDraft
        if hasUnresolvedConflict {
            replaceDrafts(initial: latestDraft)
        } else {
            // 未保存の変更が無い場合は編集中の内容も最新にする
            // （編集中の内容を変えないと、比較元との差分で誤って競合の確認が出てしまうため）
            replaceDrafts(initial: latestDraft, editing: latestDraft)
            state.editorContext = state.editorContext.applyEditors(editStore.currentVersion)
        }
    }

    func applySaveResult(_ result: Result<Void, SaveFailure>) {
        switch result {
        case .success:
            // 保存したら比較元を保存後の内容にする（競合の判定に引っかからないようにするため）
            state.editorContext = state.editorContext.applyEditors(state.editorContext.currentTemplateVersion + 1)
            replaceDrafts(initial: state.editingDraft)

        case .failure(.versionConflict):
            // 保存とバージョンの監視のレースで、先に競合を検知した場合の保険
            state.isPresentedConflictAlert = true

        case let .failure(.other(error)):
            state.error = error
        }
    }

}

// MARK: - 非同期の処理

extension HouseworkTemplateViewModel {

    /// 編集を始め、Storeが持つテンプレートの内容を下書きにする
    func startEditing() async {
        // バージョンで変更を検知するため、家事一覧のためのテンプレートの監視を止める
        await houseworkTemplateListStore.stopObservingItems()

        guard let templateId = houseworkTemplateListStore.selectedTemplateId,
              let cohabitantId = context.account.cohabitantId else { return }
        do {
            // 楽観ロックのための監視を始める
            try await editStore.startEditing(
                templateId: templateId,
                cohabitantId: cohabitantId,
                userId: context.account.id,
                now: now()
            )
            update(.editingStarted)
        } catch {
            // 編集状態の監視・登録ができないと編集が成り立たないので、Storeが持つloadStateを根拠にエラーの表示へ倒し、
            // この画面のままやり直せるようにする
            print("failed to start editing housework template: \(error)")
        }
    }

    /// 編集を終え、家事一覧のためのテンプレートの監視を戻す
    func stopEditing() async {
        guard let templateId = houseworkTemplateListStore.selectedTemplateId,
              let cohabitantId = context.account.cohabitantId else { return }
        await editStore.stopEditing(templateId: templateId, cohabitantId: cohabitantId, userId: context.account.id)
        // テンプレートの変更を検知して家事の内容をリアルタイムに更新するため、監視を戻す
        await houseworkTemplateListStore.startObservingItems(templateId: templateId, cohabitantId: cohabitantId)
    }

    /// 読み込みをやり直す
    /// - Note: 失敗した層から順にやり直す（一覧の取得から失敗している場合はconfigureから）
    func retry() async {
        guard let cohabitantId = context.account.cohabitantId else { return }
        if case .failed = houseworkTemplateListStore.loadState {
            try? await houseworkTemplateListStore.configure(cohabitantId: cohabitantId)
        }
        if let templateId = houseworkTemplateListStore.selectedTemplateId {
            await editStore.stopEditing(templateId: templateId, cohabitantId: cohabitantId, userId: context.account.id)
        }
        await startEditing()
    }

    func reloadTemplate(templateId: String) {
        guard let cohabitantId = context.account.cohabitantId else { return }
        tasks.run {
            do {
                try await self.houseworkTemplateListStore.loadDays(templateId: templateId, cohabitantId: cohabitantId)
                await self.houseworkTemplateListStore.loadMonthlyItems(
                    templateId: templateId,
                    cohabitantId: cohabitantId
                )
                self.update(.templateReloaded)
            } catch {
                self.update(.failed(DomainError.make(error) ?? .other))
            }
        }
    }

    func save(templateId: String, cohabitantId: String) {
        let draft = state.editingDraft
        let currentVersion = state.editorContext.currentTemplateVersion
        let memoLimitPolicy = HouseworkMemoLimitPolicy(isPremium: context.isPremium)
        tasks.run {
            do {
                try await self.houseworkTemplateListStore.saveTemplate(
                    days: draft.saveDays,
                    monthlyItems: draft.monthlyItems,
                    templateId: templateId,
                    cohabitantId: cohabitantId,
                    currentVersion: currentVersion,
                    memoLimitPolicy: memoLimitPolicy
                )
                self.update(.saveFinished(.success(())))
            } catch HouseworkTemplateError.versionConflict {
                self.update(.saveFinished(.failure(.versionConflict)))
            } catch {
                self.update(.saveFinished(.failure(.other(DomainError.make(error) ?? .other))))
            }
        }
    }

    func createTemplate(cohabitantId: String) {
        let templateId = makeId()
        tasks.run {
            do {
                try await self.houseworkTemplateListStore.createTemplate(
                    templateId: templateId,
                    name: "default",
                    cohabitantId: cohabitantId
                )
            } catch {
                self.update(.failed(DomainError.make(error) ?? .other))
            }
        }
    }

}

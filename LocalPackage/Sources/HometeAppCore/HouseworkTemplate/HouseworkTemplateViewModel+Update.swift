//
//  HouseworkTemplateViewModel+Update.swift
//  LocalPackage
//

import Foundation
import HometeDomain

// MARK: - 状態の変更

extension HouseworkTemplateViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case .editorsChanged, .versionChanged, .selectedTemplateChanged:
            handleStoreChange(message)

        case .editingStarted, .templateReloaded, .saveFinished, .retryFinished, .failed:
            handleAsyncResult(message)

        case let .itemEditFinished(outcome, purpose):
            itemEdit = nil
            if case let .confirmed(input) = outcome {
                applyItemEdit(input, purpose: purpose)
            }
        }
    }

    /// Storeのコールバックで受け取った変化
    func handleStoreChange(_ message: Message) {
        switch message {
        case .editorsChanged:
            applyActiveEditors()

        case let .versionChanged(version):
            // ローカルで持っているバージョンより新しければ、他のメンバーが保存したとみなして読み直す
            guard state.editorContext.currentTemplateVersion < version,
                  let templateId = houseworkTemplateListStore.selectedTemplateId else { return }
            reloadTemplate(templateId: templateId)

        case let .selectedTemplateChanged(oldValue, newValue):
            // テンプレートが無い状態から作られたら、その内容を読み込む
            guard oldValue == nil, let newValue else { return }
            reloadTemplate(templateId: newValue)

        default:
            break
        }
    }

    /// 非同期の処理の結果
    func handleAsyncResult(_ message: Message) {
        switch message {
        case .editingStarted:
            let draft = currentTemplateDraft
            replaceDrafts(initial: draft, editing: draft)

        case .templateReloaded:
            applyReloadedTemplate()

        case let .saveFinished(result):
            applySaveResult(result)

        case .retryFinished:
            state.isRetrying = false

        case let .failed(error):
            state.error = error

        default:
            break
        }
    }

    /// 画面からの操作。`update(_:)`の`Message.action`から呼ぶ
    func handle(_ action: Action) {
        switch action {
        case .appeared, .disappeared, .contextChanged, .timeElapsed, .retryTapped:
            handleLifecycle(action)

        case .itemTapped, .detailDismissed, .addTapped, .editTapped, .detailEditTapped, .itemEditDismissed:
            handleNavigation(action)

        case .deleteTapped, .detailDeleteTapped, .itemDropped, .resetTapped, .resetConfirmed, .resetConfirmDismissed:
            handleEditing(action)

        case .saveTapped, .createTemplateTapped, .conflictDiscardConfirmed, .conflictAlertDismissed:
            handleSaving(action)

        case .closeTapped, .closeConfirmed, .closeConfirmDismissed, .removeAdsTapped, .paywallDismissed,
             .errorDismissed:
            handlePresentation(action)
        }
    }

    /// 画面の出入り・外から決まる値・読み直し
    func handleLifecycle(_ action: Action) {
        switch action {
        case .appeared:
            houseworkTemplateListStore.onSelectedTemplateIdChange = { [weak self] oldValue, newValue in
                self?.update(.selectedTemplateChanged(oldValue: oldValue, newValue: newValue))
            }
            tasks.run {
                await self.startEditing()
            }

        case .disappeared:
            houseworkTemplateListStore.onSelectedTemplateIdChange = nil
            tasks.run {
                await self.stopEditing()
            }

        case let .contextChanged(context):
            self.context = context

        case .timeElapsed:
            applyActiveEditors()

        case .retryTapped:
            guard !state.isRetrying else { return }
            state.isRetrying = true
            tasks.run {
                await self.retry()
                self.update(.retryFinished)
            }

        default:
            break
        }
    }

    /// 詳細のpushと、家事の追加・編集モーダル
    func handleNavigation(_ action: Action) {
        switch action {
        case let .itemTapped(itemId):
            guard let item = state.editingDraft.item(for: itemId) else { return }
            state.detail = .init(item: item, recurrence: recurrence(for: itemId))

        case .detailDismissed:
            state.detail = nil

        case .addTapped:
            presentItemEdit(mode: .create, purpose: .create)

        case let .editTapped(itemId):
            guard let item = state.editingDraft.item(for: itemId) else { return }
            presentItemEdit(
                mode: .edit(before: .init(item: item, recurrence: recurrence(for: itemId))),
                purpose: .edit
            )

        case .detailEditTapped:
            guard let detail = state.detail else { return }
            presentItemEdit(
                mode: .edit(before: .init(item: detail.item, recurrence: detail.recurrence)),
                purpose: .editFromDetail
            )

        case .itemEditDismissed:
            itemEdit?.close()
            itemEdit = nil

        default:
            break
        }
    }

    /// 閉じる・ペイウォール・エラー
    func handlePresentation(_ action: Action) {
        switch action {
        case .closeTapped:
            if state.hasUnsavedChanges {
                // 保存していない変更内容がある場合に、閉じようとした時は確認を出す
                state.isPresentedCloseConfirm = true
            } else {
                state.isDismissed = true
            }

        case .closeConfirmed:
            state.isPresentedCloseConfirm = false
            state.isDismissed = true

        case .closeConfirmDismissed:
            state.isPresentedCloseConfirm = false

        case .removeAdsTapped:
            analyticsClient.log(.advertisement(step: .template))
            state.isPresentedPaywall = true

        case .paywallDismissed:
            state.isPresentedPaywall = false

        case .errorDismissed:
            state.error = nil

        default:
            break
        }
    }

}

//
//  RegisterHouseworkViewModel+Memo.swift
//  LocalPackage
//

import HometeDomain

/// 入力中の家事のメモを編集するシート（子のViewModel）
extension RegisterHouseworkViewModel {

    func handleMemo(_ action: Action) {
        switch action {
        case .memoTapped:
            presentMemoEdit()

        case .memoDismissed:
            // 書きかけのメモがあるときは閉じられない（#558）
            guard let memoEdit, memoEdit.state.canDismiss else { return }
            closeMemoEdit()

        default:
            break
        }
    }

    func presentMemoEdit() {
        guard memoEdit == nil else { return }
        memoEdit = HouseworkMemoEditViewModel(
            memo: state.draft.input.memo,
            isPremium: context.isPremium,
            makeItemId: makeMemoItemId,
            onFinish: { [weak self] outcome in
                self?.memoEditFinished(outcome)
            }
        )
    }

    func closeMemoEdit() {
        memoEdit?.close()
        memoEdit = nil
    }

}

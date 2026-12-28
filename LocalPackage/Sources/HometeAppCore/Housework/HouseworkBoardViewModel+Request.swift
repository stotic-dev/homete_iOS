//
//  HouseworkBoardViewModel+Request.swift
//  LocalPackage
//

import HometeDomain

// MARK: - お願いする人を選ぶシート

extension HouseworkBoardViewModel {

    /// 行のメニュー（1件）か、複数選択の一括操作（まとめて）から、お願いする人を選ぶシートを出す
    ///
    /// 一括操作では、お願いし終えるまで選択モードを抜けない。人を選ばずに閉じたときに、選び直さずに済むようにする
    func presentRequest(for items: [HouseworkBoardItem]) {
        guard !isPresentingModal, !items.isEmpty else { return }
        request = HouseworkRequestViewModel(
            items: items,
            step: .board,
            members: context.members,
            account: context.account,
            houseworkListStore: houseworkListStore,
            tasks: tasks,
            onFinish: { [weak self] outcome in
                self?.requestFinished(outcome)
            }
        )
    }

    func requestDismissed() {
        // お願いしている途中は閉じられない
        guard let request, !request.state.isSaving else { return }
        closeRequest()
        openPendingRoute()
    }

}

private extension HouseworkBoardViewModel {

    func requestFinished(_ outcome: HouseworkRequestViewModel.Outcome) {
        closeRequest()
        if outcome == .requested {
            state.isSelecting = false
            state.selectedIds = []
        }
        openPendingRoute()
    }

    func closeRequest() {
        request?.close()
        request = nil
    }

}

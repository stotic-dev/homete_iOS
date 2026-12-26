//
//  InteractiveDismissAttemptModifier.swift
//  UIPackage
//

import SwiftUI

public extension View {

    /// シートを下へスワイプして閉じられないようにし、閉じようとしたことを受け取る
    ///
    /// 変更があるときに、スワイプでもそのまま閉じず、破棄の確認を出すのに使う。
    /// SwiftUIには、止めたスワイプを受け取る口が無いため、シートの`UIPresentationController`の
    /// delegateの`presentationControllerDidAttemptToDismiss(_:)`を受け取る。
    /// - Parameters:
    ///   - isDisabled: スワイプで閉じられないようにするか
    ///   - onAttempt: 閉じられないときに、スワイプで閉じようとしたとき
    func interactiveDismissDisabled(_ isDisabled: Bool, onAttempt: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(isDisabled)
        #if os(iOS)
            .background {
                InteractiveDismissAttemptObserver(onAttempt: onAttempt)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        #endif
    }

}

#if os(iOS)
import UIKit

/// シートの中に置き、シートの`UIPresentationController`のdelegateを差し替えて、止めたスワイプを受け取る
private struct InteractiveDismissAttemptObserver: UIViewControllerRepresentable {

    let onAttempt: () -> Void

    func makeUIViewController(context _: Context) -> ObserverViewController {
        ObserverViewController()
    }

    func updateUIViewController(_ controller: ObserverViewController, context _: Context) {
        controller.onAttempt = onAttempt
        // SwiftUIが更新のたびにdelegateを設定し直すことがあるので、そのたびに差し替え直す
        controller.installProxyIfNeeded()
    }

}

private final class ObserverViewController: UIViewController {

    var onAttempt: () -> Void = {}
    private var proxy: PresentationControllerDelegateProxy?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // シートを出し終えるまでは、シートの`UIPresentationController`が決まらない
        installProxyIfNeeded()
    }

    func installProxyIfNeeded() {
        guard let presentationController = containingSheetPresentationController else { return }
        if let proxy, presentationController.delegate === proxy {
            return
        }
        let proxy = PresentationControllerDelegateProxy(original: presentationController.delegate) { [weak self] in
            self?.onAttempt()
        }
        presentationController.delegate = proxy
        self.proxy = proxy
    }

    /// このViewを含むシートの`UIPresentationController`
    private var containingSheetPresentationController: UIPresentationController? {
        var root: UIViewController = self
        while let parent = root.parent {
            root = parent
        }
        // 出されていない（シートの外に置いた）ときは触らない
        guard root.presentingViewController != nil else { return nil }
        return root.presentationController
    }

}

/// 元のdelegate（SwiftUIのもの）へすべて渡し、止めたスワイプだけ`onAttempt`にも伝える
private final class PresentationControllerDelegateProxy: NSObject, UIAdaptivePresentationControllerDelegate {

    /// delegateは弱参照なので、元のdelegateはSwiftUIが持ち続けている。循環させないよう弱参照で持つ
    private weak var original: UIAdaptivePresentationControllerDelegate?
    private let onAttempt: () -> Void

    init(original: UIAdaptivePresentationControllerDelegate?, onAttempt: @escaping () -> Void) {
        self.original = original
        self.onAttempt = onAttempt
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        original?.presentationControllerDidAttemptToDismiss?(presentationController)
        onAttempt()
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || (original?.responds(to: aSelector) ?? false)
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let original, original.responds(to: aSelector) {
            return original
        }
        return super.forwardingTarget(for: aSelector)
    }

}
#endif

//
//  SubscriptionManagementHosting.swift
//  AgentToolsPackage
//

import HometeAppCore

/// サブスクリプション管理の画面と、そこから開いたOSのサブスクリプション管理の画面
@MainActor
public protocol SubscriptionManagementHosting: AnyObject {

    var subscriptionManagement: SubscriptionManagementViewModel { get }
    /// OSのサブスクリプション管理の画面を開いた回数
    var openedManageSubscriptionsCount: Int { get }

}

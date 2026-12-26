//
//  RouteResolverInjection.swift
//

import AuthFeature
import CohabitantRegistrationFeature
import FrequentHouseworkFeature
import HomeFeature
import HometeDomain
import HometeDomainUI
import HometeInfrastructure
import HometeUI
import HouseworkTemplateFeature
import SettingFeature
import SwiftUI

private struct RouteResolverInjectionModifier: ViewModifier {

    func body(content: Content) -> some View {
        content
            .environment(\.routeResolver, RouteResolver { route in
                switch route {
                case .cohabitantRegistration:
                    CohabitantRegistrationView()
                case let .cohabitantJoin(token):
                    CohabitantJoinView(token: token)
                case .setting:
                    SettingViewScreen.make()
                case .houseworkTemplate:
                    HouseworkTemplateScreen.make()
                case .frequentHouseworkManagement:
                    FrequentHouseworkManagementScreen.make()
                case let .paywall(step, isPlanChange):
                    PaywallGate(step: step, isPlanChange: isPlanChange)
                case let .accountLink(entry):
                    AccountLinkSheet(entry: entry)
                #if DEBUG
                case .debugOnboarding:
                    DebugOnboardingScreen()
                case .debugCohabitantRegistration:
                    DebugCohabitantRegistrationScreen()
                #endif
                }
            })
    }

}

extension View {

    func routeResolverInjection() -> some View {
        modifier(RouteResolverInjectionModifier())
    }

}

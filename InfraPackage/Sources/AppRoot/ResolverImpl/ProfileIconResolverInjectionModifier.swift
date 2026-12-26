//
//  ProfileIconResolverInjectionModifier.swift
//  LocalPackage
//

import HometeUI
import SwiftUI

private struct ProfileIconResolverInjectionModifier: ViewModifier {

    func body(content: Content) -> some View {
        content
            .environment(\.profileIconResolver, ProfileIconResolver { storagePath, diameter in
                ProfileImageComponent(storagePath: storagePath, diameter: diameter)
            })
    }

}

extension View {

    func profileIconResolverInjection() -> some View {
        modifier(ProfileIconResolverInjectionModifier())
    }

}

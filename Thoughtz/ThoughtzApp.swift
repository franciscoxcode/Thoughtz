//
//  ThoughtzApp.swift
//  Thoughtz
//
//  Created by Francisco Jean on 13/11/25.
//

import SwiftUI

@main
struct ThoughtzApp: App {
    var body: some Scene {
        WindowGroup {
#if os(macOS)
            MacRootView()
#else
            PhoneRootView()
#endif
        }
    }
}

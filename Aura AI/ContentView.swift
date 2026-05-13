//
//  ContentView.swift
//  Aura AI
//
//  Created by Dusanapudi on 12/05/2026.
//

import SwiftUI

/// Entry point view — delegates immediately to ChatView.
/// Keeping ContentView as a thin router lets Xcode previews remain
/// isolated per component without touching the app entry point.
struct ContentView: View {

    /// Persisted across launches. `true` = dark mode (default), `false` = light.
    @AppStorage("isDarkMode") private var isDarkMode: Bool = true

    var body: some View {
        ChatView(isDarkMode: $isDarkMode)
            .preferredColorScheme(isDarkMode ? .dark : .light)
    }
}

#Preview {
    ContentView()
}

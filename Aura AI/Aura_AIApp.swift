//
//  Aura_AIApp.swift
//  Aura AI
//
//  Created by Dusanapudi on 12/05/2026.
//

import SwiftUI
import SwiftData

@main
struct Aura_AIApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [ChatThread.self, PersistentMessage.self])
    }
}

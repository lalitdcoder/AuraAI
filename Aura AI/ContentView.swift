//
//  ContentView.swift
//  Aura AI
//
//  Entry point. Checks model availability and renders either the chat UI
//  or a helpful unavailable-state screen.
//

import SwiftUI
import FoundationModels

/// Entry point view — delegates immediately to ChatView.
/// Keeping ContentView as a thin router lets Xcode previews remain
/// isolated per component without touching the app entry point.
struct ContentView: View {

    /// Persisted across launches. `true` = dark mode (default), `false` = light.
    @AppStorage("isDarkMode") private var isDarkMode: Bool = true

    /// Checked once on appear to decide which screen to show.
    @State private var availability: ModelAvailability = .available
    @State private var isCheckingAvailability: Bool = true

    var body: some View {
        Group {
            if isCheckingAvailability {
                // Brief splash while we read SystemLanguageModel.default.availability
                splashView
            } else if case .unavailable(let reason) = availability {
                unavailableView(reason: reason)
            } else {
                ChatView(isDarkMode: $isDarkMode)
                    .preferredColorScheme(isDarkMode ? .dark : .light)
            }
        }
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .task { await checkAvailability() }
    }

    // MARK: - Availability Check

    private func checkAvailability() async {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            availability = .available
        case .unavailable(let reason):
            availability = .unavailable(reason: String(describing: reason))
        @unknown default:
            availability = .unavailable(reason: "Unknown availability state.")
        }
        withAnimation(.easeOut(duration: 0.3)) {
            isCheckingAvailability = false
        }
    }

    // MARK: - Splash

    private var splashView: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "sparkles")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hue: 0.55, saturation: 0.7, brightness: 0.9),
                                     Color(hue: 0.63, saturation: 0.85, brightness: 0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                ProgressView()
                    .tint(.secondary)
            }
        }
    }

    // MARK: - Unavailable State

    private func unavailableView(reason: String) -> some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.15))
                        .frame(width: 80, height: 80)
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(.orange)
                }

                VStack(spacing: 8) {
                    Text("Apple Intelligence Unavailable")
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)

                    Text(friendlyReason(reason))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }

                // Deep-link into Settings
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Open Settings", systemImage: "gear")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(.tint, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            .padding()
        }
    }

    /// Converts a raw UnavailableReason description into a user-friendly string.
    private func friendlyReason(_ reason: String) -> String {
        if reason.contains("deviceNotEligible") {
            return "This device doesn't support on-device Apple Intelligence. An A17 Pro or M-series chip is required."
        } else if reason.contains("modelNotReady") || reason.contains("notReady") {
            return "The on-device model is still being downloaded. Please check Settings › Apple Intelligence & Siri."
        } else if reason.contains("disabled") {
            return "Apple Intelligence has been disabled. Enable it in Settings › Apple Intelligence & Siri."
        } else {
            return "On-device AI is unavailable right now. Please check Settings › Apple Intelligence & Siri.\n\n(\(reason))"
        }
    }
}

#Preview {
    ContentView()
}

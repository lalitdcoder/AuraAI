//
//  MessageCell.swift
//  Aura AI
//
//  Individual chat bubble. User messages use a solid accent gradient pill;
//  assistant messages use the native Liquid Glass material with Markdown rendering.
//

import SwiftUI
import Combine

// MARK: - Message Cell

struct MessageCell: View {

    let message: ChatMessage
    /// Pass true on the last assistant message while generating to show cursor.
    var isStreaming: Bool = false

    // MARK: Layout constants
    private let bubbleRadius: CGFloat = 20
    private let maxWidthFraction: CGFloat = 0.78

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.role == .user {
                Spacer(minLength: 40)
                userBubble
            } else {
                assistantBubble
                Spacer(minLength: 40)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - User Bubble
    // Solid indigo-to-violet gradient pill. Text is always white so it pops
    // against the saturated background in both light and dark modes.

    private var userBubble: some View {
        Text(message.text)
            .font(.body)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color(hue: 0.62, saturation: 0.85, brightness: 0.95),
                             Color(hue: 0.67, saturation: 0.90, brightness: 0.80)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: bubbleRadius, style: .continuous)
            )
            .shadow(color: Color(hue: 0.64, saturation: 0.8, brightness: 0.7).opacity(0.35),
                    radius: 12, x: 0, y: 6)
            .containerRelativeFrame(.horizontal, alignment: .trailing) { width, _ in
                min(width, width * maxWidthFraction)
            }
            .textSelection(.enabled)
            .transition(.asymmetric(
                insertion: .scale(scale: 0.85, anchor: .bottomTrailing)
                    .combined(with: .opacity),
                removal: .opacity
            ))
    }

    // MARK: - Assistant Bubble
    // Liquid Glass material with a very subtle indigo tint overlay so it reads
    // as "Aura's colour" while remaining readable over both mesh backgrounds.

    private var assistantBubble: some View {
        HStack(alignment: .bottom, spacing: 0) {
            // Aura avatar glyph
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hue: 0.55, saturation: 0.7, brightness: 1.0),
                                     Color(hue: 0.62, saturation: 0.8, brightness: 0.9)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 28, height: 28)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.bottom, 4)

            Group {
                if message.text.isEmpty && isStreaming {
                    ThinkingDotsView()
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                } else {
                    markdownBubbleContent
                }
            }
            // Subtle indigo tint on top of the standard glass material.
            .glassEffect(
                .regular.tint(Color(hue: 0.63, saturation: 0.4, brightness: 0.9).opacity(0.08)),
                in: RoundedRectangle(cornerRadius: bubbleRadius, style: .continuous)
            )
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                min(width, width * maxWidthFraction)
            }
            .padding(.leading, 8)
        }
        .transition(.asymmetric(
            insertion: .scale(scale: 0.85, anchor: .bottomLeading)
                .combined(with: .opacity),
            removal: .opacity
        ))
    }

    // MARK: - Markdown Content

    /// Renders the assistant's reply with full Markdown support.
    /// The streaming cursor is overlaid so it doesn't interfere with layout.
    @ViewBuilder
    private var markdownBubbleContent: some View {
        Text(.init(message.text))          // LocalizedStringKey initialiser enables Markdown
            .font(.body)
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .overlay(alignment: .bottomTrailing) {
                if isStreaming {
                    Text("▎")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 16)
                        .padding(.bottom, 12)
                }
            }
            .textSelection(.enabled)
    }
}

// MARK: - Thinking Dots Indicator

private struct ThinkingDotsView: View {
    @State private var phase: Int = 0

    private let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Color.secondary.opacity(i == phase ? 1.0 : 0.3))
                    .frame(width: 7, height: 7)
                    .scaleEffect(i == phase ? 1.2 : 0.9)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: phase)
            }
        }
        .onReceive(timer) { _ in
            phase = (phase + 1) % 3
        }
    }
}

// MARK: - Previews

#Preview("User Message") {
    MessageCell(
        message: ChatMessage(
            text: "Can you explain how FoundationModels works?",
            role: .user
        )
    )
    .padding(.vertical, 8)
    .background(Color(.systemGroupedBackground))
}

#Preview("Assistant Message — Markdown") {
    MessageCell(
        message: ChatMessage(
            text: """
            Sure! Here's a quick example:

            ```swift
            let session = LanguageModelSession(model: .default)
            let response = try await session.respond(to: "Hello!")
            ```

            - **Fast**: runs on the Neural Engine
            - **Private**: no network calls
            """,
            role: .assistant
        ),
        isStreaming: false
    )
    .padding(.vertical, 8)
    .background(Color(.systemGroupedBackground))
}

#Preview("Streaming Assistant") {
    MessageCell(
        message: ChatMessage(text: "Generating a response", role: .assistant),
        isStreaming: true
    )
    .padding(.vertical, 8)
    .background(Color(.systemGroupedBackground))
}

#Preview("Empty Streaming Bubble") {
    MessageCell(
        message: ChatMessage(text: "", role: .assistant),
        isStreaming: true
    )
    .padding(.vertical, 8)
    .background(Color(.systemGroupedBackground))
}

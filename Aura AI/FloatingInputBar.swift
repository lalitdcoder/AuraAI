//
//  FloatingInputBar.swift
//  Aura AI
//
//  Liquid Glass floating input capsule. The send/stop button morphs between
//  states using @Namespace + glassEffectID so the material physically
//  transitions rather than cross-fading.
//

import SwiftUI

// MARK: - Floating Input Bar

struct FloatingInputBar: View {

    @Binding var text: String
    let isGenerating: Bool
    let canSend: Bool
    let onSend: () -> Void
    let onStop: () -> Void

    @Namespace private var morphNamespace
    @FocusState private var isTextFieldFocused: Bool

    // Keep the bar from collapsing on empty input.
    private let minBarHeight: CGFloat = 52

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            textField
            actionButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    // MARK: - Text Field

    private var textField: some View {
        TextField("Message Aura…", text: $text, axis: .vertical)
            .font(.body)
            .lineLimit(1...6)
            .focused($isTextFieldFocused)
            .submitLabel(.send)
            .onSubmit {
                if canSend { onSend() }
            }
            .frame(minHeight: 32)
            .padding(.vertical, 2)
    }

    // MARK: - Action Button (morphing Send ↔ Stop)

    @ViewBuilder
    private var actionButton: some View {
        if isGenerating {
            stopButton
        } else {
            sendButton
        }
    }

    private var sendButton: some View {
        Button(action: onSend) {
            Image(systemName: "arrow.up")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(
                    LinearGradient(
                        colors: canSend
                            ? [Color(hue: 0.62, saturation: 0.85, brightness: 0.95),
                               Color(hue: 0.67, saturation: 0.90, brightness: 0.80)]
                            : [Color.secondary.opacity(0.4), Color.secondary.opacity(0.3)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Circle()
                )
        }
        .disabled(!canSend)
        .glassEffectID("actionButton", in: morphNamespace)
        .animation(.spring(response: 0.38, dampingFraction: 0.7), value: canSend)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private var stopButton: some View {
        Button(action: onStop) {
            Image(systemName: "stop.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(
                    LinearGradient(
                        colors: [Color(hue: 0.0, saturation: 0.75, brightness: 0.90),
                                 Color(hue: 0.03, saturation: 0.85, brightness: 0.75)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Circle()
                )
        }
        .glassEffectID("actionButton", in: morphNamespace)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }
}

// MARK: - Previews

#Preview("Idle — Empty") {
    ZStack(alignment: .bottom) {
        Color(.systemGroupedBackground).ignoresSafeArea()
        FloatingInputBar(
            text: .constant(""),
            isGenerating: false,
            canSend: false,
            onSend: {},
            onStop: {}
        )
    }
}

#Preview("Idle — With Text") {
    ZStack(alignment: .bottom) {
        Color(.systemGroupedBackground).ignoresSafeArea()
        FloatingInputBar(
            text: .constant("Explain FoundationModels to me"),
            isGenerating: false,
            canSend: true,
            onSend: {},
            onStop: {}
        )
    }
}

#Preview("Generating") {
    ZStack(alignment: .bottom) {
        Color(.systemGroupedBackground).ignoresSafeArea()
        FloatingInputBar(
            text: .constant(""),
            isGenerating: true,
            canSend: false,
            onSend: {},
            onStop: {}
        )
    }
}

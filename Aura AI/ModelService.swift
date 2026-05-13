//
//  ModelService.swift
//  Aura AI
//
//  Abstraction layer over Apple's FoundationModels framework.
//  Handles session lifecycle, prompt formatting, and streaming token delivery.
//

import Foundation
import FoundationModels

// MARK: - Streaming Token

/// A single streamed token fragment delivered from the on-device model.
struct StreamToken: Sendable {
    let text: String
}

// MARK: - Model Availability

enum ModelAvailability {
    case available
    case unavailable(reason: String)
}

// MARK: - Model Service Protocol

/// Contract for the AI model back-end. Allows easy swapping / mocking in tests.
protocol ModelServiceProtocol: Sendable {
    var availability: ModelAvailability { get async }
    func generateStream(prompt: String) -> AsyncThrowingStream<StreamToken, Error>
}

// MARK: - Live Implementation

/// Production service backed by `FoundationModels.LanguageModelSession`.
/// Each call receives a fresh, non-reused session so history is managed at the
/// ViewModel layer rather than inside the model context.
actor ModelService: ModelServiceProtocol {

    // MARK: System prompt
    // `let` constants on an actor are immutable and nonisolated-accessible.
    private let systemPrompt = """
    You are Aura, a thoughtful and concise AI assistant running entirely on-device. \
    You have no internet access. Respond clearly and helpfully. \
    Keep answers focused and avoid unnecessary padding.
    """

    // MARK: Availability

    /// Marked `nonisolated` so the actor satisfies the Sendable protocol requirement
    /// without an isolation mismatch. `SystemLanguageModel.default` is safe to
    /// read from any concurrency context.
    nonisolated var availability: ModelAvailability {
        get async {
            let model = SystemLanguageModel.default
            switch model.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                // UnavailableReason is not Error — use String(describing:) instead
                // of the non-existent .localizedDescription.
                return .unavailable(reason: String(describing: reason))
            @unknown default:
                return .unavailable(reason: "Unknown availability state.")
            }
        }
    }

    // MARK: Streaming

    /// Returns an `AsyncThrowingStream` that yields one `StreamToken` per new
    /// piece of text. `streamResponse` emits cumulative `Snapshot` values, so
    /// we diff against `previousLength` and yield only the new delta each time.
    nonisolated func generateStream(prompt: String) -> AsyncThrowingStream<StreamToken, Error> {
        // Capturing the `let` constant is safe from a nonisolated context
        // because immutable actor-stored `let`s are inherently Sendable.
        let systemPrompt = self.systemPrompt

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let session = LanguageModelSession(
                        model: .default,
                        instructions: systemPrompt
                    )

                    var previousLength = 0
                    for try await snapshot in session.streamResponse(to: prompt) {
                        guard !Task.isCancelled else { break }
                        // snapshot.content is Content.PartiallyGenerated, which
                        // resolves to String when Content == String. It holds the
                        // full accumulated response so far — we diff to get the delta.
                        let fullText = snapshot.content
                        let newText = String(fullText.dropFirst(previousLength))
                        if !newText.isEmpty {
                            continuation.yield(StreamToken(text: newText))
                        }
                        previousLength = fullText.count
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}

// MARK: - Mock Implementation (for Previews & Tests)

/// Simulates streaming with a fixed delay between tokens. Safe to use in
/// SwiftUI `#Preview` blocks and XCTest targets without any hardware.
actor MockModelService: ModelServiceProtocol {

    nonisolated var availability: ModelAvailability {
        get async { .available }
    }

    nonisolated func generateStream(prompt: String) -> AsyncThrowingStream<StreamToken, Error> {
        let words = """
        Hello! I'm Aura, your fully on-device AI assistant. \
        I'm running locally on your Apple Silicon chip using the \
        FoundationModels framework — no internet required. \
        How can I help you today?
        """.components(separatedBy: " ")

        return AsyncThrowingStream { continuation in
            Task {
                for word in words {
                    try? await Task.sleep(for: .milliseconds(60))
                    continuation.yield(StreamToken(text: word + " "))
                }
                continuation.finish()
            }
        }
    }
}

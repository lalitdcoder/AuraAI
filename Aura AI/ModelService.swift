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
    /// Generates a short title summarising the given exchange. Returns nil on failure.
    func generateTitle(userPrompt: String, assistantReply: String) async -> String?
}

// MARK: - Live Implementation

/// Production service backed by `FoundationModels.LanguageModelSession`.
/// Each call receives a fresh, non-reused session so history is managed at the
/// ViewModel layer rather than inside the model context.
actor ModelService: ModelServiceProtocol {

    // MARK: System prompts
    private let chatSystemPrompt = """
    You are Aura, a thoughtful and concise AI assistant running entirely on-device. \
    You have no internet access. Respond clearly and helpfully. \
    Keep answers focused and avoid unnecessary padding. \
    When writing code, use fenced Markdown code blocks with the language identifier.
    """

    private let titleSystemPrompt = """
    You are a title generator. Given a user message and an AI response, \
    produce a 3–5 word title that captures the topic. \
    Return ONLY the title — no quotes, no punctuation at the end, no explanation.
    """

    // MARK: Availability

    nonisolated var availability: ModelAvailability {
        get async {
            let model = SystemLanguageModel.default
            switch model.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                return .unavailable(reason: String(describing: reason))
            @unknown default:
                return .unavailable(reason: "Unknown availability state.")
            }
        }
    }

    // MARK: Chat Streaming

    /// Returns an `AsyncThrowingStream` that yields one `StreamToken` per new
    /// piece of text. Uses a String.Index cursor for robust Unicode-safe diffing.
    nonisolated func generateStream(prompt: String) -> AsyncThrowingStream<StreamToken, Error> {
        let systemPrompt = self.chatSystemPrompt

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let session = LanguageModelSession(
                        model: .default,
                        instructions: systemPrompt
                    )

                    var previousIndex: String.Index? = nil

                    for try await snapshot in session.streamResponse(to: prompt) {
                        guard !Task.isCancelled else { break }

                        let fullText = snapshot.content
                        let startIndex = previousIndex ?? fullText.startIndex
                        guard startIndex < fullText.endIndex else { continue }

                        let newText = String(fullText[startIndex...])
                        if !newText.isEmpty {
                            continuation.yield(StreamToken(text: newText))
                        }
                        previousIndex = fullText.endIndex
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    // MARK: Title Generation

    /// Runs a separate, non-streaming inference call to produce a compact title.
    /// Runs nonisolated so it can be awaited from @MainActor code without a hop.
    nonisolated func generateTitle(userPrompt: String, assistantReply: String) async -> String? {
        let systemPrompt = self.titleSystemPrompt
        let combinedPrompt = """
        User: \(userPrompt)
        Assistant: \(assistantReply.prefix(400))
        """
        do {
            let session = LanguageModelSession(
                model: .default,
                instructions: systemPrompt
            )
            let response = try await session.respond(to: combinedPrompt)
            let title = response.content
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            return title.isEmpty ? nil : title
        } catch {
            return nil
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

    nonisolated func generateTitle(userPrompt: String, assistantReply: String) async -> String? {
        try? await Task.sleep(for: .milliseconds(200))
        return "Mock Chat Title"
    }
}

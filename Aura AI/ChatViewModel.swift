//
//  ChatViewModel.swift
//  Aura AI
//
//  MVVM ViewModel: owns chat history, drives async streaming,
//  and persists conversations locally via SwiftData.
//

import Foundation
import SwiftUI
import SwiftData
import Observation

// MARK: - Chat Message Model

struct ChatMessage: Identifiable, Equatable {
    let id: UUID
    var text: String
    let role: Role
    let timestamp: Date

    enum Role: Equatable {
        case user
        case assistant
    }

    init(id: UUID = UUID(), text: String, role: Role, timestamp: Date = .now) {
        self.id = id
        self.text = text
        self.role = role
        self.timestamp = timestamp
    }
}

// MARK: - Generation State

enum GenerationState: Equatable {
    case idle
    case generating
    case error(String)
}

// MARK: - Chat ViewModel

@Observable
@MainActor
final class ChatViewModel {

    // MARK: Published State
    private(set) var messages: [ChatMessage] = []
    private(set) var generationState: GenerationState = .idle
    var inputText: String = ""

    // MARK: Private — AI
    private let modelService: any ModelServiceProtocol
    private var activeGenerationTask: Task<Void, Never>?

    // MARK: Private — Persistence
    private var modelContext: ModelContext?
    private var currentThread: ChatThread?
    /// IDs already flushed to SwiftData so we never double-insert.
    private var persistedMessageIDs: Set<UUID> = []

    // MARK: Init

    /// Production init — creates the live ModelService inside the body
    /// to satisfy Swift 6 @MainActor isolation rules.
    convenience init() {
        self.init(modelService: ModelService())
    }

    init(modelService: any ModelServiceProtocol) {
        self.modelService = modelService
    }

    // MARK: Computed

    var isGenerating: Bool { generationState == .generating }

    var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isGenerating
    }

    var modelDisplayName: String { "On-Device · Apple Intelligence" }

    // MARK: ModelContext Injection

    /// Called from the view via `.task` after the environment's ModelContext is available.
    func configureModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: Public API

    func sendMessage() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isGenerating else { return }

        let userMessage = ChatMessage(text: trimmed, role: .user)
        messages.append(userMessage)
        inputText = ""

        var assistantMessage = ChatMessage(text: "", role: .assistant)
        messages.append(assistantMessage)
        let assistantID = assistantMessage.id

        // Create a SwiftData thread on the first exchange.
        createThreadIfNeeded(title: trimmed)

        generationState = .generating

        activeGenerationTask = Task {
            do {
                let stream = await modelService.generateStream(prompt: trimmed)

                for try await token in stream {
                    guard !Task.isCancelled else { break }
                    if let index = messages.firstIndex(where: { $0.id == assistantID }) {
                        messages[index].text += token.text
                    }
                }

                generationState = .idle
                persistNewMessages()

            } catch is CancellationError {
                generationState = .idle
                persistNewMessages() // Preserve partial responses.
            } catch {
                generationState = .error(error.localizedDescription)
                if let index = messages.firstIndex(where: { $0.id == assistantID }) {
                    messages[index].text = "Something went wrong. Please try again."
                }
            }
        }
    }

    func stopGeneration() {
        activeGenerationTask?.cancel()
        activeGenerationTask = nil
        generationState = .idle
    }

    /// Clears in-memory state and starts a fresh conversation.
    /// The previous thread remains in SwiftData and is accessible from History.
    func clearHistory() {
        stopGeneration()
        messages.removeAll()
        currentThread = nil
        persistedMessageIDs = []
    }

    /// Restores a persisted thread from History into the active view.
    func loadThread(_ thread: ChatThread) {
        stopGeneration()
        currentThread = thread
        persistedMessageIDs = Set(thread.messages.map(\.id))
        messages = thread.messages
            .sorted { $0.timestamp < $1.timestamp }
            .map { ChatMessage(id: $0.id, text: $0.content,
                               role: $0.isUser ? .user : .assistant,
                               timestamp: $0.timestamp) }
    }

    // MARK: Private — Persistence Helpers

    private func createThreadIfNeeded(title: String) {
        guard currentThread == nil, let ctx = modelContext else { return }
        let thread = ChatThread(title: String(title.prefix(60)))
        ctx.insert(thread)
        currentThread = thread
    }

    /// Inserts only messages not yet in SwiftData, then saves.
    private func persistNewMessages() {
        guard let thread = currentThread, let ctx = modelContext else { return }
        for msg in messages {
            guard !persistedMessageIDs.contains(msg.id) else { continue }
            let pm = PersistentMessage(id: msg.id,
                                       content: msg.text,
                                       isUser: msg.role == .user,
                                       timestamp: msg.timestamp)
            thread.messages.append(pm)
            persistedMessageIDs.insert(msg.id)
        }
        try? ctx.save()
    }
}

// MARK: - Preview ViewModel

extension ChatViewModel {
    static var preview: ChatViewModel {
        let vm = ChatViewModel(modelService: MockModelService())
        vm.messages = [
            ChatMessage(text: "Hey Aura, what can you help me with?",
                        role: .user, timestamp: .now.addingTimeInterval(-120)),
            ChatMessage(text: "I can help you draft emails, answer questions, brainstorm ideas, summarize text — all fully offline. What would you like to explore?",
                        role: .assistant, timestamp: .now.addingTimeInterval(-90)),
            ChatMessage(text: "Can you explain how FoundationModels works?",
                        role: .user, timestamp: .now.addingTimeInterval(-30)),
            ChatMessage(text: "FoundationModels is Apple's first-party Swift SDK for running large language models entirely on-device using the Neural Engine. It exposes a session-based API with async streaming — no server, no network, no data leaving your device.",
                        role: .assistant, timestamp: .now),
        ]
        return vm
    }
}

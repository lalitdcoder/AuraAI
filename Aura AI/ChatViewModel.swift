//
//  ChatViewModel.swift
//  Aura AI
//
//  MVVM ViewModel: owns chat history, drives async streaming,
//  persists conversations locally via SwiftData, and auto-generates titles.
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
    /// True only while the title is being generated after the first exchange.
    private(set) var isGeneratingTitle: Bool = false
    var inputText: String = ""

    // MARK: Model Availability
    private(set) var modelAvailability: ModelAvailability = .available

    // MARK: Private — AI
    private let modelService: any ModelServiceProtocol
    private var activeGenerationTask: Task<Void, Never>?

    // MARK: Private — Persistence
    private var modelContext: ModelContext?
    private var currentThread: ChatThread?
    /// IDs already flushed to SwiftData so we never double-insert.
    private var persistedMessageIDs: Set<UUID> = []
    /// Tracks whether this thread has had its title generated yet.
    private var titleHasBeenGenerated: Bool = false

    // MARK: Init

    convenience init() {
        self.init(modelService: ModelService())
    }

    init(modelService: any ModelServiceProtocol) {
        self.modelService = modelService
    }

    // MARK: Computed

    var isGenerating: Bool { generationState == .generating }

    var canSend: Bool {
        guard case .available = modelAvailability else { return false }
        return !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isGenerating
    }

    var modelDisplayName: String { "On-Device · Apple Intelligence" }

    // MARK: ModelContext Injection

    /// Called from the view via `.task` after the environment's ModelContext is available.
    func configureModelContext(_ context: ModelContext) {
        self.modelContext = context
        Task { await checkAvailability() }
    }

    // MARK: Availability Check

    private func checkAvailability() async {
        modelAvailability = await modelService.availability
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

        // Create a SwiftData thread on the first exchange with a placeholder title.
        createThreadIfNeeded()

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

                // Generate a smart title after the very first complete exchange.
                if !titleHasBeenGenerated {
                    let reply = messages.last(where: { $0.role == .assistant })?.text ?? ""
                    await generateThreadTitle(userPrompt: trimmed, assistantReply: reply)
                }

            } catch is CancellationError {
                generationState = .idle
                persistNewMessages()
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
    func clearHistory() {
        stopGeneration()
        messages.removeAll()
        currentThread = nil
        persistedMessageIDs = []
        titleHasBeenGenerated = false
    }

    /// Restores a persisted thread from History into the active view.
    func loadThread(_ thread: ChatThread) {
        stopGeneration()
        currentThread = thread
        persistedMessageIDs = Set(thread.messages.map(\.id))
        titleHasBeenGenerated = true   // Don't re-generate for loaded threads.
        messages = thread.messages
            .sorted { $0.timestamp < $1.timestamp }
            .map { ChatMessage(id: $0.id, text: $0.content,
                               role: $0.isUser ? .user : .assistant,
                               timestamp: $0.timestamp) }
    }

    // MARK: Private — Persistence Helpers

    /// Creates a new thread with a placeholder title immediately so it appears
    /// in History right away. The real title is filled in after the first reply.
    private func createThreadIfNeeded() {
        guard currentThread == nil, let ctx = modelContext else { return }
        let thread = ChatThread(title: "New Chat")
        ctx.insert(thread)
        currentThread = thread
    }

    /// Generates a smart title via a hidden model call and updates SwiftData.
    private func generateThreadTitle(userPrompt: String, assistantReply: String) async {
        guard let thread = currentThread, let ctx = modelContext else { return }
        isGeneratingTitle = true
        defer { isGeneratingTitle = false }

        if let title = await modelService.generateTitle(
            userPrompt: userPrompt,
            assistantReply: assistantReply
        ) {
            thread.title = title
            try? ctx.save()
        }
        titleHasBeenGenerated = true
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
            ChatMessage(
                text: """
                I can help you **draft emails**, answer questions, brainstorm ideas, \
                and summarize text — all fully offline.

                Here's a quick example in Swift:
                ```swift
                let session = LanguageModelSession(model: .default)
                let response = try await session.respond(to: "Hello!")
                print(response.content)
                ```

                What would you like to explore?
                """,
                role: .assistant, timestamp: .now.addingTimeInterval(-90)),
            ChatMessage(text: "Can you explain how FoundationModels works?",
                        role: .user, timestamp: .now.addingTimeInterval(-30)),
            ChatMessage(text: "FoundationModels is Apple's first-party Swift SDK for running large language models entirely on-device using the Neural Engine. It exposes a session-based API with async streaming — no server, no network, no data leaving your device.",
                        role: .assistant, timestamp: .now),
        ]
        return vm
    }
}

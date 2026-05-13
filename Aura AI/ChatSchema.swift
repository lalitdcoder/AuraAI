//
//  ChatSchema.swift
//  Aura AI
//
//  SwiftData persistence schema. Uses `PersistentMessage` to avoid
//  collision with the in-memory `ChatMessage` struct in ChatViewModel.
//

import Foundation
import SwiftData

// MARK: - ChatThread

/// A single conversation session stored on-device.
@Model
final class ChatThread {

    @Attribute(.unique) var id: UUID
    var title: String
    var creationDate: Date

    /// Cascading delete — removing a thread removes all its messages.
    @Relationship(deleteRule: .cascade, inverse: \PersistentMessage.thread)
    var messages: [PersistentMessage]

    init(title: String) {
        self.id = UUID()
        self.title = title
        self.creationDate = .now
        self.messages = []
    }
}

// MARK: - PersistentMessage

/// A single persisted chat bubble belonging to a `ChatThread`.
@Model
final class PersistentMessage {

    @Attribute(.unique) var id: UUID
    var content: String
    var isUser: Bool
    var timestamp: Date
    var thread: ChatThread?

    init(id: UUID = UUID(), content: String, isUser: Bool, timestamp: Date = .now) {
        self.id = id
        self.content = content
        self.isUser = isUser
        self.timestamp = timestamp
    }
}

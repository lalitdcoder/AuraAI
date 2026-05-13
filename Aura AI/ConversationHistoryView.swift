//
//  ConversationHistoryView.swift
//  Aura AI
//
//  Sheet-presented history drawer listing past ChatThread sessions.
//  Uses @Query for live, sorted results directly from the SwiftData store.
//

import SwiftUI
import SwiftData

// MARK: - Conversation History View

struct ConversationHistoryView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \ChatThread.creationDate, order: .reverse)
    private var threads: [ChatThread]

    /// Called when the user taps a thread row; parent loads it into the ViewModel.
    let onSelect: (ChatThread) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if threads.isEmpty {
                    emptyState
                } else {
                    threadList
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(.secondary)

            Text("No History Yet")
                .font(.title3.bold())

            Text("Your conversations will appear here\nonce you start chatting with Aura.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Thread List

    private var threadList: some View {
        List {
            ForEach(threads) { thread in
                Button {
                    onSelect(thread)
                    dismiss()
                } label: {
                    threadRow(thread)
                }
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(Color(uiColor: .separator).opacity(0.4))
            }
            .onDelete { indexSet in
                for index in indexSet {
                    modelContext.delete(threads[index])
                }
                try? modelContext.save()
            }
        }
        .listStyle(.plain)
    }

    private func threadRow(_ thread: ChatThread) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(thread.title)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            HStack(spacing: 5) {
                Text(thread.creationDate, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("·")
                    .foregroundStyle(.tertiary)

                Text("\(thread.messages.count) message\(thread.messages.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

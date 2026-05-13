//
//  ChatView.swift
//  Aura AI
//
//  Root view: coordinates the scrollable message list and the floating
//  Liquid Glass input bar. The input bar is attached via .safeAreaInset
//  so the system keyboard guide automatically animates it upward.
//

import SwiftUI
import SwiftData

// MARK: - Chat View

struct ChatView: View {

    @State private var viewModel: ChatViewModel
    @State private var showHistory = false

    /// Drives `.preferredColorScheme` in ContentView. Persisted via AppStorage.
    @Binding var isDarkMode: Bool

    // Dynamic theming & SwiftData context from the environment.
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext

    /// Production init — light/dark toggle managed by ContentView.
    init(isDarkMode: Binding<Bool> = .constant(true)) {
        _viewModel = State(initialValue: ChatViewModel())
        _isDarkMode = isDarkMode
    }

    /// Explicit init for previews and tests.
    init(viewModel: ChatViewModel, isDarkMode: Binding<Bool> = .constant(true)) {
        _viewModel = State(initialValue: viewModel)
        _isDarkMode = isDarkMode
    }

    var body: some View {
        NavigationStack {
            messageList
                .background { meshBackground }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbarContent }
                .sheet(isPresented: $showHistory) {
                    ConversationHistoryView { thread in
                        viewModel.loadThread(thread)
                    }
                }
        }
        // Wire the SwiftData context into the ViewModel once the view appears.
        .task {
            viewModel.configureModelContext(modelContext)
        }
    }

    // MARK: - Background

    /// Mesh gradient that adapts its palette to the active color scheme.
    private var meshBackground: some View {
        let isDark = colorScheme == .dark
        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [0.6, 0.4], [1.0, 0.5],
                [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
            ],
            colors: isDark ? darkMeshColors : lightMeshColors
        )
        .ignoresSafeArea()
    }

    private var darkMeshColors: [Color] {[
        Color(hue: 0.60, saturation: 0.30, brightness: 0.12),
        Color(hue: 0.62, saturation: 0.25, brightness: 0.10),
        Color(hue: 0.64, saturation: 0.35, brightness: 0.14),
        Color(hue: 0.58, saturation: 0.20, brightness: 0.10),
        Color(hue: 0.63, saturation: 0.40, brightness: 0.18),
        Color(hue: 0.66, saturation: 0.30, brightness: 0.12),
        Color(hue: 0.60, saturation: 0.15, brightness: 0.08),
        Color(hue: 0.62, saturation: 0.25, brightness: 0.10),
        Color(hue: 0.65, saturation: 0.35, brightness: 0.13)
    ]}

    private var lightMeshColors: [Color] {[
        Color(hue: 0.60, saturation: 0.10, brightness: 0.96),
        Color(hue: 0.62, saturation: 0.08, brightness: 0.98),
        Color(hue: 0.64, saturation: 0.12, brightness: 0.95),
        Color(hue: 0.58, saturation: 0.07, brightness: 0.97),
        Color(hue: 0.63, saturation: 0.14, brightness: 0.93),
        Color(hue: 0.66, saturation: 0.10, brightness: 0.96),
        Color(hue: 0.60, saturation: 0.06, brightness: 0.98),
        Color(hue: 0.62, saturation: 0.09, brightness: 0.97),
        Color(hue: 0.65, saturation: 0.12, brightness: 0.95)
    ]}

    // MARK: - Message List

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    Color.clear.frame(height: 8)

                    if viewModel.messages.isEmpty {
                        emptyState
                    } else {
                        ForEach(viewModel.messages) { message in
                            MessageCell(
                                message: message,
                                isStreaming: viewModel.isGenerating &&
                                    message.id == viewModel.messages.last?.id &&
                                    message.role == .assistant
                            )
                            .id(message.id)
                        }
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.75), value: viewModel.messages.count)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.last?.text) {
                guard let lastID = viewModel.messages.last?.id else { return }
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo(lastID, anchor: .bottom)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    // ── Thinking / title-generation status pill ──────────────
                    generatingStatusBanner

                    FloatingInputBar(
                        text: $viewModel.inputText,
                        isGenerating: viewModel.isGenerating,
                        canSend: viewModel.canSend,
                        onSend: { viewModel.sendMessage() },
                        onStop: { viewModel.stopGeneration() }
                    )
                    .padding(.bottom, 8)
                }
            }
        }
    }

    // MARK: - Generating Status Banner

    @ViewBuilder
    private var generatingStatusBanner: some View {
        let showThinking = viewModel.isGenerating
        let showTitle    = viewModel.isGeneratingTitle
        let show         = showThinking || showTitle

        HStack(spacing: 6) {
            ProgressView()
                .scaleEffect(0.75)
                .tint(Color(hue: 0.62, saturation: 0.7, brightness: 0.9))
            Text(showTitle ? "Creating title…" : "Aura is thinking…")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .glassEffect(.regular, in: Capsule())
        .padding(.bottom, 6)
        .opacity(show ? 1 : 0)
        .offset(y: show ? 0 : 8)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: show)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 80)

            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hue: 0.55, saturation: 0.7, brightness: 0.9),
                                     Color(hue: 0.63, saturation: 0.85, brightness: 0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 72, height: 72)
                    .shadow(color: Color(hue: 0.62, saturation: 0.8, brightness: 0.7).opacity(0.5),
                            radius: 20, x: 0, y: 8)

                Image(systemName: "sparkles")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 6) {
                Text("Meet Aura")
                    .font(.title2.bold())
                    .foregroundStyle(.primary)

                Text("Your private, on-device AI assistant.\nNo cloud. No tracking. Just intelligence.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            suggestionChips
        }
        .padding(.top, 20)
    }

    // MARK: - Suggestion Chips
    // Three prompts tuned for a 3B on-device model's strengths.
    // "Write code" removed — not suited for a small generalist model.

    private var suggestionChips: some View {
        let suggestions: [(String, String)] = [
            ("Summarize a text",  "doc.text"),
            ("Draft an email",    "envelope"),
            ("Brainstorm ideas",  "lightbulb")
        ]
        return VStack(spacing: 10) {
            ForEach(suggestions, id: \.0) { label, icon in
                Button {
                    viewModel.inputText = label
                    viewModel.sendMessage()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color(hue: 0.62, saturation: 0.7, brightness: 0.9))
                        Text(label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13)
                }
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: 320)
            }
        }
        .padding(.top, 8)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            VStack(spacing: 1) {
                Text("Aura")
                    .font(.headline.bold())
                    .foregroundStyle(.primary)
                Text(viewModel.modelDisplayName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }

        ToolbarItem(placement: .topBarLeading) {
            Button {
                showHistory = true
            } label: {
                Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.system(size: 17, weight: .medium))
            }
        }

        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 4) {
                // Light / dark mode toggle
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        isDarkMode.toggle()
                    }
                } label: {
                    Image(systemName: isDarkMode ? "sun.max" : "moon.stars")
                        .font(.system(size: 17, weight: .medium))
                        .contentTransition(.symbolEffect(.replace))
                }

                // New conversation
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        viewModel.clearHistory()
                    }
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 17, weight: .medium))
                }
                .disabled(viewModel.messages.isEmpty && !viewModel.isGenerating)
            }
        }
    }
}

// MARK: - Previews

#Preview("Live Chat") {
    ChatView(viewModel: .preview)
}

#Preview("Empty State") {
    ChatView(viewModel: ChatViewModel(modelService: MockModelService()))
}

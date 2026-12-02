import SwiftUI
import UIKit

/// Conversational assistant sheet. Keystrokes are held in a purely local
/// `@State` buffer so background model tasks never disturb the text field.
struct AgentChatSheet: View {
    @Bindable var vm: HomeViewModel
    /// A question handed over by a voice command: put in the box, sent only when the person taps send.
    var seed: String? = nil
    @Environment(\.dismiss) private var dismiss
    @FocusState private var inputFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var localInput: String = ""
    @State private var pendingOwnerMessage: String?
    @State private var showOwnerConsent = false
    @State private var showOnlineSetup = false
    /// Message count when the pending request started; only a reply past it animates in.
    @State private var liveReplyFloor: Int?
    /// Live reply height at the last auto-scroll; we follow it a line (≥ 12 pt) at a time.
    @State private var lastFollowHeight: CGFloat = 0
    /// Set when the person drags the conversation back; auto-scroll stops until they send again.
    @State private var userScrolledUp = false
    /// The send in flight, so the composer's Stop button can cancel it.
    @State private var chatTask: Task<Void, Never>?
    @AppStorage("ownerAISharingConsent_v1") private var ownerAISharingConsent = false
    @AppStorage("aiSharingConsent_v1") private var onlineAISharingConsent = false

    /// Starts as a compact popup; drag up for the whole conversation.
    @State private var detent: PresentationDetent = .medium

    var body: some View {
            VStack(spacing: 0) {
                assistantHeader
                Text("AI answers can be wrong and aren't medical advice. Check allergens and ingredients yourself.")
                    .font(.caption2)
                    .foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.bottom, Spacing.xs)
                    .accessibilityIdentifier("chat.disclaimer")
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: Spacing.md) {
                            if vm.chatMessages.isEmpty { emptyPrompt }
                            ForEach(vm.chatMessages) { msg in
                                let live = msg.id == liveReplyID
                                ChatBubble(message: msg, isLive: live,
                                           onFinished: {
                                               liveReplyFloor = nil
                                               // catch the last few points the per-line follow skipped
                                               if !userScrolledUp { proxy.scrollTo(msg.id.uuidString, anchor: .bottom) }
                                           },
                                           onHeightChange: { height in
                                               guard live, !userScrolledUp,
                                                     height - lastFollowHeight >= 12 else { return }
                                               lastFollowHeight = height
                                               proxy.scrollTo(msg.id.uuidString, anchor: .bottom)
                                           })
                                    .id(msg.id.uuidString)
                                    .accessibilityIdentifier(msg.role == "assistant" ? "chat.assistantReply" : "chat.userMessage")
                            }
                            if vm.isChatLoading {
                                // Same place as the reply bubble, which picks up from these dots.
                                GooThinkingBubble()
                                    .padding(.trailing, ChatBubble.farInset)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, Spacing.lg)
                                    .id("typing")
                            }
                            if let notice = vm.chatNotice, !notice.isEmpty {
                                VStack(alignment: .leading, spacing: Spacing.sm) {
                                    Label(notice, systemImage: "exclamationmark.bubble")
                                        .font(.subheadline)
                                        .accessibilityIdentifier("chat.notice")
                                    if needsOnlineSetup { onlineSetupButton }
                                }
                                .padding(Spacing.lg)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                                .padding(.horizontal, Spacing.lg)
                                .id("notice")
                            }
                        }
                        .padding(.vertical, Spacing.lg)
                    }
                    // iOS 17 has no onScrollGeometryChange: a finger pulling the content
                    // down means the person is reading back, so stop following the reply.
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 12).onChanged { drag in
                            if drag.translation.height > 0 && !userScrolledUp { userScrolledUp = true }
                        }
                    )
                    .onChange(of: vm.chatMessages.count) {
                        guard !userScrolledUp else { return }
                        withAnimation(reduceMotion ? .none : .snappyValue) {
                            proxy.scrollTo(vm.chatMessages.last?.id.uuidString ?? "typing", anchor: .bottom)
                        }
                    }
                    .onChange(of: vm.isChatLoading) {
                        if vm.isChatLoading {
                            // The next assistant message after this point is the one that animates.
                            liveReplyFloor = vm.chatMessages.count
                            lastFollowHeight = 0
                            withAnimation(reduceMotion ? .none : .snappyValue) { proxy.scrollTo("typing", anchor: .bottom) }
                        }
                    }
                    .onChange(of: vm.chatNotice) { _, notice in
                        if notice != nil {
                            withAnimation(reduceMotion ? .none : .snappyValue) { proxy.scrollTo("notice", anchor: .bottom) }
                        }
                    }
                }

                inputBar
            }
            // One surface for the whole popup: Nourlo, conversation and composer.
            .background(Color.surfaceGrouped.ignoresSafeArea())
        .presentationDetents([.medium, .large], selection: $detent)
        .onAppear { if let seed, localInput.isEmpty { localInput = seed } }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Radius.sheet)
        .presentationBackground(Color.surfaceGrouped)
        // Sending a message opens the popup fully so the reply has room.
        .onChange(of: vm.chatMessages.count) { _, count in
            if count > 1 { detent = .large }
        }
        .sheet(isPresented: $showOnlineSetup) { ChatAISetupView() }
        .alert("Use AI on your Mac?", isPresented: $showOwnerConsent) {
            Button("Allow and send") {
                ownerAISharingConsent = true
                if let message = pendingOwnerMessage { sendPrepared(message) }
                pendingOwnerMessage = nil
            }
            Button("Not now", role: .cancel) { pendingOwnerMessage = nil }
        } message: {
            Text("AI requests can include your message, nutrition goals, body measurements, food preferences, shopping items, owned food quantities and remaining daily targets. This private test sends them \(OwnerAITestConfiguration.current?.transportDescription ?? "to your Mac") to the model on your Mac. Keep the Mac awake. You can turn sharing off in Profile." as String)
        }
        .onChange(of: vm.chatNotice) { _, notice in
            if UIAccessibility.isVoiceOverRunning, let notice, !notice.isEmpty {
                UIAccessibility.post(notification: .announcement, argument: notice)
            }
        }
    }

    /// The newest assistant message, while it is still streaming in. History renders statically.
    private var liveReplyID: UUID? {
        guard let floor = liveReplyFloor, let last = vm.chatMessages.last,
              last.role == "assistant", vm.chatMessages.count > floor else { return nil }
        return last.id
    }

    private var mood: MascotMood {
        if vm.isChatLoading { return .thinking }
        if vm.lastChatFailed { return .worried }
        return vm.chatMessages.last?.role == "assistant" ? .celebrate : .idle
    }

    /// Nourlo leads the popup: the bowl reacts to what is happening (thinking,
    /// celebrating a reply, offering help) and says what it is doing.
    private var assistantHeader: some View {
        HStack(alignment: .center, spacing: Spacing.md) {
            MascotGuideView(mood: mood, size: 64)
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nourlo")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(Color.labelPrimary)
                if vm.isChatLoading {
                    ThinkingText(phrases: ["Thinking…", "Checking what’s At home…", "Reading your goals…", "Writing a reply…"],
                                 font: .subheadline.weight(.medium), color: .labelSecondary,
                                 label: "Nourlo is working on a reply")
                } else {
                    Text(vm.assistantModeLabel)
                        .font(.subheadline)
                        .foregroundStyle(Color.labelSecondary)
                        .accessibilityIdentifier("chat.assistantMode")
                }
            }
            Spacer(minLength: Spacing.sm)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.labelSecondary)
                    .frame(width: 32, height: 32)
                    .background(Color.surfaceSecondary, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityLabel("Done")
            .accessibilityIdentifier("chat.done")
        }
        .padding(.leading, Spacing.md)
        .padding(.trailing, Spacing.sm)
        .padding(.top, Spacing.lg)
        .padding(.bottom, Spacing.xs)
    }

    /// The first thing in an empty popup: a message from Nourlo, then things to ask.
    private var emptyPrompt: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(needsOnlineSetup
                 ? "Hi! I can answer once online AI is set up. You can write your question first."
                 : "Hi! What would help today? Pick one or ask me anything about meals, groceries or logging.")
                .font(.subheadline)
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
                .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .padding(.trailing, ChatBubble.farInset)
                .fixedSize(horizontal: false, vertical: true)

            if needsOnlineSetup { onlineSetupButton }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.sm) {
                    prompt("Plan a simple meal", text: "Suggest a simple meal using the foods I have.")
                    prompt("Build a grocery list", text: "Help me build a grocery list for my next few meals.")
                    prompt("Estimate a portion", text: "How can I estimate a portion before logging food?")
                }
                .padding(.horizontal, Spacing.lg)
            }
            .padding(.horizontal, -Spacing.lg)
        }
        .padding(.horizontal, Spacing.lg)
    }

    private var needsOnlineSetup: Bool {
        OwnerAITestConfiguration.current == nil && (!AIAccountService.shared.isSignedIn || !onlineAISharingConsent)
    }

    private var onlineSetupButton: some View {
        // A bordered-prominent button took the brand tint as its fill and drew
        // white text on it, which is invisible in dark mode.
        Button {
            inputFocused = false
            showOnlineSetup = true
        } label: {
            Label("Set up online AI", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, Spacing.xl)
                .frame(minHeight: 44)
                .background(Color.dullPink, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityIdentifier("chat.setup")
    }

    private func prompt(_ title: String, text: String) -> some View {
        Button {
            localInput = text
            inputFocused = true
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, Spacing.lg)
                .frame(minHeight: 44)
                .background(Color.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .disabled(vm.isChatLoading)
        .accessibilityHint("Fills the message field. Review it before sending to online AI.")
    }

    /// The backend clamps a chat message to 2,000 characters (`handle_agent_chat`).
    static let messageLimit = 2000

    private var inputBar: some View {
        PromptBox(
            text: $localInput,
            placeholder: "Ask about meals or groceries…",
            isLoading: vm.isChatLoading,
            canSend: canSend,
            limit: Self.messageLimit,
            focused: $inputFocused,
            sendIdentifier: "chat.send",
            onSend: send,
            onStop: stopReply
        )
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.md)
    }

    /// Cancels the request in flight: the model's task sees the cancellation and
    /// drops the reply, and `isChatLoading` turns off when it returns.
    private func stopReply() {
        chatTask?.cancel()
        chatTask = nil
    }

    private var canSend: Bool {
        !localInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !vm.isChatLoading
    }

    private func send() {
        let cleaned = localInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        if OwnerAITestConfiguration.current != nil && !ownerAISharingConsent {
            pendingOwnerMessage = cleaned
            showOwnerConsent = true
            return
        }
        // Keep the typed text when sign-in or consent is missing.
        if needsOnlineSetup {
            inputFocused = false
            showOnlineSetup = true
            return
        }
        sendPrepared(cleaned)
    }

    private func sendPrepared(_ cleaned: String) {
        vm.chatInput = cleaned
        localInput = ""
        userScrolledUp = false   // sending means they are back at the conversation's end
        chatTask = Task { await vm.sendChatMessage() }
    }
}

private struct ChatAISetupView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("aiSharingConsent_v1") private var sharingConsent = false

    var body: some View {
        NavigationStack {
            Form {
                AIAccountSection()
                Section {
                    Toggle("Allow online AI suggestions", isOn: $sharingConsent)
                        .toggleStyle(.spring)
                        .accessibilityIdentifier("chat.aiConsent")
                    NavigationLink("Privacy policy") { LegalDocumentView(resource: "Privacy", title: "Privacy policy") }
                } header: {
                    Text("AI sharing")
                } footer: {
                    Text("When enabled, online AI requests send relevant body measurements, goals, dietary preferences, shopping items, owned food quantities, remaining daily targets and messages through Nourlo's backend to Groq. Account access and sharing are separate choices. Turning sharing off stops future AI requests. Read the Privacy Policy before enabling.")
                }
            }
            .navigationTitle("Set up Ask Nourlo")
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }.accessibilityIdentifier("chat.setupDone")
            } }
        }
    }
}
// MARK: - Chat bubble

private struct ChatBubble: View {
    let message: ChatMessage
    /// The newest reply: it opens out of the thinking dots and streams in.
    var isLive = false
    var onFinished: () -> Void = {}
    var onHeightChange: (CGFloat) -> Void = { _ in }
    var isUser: Bool { message.role == "user" }
    /// The gap on the far side of a bubble, so whose message it is reads at a glance.
    static let farInset: CGFloat = Spacing.xxl + Spacing.xl

    var body: some View {
        Group {
            if isLive && !isUser {
                GooThinkingBubble(isAnswered: true, accessibilityText: message.content) {
                    StreamingReplyText(text: message.content, delay: 0.6, onFinished: onFinished)
                        .modifier(BubbleText(isUser: false))
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeightChange($0) }
            } else {
                // What was typed or answered, never looked up as interface text.
                Text(verbatim: message.content)
                    .modifier(BubbleText(isUser: isUser))
                    .background(
                        isUser ? Color.dullPink : Color.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                    )
            }
        }
        .padding(isUser ? .leading : .trailing, Self.farInset)
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .padding(.horizontal, Spacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isUser ? String(localized: "You: \(message.content)", bundle: .app) : String(localized: "Nourlo: \(message.content)", bundle: .app))
    }
}

private struct BubbleText: ViewModifier {
    let isUser: Bool
    func body(content: Content) -> some View {
        content
            .font(.subheadline)
            .foregroundStyle(isUser ? Color.onAccent : Color.labelPrimary)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
    }
}

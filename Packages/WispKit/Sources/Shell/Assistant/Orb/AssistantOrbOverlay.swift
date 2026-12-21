import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// The assistant's orb over the page's top corner, with what comes out of it: the question field, which grows out of
/// its side, and the answer, which grows out of the droplet it lets go (`OrbAnswerCard`).
///
/// Click it to ask, click it again to send, close or stop. Drag it along the top edge when it covers something.
struct AssistantOrbOverlay: View {
    let model: BrowserWindowModel
    /// The orb's distance from the right edge while it's being dragged.
    @State private var dragged: Double?

    private static let space = "assistant orb"

    var body: some View {
        let orb = model.orb
        GeometryReader { proxy in
            if model.showsOrb {
                let place = OrbPlacement(page: proxy.size, inset: dragged ?? model.settings.settings.assistantOrbInset,
                                         drop: isCornerTaken ? 44 : 0)
                OrbLayer(model: model, place: place, dragged: $dragged, space: Self.space)
                    .animation(model.motion.animation, value: isCornerTaken)
                    .transition(.opacity)
            }
        }
        .coordinateSpace(.named(Self.space))
        .animation(model.motion.animation, value: model.showsOrb)
        .onChange(of: model.showsOrb) { _, shows in
            // Its field would come back without the keyboard; the answer keeps until the page does.
            if !shows { orb.closeField(.off) }
        }
        .onChange(of: model.chatEngine) {
            (model.assistantState as? AssistantChat)?.followEngine()
            if orb.state.hasAnswer || orb.state.stage != .resting { orb.reset() }
            if orb.state.isAsking, !model.chatIsAvailable, model.showsOrb { model.continueOrbInPanel() }
        }
        .onChange(of: model.sidePanel) { _, panel in
            if panel == .assistant { orb.reset() }
        }
    }

    /// The find bar or Reader's buttons are in the corner: the orb waits below them.
    private var isCornerTaken: Bool {
        model.find.isPresented || model.selectedTab.map { model.readerArticles[$0.id] != nil } == true
    }
}

/// The orb and whatever is out of it right now.
private struct OrbLayer: View {
    let model: BrowserWindowModel
    let place: OrbPlacement
    @Binding var dragged: Double?
    let space: String

    var body: some View {
        let state = model.orb.state
        ZStack(alignment: .topLeading) {
            if state.stage == .dividing || state.hasAnswer || state.stage == .absorbing {
                OrbAnswerCard(model: model, place: place)
                    .offset(x: place.minX, y: place.home.y + OrbPlacement.answerTop)
                    // The way in and out is its own (from the droplet and back).
                    .transition(.identity)
            }
            if state.isAsking {
                OrbField(model: model, place: place)
                    .offset(x: place.minX, y: place.home.y - OrbField.height / 2)
            }
            if let status = workingStatus {
                OrbStatus(text: status)
                    .frame(width: place.width, alignment: place.side < 0 ? .trailing : .leading)
                    .offset(x: place.minX, y: place.home.y + 30)
                    .transition(.opacity)
            }
            OrbButton(model: model, place: place, dragged: $dragged, space: space)
                .position(place.home)
        }
    }

    /// Words under the thinking orb: what it's on ("Reading part 2 of 4…"), or that it's working at all when it can't
    /// show that by moving.
    private var workingStatus: String? {
        guard model.orb.state.stage == .working else { return nil }
        return model.assistantChat.status ?? (model.motion.allowsAmbientMotion ? nil : "Thinking")
    }
}

/// The orb itself, clickable and draggable.
private struct OrbButton: View {
    let model: BrowserWindowModel
    let place: OrbPlacement
    @Binding var dragged: Double?
    let space: String
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.wispLightweight) private var lightweight

    var body: some View {
        let orb = model.orb
        let mood = orb.state.mood(isRunningPlan: isRunningPlan)
        let isResting = mood == .idle || mood == .holding
        // Just drifting is for the window in front, and not worth the battery in Low Power Mode or Lightweight Mode.
        let runs = !isResting || (activeState == .key && !lightweight && !ProcessInfo.processInfo.isLowPowerModeEnabled)
        WispOrb(mood: mood, side: place.side, runs: runs, nudge: orb.nudges)
            .overlay {
                Circle()
                    .fill(.clear)
                    .frame(width: 50, height: 50) // room for its drifting
                    .contentShape(Circle())
                    .onHover { if $0, isResting { orb.nudge() } }
                    .onTapGesture(perform: click)
                    .gesture(drag, isEnabled: canDrag)
                    .wispContextMenu { menu }
                    .wispHelp(label)
                    .accessibilityElement()
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, click)
            }
    }

    private var isRunningPlan: Bool {
        model.orb.state.hasAnswer && model.assistantChat.messages.contains { $0.run?.phase == .running }
    }

    private var canSend: Bool { !model.orb.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var label: String {
        let state = model.orb.state
        if state.stage == .working { return "Stop" }
        if state.isAsking { return canSend ? "Ask" : "Close" }
        return state.hasAnswer ? "Ask a follow-up" : "Ask the assistant"
    }

    private func click() {
        let orb = model.orb
        if orb.state.stage == .working {
            orb.stop(model.assistantChat)
        } else if orb.state.isAsking, canSend {
            model.sendFromOrb()
        } else {
            model.toggleAssistant()
        }
    }

    // MARK: Moving it

    private var canDrag: Bool {
        let state = model.orb.state
        return state.stage == .resting && !state.isAsking && !state.hasAnswer
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named(space))
            .onChanged { dragged = inset(at: $0.location.x) }
            .onEnded { value in
                model.settings.update { $0.assistantOrbInset = inset(at: value.location.x) }
                dragged = nil
            }
    }

    private func inset(at x: Double) -> Double {
        OrbPlacement.clamped(place.pageWidth - x, pageWidth: place.pageWidth)
    }

    @ViewBuilder
    private var menu: some View {
        Button("Open in Side Panel", systemImage: "sidebar.right") { model.continueOrbInPanel() }
        if model.hasReadablePage, model.assistantMode(.pageSummaries) != .off {
            Button("Summarize This Page", systemImage: "text.badge.star") { model.summarizeSelectedPage() }
        }
        if !model.isPrivate {
            Picker("Chat answers from", selection: model.settings.binding(\.chatEngine)) {
                ForEach(ChatEngine.allCases) { Text($0.displayName).tag($0) }
            }
        }
        Divider()
        Button("Move Back to the Corner", systemImage: "arrow.up.right") {
            withMotion(model.motion) { model.settings.update { $0.assistantOrbInset = OrbPlacement.margin } }
        }
        .disabled(model.settings.settings.assistantOrbInset == OrbPlacement.margin)
        Button("Hide the Orb", systemImage: "eye.slash") {
            model.orb.reset()
            withMotion(model.motion) { model.settings.update { $0.assistantOrb = false } }
            model.showPageToolNote("Turn it back on in Settings ▸ Tools ▸ Assistant.")
        }
    }
}

/// What the orb is doing, in a few quiet words.
private struct OrbStatus: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .wispSurface(in: Capsule())
            .allowsHitTesting(false)
    }
}

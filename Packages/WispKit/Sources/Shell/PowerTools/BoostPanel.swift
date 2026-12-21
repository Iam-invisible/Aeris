import AppKit
import Boosts
import BrowserCore
import DesignSystem
import SwiftUI

/// Edits the selected page's boost: hide parts of it, font, width, colors and custom CSS. Every change
/// applies to the open page right away and is saved.
struct BoostPanel: View {
    let model: BrowserWindowModel
    let tools: PowerTools
    @State private var css = ""
    @State private var cssTask: Task<Void, Never>?

    var body: some View {
        if let boost = model.selectedBoost, let site = model.boostSite {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let problem = tools.boosts.problem {
                        Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    }
                    Toggle(isOn: Binding(get: { boost.isEnabled }, set: { on in model.updateSelectedBoost { $0.isEnabled = on } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Boost \(site)").font(.system(size: 13, weight: .semibold))
                            Text("Only you see these changes.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.wisp)
                    let presets = BoostPreset.presets(forSite: site)
                    if !presets.isEmpty { presetSection(boost, presets: presets) }
                    hideSection(boost)
                    styleSection(boost)
                    cssSection
                    if !boost.isEmpty {
                        Button("Remove Boost", role: .destructive) { model.deleteSelectedBoost() }
                            .buttonStyle(.wispLink)
                    }
                }
                .padding(12)
            }
            .onAppear { css = boost.customCSS }
            .onChange(of: boost.id) { css = model.selectedBoost?.customCSS ?? "" }
            .onChange(of: site) { css = model.selectedBoost?.customCSS ?? "" }
        } else {
            Text("Open a website to boost it.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// One-click calm versions of big sites ("YouTube without Shorts").
    private func presetSection(_ boost: Boost, presets: [BoostPreset]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Calm presets").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            ForEach(presets) { preset in
                Toggle(isOn: Binding(get: { boost.isEnabled && preset.isApplied(in: boost) }, set: { on in
                    model.updateSelectedBoost { boost in
                        if on { preset.apply(to: &boost) } else { preset.remove(from: &boost, keeping: presets) }
                    }
                })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(preset.title)
                        Text(preset.summary).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.wisp)
                .controlSize(.small)
            }
        }
    }

    private func hideSection(_ boost: Boost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hide parts of the page").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            if model.isZapping {
                Button("Done Hiding") { model.stopZapping() }
                    .buttonStyle(.wispPrimary)
                Text("Click anything on the page to hide it. Press Esc when you're done.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Choose What to Hide…", systemImage: "eye.slash") { model.startZapping() }
            }
            // Parts hidden by a preset are listed under the preset, not here.
            let presetParts = Set(BoostPreset.presets(forSite: boost.site).filter { $0.isApplied(in: boost) }
                .flatMap(\.hiddenSelectors))
            ForEach(boost.hiddenSelectors.filter { !presetParts.contains($0) }, id: \.self) { selector in
                HStack {
                    Text(selector).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                        .wispHelp(selector)
                    Spacer()
                    Button { model.unhide(selector) } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.wispText)
                        .wispHelp("Show it again")
                }
            }
        }
    }

    private func styleSection(_ boost: Boost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Style").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            WispMenuPicker("Font", selection: Binding(get: { boost.font }, set: { font in model.updateSelectedBoost { $0.font = font } }),
                           options: Array(BoostFont.allCases)) { $0.displayName }
            WispMenuPicker("Width", selection: Binding(get: { boost.pageWidth },
                                                       set: { width in model.updateSelectedBoost { $0.pageWidth = width } }),
                           options: Array(BoostWidth.allCases)) { $0.displayName }
            colorRow("Text", value: boost.textColor) { hex in model.updateSelectedBoost { $0.textColor = hex } }
            colorRow("Background", value: boost.backgroundColor) { hex in
                model.updateSelectedBoost { $0.backgroundColor = hex }
            }
        }
    }

    private func colorRow(_ title: String, value: String?, set: @escaping (String?) -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            WispColorWell(title, hex: Binding(get: { value }, set: { set($0) }))
        }
    }

    private var cssSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Custom CSS").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            TextEditor(text: $css)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
                .onChange(of: css) { _, text in
                    // Applied a moment after typing stops, so half-typed rules don't flash on the page.
                    cssTask?.cancel()
                    cssTask = Task {
                        try? await Task.sleep(for: .milliseconds(500))
                        guard !Task.isCancelled, model.selectedBoost?.customCSS != text else { return }
                        model.updateSelectedBoost { $0.customCSS = text }
                    }
                }
        }
    }
}

import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// What the editor's buttons ask the window to do.
@MainActor
struct AnnotationEditorActions {
    var copy: () -> Void
    var save: () -> Void
    var share: () -> Void
}

/// Holds the AppKit view the share picker is anchored to (the Share button's background).
@MainActor
final class ShareAnchor {
    weak var view: NSView?
}

/// The annotation window's content: the toolbar (tools, colors, undo, copy, save, share) above the canvas,
/// on a dark neutral background so any page stands out.
struct AnnotationEditorView: View {
    @Bindable var document: AnnotationDocument
    let canvas: AnnotationCanvasView
    let motion: MotionPreset
    let actions: AnnotationEditorActions
    let shareAnchor: ShareAnchor

    var body: some View {
        VStack(spacing: 12) {
            toolbar
            CanvasHost(canvas: canvas)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .background(Color(white: 0.11).ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let notice = document.notice {
                Text(notice)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .wispSurface(cornerRadius: 16)
                    .wispShadow()
                    .padding(.bottom, 28)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .environment(\.wispMotion, motion)
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            ForEach(AnnotationTool.allCases) { tool in
                ToolButton(tool: tool, isSelected: document.tool == tool) {
                    withMotion(motion) { document.tool = tool }
                }
            }
            divider
            ForEach(AnnotationColor.palette) { color in
                ColorSwatch(color: color, isSelected: document.color == color) {
                    withMotion(motion) { document.color = color }
                }
            }
            divider
            IconButton("arrow.uturn.backward", help: "Undo", isEnabled: document.history.canUndo) { document.undo() }
            IconButton("arrow.uturn.forward", help: "Redo", isEnabled: document.history.canRedo) { document.redo() }
            Spacer(minLength: 12)
            IconButton("doc.on.doc", help: "Copy", action: actions.copy)
            IconButton("square.and.arrow.down", help: "Save…", action: actions.save)
            IconButton("square.and.arrow.up", help: "Share", action: actions.share)
                .background(ShareAnchorView(anchor: shareAnchor))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .wispSurface(cornerRadius: 12)
    }

    private var divider: some View {
        WispDivider(.vertical)
            .frame(height: 18)
            .padding(.horizontal, 6)
    }
}

/// A tool in the toolbar, filled with the accent color while it's the current one.
private struct ToolButton: View {
    let tool: AnnotationTool
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: tool.systemImage)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.09 : 0)))
                )
                .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.75))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp("\(tool.displayName) (\(String(tool.shortcutKey).uppercased()))")
        .accessibilityLabel(tool.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A color in the toolbar, ringed while it's the current one.
private struct ColorSwatch: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(cgColor: color.cgColor()))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                .frame(width: 16, height: 16)
                .padding(3)
                .overlay(Circle().strokeBorder(Color.primary.opacity(isSelected ? 0.9 : 0), lineWidth: 2))
                .frame(width: 26, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .wispHelp(color.name)
        .accessibilityLabel(color.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Puts the AppKit canvas into the SwiftUI layout.
private struct CanvasHost: NSViewRepresentable {
    let canvas: AnnotationCanvasView

    func makeNSView(context: Context) -> AnnotationCanvasView { canvas }
    func updateNSView(_ nsView: AnnotationCanvasView, context: Context) {}
}

/// An invisible view behind the Share button, so the share menu opens from the button.
private struct ShareAnchorView: NSViewRepresentable {
    let anchor: ShareAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}

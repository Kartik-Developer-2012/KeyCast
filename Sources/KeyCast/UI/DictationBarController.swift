import Foundation
import AppKit
import SwiftUI

private final class DictationPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Floating bottom-center Wispr-Flow-style Dictation capsule bar.
public final class DictationBarController {
    public static let shared = DictationBarController()
    private var panel: DictationPanel?

    public func show() {
        DispatchQueue.main.async {
            if self.panel == nil {
                self.createPanel()
            }
            guard let panel = self.panel else { return }
            let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens[0]
            let width: CGFloat = 216
            let height: CGFloat = 54
            let x = screen.frame.midX - width / 2
            let y = screen.visibleFrame.minY + 28
            panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
            panel.orderFrontRegardless()
        }
    }

    public func hide() {
        DispatchQueue.main.async {
            self.panel?.orderOut(nil)
        }
    }

    private func createPanel() {
        let p = DictationPanel(
            contentRect: NSRect(x: 0, y: 0, width: 216, height: 54),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.isMovableByWindowBackground = true

        let hosting = NSHostingView(rootView: DictationCapsuleView())
        p.contentView = hosting
        self.panel = p
    }
}

private struct DictationCapsuleView: View {
    @ObservedObject var service = DictationService.shared

    var body: some View {
        HStack(spacing: 14) {
            // Left Cancel (X) Circle
            Button(action: { service.cancel() }) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.26))
                        .frame(width: 34, height: 34)
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)
            .help("Cancel Dictation")

            // Center Live Audio-Reactive Dot Waveform
            HStack(spacing: 4) {
                ForEach(0..<service.audioLevels.count, id: \.self) { idx in
                    let level = service.audioLevels[idx]
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 3.2, height: max(4, min(20, 4 + level * 18)))
                        .animation(.easeOut(duration: 0.08), value: level)
                }
            }
            .frame(width: 82, height: 24)

            // Right Stop & Insert (Crimson Red Square-in-Circle matching KeyCast Logo)
            Button(action: { service.finishAndInsert() }) {
                ZStack {
                    Circle()
                        .fill(KeyCastTheme.accent)
                        .frame(width: 34, height: 34)
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 13, height: 13)
                }
            }
            .buttonStyle(.plain)
            .help("Stop & Insert Text")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            Capsule()
                .fill(Color(red: 0.04, green: 0.04, blue: 0.05).opacity(0.94))
        )
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.16), lineWidth: 1.0)
        )
    }
}

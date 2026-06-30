import AppKit
import SwiftUI

/// Observable state the SwiftUI HUD renders.
public final class HUDModel: ObservableObject {
    @Published var state: FlowState = .idle
}

// MARK: - SwiftUI content

struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        HStack(spacing: 9) {
            LogoMark(size: 24)
            statusContent
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous).fill(Color.black.opacity(0.85))
        )
        .overlay(
            Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
        .fixedSize()
    }

    @ViewBuilder
    private var statusContent: some View {
        switch model.state {
        case .listening:
            HStack(spacing: 7) { Waveform(); Text("Listening") }
        case .processing:
            HStack(spacing: 7) {
                ProgressView().controlSize(.small).tint(.white)
                Text("Thinking")
            }
        case .inserting:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Done")
            }
        case .error(let message):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                Text(message).lineLimit(1)
            }
        case .idle:
            EmptyView()
        }
    }
}

/// Simple animated listening waveform.
struct Waveform: View {
    @State private var animating = false
    private let heights: [CGFloat] = [0.4, 0.8, 1.0, 0.6, 0.45]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(heights.indices, id: \.self) { i in
                Capsule()
                    .fill(.white)
                    .frame(width: 2.5, height: animating ? 14 * heights[i] : 4)
                    .animation(
                        .easeInOut(duration: 0.45)
                            .repeatForever()
                            .delay(Double(i) * 0.08),
                        value: animating)
            }
        }
        .frame(height: 16)
        .onAppear { animating = true }
    }
}

// MARK: - Panel host (StatusPresenting)

@MainActor
public final class NotchHUD: StatusPresenting {
    private let panel: NSPanel
    private let model = HUDModel()
    private let hudSide: Config.HUDSide
    private var hideWorkItem: DispatchWorkItem?

    public init(side: Config.HUDSide = .right) {
        self.hudSide = side
        let size = NSSize(width: 200, height: 44)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false

        let host = NSHostingView(rootView: HUDView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        panel.alphaValue = 0
    }

    public func present(_ state: FlowState) {
        model.state = state
        if case .idle = state {
            scheduleHide()
        } else {
            show()
        }
    }

    private func show() {
        hideWorkItem?.cancel()
        reposition()
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 1
        }
    }

    /// Keep the final "Done" state briefly visible before fading out.
    private func scheduleHide() {
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.fadeOut() }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func fadeOut() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak panel] in
            panel?.orderOut(nil)
        })
    }

    /// Position the pill just to the side of the notch (or offset from center on
    /// notch-less displays).
    private func reposition() {
        guard let screen = NSScreen.main else { return }
        let size = panel.frame.size
        let x: CGFloat
        switch hudSide {
        case .right:
            if let aux = screen.auxiliaryTopRightArea {
                x = aux.minX + 14
            } else {
                x = screen.frame.midX + 90
            }
        case .left:
            if let aux = screen.auxiliaryTopLeftArea {
                x = aux.maxX - size.width - 14
            } else {
                x = screen.frame.midX - 90 - size.width
            }
        }
        let y = screen.frame.maxY - size.height - 2
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

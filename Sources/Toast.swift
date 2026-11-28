// the short message shown under the menu bar icon, and the badge on the icon
import Cocoa
import SwiftUI

struct ToastView: View {
    let text: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundColor(color)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.85)))
        .background(RoundedRectangle(cornerRadius: 12).fill(color))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.6)))
        .frame(maxWidth: 320)
        .fixedSize()
    }
}

final class Toast {
    private var panel: NSPanel?
    private var timer: Timer?

    // anchor is the menu bar button in screen coordinates; the panel never takes the focus
    func show(_ view: ToastView, below anchor: NSRect) {
        hide()
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = host
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        var x = anchor.midX - size.width / 2
        if let visible = screen?.visibleFrame { x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8) }
        panel.setFrameOrigin(NSPoint(x: x, y: anchor.minY - size.height - 6))
        panel.orderFrontRegardless()
        self.panel = panel
        // longer messages stay longer
        let timer = Timer(timeInterval: max(1.8, Double(view.text.count) * 0.06), repeats: false) { [weak self] _ in self?.hide() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // released each time, so that nothing stays in memory between messages
    func hide() {
        timer?.invalidate()
        panel?.orderOut(nil)
        panel = nil
    }
}

// the menu bar icon with a green check mark in its corner
func badged(_ icon: NSImage) -> NSImage {
    let size = NSSize(width: 22, height: 18)
    return NSImage(size: size, flipped: false) { _ in
        let tinted = NSImage(size: icon.size, flipped: false) { rect in
            icon.draw(in: rect)
            NSColor.labelColor.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
        NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.white, .systemGreen])
                .applying(.init(pointSize: 10, weight: .bold)))?
            .draw(in: NSRect(x: 11, y: 0, width: 11, height: 11))
        return true
    }
}

import AppKit
import SwiftUI

/// Tracks when the MenuBarExtra window opens and closes, and forwards key events
/// while it is key. SwiftUI's onAppear/onDisappear don't fire reliably for
/// MenuBarExtra windows, but key-window notifications do.
struct MenuWindowObserver: NSViewRepresentable {
    var onOpen: @MainActor () -> Void
    var onClose: @MainActor () -> Void
    var onKeyDown: @MainActor (NSEvent) -> Bool

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.handlers = self
        return view
    }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.handlers = self
    }

    final class ObserverView: NSView {
        var handlers: MenuWindowObserver?
        private var observers: [NSObjectProtocol] = []
        private var keyMonitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeObservers()
            guard let window else { return }

            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowOpened() }
            })
            observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowClosed() }
            })
            if window.isKeyWindow { windowOpened() }
        }

        private func windowOpened() {
            handlers?.onOpen()
            guard keyMonitor == nil else { return }
            // Local monitors run on the main thread; NSEvent just isn't marked Sendable.
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                nonisolated(unsafe) let event = event
                let consumed = MainActor.assumeIsolated { self?.handleKey(event) ?? false }
                return consumed ? nil : event
            }
        }

        private func handleKey(_ event: NSEvent) -> Bool {
            guard event.window === window, let handlers else { return false }
            return handlers.onKeyDown(event)
        }

        private func windowClosed() {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
            handlers?.onClose()
        }

        private func removeObservers() {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers.removeAll()
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }

        deinit {
            MainActor.assumeIsolated { removeObservers() }
        }
    }
}

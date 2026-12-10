import AppKit
import SwiftUI

/// Only the active stage window owns unmodified game keys. Sheets and text editors keep native input.
struct StageKeys: NSViewRepresentable {
    let handle: (NSEvent) -> Bool
    let releaseControl: () -> Void

    final class Listener: NSView {
        var handle: ((NSEvent) -> Bool)?
        var releaseControl: (() -> Void)?
        private var monitor: Any?
        private var resign: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window else { return }
            resign = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification,
                                                            object: window, queue: .main) { [weak self] _ in
                self?.releaseControl?()
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self, weak window] event in
                guard let self, let window, window.isKeyWindow, event.window === window,
                      window.attachedSheet == nil, !(window.firstResponder is NSTextView) else { return event }
                return self.handle?(event) == true ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let resign { NotificationCenter.default.removeObserver(resign) }
            monitor = nil
            resign = nil
        }
    }

    func makeNSView(context: Context) -> Listener { Listener() }
    func updateNSView(_ view: Listener, context: Context) {
        view.handle = handle
        view.releaseControl = releaseControl
    }
    static func dismantleNSView(_ view: Listener, coordinator: ()) { view.stop() }
}

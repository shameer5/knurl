import AppKit
import SwiftUI

/// Reports whether the window this sits in can be seen: false while it is closed, minimized, on another
/// Space or completely covered.
///
/// SwiftUI does not track this. A window that closes keeps its views and `onDisappear` is not called, so
/// anything that repeats (the touch stream, an animation clock, a poll) has to learn here when to stop.
/// Only changes are reported, counting from "not seen", and a view that leaves its window reports false.
struct WindowVisibility: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.onChange = onChange
        return probe
    }

    func updateNSView(_ probe: Probe, context: Context) {
        probe.onChange = onChange
    }

    final class Probe: NSView {
        var onChange: ((Bool) -> Void)?
        private var seen = false
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            if let window {
                let center = NotificationCenter.default
                // Occlusion covers closing, minimizing, another Space and being covered.
                // The other two make sure a close always stops and a reopen always resumes.
                observers = [
                    center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                        self?.report(self?.window?.occlusionState.contains(.visible) ?? false)
                    },
                    center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                        self?.report(false)
                    },
                    center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                        self?.report(true)
                    },
                ]
            }
            // Not from inside this call: SwiftUI is in the middle of an update, and `onChange` may set state.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.report(self.window.map { $0.isVisible && $0.occlusionState.contains(.visible) } ?? false)
            }
        }

        private func report(_ now: Bool) {
            guard now != seen else { return }
            seen = now
            onChange?(now)
        }

        private func stopObserving() {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
        }

        deinit {
            stopObserving()
            if seen, let onChange { DispatchQueue.main.async { onChange(false) } }
        }
    }
}

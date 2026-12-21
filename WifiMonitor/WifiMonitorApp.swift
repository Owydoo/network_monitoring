import SwiftUI

@main
struct WifiMonitorApp: App {
    @StateObject private var monitor = WifiMonitor()

    var body: some Scene {
        MenuBarExtra {
            ContentView(monitor: monitor)
        } label: {
            StatusLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Ce qui s'affiche en permanence dans la barre de menus : pastille de couleur + valeur courte.
struct StatusLabel: View {
    @ObservedObject var monitor: WifiMonitor

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: StatusDot.image(for: monitor.quality))
                .renderingMode(.original)
            if monitor.quality == .offline {
                OfflineDurationText(monitor: monitor, clock: monitor.clock, prefix: "Coupé")
            } else {
                Text(text).monospacedDigit()
            }
        }
        .task { await Snapshot.runIfRequested(monitor: monitor) }
    }

    private var text: String {
        switch monitor.quality {
        case .unknown:
            return "…"
        case .offline:
            return "Coupé"
        case .good, .poor:
            return monitor.lastLatencyMs.map { "\(Int($0.rounded())) ms" } ?? "…"
        }
    }
}

/// Pas de TimelineView ici : dans un libellé MenuBarExtra, il provoque une boucle de mise à jour.
struct OfflineDurationText: View {
    let monitor: WifiMonitor
    @ObservedObject var clock: OfflineClock
    let prefix: String

    var body: some View {
        Text("\(prefix) \(formatDuration(monitor.offlineDuration(at: clock.now)))").monospacedDigit()
    }
}

/// Outil de documentation : avec `WIFIMONITOR_SNAPSHOT=1`, le popover est aussi affiché
/// dans une fenêtre normale (nom du réseau masqué) et son numéro de fenêtre est écrit
/// sur la sortie standard, pour `screencapture -l <numéro>`.
enum Snapshot {
    static var isActive: Bool { ProcessInfo.processInfo.environment["WIFIMONITOR_SNAPSHOT"] != nil }
    private static var window: NSWindow?

    @MainActor
    static func runIfRequested(monitor: WifiMonitor) async {
        guard isActive, window == nil else { return }
        let host = NSHostingController(rootView: ContentView(monitor: monitor))
        let w = NSWindow(contentViewController: host)
        w.styleMask = [.titled, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window = w
        print(w.windowNumber)
        fflush(stdout)
    }
}

enum StatusDot {
    static func color(for q: ConnectionQuality) -> NSColor {
        switch q {
        case .good: .systemGreen
        case .poor: .systemOrange
        case .offline: .systemRed
        case .unknown: .systemGray
        }
    }

    private static var cache: [ConnectionQuality: NSImage] = [:]

    static func image(for q: ConnectionQuality) -> NSImage {
        if let img = cache[q] { return img }
        let color = color(for: q)
        let img = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { r in
            color.setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        img.isTemplate = false   // garde la couleur dans la barre de menus
        cache[q] = img
        return img
    }
}

func formatDuration(_ t: TimeInterval) -> String {
    let s = Int(t)
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}

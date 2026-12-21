import SwiftUI
import Charts

struct ContentView: View {
    @ObservedObject var monitor: WifiMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            if monitor.locationDenied {
                Text("SSID masqué : autorisez la localisation dans Réglages Système.")
                    .font(.caption).foregroundStyle(.orange)
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                row("Latence", latencyText)
                row("Pertes (1 min)", monitor.lossRatio.map { "\(Int(($0 * 100).rounded())) %" } ?? "—")
                if monitor.rssi != 0 {
                    row("Signal", "\(monitor.rssi) dBm (\(signalQuality))")
                    row("SNR", "\(monitor.rssi - monitor.noise) dB")
                    row("Débit lien", "\(Int(monitor.txRate)) Mb/s")
                    if let c = monitor.channel { row("Canal", "\(c)") }
                    row("↓ / ↑", "\(fmt(monitor.downBps)) / \(fmt(monitor.upBps))")
                }
            }
            .font(.system(.body, design: .monospaced))

            latencyChart

            Divider()
            HStack {
                Text("Mesure toutes les").font(.caption).foregroundStyle(.secondary)
                Picker("", selection: $monitor.probeInterval) {
                    Text("5 s").tag(5.0)
                    Text("10 s").tag(10.0)
                    Text("30 s").tag(30.0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
            }
            Button("Quitter") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 320)
        .background(WindowKeyObserver(
            onShow: { monitor.popoverDidAppear() },
            onHide: { monitor.popoverDidDisappear() }))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(nsImage: StatusDot.image(for: monitor.quality)).renderingMode(.original)
            VStack(alignment: .leading, spacing: 1) {
                if monitor.quality == .offline {
                    OfflineDurationText(monitor: monitor, clock: monitor.clock, prefix: "Coupée depuis")
                        .font(.headline)
                } else {
                    Text(verdict).font(.headline)
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var verdict: String {
        switch monitor.quality {
        case .good: "Bonne connexion"
        case .poor: "Connexion instable"
        case .offline: "Coupée"
        case .unknown: "Mesure en cours…"
        }
    }

    private var subtitle: String {
        if monitor.quality == .offline { return monitor.offlineReason }
        if Snapshot.isActive { return "Mon réseau Wi-Fi" }
        return monitor.ssid ?? (monitor.rssi != 0 ? "Wi-Fi" : "Réseau")
    }

    private var latencyText: String {
        let last = monitor.lastLatencyMs.map { "\(Int($0.rounded())) ms" } ?? "—"
        guard let med = monitor.medianLatencyMs else { return last }
        return "\(last) (méd. \(Int(med.rounded())))"
    }

    @ViewBuilder
    private var latencyChart: some View {
        if !monitor.probes.isEmpty {
            Chart(monitor.probes) { p in
                if let ms = p.latencyMs {
                    BarMark(x: .value("t", p.date), y: .value("ms", min(ms, 500)))
                        .foregroundStyle(ms > WifiMonitor.poorLatencyMs ? .orange : .green)
                } else {
                    RuleMark(x: .value("t", p.date))
                        .foregroundStyle(.red.opacity(0.7))
                }
            }
            .chartYScale(domain: 0...500)
            .chartYAxis { AxisMarks(values: [0, 250, 500]) }
            .chartXAxis(.hidden)
            .frame(height: 70)
            Text("Latence (barres) et échecs (rouge), \(Int(monitor.probeInterval * 120 / 60)) dernières min")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var signalQuality: String {
        switch monitor.rssi {
        case ..<(-80): "faible"
        case ..<(-70): "moyen"
        case ..<(-60): "bon"
        default: "excellent"
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        GridRow { Text(k).foregroundStyle(.secondary); Text(v) }
    }

    private func fmt(_ bps: Double) -> String {
        let b = max(bps, 0)
        if b >= 1_000_000 { return String(format: "%.1f MB/s", b / 1_000_000) }
        return String(format: "%.0f kB/s", b / 1_000)
    }
}

/// Détecte l'ouverture / fermeture réelle du popover via le statut « key » de sa fenêtre.
struct WindowKeyObserver: NSViewRepresentable {
    let onShow: () -> Void
    let onHide: () -> Void

    func makeNSView(context: Context) -> NSView {
        let v = ObserverView()
        v.onShow = onShow; v.onHide = onHide
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class ObserverView: NSView {
        var onShow: () -> Void = {}
        var onHide: () -> Void = {}
        private var tokens: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            tokens.forEach(NotificationCenter.default.removeObserver)
            tokens = []
            guard let w = window else { return }
            let nc = NotificationCenter.default
            tokens.append(nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: w, queue: .main) { [weak self] _ in self?.onShow() })
            tokens.append(nc.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { [weak self] _ in self?.onHide() })
            if w.isKeyWindow { onShow() }
        }
    }
}

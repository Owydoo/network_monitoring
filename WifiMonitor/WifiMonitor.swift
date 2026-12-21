import AppKit
import CoreWLAN
import CoreLocation
import Network

enum ConnectionQuality {
    case unknown, good, poor, offline
}

/// Tique à 1 s uniquement pendant une coupure.
final class OfflineClock: ObservableObject {
    @Published private(set) var now = Date()
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        now = Date()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.now = Date() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate(); timer = nil
    }
}

struct Probe: Identifiable {
    let id = UUID()
    let date: Date
    let latencyMs: Double?   // nil = échec
}

/// Moniteur de connexion pensé pour un usage nomade (train) :
/// - Sonde de latence TCP périodique (5/10/30 s) → seule mesure fiable de l'accès réel à Internet.
/// - Interface hors ligne → aucune sonde, on attend l'événement système de retour.
/// - Popover ouvert → échantillonnage 1 s des détails Wi-Fi (RSSI, débit…), arrêté à la fermeture.
final class WifiMonitor: NSObject, ObservableObject, CWEventDelegate, CLLocationManagerDelegate {
    // État global
    @Published private(set) var quality: ConnectionQuality = .unknown
    @Published private(set) var pathSatisfied = false
    @Published private(set) var offlineSince: Date?

    // Sondes
    @Published private(set) var lastLatencyMs: Double?
    @Published private(set) var probes: [Probe] = []
    @Published var probeInterval: Double = WifiMonitor.loadInterval() {
        didSet {
            UserDefaults.standard.set(probeInterval, forKey: Self.intervalKey)
            scheduleProbes()
        }
    }

    // Détails Wi-Fi
    @Published private(set) var ssid: String?
    @Published private(set) var bssid: String?
    @Published private(set) var rssi = 0
    @Published private(set) var noise = 0
    @Published private(set) var txRate = 0.0
    @Published private(set) var channel: Int?
    @Published private(set) var downBps = 0.0
    @Published private(set) var upBps = 0.0
    @Published private(set) var locationDenied = false

    // Réglages du verdict
    static let window = 12                 // sondes prises en compte pour pertes / médiane
    static let offlineAfterFailures = 2    // échecs consécutifs → « coupé »
    static let poorLossRatio = 0.2
    static let poorLatencyMs = 250.0
    static let poorRSSI = -80
    private static let hosts = ["1.1.1.1", "8.8.8.8"]
    private static let probeTimeout = 2.5
    private static let maxProbes = 120
    private static let intervalKey = "probeInterval"

    /// Horloge séparée : seule la durée de coupure l'observe, pas tout le popover.
    let clock = OfflineClock()

    private let client = CWWiFiClient.shared()
    private let pathMonitor = NWPathMonitor()
    private let location = CLLocationManager()
    private let probeQueue = DispatchQueue(label: "wifi.probe", qos: .utility)
    private var probeTimer: Timer?
    private var sampleTimer: Timer?
    private var probeInFlight = false
    private var consecutiveFailures = 0
    private var lastBytes: (rx: UInt64, tx: UInt64, t: Date)?

    override init() {
        super.init()
        location.delegate = self
        updateLocationStatus()
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }

        client.delegate = self
        for e: CWEventType in [.ssidDidChange, .bssidDidChange, .linkDidChange] {
            try? client.startMonitoringEvent(with: e)
        }

        pathMonitor.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async { self?.pathChanged(p.status == .satisfied) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "wifi.path", qos: .utility))

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        refreshWifi()
    }

    // MARK: Chemin réseau
    private func pathChanged(_ satisfied: Bool) {
        pathSatisfied = satisfied
        refreshWifi()
        if satisfied {
            consecutiveFailures = 0
            probe()
            scheduleProbes()
        } else {
            probeTimer?.invalidate(); probeTimer = nil
        }
        evaluate()
    }

    @objc private func didWake() {
        refreshWifi()
        probe()
    }

    // MARK: Sondes de latence
    private func scheduleProbes() {
        probeTimer?.invalidate(); probeTimer = nil
        guard pathSatisfied else { return }
        let t = Timer(timeInterval: probeInterval, repeats: true) { [weak self] _ in self?.probe() }
        t.tolerance = probeInterval * 0.2
        RunLoop.main.add(t, forMode: .common)
        probeTimer = t
    }

    private func probe() {
        guard pathSatisfied, !probeInFlight else { return }
        probeInFlight = true
        connect(hostIndex: 0)
    }

    /// Connexion TCP sur le port 443 ; en cas d'échec, on tente l'hôte suivant
    /// pour éviter les faux « coupé » si un seul serveur est filtré.
    private func connect(hostIndex: Int) {
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = Int(Self.probeTimeout.rounded(.up))
        let conn = NWConnection(host: NWEndpoint.Host(Self.hosts[hostIndex]), port: 443,
                                using: NWParameters(tls: nil, tcp: tcp))
        let start = DispatchTime.now()
        var done = false

        let finish: (Double?) -> Void = { [weak self] ms in
            guard !done else { return }
            done = true
            conn.stateUpdateHandler = nil
            conn.cancel()
            DispatchQueue.main.async {
                guard let self else { return }
                if ms == nil, hostIndex + 1 < Self.hosts.count {
                    self.connect(hostIndex: hostIndex + 1)
                } else {
                    self.record(ms)
                }
            }
        }

        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                finish(Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6)
            case .failed, .waiting:
                finish(nil)
            default:
                break
            }
        }
        conn.start(queue: probeQueue)
        probeQueue.asyncAfter(deadline: .now() + Self.probeTimeout) { finish(nil) }
    }

    private func record(_ ms: Double?) {
        probeInFlight = false
        probes.append(Probe(date: Date(), latencyMs: ms))
        if probes.count > Self.maxProbes { probes.removeFirst(probes.count - Self.maxProbes) }
        if let ms {
            lastLatencyMs = ms
            consecutiveFailures = 0
        } else {
            consecutiveFailures += 1
        }
        if let i = client.interface() { set(\.rssi, i.rssiValue()) }
        evaluate()
    }

    // MARK: Verdict
    var recentProbes: ArraySlice<Probe> { probes.suffix(Self.window) }

    var lossRatio: Double? {
        let w = recentProbes
        guard !w.isEmpty else { return nil }
        return Double(w.filter { $0.latencyMs == nil }.count) / Double(w.count)
    }

    var medianLatencyMs: Double? {
        let v = recentProbes.compactMap(\.latencyMs).sorted()
        guard !v.isEmpty else { return nil }
        return v.count % 2 == 1 ? v[v.count / 2] : (v[v.count / 2 - 1] + v[v.count / 2]) / 2
    }

    /// Raison de la coupure, pour le popover.
    var offlineReason: String {
        if !pathSatisfied {
            return ssid == nil && rssi == 0 ? String(localized: "Wi-Fi disconnected") : String(localized: "No network")
        }
        return String(localized: "Wi-Fi connected, no Internet access")
    }

    private func evaluate() {
        let q: ConnectionQuality
        if !pathSatisfied || consecutiveFailures >= Self.offlineAfterFailures {
            q = .offline
        } else if recentProbes.isEmpty {
            q = .unknown
        } else if (lossRatio ?? 0) >= Self.poorLossRatio
                    || (medianLatencyMs ?? 0) > Self.poorLatencyMs
                    || consecutiveFailures > 0
                    || (rssi != 0 && rssi <= Self.poorRSSI) {
            q = .poor
        } else {
            q = .good
        }
        if quality != q { quality = q }

        if q == .offline {
            if offlineSince == nil { offlineSince = Date(); clock.start() }
        } else if offlineSince != nil {
            offlineSince = nil
            clock.stop()
        }
    }

    func offlineDuration(at date: Date) -> TimeInterval {
        offlineSince.map { max(0, date.timeIntervalSince($0)) } ?? 0
    }

    // MARK: Cycle de vie du popover
    private(set) var popoverVisible = false

    func popoverDidAppear() {
        guard !popoverVisible else { return }
        popoverVisible = true
        refreshWifi()
        sampleTimer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        sampleTimer = t
    }

    func popoverDidDisappear() {
        guard popoverVisible else { return }
        popoverVisible = false
        sampleTimer?.invalidate(); sampleTimer = nil
        lastBytes = nil
        set(\.downBps, 0); set(\.upBps, 0)
    }

    // MARK: Lecture Wi-Fi
    func refreshWifi() {
        guard let i = client.interface() else { return }
        set(\.ssid, i.ssid())
        set(\.bssid, i.bssid())
        set(\.rssi, i.rssiValue())
        set(\.noise, i.noiseMeasurement())
        set(\.txRate, i.transmitRate())
        set(\.channel, i.wlanChannel()?.channelNumber)
    }

    private func sample() {
        guard let i = client.interface() else { return }
        set(\.rssi, i.rssiValue())
        set(\.noise, i.noiseMeasurement())
        set(\.txRate, i.transmitRate())
        if let name = i.interfaceName, let c = Self.byteCounters(for: name) {
            let t = Date()
            if let last = lastBytes {
                let dt = t.timeIntervalSince(last.t)
                if dt > 0 {
                    set(\.downBps, Double(c.rx &- last.rx) / dt)
                    set(\.upBps, Double(c.tx &- last.tx) / dt)
                }
            }
            lastBytes = (c.rx, c.tx, t)
        }
    }

    static func byteCounters(for name: String) -> (rx: UInt64, tx: UInt64)? {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return nil }
        defer { freeifaddrs(ifap) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = p.pointee
            guard String(cString: ifa.ifa_name) == name,
                  ifa.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.ifa_data else { continue }
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            return (UInt64(d.ifi_ibytes), UInt64(d.ifi_obytes))
        }
        return nil
    }

    private func set<T: Equatable>(_ kp: ReferenceWritableKeyPath<WifiMonitor, T>, _ v: T) {
        if self[keyPath: kp] != v { self[keyPath: kp] = v }
    }

    private static func loadInterval() -> Double {
        let v = UserDefaults.standard.double(forKey: intervalKey)
        return [5, 10, 30].contains(v) ? v : 5
    }

    // MARK: CWEventDelegate
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { DispatchQueue.main.async { self.refreshWifi() } }
    func bssidDidChangeForWiFiInterface(withName interfaceName: String) {
        // Changement de borne (fréquent en train) : on re-mesure tout de suite.
        DispatchQueue.main.async { self.refreshWifi(); self.probe() }
    }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { DispatchQueue.main.async { self.refreshWifi() } }

    // MARK: Localisation (nécessaire pour le SSID)
    private func updateLocationStatus() {
        let s = location.authorizationStatus
        locationDenied = (s == .denied || s == .restricted)
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        updateLocationStatus(); refreshWifi()
    }
}

import Foundation
import CoreBluetooth
import ActivityKit
import UserNotifications
import CoreLocation

final class OBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate, CLLocationManagerDelegate {
    @Published var status = "Neconectat"
    @Published var speed = -1
    @Published var coolant = -1
    @Published var oil = -1
    @Published var trans = -2          // cererea pentru cutie nu e încă configurată
    @Published var rpm = -1
    @Published var voltage: Double? = nil
    @Published var boost: Double? = nil
    @Published var boostNA = false
    private var baro = 101
    private var lastMap = -1
    @Published var warm = false
    @Published var paused = false
    @Published var gpsSpeed = -1
    @Published var useGPS: Bool { didSet { UserDefaults.standard.set(useGPS, forKey: "useGPS") } }
    var displaySpeed: Int { (useGPS && gpsSpeed >= 0) ? gpsSpeed : speed }
    private let locMgr = CLLocationManager()
    @Published var terminalLog = ""
    @Published var oilTarget: Int { didSet { UserDefaults.standard.set(oilTarget, forKey: "oilTarget") } }
    @Published var coolantTarget: Int { didSet { UserDefaults.standard.set(coolantTarget, forKey: "coolantTarget") } }
    @Published var transTarget: Int { didSet { UserDefaults.standard.set(transTarget, forKey: "transTarget") } }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var buffer = ""
    private var current = ""
    private var rawPending: String?
    private var initQueue: [String] = []
    private var pollIndex = 0
    private var lastSent = Date()
    private var lastUpdate = Date.distantPast
    private var watchdog: Timer?
    private var activity: Activity<OBDAttributes>?
    private let pollPIDs = ["010D", "010C", "0105", "010D", "010C", "015C", "010D", "010C",
                            "010B", "010D", "010C", "0133", "010D", "010C", "ATRV"]

    override init() {
        let d = UserDefaults.standard
        useGPS = d.object(forKey: "useGPS") as? Bool ?? true
        oilTarget = d.object(forKey: "oilTarget") as? Int ?? 85
        coolantTarget = d.object(forKey: "coolantTarget") as? Int ?? 85
        transTarget = d.object(forKey: "transTarget") as? Int ?? 40
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        locMgr.delegate = self
        locMgr.desiredAccuracy = kCLLocationAccuracyBest
        locMgr.allowsBackgroundLocationUpdates = true
        locMgr.pausesLocationUpdatesAutomatically = false
        locMgr.requestWhenInUseAuthorization()
        locMgr.startUpdatingLocation()
    }

    // MARK: GPS
    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let l = locs.last, l.speed >= 0, l.horizontalAccuracy >= 0 else { return }
        gpsSpeed = Int((l.speed * 3.6).rounded())
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        if m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways {
            m.startUpdatingLocation()
        }
    }

    // MARK: scan / connect
    func startScan() {
        guard central.state == .poweredOn else { status = "Pornește Bluetooth"; return }
        status = "Caut vLinker..."
        central.scanForPeripherals(withServices: nil, options: nil)
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { startScan() } else { status = "Bluetooth oprit" }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        guard name.lowercased().contains("vlinker") || name.lowercased().contains("vgate") else { return }
        c.stopScan()
        peripheral = p
        p.delegate = self
        status = "Conectare la \(name)..."
        c.connect(p, options: nil)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        status = "Conectat, caut serviciile..."
        p.discoverServices(nil)
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        status = "Deconectat, reîncerc..."
        writeChar = nil
        watchdog?.invalidate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.startScan() }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] {
            if s.uuid.uuidString.count == 4 && s.uuid.uuidString.hasPrefix("18") { continue }
            p.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            if ch.properties.contains(.notify) || ch.properties.contains(.indicate) {
                p.setNotifyValue(true, for: ch)
            }
            if writeChar == nil && (ch.properties.contains(.write) || ch.properties.contains(.writeWithoutResponse)) {
                writeChar = ch
            }
        }
        if writeChar != nil && initQueue.isEmpty && current.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.beginInit() }
        }
    }

    // MARK: ELM327
    private func write(_ s: String) {
        guard let p = peripheral, let w = writeChar else { return }
        let type: CBCharacteristicWriteType = w.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        p.writeValue((s + "\r").data(using: .ascii)!, for: w, type: type)
        lastSent = Date()
    }

    private func beginInit() {
        status = "Inițializare adaptor..."
        initQueue = ["ATZ", "ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"]
        buffer = ""
        sendNext()
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, !self.paused, Date().timeIntervalSince(self.lastSent) > 4 else { return }
            self.buffer = ""
            self.sendNext()
        }
    }

    private func sendNext() {
        guard !paused else { return }
        if !initQueue.isEmpty {
            current = initQueue.removeFirst()
        } else {
            current = pollPIDs[pollIndex % pollPIDs.count]
            pollIndex += 1
            status = "Citesc date live"
        }
        write(current)
    }

    func setPaused(_ p: Bool) {
        paused = p
        if !p { buffer = ""; sendNext() }
    }

    func sendRaw(_ cmd: String) {
        let c = cmd.trimmingCharacters(in: .whitespaces).uppercased()
        guard !c.isEmpty, writeChar != nil else { terminalLog += "Neconectat\n"; return }
        rawPending = c
        buffer = ""
        write(c)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let d = ch.value, let s = String(data: d, encoding: .ascii) else { return }
        buffer += s
        guard buffer.contains(">") else { return }
        let display = buffer.replacingOccurrences(of: ">", with: "").replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
        let resp = buffer.replacingOccurrences(of: ">", with: "")
            .replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: " ", with: "").uppercased()
        buffer = ""
        if let raw = rawPending {
            terminalLog += "> \(raw)\n\(display)\n"
            rawPending = nil
            return
        }
        handle(resp)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.sendNext() }
    }

    private func byte(after tag: String, in s: String) -> Int? {
        guard let r = s.range(of: tag) else { return nil }
        let rest = s[r.upperBound...]
        guard rest.count >= 2 else { return nil }
        return Int(rest.prefix(2), radix: 16)
    }

    private func word(after tag: String, in s: String) -> Int? {
        guard let r = s.range(of: tag) else { return nil }
        let rest = s[r.upperBound...]
        guard rest.count >= 4 else { return nil }
        return Int(rest.prefix(4), radix: 16)
    }

    private func handle(_ r: String) {
        switch current {
        case "010D":
            if let v = byte(after: "410D", in: r) { speed = v }
        case "0105":
            if let v = byte(after: "4105", in: r) { coolant = v - 40 }
            else if r.contains("NODATA") { coolant = -2 }
        case "015C":
            if let v = byte(after: "415C", in: r) { oil = v - 40 }
            else if r.contains("NODATA") || r.contains("?") { oil = -2 }
        case "010C":
            if let v = word(after: "410C", in: r) { rpm = v / 4 }
        case "010B":
            if let v = byte(after: "410B", in: r) { lastMap = v; boost = Double(v - baro) / 100.0 }
            else if r.contains("NODATA") { boostNA = true }
        case "0133":
            if let v = byte(after: "4133", in: r) {
                baro = v
                if lastMap >= 0 { boost = Double(lastMap - baro) / 100.0 }
            }
        case "ATRV":
            if let v = Double(r.replacingOccurrences(of: "V", with: "")) { voltage = v }
        default: return
        }
        evaluateWarm()
        pushActivity()
    }

    // MARK: încălzire
    private func evaluateWarm() {
        let pairs: [(Int, Int)] = [(oil, oilTarget), (coolant, coolantTarget), (trans, transTarget)].filter { $0.0 >= 0 }
        let now = !pairs.isEmpty && pairs.allSatisfy { $0.0 >= $0.1 }
        if now && !warm { notifyWarm() }
        if now != warm { warm = now }
    }

    private func notifyWarm() {
        let c = UNMutableNotificationContent()
        c.title = "Motor cald"
        c.body = "Toate temperaturile au atins ținta."
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "warm", content: c, trigger: nil))
    }

    // MARK: Live Activity
    private func state() -> OBDAttributes.ContentState {
        .init(speed: displaySpeed, coolant: coolant, oil: oil, trans: trans,
              coolantTarget: coolantTarget, oilTarget: oilTarget, transTarget: transTarget)
    }

    func startActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, activity == nil else { return }
        activity = try? Activity.request(attributes: OBDAttributes(name: "BMW"),
                                         content: ActivityContent(state: state(), staleDate: nil))
    }

    private func pushActivity() {
        guard let a = activity, Date().timeIntervalSince(lastUpdate) > 2 else { return }
        lastUpdate = Date()
        let content = ActivityContent(state: state(), staleDate: nil)
        Task { await a.update(content) }
    }
}

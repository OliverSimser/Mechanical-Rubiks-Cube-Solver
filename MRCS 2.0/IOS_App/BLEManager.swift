import CoreBluetooth

final class BLEManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    // Nordic UART Service: the ESP32 must advertise this service and expose a writable RX characteristic.
    static let serviceUUID = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    static let rxUUID = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")

    @Published private(set) var status = "Not connected"
    @Published private(set) var isConnected = false
    var onConnected: (() -> Void)?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var rx: CBCharacteristic?
    private var wantsConnection = false

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func connect() {
        wantsConnection = true
        guard central.state == .poweredOn else { status = "Waiting for Bluetooth…"; return }
        status = "Scanning for ESP32…"
        central.scanForPeripherals(withServices: [Self.serviceUUID])
    }

    func disconnect() {
        wantsConnection = false
        central.stopScan()
        if let p = peripheral { central.cancelPeripheralConnection(p) }
    }

    /// Sends one newline-terminated line, chunked to the negotiated MTU.
    func send(_ line: String) {
        guard let p = peripheral, let rx = rx else { return }
        let type: CBCharacteristicWriteType = rx.properties.contains(.write) ? .withResponse : .withoutResponse
        let data = Data((line + "\n").utf8)
        let chunk = max(20, p.maximumWriteValueLength(for: type))
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunk, data.count)
            p.writeValue(data.subdata(in: offset..<end), for: rx, type: type)
            offset = end
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            status = "Bluetooth ready"
            if wantsConnection { connect() }
        } else {
            status = "Bluetooth unavailable"
            isConnected = false
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        status = "Connecting to \(peripheral.name ?? "ESP32")…"
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectionLost("Connection failed")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectionLost("Disconnected")
    }

    private func connectionLost(_ message: String) {
        status = message
        isConnected = false
        rx = nil
        peripheral = nil
        if wantsConnection { connect() }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
            status = "UART service not found"; return
        }
        peripheral.discoverCharacteristics([Self.rxUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let c = service.characteristics?.first(where: { $0.uuid == Self.rxUUID }) else {
            status = "RX characteristic not found"; return
        }
        rx = c
        isConnected = true
        status = "Connected: \(peripheral.name ?? "ESP32")"
        onConnected?()
    }
}

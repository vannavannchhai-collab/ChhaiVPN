import Foundation
import AVFoundation
import Libbox

class SimplePlatformInterface: NSObject, LibboxPlatformInterfaceProtocol {
    func openTun(_ options: LibboxTunOptionsProtocol?, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func usePlatformAutoDetectControl() -> Bool { return false }
    func autoDetectControl(_ fd: Int32) throws {}
    func findConnectionOwner(_ ipProtocol: Int32, sourceAddress: String?, sourcePort: Int32, destinationAddress: String?, destinationPort: Int32, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func packageName(byUid uid: Int32, error: NSErrorPointer) -> String { return "" }
    func uid(byPackageName packageName: String?, ret0_: UnsafeMutablePointer<Int32>?, error: NSErrorPointer) -> Bool { return false }
    func useProcFS() -> Bool { return false }
    func writeLog(_ message: String?) { if let msg = message { print("[Libbox] \(msg)") } }
    func startDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {}
    func closeDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {}
    func getInterfaces() throws -> LibboxNetworkInterfaceIteratorProtocol { throw NSError(domain: "Libbox", code: 0) }
    func underNetworkExtension() -> Bool { return false }
    func includeAllNetworks() -> Bool { return false }
    func clearDNSCache() {}
    func readWIFIState() -> LibboxWIFIState? { return nil }
    func send(_ notification: LibboxNotification?) throws {}
    func systemCertificates() -> LibboxStringIteratorProtocol? { return nil }
    func localDNSTransport() -> LibboxLocalDNSTransportProtocol? { return nil }
}

class VPNManager: ObservableObject {
    @Published var isConnected = false
    @Published var statusText = "Disconnected"
    @Published var errorMessage: String?

    private var boxService: LibboxBoxService?
    private let platform = SimplePlatformInterface()
    private var audioPlayer: AVAudioPlayer?

    init() {
        let baseDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path
        let workDir = baseDir + "/sing-box"
        let tempDir = NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: workDir, withIntermediateDirectories: true)

        if let options = LibboxSetupOptions() {
            options.basePath = baseDir
            options.workingPath = workDir
            options.tempPath = tempDir
            options.fixAndroidStack = false
            var err: NSError?
            LibboxSetup(options, &err)
        }
    }

    func toggle(vlessLink: String) {
        if isConnected { stop() } else { start(vlessLink: vlessLink) }
    }

    func start(vlessLink: String) {
        errorMessage = nil
        do {
            let configJSON = try VLESSParser.buildSingBoxConfig(from: vlessLink, localPort: 10808)
            var err: NSError?
            guard let service = LibboxNewService(configJSON, platform, &err) else {
                throw err ?? NSError(domain: "ChhaiVPN", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create Libbox Service"])
            }
            try service.start()
            self.boxService = service
            self.isConnected = true
            self.statusText = "Connected: 127.0.0.1:10808"
            startSilentAudioKeepAlive()
        } catch {
            self.errorMessage = error.localizedDescription
            self.statusText = "Connection Failed"
            self.isConnected = false
        }
    }

    func stop() {
        stopSilentAudioKeepAlive()
        try? boxService?.close()
        boxService = nil
        isConnected = false
        statusText = "Disconnected"
    }

    private func startSilentAudioKeepAlive() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let wavData = createSilentWAVData(durationSeconds: 1.0, sampleRate: 8000)
            audioPlayer = try AVAudioPlayer(data: wavData)
            audioPlayer?.numberOfLoops = -1
            audioPlayer?.volume = 0.01
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
        } catch {
            print("[KeepAlive] Audio Error: \(error.localizedDescription)")
        }
    }

    private func stopSilentAudioKeepAlive() {
        audioPlayer?.stop()
        audioPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func createSilentWAVData(durationSeconds: Double, sampleRate: Int) -> Data {
        let numSamples = Int(Double(sampleRate) * durationSeconds)
        let dataSize = numSamples * 2
        let fileSize = 36 + dataSize
        var data = Data()
        data.append("RIFF".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(fileSize).littleEndian) { Data($0) })
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt32(sampleRate).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt32(sampleRate * 2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(16).littleEndian) { Data($0) })
        data.append("data".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(dataSize).littleEndian) { Data($0) })
        data.append(Data(count: dataSize))
        return data
    }
}

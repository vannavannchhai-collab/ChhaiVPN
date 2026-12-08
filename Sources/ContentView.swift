import SwiftUI

struct ContentView: View {
    @StateObject private var vpn = VPNManager()
    @State private var selectedTab = 0
    @State private var showAddSheet = false
    @State private var newURIInput = ""
    @State private var pulseAnimation = false
    @State private var realIPInfo = "Not Tested"
    @State private var isCheckingIP = false

    let bgDark = Color(red: 0.05, green: 0.07, blue: 0.12)
    let cardDark = Color(red: 0.09, green: 0.12, blue: 0.20)
    let accentCyan = Color(red: 0.0, green: 0.78, blue: 1.0)
    let accentBlue = Color(red: 0.12, green: 0.45, blue: 0.98)

    init() {
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 1.0)
        UITabBar.appearance().standardAppearance = tabAppearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            homeTab
                .tabItem {
                    Label("Home", systemImage: "power.circle.fill")
                }
                .tag(0)

            configsTab
                .tabItem {
                    Label("Configs", systemImage: "server.rack")
                }
                .tag(1)

            logsTab
                .tabItem {
                    Label("Logs", systemImage: "terminal.fill")
                }
                .tag(2)
        }
        .preferredColorScheme(.dark)
        .tint(accentCyan)
        .sheet(isPresented: $showAddSheet) {
            addConfigSheet
        }
    }

    var homeTab: some View {
        GeometryReader { geo in
            let isCompactHeight = geo.size.height < 700
            let buttonOuterSize = min(max(geo.size.width * 0.44, 145), min(geo.size.height * 0.26, 200))
            let buttonInnerSize = buttonOuterSize * 0.84
            let pulseSize = buttonOuterSize * 1.16

            ZStack {
                bgDark.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: isCompactHeight ? 14 : 20) {
                        // Header Bar
                        HStack {
                            HStack(spacing: 8) {
                                Image(systemName: "shield.lefthalf.filled")
                                    .foregroundColor(accentCyan)
                                    .font(.title2)
                                Text("ChhaiVPN")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("SING-BOX CORE")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(accentCyan.opacity(0.15))
                                .foregroundColor(accentCyan)
                                .cornerRadius(8)
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)

                        // Traffic & Duration Card
                        HStack(spacing: 0) {
                            statBox(title: "UPLOAD", value: formatBytes(vpn.uploadBytes), icon: "arrow.up", color: .orange)
                            Divider().background(Color.white.opacity(0.1)).frame(height: 34)
                            statBox(title: "DURATION", value: formatTime(vpn.connectedSeconds), icon: "clock", color: accentCyan)
                            Divider().background(Color.white.opacity(0.1)).frame(height: 34)
                            statBox(title: "DOWNLOAD", value: formatBytes(vpn.downloadBytes), icon: "arrow.down", color: .green)
                        }
                        .padding(.vertical, isCompactHeight ? 10 : 14)
                        .background(cardDark)
                        .cornerRadius(16)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        .padding(.horizontal)

                        Spacer(minLength: isCompactHeight ? 8 : 16)

                        // Responsive V2Box Power Button
                        ZStack {
                            if vpn.isConnected {
                                Circle()
                                    .stroke(accentCyan.opacity(0.25), lineWidth: 2)
                                    .frame(width: pulseSize, height: pulseSize)
                                    .scaleEffect(pulseAnimation ? 1.08 : 0.96)
                                    .opacity(pulseAnimation ? 0.3 : 0.8)
                                    .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: pulseAnimation)
                            }

                            Circle()
                                .fill(cardDark)
                                .frame(width: buttonOuterSize, height: buttonOuterSize)
                                .shadow(color: vpn.isConnected ? accentCyan.opacity(0.45) : Color.black.opacity(0.4), radius: 20)

                            Button(action: {
                                vpn.toggle()
                                pulseAnimation = vpn.isConnected
                                if !vpn.isConnected { realIPInfo = "Not Tested" }
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: vpn.isConnected ? [accentCyan, accentBlue] : [Color(white: 0.16), Color(white: 0.12)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: buttonInnerSize, height: buttonInnerSize)

                                    VStack(spacing: 6) {
                                        Image(systemName: "power")
                                            .font(.system(size: buttonInnerSize * 0.28, weight: .bold))
                                            .foregroundColor(vpn.isConnected ? .white : accentCyan)
                                        Text(vpn.isConnected ? "CONNECTED" : "CONNECT")
                                            .font(.system(size: max(10, buttonInnerSize * 0.08), weight: .bold))
                                            .tracking(1.1)
                                            .foregroundColor(vpn.isConnected ? .white : .gray)
                                    }
                                }
                            }
                        }
                        .frame(height: pulseSize)
                        .onAppear { pulseAnimation = vpn.isConnected }

                        VStack(spacing: 8) {
                            Text(vpn.statusText)
                                .font(.subheadline.monospaced())
                                .foregroundColor(vpn.isConnected ? .green : .gray)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            if vpn.isConnected {
                                Button(action: { checkRealProxyIP() }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "globe")
                                        Text(isCheckingIP ? "Checking Proxy IP..." : "Real IP: \(realIPInfo)")
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(cardDark)
                                    .foregroundColor(accentCyan)
                                    .cornerRadius(20)
                                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(accentCyan.opacity(0.4), lineWidth: 1))
                                }
                            }

                            if let err = vpn.errorMessage {
                                Text(err)
                                    .font(.caption)
                                    .foregroundColor(.red)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                            }
                        }

                        Spacer(minLength: isCompactHeight ? 8 : 16)

                        // Active Server Selector Card
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("ACTIVE NODE")
                                    .font(.caption2.bold())
                                    .foregroundColor(.gray)
                                Spacer()
                                Button(action: { vpn.testAllPings() }) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "speedometer")
                                        Text(vpn.isTestingPing ? "Pinging..." : "Ping All")
                                    }
                                    .font(.caption.bold())
                                    .foregroundColor(accentCyan)
                                }
                            }

                            if let active = vpn.selectedServer {
                                Button(action: { selectedTab = 1 }) {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10)
                                                .fill(accentBlue.opacity(0.2))
                                                .frame(width: 40, height: 40)
                                            Text("VL")
                                                .font(.caption.bold())
                                                .foregroundColor(accentCyan)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(active.name)
                                                .font(.subheadline.bold())
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text("\(active.address):\(active.port) • \(active.network)/\(active.security)")
                                                .font(.caption2)
                                                .foregroundColor(.gray)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 4)

                                        pingBadge(ms: active.pingMs)
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                    .padding(12)
                                    .background(cardDark)
                                    .cornerRadius(14)
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(accentCyan.opacity(0.3), lineWidth: 1))
                                }
                            } else {
                                Button(action: { showAddSheet = true }) {
                                    HStack {
                                        Image(systemName: "plus.circle.fill")
                                        Text("Add VLESS Config")
                                            .fontWeight(.semibold)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(cardDark)
                                    .foregroundColor(accentCyan)
                                    .cornerRadius(14)
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 16)
                    }
                    .frame(maxWidth: 600)
                    .frame(minHeight: geo.size.height)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    var configsTab: some View {
        NavigationStack {
            ZStack {
                bgDark.ignoresSafeArea()

                if vpn.servers.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "tray")
                            .font(.system(size: 44))
                            .foregroundColor(.gray)
                        Text("No VLESS Configs Yet")
                            .font(.headline)
                            .foregroundColor(.white)
                        Button("Import from Clipboard") {
                            if let clip = UIPasteboard.general.string {
                                _ = vpn.addServer(uri: clip)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(accentBlue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                    .padding()
                } else {
                    List {
                        ForEach(vpn.servers) { server in
                            Button(action: {
                                vpn.selectServer(server)
                                selectedTab = 0
                            }) {
                                HStack(spacing: 12) {
                                    Image(systemName: server.id == vpn.selectedServerID ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(server.id == vpn.selectedServerID ? accentCyan : .gray)
                                        .font(.title3)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(server.name)
                                            .font(.subheadline.bold())
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text("\(server.protocolType) • \(server.network) • \(server.security)")
                                            .font(.caption2)
                                            .foregroundColor(.gray)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 6)
                                    pingBadge(ms: server.pingMs)
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(cardDark)
                        }
                        .onDelete(perform: vpn.deleteServer)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("VLESS Configs")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button(action: { vpn.testAllPings() }) {
                        Image(systemName: "speedometer")
                    }
                    Button(action: {
                        if let clip = UIPasteboard.general.string, clip.lowercased().contains("vless://") {
                            _ = vpn.addServer(uri: clip)
                        } else {
                            newURIInput = ""
                            showAddSheet = true
                        }
                    }) {
                        Image(systemName: "plus")
                    }
                }
            }
        }
    }

    var logsTab: some View {
        NavigationStack {
            ZStack {
                bgDark.ignoresSafeArea()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(vpn.logs, id: \.self) { log in
                            Text(log)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.green)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Core Logs")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Clear") { vpn.logs.removeAll() }
                }
            }
        }
    }

    var addConfigSheet: some View {
        NavigationStack {
            ZStack {
                bgDark.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        Text("Paste one or multiple vless:// links below:")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        TextEditor(text: $newURIInput)
                            .font(.system(size: 13, design: .monospaced))
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(cardDark)
                            .cornerRadius(12)
                            .frame(minHeight: 150, maxHeight: 220)

                        HStack(spacing: 12) {
                            Button(action: {
                                if let clip = UIPasteboard.general.string {
                                    newURIInput = clip
                                }
                            }) {
                                Label("Paste", systemImage: "doc.on.clipboard")
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(cardDark)
                                    .foregroundColor(.white)
                                    .cornerRadius(12)
                            }

                            Button(action: {
                                if vpn.addServer(uri: newURIInput) {
                                    showAddSheet = false
                                }
                            }) {
                                Text("Save Config")
                                    .bold()
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(accentBlue)
                                    .foregroundColor(.white)
                                    .cornerRadius(12)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Add VLESS URI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { showAddSheet = false }
                }
            }
        }
    }

    func statBox(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundColor(color)
                Text(title)
                    .font(.caption2.bold())
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            Text(value)
                .font(.subheadline.bold().monospacedDigit())
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }

    func pingBadge(ms: Int?) -> some View {
        Group {
            if let ms = ms {
                if ms < 0 {
                    Text("Timeout")
                        .font(.caption2.bold())
                        .foregroundColor(.red)
                } else {
                    Text("\(ms) ms")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundColor(ms < 250 ? .green : (ms < 600 ? .yellow : .orange))
                }
            } else {
                Text("-- ms")
                    .font(.caption2)
                    .foregroundColor(.gray)
            }
        }
        .fixedSize()
    }

    func formatTime(_ totalSeconds: Int) -> String {
        let h = totalSeconds / 3600
        let m = (totalSeconds % 3600) / 60
        let s = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    func checkRealProxyIP() {
        isCheckingIP = true
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable as String: true,
            kCFNetworkProxiesHTTPProxy as String: "127.0.0.1",
            kCFNetworkProxiesHTTPPort as String: 10808,
            "HTTPSEnable": true,
            "HTTPSProxy": "127.0.0.1",
            "HTTPSPort": 10808
        ]
        let session = URLSession(configuration: config)
        guard let url = URL(string: "http://ip-api.com/json/?fields=query,countryCode") else { return }
        session.dataTask(with: url) { data, _, _ in
            DispatchQueue.main.async {
                isCheckingIP = false
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let ip = json["query"] as? String,
                   let cc = json["countryCode"] as? String {
                    realIPInfo = "\(ip) (\(cc))"
                } else {
                    realIPInfo = "Proxy Timeout"
                }
            }
        }.resume()
    }
}

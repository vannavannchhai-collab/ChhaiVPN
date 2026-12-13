import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vpn: VpnManager
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeTabView(onPickServer: { selectedTab = 1 })
                .tabItem {
                    Label("ទំព័រដើម", systemImage: "house.fill")
                }
                .tag(0)

            ServersTabView()
                .tabItem {
                    Label("ម៉ាស៊ីនមេ", systemImage: "server.rack")
                }
                .tag(1)

            SettingsTabView()
                .tabItem {
                    Label("ការកំណត់", systemImage: "gearshape.fill")
                }
                .tag(2)
        }
    }
}

struct HomeTabView: View {
    @EnvironmentObject var vpn: VpnManager
    var onPickServer: () -> Void

    private var accentColor: Color {
        switch vpn.status {
        case .connected: return .green
        case .connecting, .disconnecting: return .orange
        case .disconnected: return .blue
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 18) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(accentColor)
                                .frame(width: 9, height: 9)
                            Text(vpn.status.khmerLabel)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(accentColor)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(accentColor.opacity(0.14))
                        .clipShape(Capsule())

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            vpn.toggleConnection()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(accentColor.opacity(0.14))
                                    .frame(width: 148, height: 148)
                                    .overlay(
                                        Circle()
                                            .stroke(accentColor, lineWidth: 2.5)
                                    )

                                VStack(spacing: 6) {
                                    Image(systemName: "power")
                                        .font(.system(size: 40, weight: .semibold))
                                        .foregroundColor(accentColor)
                                    Text(vpn.status == .connected ? vpn.formattedDuration : "ចុចដើម្បីភ្ជាប់")
                                        .font(.caption.monospacedDigit().weight(.semibold))
                                        .foregroundColor(.primary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }

                Section("ស្ថានភាពបណ្តាញ") {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.title3)
                            .foregroundColor(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ទាញយក")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(vpn.downloadSpeedText)
                                .font(.headline.monospacedDigit())
                        }
                        Spacer()
                        SparklineView(points: vpn.downloadHistory, color: .blue)
                            .frame(width: 90, height: 24)
                    }
                    .padding(.vertical, 2)

                    HStack(spacing: 12) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title3)
                            .foregroundColor(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("បង្ហោះ")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(vpn.uploadSpeedText)
                                .font(.headline.monospacedDigit())
                        }
                        Spacer()
                        SparklineView(points: vpn.uploadHistory, color: .green)
                            .frame(width: 90, height: 24)
                    }
                    .padding(.vertical, 2)
                }

                Section("ម៉ាស៊ីនមេបច្ចុប្បន្ន") {
                    Button {
                        onPickServer()
                    } label: {
                        HStack(spacing: 12) {
                            Text(vpn.selectedServer?.flagEmoji ?? "🌐")
                                .font(.title2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(vpn.selectedServer?.name ?? "ជ្រើសរើសម៉ាស៊ីនមេ")
                                    .font(.body.weight(.medium))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text(vpn.selectedServer?.protocolType.rawValue ?? "VLESS / VMess")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if let ms = vpn.selectedServer?.latencyMs, ms > 0 {
                                Text("\(ms) ms")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(ms < 150 ? .green : (ms < 300 ? .orange : .red))
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                if let err = vpn.errorMessage {
                    Section("បញ្ហា") {
                        Text(err)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("ChhaiVPN")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Image("BrandLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
        }
    }
}

struct SparklineView: View {
    let points: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let maxVal = max(points.max() ?? 1, 1)
            Path { path in
                for (idx, val) in points.enumerated() {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                    let y = geo.size.height * (1 - CGFloat(val / maxVal))
                    if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

struct ServersTabView: View {
    @EnvironmentObject var vpn: VpnManager
    @State private var searchText = ""
    @State private var showImportSheet = false
    @State private var importInput = ""

    private var filtered: [ServerProfile] {
        if searchText.isEmpty { return vpn.servers }
        return vpn.servers.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.protocolType.rawValue.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { server in
                    let isSelected = server.id == vpn.selectedServerId
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        vpn.selectServer(server)
                    } label: {
                        HStack(spacing: 12) {
                            Text(server.flagEmoji)
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(server.name)
                                    .font(.body.weight(.medium))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text("\(server.protocolType.rawValue) • \(server.address):\(server.port)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let ms = server.latencyMs {
                                Text(ms > 0 ? "\(ms) ms" : "Timeout")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(ms <= 0 ? .red : (ms < 150 ? .green : (ms < 300 ? .orange : .red)))
                            }
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(.accentColor)
                            }
                        }
                    }
                    .swipeActions {
                        if !server.isBuiltIn {
                            Button(role: .destructive) {
                                vpn.deleteServer(server)
                            } label: {
                                Label("លុប", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("ម៉ាស៊ីនមេ")
            .searchable(text: $searchText, prompt: "ស្វែងរកម៉ាស៊ីនមេ")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await vpn.syncRemoteServers() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(vpn.isSyncing)

                    Button {
                        vpn.pingAllServers()
                    } label: {
                        if vpn.isPinging {
                            ProgressView()
                        } else {
                            Text("Ping")
                        }
                    }
                    .disabled(vpn.isPinging)

                    Button {
                        showImportSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showImportSheet) {
                NavigationStack {
                    Form {
                        Section("បិទភ្ជាប់តំណ Config (VLESS / VMess / Trojan / SS)") {
                            TextEditor(text: $importInput)
                                .frame(minHeight: 160)
                        }
                        Section {
                            Button("បញ្ចូល Config") {
                                _ = vpn.importLinks(importInput)
                                importInput = ""
                                showImportSheet = false
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .navigationTitle("បន្ថែម Config")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("បិទ") { showImportSheet = false }
                        }
                    }
                }
            }
        }
    }
}

struct SettingsTabView: View {
    @EnvironmentObject var vpn: VpnManager

    private let dnsOptions = ["1.1.1.1", "8.8.8.8", "9.9.9.9"]

    var body: some View {
        NavigationStack {
            Form {
                Section("ការកំណត់បណ្តាញ") {
                    Picker("DNS ម៉ាស៊ីនមេ", selection: Binding(
                        get: { vpn.settings.dnsServer },
                        set: { var s = vpn.settings; s.dnsServer = $0; vpn.updateSettings(s) }
                    )) {
                        ForEach(dnsOptions, id: \.self) { Text($0).tag($0) }
                    }

                    Picker("របៀប Routing", selection: Binding(
                        get: { vpn.settings.routingMode },
                        set: { var s = vpn.settings; s.routingMode = $0; vpn.updateSettings(s) }
                    )) {
                        ForEach(RoutingMode.allCases, id: \.self) { mode in
                            Text(mode.khmerTitle).tag(mode)
                        }
                    }

                    Toggle("ធ្វើបច្ចុប្បន្នភាព Server ស្វ័យប្រវត្តិ", isOn: Binding(
                        get: { vpn.settings.autoSyncRemote },
                        set: { var s = vpn.settings; s.autoSyncRemote = $0; vpn.updateSettings(s) }
                    ))
                }

                Section("អំពីកម្មវិធី") {
                    HStack {
                        Text("ឈ្មោះកម្មវិធី")
                        Spacer()
                        Text("ChhaiVPN iOS 1.0.0").foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Core Engine")
                        Spacer()
                        Text("SwiftyXrayKit (Xray-core)").foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("ការកំណត់")
        }
    }
}

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vpn: VpnManager
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeTabView(onPickServer: {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    selectedTab = 1
                }
            })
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

struct ScaleBounceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

struct HomeTabView: View {
    @EnvironmentObject var vpn: VpnManager
    var onPickServer: () -> Void

    @State private var orbitAngle: Double = 0
    @State private var rippleScale: CGFloat = 0.88
    @State private var rippleOpacity: Double = 0.65
    @State private var dotPulse: Bool = false

    private var accentColor: Color {
        switch vpn.status {
        case .connected: return .green
        case .connecting, .disconnecting: return .orange
        case .disconnected: return .blue
        }
    }

    private var isActive: Bool {
        vpn.status == .connected || vpn.status == .connecting
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 20) {
                        HStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(accentColor.opacity(0.35))
                                    .frame(width: 14, height: 14)
                                    .scaleEffect(dotPulse && isActive ? 1.45 : 0.9)
                                    .opacity(dotPulse && isActive ? 0.0 : 0.8)
                                Circle()
                                    .fill(accentColor)
                                    .frame(width: 8, height: 8)
                            }
                            Text(vpn.status.khmerLabel)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(accentColor)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(accentColor.opacity(0.14))
                        .clipShape(Capsule())
                        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: vpn.status)

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            vpn.toggleConnection()
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(accentColor.opacity(isActive ? rippleOpacity : 0), lineWidth: 2)
                                    .frame(width: 158, height: 158)
                                    .scaleEffect(isActive ? rippleScale : 0.9)

                                Circle()
                                    .trim(from: 0, to: isActive ? 0.38 : 0.15)
                                    .stroke(
                                        AngularGradient(
                                            colors: [accentColor, accentColor.opacity(0.1)],
                                            center: .center
                                        ),
                                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                                    )
                                    .frame(width: 170, height: 170)
                                    .rotationEffect(.degrees(orbitAngle))
                                    .opacity(isActive ? 1 : 0.35)

                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [accentColor.opacity(0.24), accentColor.opacity(0.08)],
                                            center: .center,
                                            startRadius: 8,
                                            endRadius: 76
                                        )
                                    )
                                    .frame(width: 144, height: 144)
                                    .overlay(
                                        Circle()
                                            .stroke(accentColor, lineWidth: 2.5)
                                    )
                                    .shadow(color: accentColor.opacity(isActive ? 0.35 : 0.12), radius: isActive ? 16 : 6)

                                VStack(spacing: 6) {
                                    Image(systemName: "power")
                                        .font(.system(size: 40, weight: .semibold))
                                        .foregroundColor(accentColor)
                                        .scaleEffect(vpn.status == .connecting ? 1.08 : 1.0)
                                    Text(vpn.status == .connected ? vpn.formattedDuration : "ចុចដើម្បីភ្ជាប់")
                                        .font(.caption.monospacedDigit().weight(.semibold))
                                        .foregroundColor(.primary)
                                }
                            }
                            .frame(width: 196, height: 196)
                        }
                        .buttonStyle(ScaleBounceButtonStyle())
                        .animation(.spring(response: 0.4, dampingFraction: 0.72), value: vpn.status)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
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
                    .transition(.opacity.combined(with: .move(edge: .top)))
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
            .onAppear {
                withAnimation(.linear(duration: 2.6).repeatForever(autoreverses: false)) {
                    orbitAngle = 360
                }
                withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                    rippleScale = 1.38
                    rippleOpacity = 0.0
                }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) {
                    dotPulse = true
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
            .animation(.easeOut(duration: 0.35), value: points)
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
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            vpn.selectServer(server)
                        }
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
                                    .transition(.opacity)
                            }
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(.accentColor)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                    }
                    .swipeActions {
                        if !server.isBuiltIn {
                            Button(role: .destructive) {
                                withAnimation {
                                    vpn.deleteServer(server)
                                }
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

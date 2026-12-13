import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vpn: VpnManager
    @State private var selectedTab = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            CyberTheme.bg.ignoresSafeArea()

            ZStack {
                HomeTabView(onPickServer: { switchTab(1) })
                    .opacity(selectedTab == 0 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 0)

                ServersTabView()
                    .opacity(selectedTab == 1 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 1)

                SettingsTabView()
                    .opacity(selectedTab == 2 ? 1 : 0)
                    .allowsHitTesting(selectedTab == 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            v2boxTabBar
        }
        .ignoresSafeArea(.keyboard)
    }

    private func switchTab(_ index: Int) {
        guard selectedTab != index else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        selectedTab = index
    }

    private var v2boxTabBar: some View {
        HStack(spacing: 6) {
            v2boxTabItem(index: 0, icon: "house.fill", title: "ទំព័រដើម")
            v2boxTabItem(index: 1, icon: "rectangle.stack.fill", title: "Configs")
            v2boxTabItem(index: 2, icon: "gearshape.fill", title: "ការកំណត់")
        }
        .padding(6)
        .background(
            ZStack {
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.05))
                Capsule(style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.35),
                                Color.white.opacity(0.08),
                                CyberTheme.cyan.opacity(0.28)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 8)
        )
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func v2boxTabItem(index: Int, icon: String, title: String) -> some View {
        let active = selectedTab == index
        return Button {
            switchTab(index)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(active ? CyberTheme.cyan : Color.white.opacity(0.72))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(active ? CyberTheme.cyan.opacity(0.18) : Color.clear)
                    .overlay(
                        Capsule()
                            .stroke(active ? Color.white.opacity(0.22) : Color.clear, lineWidth: 0.8)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct HomeTabView: View {
    @EnvironmentObject var vpn: VpnManager
    var onPickServer: () -> Void

    @State private var rotateAngle: Double = 0
    @State private var pulseScale: CGFloat = 0.85

    private var accentColor: Color {
        switch vpn.status {
        case .connected: return CyberTheme.green
        case .connecting, .disconnecting: return CyberTheme.amber
        case .disconnected: return CyberTheme.cyan
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                headerBar
                statusPill
                radarPowerButton
                speedCards
                activeServerCard
                if let err = vpn.errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(CyberTheme.red)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CyberTheme.red.opacity(0.12))
                        .cornerRadius(12)
                }
            }
            .padding()
            .padding(.bottom, 92)
        }
        .onAppear {
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) {
                rotateAngle = 360
            }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                pulseScale = 1.18
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            Image("BrandLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text("ChhaiVPN")
                .font(.title2.bold())
                .foregroundColor(.white)
            Spacer()
            Text("iOS")
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(CyberTheme.cyan.opacity(0.16))
                .foregroundColor(CyberTheme.cyan)
                .clipShape(Capsule())
        }
    }

    private var statusPill: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(accentColor)
                .frame(width: 8, height: 8)
            Text(vpn.status.khmerLabel)
                .font(.subheadline.bold())
                .foregroundColor(accentColor)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(accentColor.opacity(0.12))
        .overlay(Capsule().stroke(accentColor.opacity(0.35), lineWidth: 1))
        .clipShape(Capsule())
    }

    private var radarPowerButton: some View {
        ZStack {
            Circle()
                .stroke(accentColor.opacity(vpn.status == .connected ? 0.25 : 0.12), lineWidth: 2)
                .frame(width: 210, height: 210)
                .scaleEffect(pulseScale)

            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(
                    AngularGradient(colors: [accentColor, .clear], center: .center),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .frame(width: 185, height: 185)
                .rotationEffect(.degrees(rotateAngle))

            Button {
                vpn.toggleConnection()
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [accentColor.opacity(0.28), CyberTheme.card],
                                center: .center,
                                startRadius: 10,
                                endRadius: 80
                            )
                        )
                        .frame(width: 152, height: 152)
                        .overlay(Circle().stroke(accentColor, lineWidth: 2))

                    VStack(spacing: 8) {
                        Image(systemName: "power")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundColor(accentColor)
                        Text(vpn.status == .connected ? vpn.formattedDuration : "ចុចដើម្បីភ្ជាប់")
                            .font(.caption.monospacedDigit().bold())
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var speedCards: some View {
        HStack(spacing: 12) {
            sparkCard(title: "ទាញយក", value: vpn.downloadSpeedText, color: CyberTheme.cyan, points: vpn.downloadHistory)
            sparkCard(title: "បង្ហោះ", value: vpn.uploadSpeedText, color: CyberTheme.green, points: vpn.uploadHistory)
        }
    }

    private func sparkCard(title: String, value: String, color: Color, points: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundColor(CyberTheme.textSecondary)
            Text(value)
                .font(.headline.monospacedDigit().bold())
                .foregroundColor(.white)
            SparklineView(points: points, color: color)
                .frame(height: 28)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CyberTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(CyberTheme.cardBorder, lineWidth: 1))
        .cornerRadius(16)
    }

    private var activeServerCard: some View {
        Button(action: onPickServer) {
            HStack(spacing: 12) {
                Text(vpn.selectedServer?.flagEmoji ?? "🌐")
                    .font(.title2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(vpn.selectedServer?.name ?? "ជ្រើសរើសម៉ាស៊ីនមេ")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(vpn.selectedServer?.protocolType.rawValue ?? "VLESS / VMess")
                        .font(.caption)
                        .foregroundColor(CyberTheme.textSecondary)
                }
                Spacer()
                if let ms = vpn.selectedServer?.latencyMs, ms > 0 {
                    Text("\(ms) ms")
                        .font(.caption.bold())
                        .foregroundColor(CyberTheme.green)
                }
                Image(systemName: "chevron.right")
                    .foregroundColor(CyberTheme.textSecondary)
            }
            .padding(14)
            .background(CyberTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(CyberTheme.cardBorder, lineWidth: 1))
            .cornerRadius(16)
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
        VStack(spacing: 12) {
            HStack {
                Text("ម៉ាស៊ីនមេ")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                Spacer()
                Button {
                    Task { await vpn.syncRemoteServers() }
                } label: {
                    Image(systemName: vpn.isSyncing ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.clockwise")
                        .foregroundColor(CyberTheme.cyan)
                        .padding(8)
                }
                Button {
                    vpn.pingAllServers()
                } label: {
                    Text(vpn.isPinging ? "កំពុងតេស្ត..." : "តេស្ត Ping")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(CyberTheme.card)
                        .foregroundColor(vpn.isPinging ? CyberTheme.cyan : CyberTheme.green)
                        .cornerRadius(10)
                }
                .disabled(vpn.isPinging)
                Button {
                    showImportSheet = true
                } label: {
                    Label("បន្ថែម", systemImage: "plus")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(CyberTheme.cyan)
                        .foregroundColor(.black)
                        .cornerRadius(10)
                }
            }
            .padding(.horizontal)
            .padding(.top, 10)

            TextField("ស្វែងរកម៉ាស៊ីនមេ...", text: $searchText)
                .padding(10)
                .background(CyberTheme.card)
                .cornerRadius(12)
                .foregroundColor(.white)
                .padding(.horizontal)

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(filtered) { server in
                        let isSelected = server.id == vpn.selectedServerId
                        HStack(spacing: 12) {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                vpn.selectServer(server)
                            } label: {
                                HStack(spacing: 12) {
                                    Text(server.flagEmoji).font(.title3)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(server.name)
                                            .font(.subheadline.bold())
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text("\(server.protocolType.rawValue) • \(server.address):\(server.port)")
                                            .font(.caption2)
                                            .foregroundColor(CyberTheme.textSecondary)
                                    }
                                    Spacer()
                                    if let ms = server.latencyMs {
                                        Text(ms > 0 ? "\(ms) ms" : "Timeout")
                                            .font(.caption.bold())
                                            .foregroundColor(ms <= 0 ? CyberTheme.red : (ms < 150 ? CyberTheme.green : (ms < 300 ? .orange : CyberTheme.red)))
                                    }
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(CyberTheme.cyan)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !server.isBuiltIn {
                                Button {
                                    vpn.deleteServer(server)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundColor(CyberTheme.red.opacity(0.85))
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(CyberTheme.card)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(isSelected ? CyberTheme.cyan : CyberTheme.cardBorder, lineWidth: isSelected ? 1.5 : 1)
                                )
                        )
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 96)
            }
        }
        .sheet(isPresented: $showImportSheet) {
            NavigationStack {
                VStack(spacing: 12) {
                    TextEditor(text: $importInput)
                        .frame(height: 180)
                        .padding(8)
                        .background(CyberTheme.card)
                        .cornerRadius(12)
                    Button("បញ្ចូល Config") {
                        _ = vpn.importLinks(importInput)
                        importInput = ""
                        showImportSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(CyberTheme.cyan)
                    Spacer()
                }
                .padding()
                .background(CyberTheme.bg.ignoresSafeArea())
                .navigationTitle("បន្ថែមតំណ VLESS / VMess")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("បិទ") { showImportSheet = false }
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
        .scrollContentBackground(.hidden)
        .background(CyberTheme.bg)
    }
}

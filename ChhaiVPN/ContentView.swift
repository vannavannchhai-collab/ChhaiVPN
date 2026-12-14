import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vpn: VpnManager
    @State private var selectedTab = 0

    var body: some View {
        ZStack(alignment: .bottom) {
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

            if let toast = vpn.toastMessage {
                Text(toast)
                    .font(.footnote.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.82))
                    .clipShape(Capsule())
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(response: 0.3, dampingFraction: 0.8), value: vpn.toastMessage)
            }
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
    @State private var showScanner = false
    @State private var showDiagnostics = false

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
                            Text("ទាញយក (\(vpn.totalDownloadText))")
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
                            Text("បង្ហោះ (\(vpn.totalUploadText))")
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

                Section("ឧបករណ៍រហ័ស") {
                    HStack(spacing: 10) {
                        Button {
                            vpn.pingAllServers(autoSelectFastest: true)
                        } label: {
                            VStack(spacing: 6) {
                                if vpn.isPinging {
                                    ProgressView()
                                } else {
                                    Image(systemName: "bolt.fill")
                                        .font(.title3)
                                }
                                Text("រើសលឿនបំផុត")
                                    .font(.caption2.weight(.medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                        .disabled(vpn.isPinging)

                        Button {
                            showScanner = true
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.title3)
                                Text("ស្កេន QR")
                                    .font(.caption2.weight(.medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showDiagnostics = true
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.title3)
                                Text("ពិនិត្យ IP")
                                    .font(.caption2.weight(.medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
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
            .sheet(isPresented: $showScanner) {
                QRCodeScannerSheet { scanned in
                    let count = vpn.importLinks(scanned)
                    if count > 0 {
                        vpn.showToast("បានស្កេនបន្ថែម \(count) ម៉ាស៊ីនមេ!")
                    }
                }
            }
            .sheet(isPresented: $showDiagnostics) {
                DiagnosticsSheet()
                    .environmentObject(vpn)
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
    @State private var selectedSubFilter: String = "all"
    @State private var showImportSheet = false
    @State private var showScanner = false
    @State private var showSubscriptions = false
    @State private var showNewServerEditor = false
    @State private var editingServer: ServerProfile?
    @State private var qrServer: ServerProfile?
    @State private var importInput = ""

    private var filtered: [ServerProfile] {
        var list = vpn.servers
        if selectedSubFilter == "manual" {
            list = list.filter { $0.subscriptionId == nil }
        } else if selectedSubFilter != "all" {
            list = list.filter { $0.subscriptionId == selectedSubFilter }
        }

        if !searchText.isEmpty {
            list = list.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                $0.protocolType.rawValue.localizedCaseInsensitiveContains(searchText) ||
                $0.address.localizedCaseInsensitiveContains(searchText)
            }
        }

        switch vpn.settings.sortMode {
        case .manual:
            return list
        case .ping:
            return list.sorted { a, b in
                let la = (a.latencyMs ?? 99999) > 0 ? (a.latencyMs ?? 99999) : 99999
                let lb = (b.latencyMs ?? 99999) > 0 ? (b.latencyMs ?? 99999) : 99999
                return la < lb
            }
        case .name:
            return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Picker("តម្រៀប", selection: Binding(
                            get: { vpn.settings.sortMode },
                            set: { var s = vpn.settings; s.sortMode = $0; vpn.updateSettings(s) }
                        )) {
                            ForEach(ServerSortMode.allCases, id: \.self) { mode in
                                Text(mode.khmerTitle).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)

                        Spacer()

                        Picker("ក្រុម", selection: $selectedSubFilter) {
                            Text("ទាំងអស់ (\(vpn.servers.count))").tag("all")
                            ForEach(vpn.subscriptions) { sub in
                                Text(sub.name).tag(sub.id)
                            }
                            Text("ផ្ទាល់ខ្លួន").tag("manual")
                        }
                        .pickerStyle(.menu)
                    }
                }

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
                                Text("\(server.protocolType.rawValue) • \(server.network.uppercased()) • \(server.address):\(server.port)")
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
                    .contextMenu {
                        Button {
                            vpn.selectServer(server)
                        } label: {
                            Label("ជ្រើសរើសប្រើ", systemImage: "checkmark.circle")
                        }
                        Button {
                            editingServer = server
                        } label: {
                            Label("កែសម្រួល Config", systemImage: "slider.horizontal.3")
                        }
                        Button {
                            qrServer = server
                        } label: {
                            Label("បង្ហាញ QR Code", systemImage: "qrcode")
                        }
                        Button {
                            let uri = server.rawUri.isEmpty ? ConfigParser.buildUri(from: server) : server.rawUri
                            UIPasteboard.general.string = uri
                            vpn.showToast("បានចម្លងតំណ Config")
                        } label: {
                            Label("ចម្លងតំណ (Copy URI)", systemImage: "doc.on.doc")
                        }
                        Button {
                            vpn.duplicateServer(server)
                        } label: {
                            Label("ចម្លងបន្ថែម (Duplicate)", systemImage: "plus.square.on.square")
                        }
                        if !server.isBuiltIn {
                            Button(role: .destructive) {
                                vpn.deleteServer(server)
                            } label: {
                                Label("លុប", systemImage: "trash")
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
                        vpn.pingAllServers(autoSelectFastest: false)
                    } label: {
                        if vpn.isPinging {
                            ProgressView()
                        } else {
                            Text("Ping")
                        }
                    }
                    .disabled(vpn.isPinging)

                    Button {
                        vpn.pingAllServers(autoSelectFastest: true)
                    } label: {
                        Image(systemName: "bolt.fill")
                    }
                    .disabled(vpn.isPinging)

                    Menu {
                        Button {
                            showImportSheet = true
                        } label: {
                            Label("បិទភ្ជាប់តំណ / Subscription", systemImage: "doc.on.clipboard")
                        }
                        Button {
                            showScanner = true
                        } label: {
                            Label("ស្កេន QR Code", systemImage: "qrcode.viewfinder")
                        }
                        Button {
                            showNewServerEditor = true
                        } label: {
                            Label("បង្កើត Config ដោយដៃ", systemImage: "slider.horizontal.3")
                        }
                        Divider()
                        Button {
                            showSubscriptions = true
                        } label: {
                            Label("គ្រប់គ្រង Subscription", systemImage: "link.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showImportSheet) {
                NavigationStack {
                    Form {
                        Section("បិទភ្ជាប់តំណ Config ឬ Subscription URL") {
                            TextEditor(text: $importInput)
                                .frame(minHeight: 160)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        Section {
                            Button("បិទភ្ជាប់ពី Clipboard") {
                                if let clip = UIPasteboard.general.string {
                                    importInput = clip
                                }
                            }
                            Button("បញ្ចូល Config") {
                                let count = vpn.importLinks(importInput)
                                if count > 0 {
                                    vpn.showToast("បានបញ្ចូល \(count) ម៉ាស៊ីនមេ")
                                }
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
            .sheet(isPresented: $showScanner) {
                QRCodeScannerSheet { scanned in
                    let count = vpn.importLinks(scanned)
                    if count > 0 {
                        vpn.showToast("បានស្កេនបន្ថែម \(count) ម៉ាស៊ីនមេ!")
                    }
                }
            }
            .sheet(isPresented: $showSubscriptions) {
                SubscriptionsSheet()
                    .environmentObject(vpn)
            }
            .sheet(isPresented: $showNewServerEditor) {
                ServerEditorSheet(existing: nil)
                    .environmentObject(vpn)
            }
            .sheet(item: $editingServer) { server in
                ServerEditorSheet(existing: server)
                    .environmentObject(vpn)
            }
            .sheet(item: $qrServer) { server in
                QRCodeDisplaySheet(server: server)
            }
        }
    }
}

struct SettingsTabView: View {
    @EnvironmentObject var vpn: VpnManager
    @State private var showSubscriptions = false
    @State private var showRoutingRules = false
    @State private var showDiagnostics = false

    private let dnsOptions = ["1.1.1.1", "8.8.8.8", "9.9.9.9", "223.5.5.5"]

    var body: some View {
        NavigationStack {
            Form {
                Section("ការកំណត់បណ្តាញ & Core") {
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

                    Button {
                        showRoutingRules = true
                    } label: {
                        Label("កំណត់ Domain ផ្ទាល់ខ្លួន (Direct / Proxy / Block)", systemImage: "arrow.triangle.branch")
                    }

                    Toggle("ធ្វើបច្ចុប្បន្នភាព Subscription ស្វ័យប្រវត្តិ", isOn: Binding(
                        get: { vpn.settings.autoSyncRemote },
                        set: { var s = vpn.settings; s.autoSyncRemote = $0; vpn.updateSettings(s) }
                    ))

                    Toggle("អនុញ្ញាត Allow Insecure TLS", isOn: Binding(
                        get: { vpn.settings.allowInsecure },
                        set: { var s = vpn.settings; s.allowInsecure = $0; vpn.updateSettings(s) }
                    ))

                    Toggle("បើក Mux (បង្កើនល្បឿនតភ្ជាប់ច្រើន)", isOn: Binding(
                        get: { vpn.settings.enableMux },
                        set: { var s = vpn.settings; s.enableMux = $0; vpn.updateSettings(s) }
                    ))

                    if vpn.settings.enableMux {
                        Stepper("Mux Concurrency: \(vpn.settings.muxConcurrency)", value: Binding(
                            get: { vpn.settings.muxConcurrency },
                            set: { var s = vpn.settings; s.muxConcurrency = $0; vpn.updateSettings(s) }
                        ), in: 1...32)
                    }
                }

                Section("ឧបករណ៍ V2Box") {
                    Button {
                        showSubscriptions = true
                    } label: {
                        HStack {
                            Label("គ្រប់គ្រង Subscription", systemImage: "link.badge.plus")
                            Spacer()
                            Text("\(vpn.subscriptions.count)")
                                .foregroundColor(.secondary)
                        }
                    }

                    Button {
                        showDiagnostics = true
                    } label: {
                        Label("ពិនិត្យ IP, Xray JSON & Logs", systemImage: "waveform.path.ecg")
                    }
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
            .sheet(isPresented: $showSubscriptions) {
                SubscriptionsSheet()
                    .environmentObject(vpn)
            }
            .sheet(isPresented: $showRoutingRules) {
                RoutingRulesSheet()
                    .environmentObject(vpn)
            }
            .sheet(isPresented: $showDiagnostics) {
                DiagnosticsSheet()
                    .environmentObject(vpn)
            }
        }
    }
}

import SwiftUI

struct SubscriptionsSheet: View {
    @EnvironmentObject var vpn: VpnManager
    @Environment(\.dismiss) private var dismiss

    @State private var newName = ""
    @State private var newUrl = ""
    @State private var isAdding = false
    @State private var feedback: String?

    var body: some View {
        NavigationStack {
            List {
                Section("បន្ថែម Subscription ថ្មី") {
                    TextField("ឈ្មោះ (ឧ. VIP Servers)", text: $newName)
                    TextField("https://...", text: $newUrl)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button {
                        guard !newUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        isAdding = true
                        Task {
                            let count = await vpn.addSubscription(name: newName, url: newUrl)
                            isAdding = false
                            if count > 0 {
                                newName = ""
                                newUrl = ""
                                feedback = "បានបន្ថែម និងទាញយក \(count) ម៉ាស៊ីនមេ!"
                            } else {
                                feedback = "មិនអាចទាញយក Config ពីតំណនេះបានទេ"
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isAdding {
                                ProgressView()
                            } else {
                                Label("បន្ថែម & ធ្វើបច្ចុប្បន្នភាព", systemImage: "plus.circle.fill")
                            }
                            Spacer()
                        }
                    }
                    .disabled(isAdding || newUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let feedback {
                    Section {
                        Text(feedback)
                            .font(.footnote)
                            .foregroundColor(.accentColor)
                    }
                }

                Section("បញ្ជី Subscription (\(vpn.subscriptions.count))") {
                    ForEach(vpn.subscriptions) { sub in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(sub.name)
                                    .font(.headline)
                                Spacer()
                                Text("\(sub.serverCount) ម៉ាស៊ីនមេ")
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.15))
                                    .clipShape(Capsule())
                            }

                            Text(sub.url)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)

                            HStack {
                                if let date = sub.lastUpdated {
                                    Text("ធ្វើបច្ចុប្បន្នភាព៖ \(date.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                } else {
                                    Text("មិនទាន់ធ្វើបច្ចុប្បន្នភាព")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    Task {
                                        let count = await vpn.updateSubscription(sub)
                                        feedback = "បានធ្វើបច្ចុប្បន្នភាព \(sub.name): \(count) ម៉ាស៊ីនមេ"
                                    }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .buttonStyle(.borderless)
                                .disabled(vpn.isSyncing)
                            }

                            Toggle("ធ្វើបច្ចុប្បន្នភាពស្វ័យប្រវត្តិ", isOn: Binding(
                                get: { sub.autoUpdate },
                                set: { _ in vpn.toggleSubscriptionAutoUpdate(sub) }
                            ))
                            .font(.caption)
                        }
                        .padding(.vertical, 4)
                        .swipeActions {
                            if sub.id != "official_default" {
                                Button(role: .destructive) {
                                    vpn.deleteSubscription(sub)
                                } label: {
                                    Label("លុប", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("បិទ") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("ទាំងអស់") {
                        Task {
                            let count = await vpn.updateAllSubscriptions(silent: false)
                            feedback = "បានធ្វើបច្ចុប្បន្នភាពសរុប \(count) ម៉ាស៊ីនមេ"
                        }
                    }
                    .disabled(vpn.isSyncing)
                }
            }
        }
    }
}

struct ServerEditorSheet: View {
    @EnvironmentObject var vpn: VpnManager
    @Environment(\.dismiss) private var dismiss

    let existing: ServerProfile?

    @State private var name: String = ""
    @State private var protocolType: VpnProtocol = .vless
    @State private var address: String = ""
    @State private var portText: String = "443"
    @State private var uuidOrPassword: String = ""
    @State private var network: String = "ws"
    @State private var security: String = "tls"
    @State private var sni: String = ""
    @State private var host: String = ""
    @State private var path: String = "/"
    @State private var flow: String = ""
    @State private var publicKey: String = ""
    @State private var shortId: String = ""
    @State private var fingerprint: String = "chrome"
    @State private var allowInsecure: Bool = false

    private let networks = ["tcp", "ws", "grpc"]
    private let securities = ["none", "tls", "reality"]
    private let fingerprints = ["chrome", "safari", "firefox", "ios", "random"]

    var body: some View {
        NavigationStack {
            Form {
                Section("ព័ត៌មានមូលដ្ឋាន") {
                    TextField("ឈ្មោះម៉ាស៊ីនមេ (ឧ. SG VIP)", text: $name)
                    Picker("Protocol", selection: $protocolType) {
                        ForEach(VpnProtocol.allCases, id: \.self) { proto in
                            Text(proto.rawValue).tag(proto)
                        }
                    }
                    TextField("Address / Domain / IP", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port (ឧ. 443)", text: $portText)
                        .keyboardType(.numberPad)
                    TextField(protocolType == .shadowsocks ? "method:password" : "UUID ឬ Password", text: $uuidOrPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("ការដឹកជញ្ជូន (Transport & Security)") {
                    Picker("Network", selection: $network) {
                        ForEach(networks, id: \.self) { Text($0.uppercased()).tag($0) }
                    }
                    Picker("Security", selection: $security) {
                        ForEach(securities, id: \.self) { Text($0.uppercased()).tag($0) }
                    }
                    TextField("SNI (Server Name)", text: $sni)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Host Header", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Path / ServiceName", text: $path)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("កម្រិតខ្ពស់ (Reality / TLS)") {
                    Picker("Fingerprint", selection: $fingerprint) {
                        ForEach(fingerprints, id: \.self) { Text($0).tag($0) }
                    }
                    if protocolType == .vless {
                        TextField("Flow (ឧ. xtls-rprx-vision)", text: $flow)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    if security == "reality" {
                        TextField("Public Key (pbk)", text: $publicKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Short ID (sid)", text: $shortId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Toggle("អនុញ្ញាត Allow Insecure TLS", isOn: $allowInsecure)
                }
            }
            .navigationTitle(existing == nil ? "បង្កើត Config ដោយដៃ" : "កែសម្រួល Config")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("បោះបង់") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("រក្សាទុក") {
                        save()
                    }
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              uuidOrPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let s = existing {
                    name = s.name
                    protocolType = s.protocolType
                    address = s.address
                    portText = String(s.port)
                    uuidOrPassword = s.uuidOrPassword
                    network = s.network.isEmpty ? "tcp" : s.network
                    security = s.security.isEmpty ? "none" : s.security
                    sni = s.sni
                    host = s.host
                    path = s.path
                    flow = s.flow
                    publicKey = s.publicKey
                    shortId = s.shortId
                    fingerprint = s.fingerprint.isEmpty ? "chrome" : s.fingerprint
                    allowInsecure = s.allowInsecure
                }
            }
        }
    }

    private func save() {
        let port = Int(portText) ?? 443
        let cleanAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = ServerProfile(
            id: existing?.id ?? UUID().uuidString,
            name: cleanName.isEmpty ? "\(cleanAddr):\(port)" : cleanName,
            protocolType: protocolType,
            address: cleanAddr,
            port: port,
            uuidOrPassword: uuidOrPassword.trimmingCharacters(in: .whitespacesAndNewlines),
            network: network,
            security: security,
            sni: sni.trimmingCharacters(in: .whitespacesAndNewlines),
            host: host.trimmingCharacters(in: .whitespacesAndNewlines),
            path: path.trimmingCharacters(in: .whitespacesAndNewlines),
            flow: flow.trimmingCharacters(in: .whitespacesAndNewlines),
            publicKey: publicKey.trimmingCharacters(in: .whitespacesAndNewlines),
            shortId: shortId.trimmingCharacters(in: .whitespacesAndNewlines),
            fingerprint: fingerprint,
            rawUri: existing?.rawUri ?? "",
            latencyMs: existing?.latencyMs,
            isBuiltIn: existing?.isBuiltIn ?? false,
            subscriptionId: existing?.subscriptionId,
            allowInsecure: allowInsecure
        )
        vpn.saveEditedServer(profile)
        dismiss()
    }
}

struct RoutingRulesSheet: View {
    @EnvironmentObject var vpn: VpnManager
    @Environment(\.dismiss) private var dismiss

    @State private var directDomains: String = ""
    @State private var proxyDomains: String = ""
    @State private var blockedDomains: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Domain ឆ្លងកាត់ផ្ទាល់ (Direct - មិនឆ្លង VPN)") {
                    TextEditor(text: $directDomains)
                        .frame(minHeight: 80)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("ឧទាហរណ៍៖ apple.com, google.com.kh (បំបែកដោយក្បៀស ឬចុះបន្ទាត់)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Section("Domain បង្ខំឆ្លង VPN (Proxy)") {
                    TextEditor(text: $proxyDomains)
                        .frame(minHeight: 80)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Domain ទប់ស្កាត់ (Block)") {
                    TextEditor(text: $blockedDomains)
                        .frame(minHeight: 80)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("ច្បាប់ Routing ផ្ទាល់ខ្លួន")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("បិទ") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("រក្សាទុក") {
                        var s = vpn.settings
                        s.directDomains = directDomains
                        s.proxyDomains = proxyDomains
                        s.blockedDomains = blockedDomains
                        vpn.updateSettings(s)
                        dismiss()
                    }
                }
            }
            .onAppear {
                directDomains = vpn.settings.directDomains
                proxyDomains = vpn.settings.proxyDomains
                blockedDomains = vpn.settings.blockedDomains
            }
        }
    }
}

struct DiagnosticsSheet: View {
    @EnvironmentObject var vpn: VpnManager
    @Environment(\.dismiss) private var dismiss

    @State private var ipInfo: PublicIPInfo?
    @State private var isCheckingIp = false
    @State private var logs: [String] = []
    @State private var selectedSegment = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("ផ្នែក", selection: $selectedSegment) {
                    Text("ពិនិត្យ IP").tag(0)
                    Text("Xray JSON").tag(1)
                    Text("Logs").tag(2)
                }
                .pickerStyle(.segmented)
                .padding()

                if selectedSegment == 0 {
                    List {
                        Section("ព័ត៌មាន IP បច្ចុប្បន្ន") {
                            if isCheckingIp {
                                HStack {
                                    ProgressView()
                                    Text("កំពុងពិនិត្យ IP...")
                                        .foregroundColor(.secondary)
                                }
                            } else if let info = ipInfo {
                                LabeledContent("IP Address", value: info.ip)
                                if let city = info.city, let country = info.country {
                                    LabeledContent("ទីតាំង", value: "\(city), \(country)")
                                }
                                if let org = info.org {
                                    LabeledContent("ISP / Org", value: org)
                                }
                            } else {
                                Text("ចុច «ពិនិត្យ IP ឥឡូវ» ដើម្បីមើល IP សាធារណៈរបស់អ្នក")
                                    .foregroundColor(.secondary)
                            }
                        }
                        Section {
                            Button {
                                isCheckingIp = true
                                Task {
                                    ipInfo = await vpn.checkPublicIP()
                                    isCheckingIp = false
                                }
                            } label: {
                                Label("ពិនិត្យ IP ឥឡូវ", systemImage: "network")
                                    .frame(maxWidth: .infinity, alignment: .center)
                            }
                            .disabled(isCheckingIp)
                        }
                    }
                } else if selectedSegment == 1 {
                    let json = vpn.activeConfigJson()
                    ScrollView {
                        Text(json)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .padding()
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("ចម្លង") {
                                UIPasteboard.general.string = json
                            }
                        }
                    }
                } else {
                    List {
                        if logs.isEmpty {
                            Text("មិនទាន់មាន Log នៅឡើយទេ")
                                .foregroundColor(.secondary)
                        } else {
                            ForEach(Array(logs.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.caption2.monospaced())
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .toolbar {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            Button("ផ្ទុកឡើងវិញ") {
                                logs = SharedStore.loadLogs().reversed()
                            }
                            Button("សម្អាត", role: .destructive) {
                                SharedStore.clearLogs()
                                logs = []
                            }
                        }
                    }
                }
            }
            .navigationTitle("ឧបករណ៍ត្រួតពិនិត្យ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("បិទ") { dismiss() }
                }
            }
            .onAppear {
                logs = SharedStore.loadLogs().reversed()
                if ipInfo == nil {
                    isCheckingIp = true
                    Task {
                        ipInfo = await vpn.checkPublicIP()
                        isCheckingIp = false
                    }
                }
            }
        }
    }
}

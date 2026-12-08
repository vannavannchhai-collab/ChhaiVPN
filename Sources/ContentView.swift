import SwiftUI

struct ContentView: View {
    @AppStorage("vless_link") private var vlessLink: String = ""
    @StateObject private var vpn = VPNManager()

    var body: some View {
        NavigationView {
            VStack(spacing: 22) {
                HStack(spacing: 8) {
                    Circle().fill(vpn.isConnected ? Color.green : Color.red).frame(width: 12, height: 12)
                    Text(vpn.statusText).font(.headline)
                }
                .padding(.top, 16)

                Button(action: { vpn.toggle(vlessLink: vlessLink) }) {
                    ZStack {
                        Circle().fill(vpn.isConnected ? Color.green.opacity(0.15) : Color.blue.opacity(0.15)).frame(width: 160, height: 160)
                        Circle().stroke(vpn.isConnected ? Color.green : Color.blue, lineWidth: 4).frame(width: 140, height: 140)
                        VStack(spacing: 6) {
                            Image(systemName: "power").font(.system(size: 38, weight: .bold))
                            Text(vpn.isConnected ? "STOP" : "CONNECT").font(.caption.bold())
                        }
                        .foregroundColor(vpn.isConnected ? .green : .blue)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("VLESS Link:").font(.subheadline.bold())
                    TextField("vless://uuid@domain:443?...", text: $vlessLink)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                .padding(.horizontal)

                if let err = vpn.errorMessage {
                    Text(err).font(.caption).foregroundColor(.red).padding(.horizontal)
                }

                if vpn.isConnected {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Wi-Fi Proxy Settings:").font(.footnote.bold())
                        Text("Server: 127.0.0.1 | Port: 10808").font(.footnote.monospaced())
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.1))
                    .cornerRadius(10)
                    .padding(.horizontal)
                }
                Spacer()
            }
            .navigationTitle("ChhaiVPN")
        }
    }
}

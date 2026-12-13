import SwiftUI

@main
struct ChhaiVPNApp: App {
    @StateObject private var vpnManager = VpnManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(vpnManager)
                .preferredColorScheme(.dark)
        }
    }
}

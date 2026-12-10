import SwiftUI

private struct GatewayHealth: Decodable {
    let protocol_version: Int
    let mode: String
    let billing_configured: Bool
    let speech_configured: Bool
    let writing_configured: Bool
}

struct BackendConnectionStatus: View {
    @ObservedObject var billing: BillingStore
    @State private var busy=false
    @State private var message:String?
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            Text("Backend connection").font(.headline)
            if !billing.preview, let origin=billing.config.endpoint {
                Button(busy ? "Checking…" : "Check backend") { Task { await check(origin) } }.disabled(busy)
                if let message { Text(message).foregroundStyle(Color.muted).textSelection(.enabled) }
            } else {
                Text("No hosted server is configured in this build.").foregroundStyle(Color.muted)
            }
        }
    }
    @MainActor private func check(_ origin:URL) async {
        busy=true; message=nil
        defer { busy=false }
        let session=URLSession(configuration:.ephemeral,delegate:NoRedirects(),delegateQueue:nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let req=URLRequest(url:origin.appendingPathComponent("healthz"),timeoutInterval:8)
            let (data,response)=try await session.data(for:req)
            guard (response as? HTTPURLResponse)?.statusCode==200, data.count<=8192 else {
                throw AppIssue("Server status unavailable.")
            }
            let health=try JSONDecoder().decode(GatewayHealth.self,from:data)
            guard health.protocol_version==1, health.mode==billing.config.mode else {
                message="The backend’s billing mode or protocol does not match this app.";return
            }
            func state(_ configured:Bool)->String {configured ? "configured":"not configured"}
            message="Server reachable. Billing: \(state(health.billing_configured)); speech: \(state(health.speech_configured)); writing: \(state(health.writing_configured)). External services have not been tested."
        } catch {
            message="Couldn’t verify the server. Check the address and try again."
        }
    }
}

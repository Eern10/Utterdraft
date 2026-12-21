import SwiftUI
import AppKit
import Foundation

private struct SlackPilotReply: Decodable {
    let state: String?
    let authorizeURL: String?
    let sampleAvailable: Bool?
    let error: String?
}
struct SlackPilotCard: View {
    @ObservedObject var app: Studio
    @State private var status = "Not connected"
    @State private var working = false
    private var enabled: Bool { app.billing.config.mode == "test" && app.billing.config.endpoint?.scheme == "https" }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Slack").font(.headline)
            Text("Read-only pilot · one test channel · no message text imported.")
                .font(.callout).foregroundStyle(Color.muted)
            Text(enabled ? status : "Requires a configured SkillType HTTPS test gateway.")
                .font(.callout).foregroundStyle(Color.muted)
            if enabled {
                HStack {
                    Button("Connect Slack") { run("start") }.buttonStyle(ActionStyle(primary: true))
                    Button("Test Slack access") { run("test") }.buttonStyle(ActionStyle())
                    Menu("Manage") {
                        Button("Refresh status") { run("status") }
                        Button("Clear local pilot connection") { run("disconnect") }
                    }
                }.disabled(working)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.rail, in: RoundedRectangle(cornerRadius: 10))
    }
    private func run(_ action: String) {
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                let route = try app.billing.cloudRoute(context: [:], vocabulary: [:])
                var request = URLRequest(url:route.endpoint.appendingPathComponent("v1/connectors/slack/"+action))
                request.httpMethod = "POST"; request.timeoutInterval = 20
                request.setValue("Bearer "+route.credential, forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = Data("{}".utf8)
                let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)
                defer { session.finishTasksAndInvalidate() }
                let (data, response) = try await session.data(for: request)
                let reply = try JSONDecoder().decode(SlackPilotReply.self, from: data)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    throw AppIssue(reply.error ?? "Slack pilot is unavailable on this gateway.")
                }
                if let raw = reply.authorizeURL {
                    guard let url = URL(string:raw), url.scheme == "https", url.host == "slack.com",
                          url.port == nil, url.user == nil, url.password == nil, url.path == "/oauth/v2/authorize",
                          NSWorkspace.shared.open(url)
                    else { throw AppIssue("Could not open Slack’s authorization page.") }
                    status = "Finish authorizing in your browser, then test access here."
                } else if reply.state == "verified" {
                    status = "Connected · read access verified for the test channel."
                } else if reply.state == "authorized" {
                    status = "Authorized · run Test Slack access to verify."
                } else { status = "Not connected" }
            } catch { status = error.localizedDescription }
        }
    }
}

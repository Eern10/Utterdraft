import AppKit
import Foundation
import SwiftUI

struct ClaudeMCPCard: View {
    @State private var status = ""

    private var claudeURL: URL? {
        let main = URL(fileURLWithPath: "/Applications/Claude.app", isDirectory: true)
        let id = "com.anthropic.claudefordesktop"
        if Bundle(url: main)?.bundleIdentifier == id { return main }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 12) {
                if let url = claudeURL {
                    Button {
                        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                    } label: {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 34, height: 34)
                            .padding(5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Open Claude Desktop")
                    .help("Open Claude Desktop")
                }
                Text(status).font(.callout).foregroundStyle(Color.muted)
            }
            Text("To verify, ask Claude to run SkillType’s transcribe tool without arguments. This uses the bundled demo, not your microphone or history.")
                .font(.callout).foregroundStyle(Color.muted)
            Button("Refresh Claude status") { status = Self.check() }.buttonStyle(ActionStyle())
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.rail, in: RoundedRectangle(cornerRadius: 10))
        .onAppear { status = Self.check() }
    }

    static func check(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        let files = FileManager.default
        let support = home.appendingPathComponent("Library/Application Support")
        let local = support.appendingPathComponent("SkillType/MCP")
        let server = local.appendingPathComponent("server.mjs")
        let cfg = support.appendingPathComponent("Claude/claude_desktop_config.json")
        guard files.isReadableFile(atPath: server.path) else { return "SkillType’s local MCP service is not installed." }
        guard let attrs = try? files.attributesOfItem(atPath: cfg.path),
              let size = attrs[.size] as? NSNumber, size.intValue <= 512 * 1024,
              let data = try? Data(contentsOf: cfg),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let entries = json["mcpServers"] as? [String: Any],
              let item = entries["skilltype"] as? [String: Any],
              let args = item["args"] as? [String], args == [server.path],
              let command = item["command"] as? String, command.hasPrefix("/"),
              files.isExecutableFile(atPath: command)
        else { return "Claude is not configured for the SkillType service." }
        let receipt = local.appendingPathComponent("claude-demo-receipt.v1.json")
        if let attrs = try? files.attributesOfItem(atPath: receipt.path),
           attrs[.type] as? FileAttributeType == .typeRegular,
           let size = attrs[.size] as? NSNumber, size.intValue < 1024,
           let updated = attrs[.modificationDate] as? Date,
           updated >= ((try? cfg.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantFuture),
           let data = try? Data(contentsOf: receipt),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Int],
           json["version"] == 1 {
            return "Claude demo verified · last successful call " + updated.formatted(date: .abbreviated, time: .shortened)
        }
        return "Configured · run the Claude demo to verify."
    }
}
import AppKit
import Foundation
import Darwin
import SwiftUI

struct ClaudeMCPCard: View {
    @State private var status = ""

    private var claudeURL: URL? {
        let main = URL(fileURLWithPath: "/Applications/Claude.app", isDirectory: true)
        let id = "com.anthropic.claudefordesktop"
        if Bundle(url: main)?.bundleIdentifier == id { return main }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }

    @State private var showSetup = false
    @State private var setupIssue = ""

    private func openClaude() {
        guard let url = claudeURL else { status = "Claude Desktop is not installed."; return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    if let url = claudeURL {
                        Button(action: openClaude) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable().scaledToFit().frame(width: 24, height: 24)
                        }.buttonStyle(.borderless).accessibilityLabel("Open Claude Desktop").help("Open Claude Desktop")
                    }
                    Text("Claude").font(.headline)
                }
                Text("Connect Claude to SkillType’s local transcription tool.")
                Text(status).font(.callout).foregroundStyle(Color.muted)
            }
            Spacer(minLength: 12)
            Button("Add to Claude") { setupIssue = ""; showSetup = true }.buttonStyle(ActionStyle())
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.rail, in: RoundedRectangle(cornerRadius: 12))
        .onAppear { status = Self.check() }
        .sheet(isPresented: $showSetup, onDismiss: { status = Self.check() }) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Add to Claude").font(.title2.bold())
                Text("Claude can transcribe the bundled sample or audio you explicitly supply. Meeting notes, saved transcripts, and your microphone aren’t shared.")
                Text(status).font(.callout).foregroundStyle(Color.muted)
                if !setupIssue.isEmpty { Text(setupIssue).font(.callout) }
                HStack {
                    Button("Done") { showSetup = false }
                    Button("Refresh status") { status = Self.check() }
                    Spacer()
                    if status.hasPrefix("Configured") || status.hasPrefix("Claude demo verified") {
                        Button("Open Claude", action: openClaude)
                    } else {
                        Button("Configure Claude") {
                            do {
                                try Self.configure()
                                status = Self.check()
                                setupIssue = "Restart Claude Desktop, then run the SkillType demo."
                            } catch { setupIssue = error.localizedDescription }
                        }.disabled(claudeURL == nil)
                    }
                }
            }.padding(24).frame(width: 470)
        }
    }

    static func configure(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                          nodePaths: [String] = ["/opt/homebrew/bin/node", "/usr/local/bin/node"]) throws {
        let files = FileManager.default
        let support = home.appendingPathComponent("Library/Application Support")
        let server = support.appendingPathComponent("SkillType/MCP/server.mjs")
        let folder = support.appendingPathComponent("Claude")
        let config = folder.appendingPathComponent("claude_desktop_config.json")
        guard files.isReadableFile(atPath: server.path),
              let node = nodePaths.first(where: { files.isExecutableFile(atPath: $0) })
        else { throw AppIssue("Install the SkillType MCP service and Node.js before configuring Claude.") }
        if files.fileExists(atPath: folder.path) {
            guard (try files.attributesOfItem(atPath: folder.path))[.type] as? FileAttributeType == .typeDirectory
            else { throw AppIssue("Claude’s settings folder is not a regular directory.") }
        } else {
            try files.createDirectory(at: folder, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
        }
        var root: [String: Any] = [:]
        var saved: Data?
        if let attrs = try? files.attributesOfItem(atPath: config.path) {
            guard attrs[.type] as? FileAttributeType == .typeRegular,
                  let size = attrs[.size] as? NSNumber, size.intValue <= 512 * 1024
            else { throw AppIssue("Claude’s settings file cannot be edited safely.") }
            let data = try Data(contentsOf: config)
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            else { throw AppIssue("Claude’s settings are not valid JSON. No settings were changed.") }
            root = json
            saved = data
        }
        var entries: [String: Any] = [:]
        if let existing = root["mcpServers"] {
            guard let typed = existing as? [String: Any] else {
                throw AppIssue("Claude’s MCP settings could not be read safely.")
            }
            entries = typed
        }
        guard entries["skilltype"] == nil else {
            throw AppIssue("Claude already has a SkillType entry. It was not overwritten.")
        }
        entries["skilltype"] = ["command": node, "args": [server.path]]
        root["mcpServers"] = entries
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let stage = folder.appendingPathComponent(".skilltype-config-" + UUID().uuidString)
        defer { try? files.removeItem(at: stage) }
        let fd = open(stage.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw AppIssue("Could not stage Claude’s settings securely.") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try handle.write(contentsOf: data)
        try handle.close()
        if let saved {
            guard let latest = try? Data(contentsOf: config), latest == saved else {
                throw AppIssue("Claude’s settings changed while saving. Please try again.")
            }
            _ = try files.replaceItemAt(config, withItemAt: stage, options: .usingNewMetadataOnly)
        } else {
            try files.moveItem(at: stage, to: config)
        }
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
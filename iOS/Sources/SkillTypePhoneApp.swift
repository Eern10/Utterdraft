import AVFoundation
import EventKit
import Speech
import Security
import SwiftUI
import UIKit
import UserNotifications

@main struct SkillTypePhoneApp: App {
    @AppStorage("skilltype.appearance") private var appearance = "System"
    var body: some Scene {
        WindowGroup {
            SkillTypeHome().preferredColorScheme(appearance == "Light" ? .light : appearance == "Dark" ? .dark : nil)
        }
    }
}

private enum PhonePalette {
    static let paper = Color(red: 0.969, green: 0.961, blue: 0.937)
    static let ink = Color(red: 0.082, green: 0.145, blue: 0.133)
    static let teal = Color(red: 0.031, green: 0.40, blue: 0.353)
    static let mint = Color(red: 0.867, green: 0.945, blue: 0.910)
    static let night = Color(red: 0.051, green: 0.098, blue: 0.094)
}

private enum QuietSignalPalette {
    static let paper = Color(red: 0.957, green: 0.953, blue: 0.929)
    static let night = Color(red: 0.063, green: 0.110, blue: 0.098)
    static let cream = Color(red: 1, green: 0.992, blue: 0.969)
    static let nightCard = Color(red: 0.094, green: 0.165, blue: 0.141)
    static let ink = Color(red: 0.075, green: 0.165, blue: 0.129)
    static let lime = Color(red: 0.839, green: 0.992, blue: 0.714)
    static let console = LinearGradient(
        colors: [Color(red: 0.055, green: 0.165, blue: 0.137), Color(red: 0.141, green: 0.392, blue: 0.298)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

private struct QuietWaveform: View {
    let level: CGFloat?
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let bars: [CGFloat] = [5, 9, 15, 11, 22, 14, 28, 38, 21, 50, 30, 44, 19, 34, 27, 16, 24, 11, 15, 6, 4]
    private var strength: CGFloat { active ? (reduceMotion ? 0.4 : (level ?? 0)) : 0 }
    var body: some View {
        GeometryReader { proxy in
            let width = min(7, proxy.size.width / 40)
            HStack(spacing: width * 0.8) {
                ForEach(bars.indices, id: \.self) { index in
                    Capsule()
                        .fill(QuietSignalPalette.lime.opacity((7...13).contains(index) ? 1 : 0.5))
                        .frame(width: width, height: level == nil ? bars[index] : max(4, bars[index] * (0.13 + strength * 0.87)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 64)
        .accessibilityHidden(true)
    }
}

private struct SkillTypeMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13).fill(PhonePalette.teal)
            HStack(spacing: 3) {
                ForEach(Array([9.0, 16, 24, 16, 9].enumerated()), id: \.offset) { bar in
                    Capsule().fill(.white).frame(width: 3, height: bar.element)
                }
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

private struct SkillTypeIntro: View {
    let finish: () -> Void
    @State private var phase = 0
    private let scales: [CGFloat] = [1, 0.48, 1.28, 0.06]
    private let fills: [Double] = [0.18, 0.26, 0.34, 0.0]

    var body: some View {
        ZStack {
            PhonePalette.night.ignoresSafeArea()
            Ellipse()
                .fill(PhonePalette.teal.opacity(fills[phase]))
                .frame(width: 176, height: 110)
                .blur(radius: 24)
                .scaleEffect(scales[phase])
                .accessibilityHidden(true)
            VStack(spacing: 13) {
                SkillTypeMark().scaleEffect(1.45).padding(10)
                Text("UtterDraft")
                    .font(.system(.largeTitle, design: .default, weight: .bold))
                    .foregroundStyle(.white)
            }
            .scaleEffect(x: scales[phase], y: scales[phase] * (phase == 1 ? 0.76 : 1))
            .opacity(phase == 3 ? 0.12 : 1)
            .accessibilityHidden(true)
        }
        .safeAreaInset(edge: .bottom, alignment: .trailing) {
            Button(action: finish) {
                Text("Skip intro").font(.subheadline.weight(.semibold))
                    .foregroundStyle(PhonePalette.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(PhonePalette.mint, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 24)
        }
        .task {
            do {
                try await Task.sleep(for: .milliseconds(140))
                withAnimation(.easeInOut(duration: 0.23)) { phase = 1 }
                try await Task.sleep(for: .milliseconds(250))
                withAnimation(.easeOut(duration: 0.29)) { phase = 2 }
                try await Task.sleep(for: .milliseconds(320))
                withAnimation(.easeIn(duration: 0.28)) { phase = 3 }
                try await Task.sleep(for: .milliseconds(310))
                finish()
            } catch { return }
        }
    }
}

struct SkillTypeHome: View {
    private enum Tab: Hashable { case home, history, meetings, tools }
    @StateObject private var history = TranscriptHistory()
    @StateObject private var tools = WritingTools()
    @State private var tab = Tab.home
    @State private var launchFinished = false
    @AppStorage("skilltype.appearance") private var appearance = "System"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var surface: Color { scheme == .dark ? QuietSignalPalette.night : QuietSignalPalette.paper }
    private var cardSurface: Color { scheme == .dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream }
    private var accent: Color { scheme == .dark ? PhonePalette.mint : PhonePalette.teal }
    private var showIntro: Bool { !launchFinished && !reduceMotion }

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                NavigationStack { home }
                    .tabItem { Label("Home", systemImage: "house") }
                    .tag(Tab.home)
                NavigationStack { HistoryScreen(history: history) }
                    .tabItem { Label("History", systemImage: "clock") }
                    .tag(Tab.history)
                NavigationStack { NotetakerHome(history: history, tools: tools, meetingsTab: true) }
                    .tabItem { Label("Meetings", systemImage: "calendar") }
                    .tag(Tab.meetings)
                NavigationStack { toolList }
                    .tabItem { Label("Tools", systemImage: "square.grid.2x2") }
                    .tag(Tab.tools)
            }
            .tint(accent)
            .accessibilityHidden(showIntro)
            .allowsHitTesting(!showIntro)
            if showIntro {
                SkillTypeIntro(finish: finishLaunch).transition(.opacity).zIndex(1)
            }
        }
        .onAppear { if reduceMotion { launchFinished = true } }
        .onChange(of: reduceMotion) { _, enabled in if enabled { launchFinished = true } }
    }

    private func finishLaunch() {
        withAnimation(.easeOut(duration: 0.22)) { launchFinished = true }
    }

    private var home: some View {
        page {
            HStack(spacing: 10) {
                SkillTypeMark()
                Text("UtterDraft").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                themeToggle
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("VOICE WORKSPACE").font(.caption.weight(.bold)).tracking(1.3).foregroundStyle(accent)
                Text("Say it. Make it yours.").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("From a quick thought to text you can use.").font(.subheadline).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("VOICE CAPTURE").tracking(1.2)
                        Spacer(minLength: 8)
                        Text("ON DEVICE").padding(.horizontal, 9).padding(.vertical, 5)
                            .background(.white.opacity(0.12), in: Capsule())
                    }
                    Text("ON-DEVICE VOICE CAPTURE").tracking(0.5)
                }
                .font(.caption.weight(.bold)).foregroundStyle(QuietSignalPalette.lime)
                QuietWaveform(level: nil, active: false)
                NavigationLink {
                    DictationScreen(history: history, tools: tools)
                } label: {
                    Label("Start dictation", systemImage: "arrow.right")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(QuietSignalPalette.ink)
                        .background(QuietSignalPalette.lime, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("skilltype.dictation.open")
            }
            .padding(19)
            .background(QuietSignalPalette.console, in: RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Quick tools").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("All tools") { tab = .tools }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                notetaker
                scratchpad
                Button { tab = .history } label: {
                    feature("Recent transcripts", "View history", emphasized: false)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var themeToggle: some View {
        let dark = scheme == .dark
        return Button {
            appearance = dark ? "Light" : "Dark"
        } label: {
            Image(systemName: dark ? "sun.max.fill" : "moon")
                .font(.body.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
                .background(cardSurface, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dark ? "Switch to Light mode" : "Switch to Dark mode")
        .accessibilityIdentifier("skilltype.theme.toggle")
    }

    private var toolList: some View {
        page {
            VStack(alignment: .leading, spacing: 6) {
                Text("WORKSPACE").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(accent)
                Text("Tools").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Keep the extra features one tap away.").foregroundStyle(.secondary)
            }
            VStack(spacing: 10) {
                notetaker
                scratchpad
                NavigationLink { WritingLibrary(tools: tools, kind: .dictionary) } label: {
                    feature("Dictionary", "Save names and technical terms.")
                }
                NavigationLink { WritingLibrary(tools: tools, kind: .snippets) } label: {
                    feature("Snippets", "Reuse text you type often.")
                }
                NavigationLink { PhoneStyleScreen() } label: {
                    feature("Style", "Choose appearance and transcript formatting.")
                }
                NavigationLink { TransformScreen(source: "") } label: {
                    feature("Transforms", "Preview changes before applying them.")
                }
                NavigationLink { InsightsScreen(history: history) } label: {
                    feature("Insights", "See saved transcripts and word counts.")
                }
                NavigationLink { PhoneMCPHub() } label: {
                    feature("AI Connectors", "Set up Claude, ChatGPT and Gemini with MCP.")
                }
                NavigationLink { KeyboardGuide() } label: {
                    feature("Keyboard", "Set up the UtterDraft typing keyboard.")
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var notetaker: some View {
        NavigationLink { NotetakerHome(history: history, tools: tools) } label: {
            feature("Notetaker", "Capture a short clip or write a meeting note.")
        }.buttonStyle(.plain)
    }
    private var scratchpad: some View {
        NavigationLink { ScratchpadScreen(tools: tools) } label: {
            feature("Scratchpad", "A place for thoughts you want to keep.")
        }.buttonStyle(.plain)
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15, content: content)
                .frame(maxWidth: 500)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
        }
        .background(surface.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbarBackground(surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    private func feature(_ title: String, _ detail: String, emphasized: Bool = false) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold)).foregroundStyle(accent).accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 70)
        .background(emphasized ? (scheme == .dark ? PhonePalette.teal.opacity(0.30) : PhonePalette.mint) : cardSurface,
                    in: RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}


private enum PhoneAIProvider: String, CaseIterable, Identifiable {
    case claude = "Claude", chatGPT = "ChatGPT", gemini = "Gemini"
    var id: Self { self }
    var icon: String {
        switch self {
        case .claude: return "text.bubble"
        case .chatGPT: return "bubble.left.and.bubble.right"
        case .gemini: return "sparkle.magnifyingglass"
        }
    }
    var route: String {
        switch self {
        case .claude: return "Custom connector via Claude web or desktop"
        case .chatGPT: return "Custom MCP setup on ChatGPT web"
        case .gemini: return "Gemini web setup · US eligibility"
        }
    }
    var detail: String {
        switch self {
        case .claude:
            return "Add your remote MCP URL in Claude’s connector settings. Web or desktop is the primary setup route. A server running only on your Mac is not reachable by a remote connector."
        case .chatGPT:
            return "Add a custom MCP server in a supported ChatGPT web workspace. Workspace permissions apply. You can’t add custom MCP servers from the ChatGPT mobile app."
        case .gemini:
            return "Google currently limits Gemini custom-app setup to eligible US personal accounts. Use Gemini web to connect it if eligible. This is different from MCP in Google’s Antigravity tools."
        }
    }
    var docs: URL {
        switch self {
        case .claude: return URL(string: "https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp")!
        case .chatGPT: return URL(string: "https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt")!
        case .gemini: return URL(string: "https://support.google.com/gemini/answer/17209137")!
        }
    }
}

private struct PhoneMCPHub: View {
    @Environment(\.colorScheme) private var scheme
    private var card: Color { scheme == .dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 6) {
                Text("AI CONNECTORS").font(.caption.weight(.bold)).tracking(1.2)
                    .foregroundStyle(scheme == .dark ? QuietSignalPalette.lime : PhonePalette.teal)
                Text("MCP").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Check a server and find the setup steps for your AI app.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            Section("Use AI in UtterDraft") {
                NavigationLink {
                    PhoneLiveAIScreen()
                } label: {
                    Label("Live AI pilot", systemImage: "bubble.left.and.bubble.right")
                }.listRowBackground(card)
            }
            Section("MCP provider setup") {
                ForEach(PhoneAIProvider.allCases) { provider in
                    NavigationLink {
                        List {
                            Section("Setup") {
                                Text(provider.detail).font(.body)
                                Link(destination: provider.docs) {
                                    Label("Open official instructions", systemImage: "arrow.up.right.square")
                                }
                            }.listRowBackground(card)
                            Section("Connection status") {
                                Label("No MCP account linked", systemImage: "link")
                                Text("This MCP setup is separate from the Live AI pilot. It does not sign into an AI account.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }.listRowBackground(card)
                        }
                        .scrollContentBackground(.hidden)
                        .background((scheme == .dark ? QuietSignalPalette.night : QuietSignalPalette.paper).ignoresSafeArea())
                        .navigationTitle(provider.rawValue).navigationBarTitleDisplayMode(.inline)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: provider.icon).font(.headline)
                                .foregroundStyle(scheme == .dark ? QuietSignalPalette.lime : PhonePalette.teal)
                                .frame(width: 44, height: 44)
                                .background(PhonePalette.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(provider.rawValue).font(.headline)
                                Text(provider.route).font(.footnote).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 3)
                    }.listRowBackground(card)
                }
            }
            Section {
                NavigationLink {
                    PhoneMCPCheckScreen()
                } label: {
                    Label("Check MCP endpoint", systemImage: "checkmark.shield")
                }.listRowBackground(card)
            } footer: {
                Text("Checks an HTTPS server you specify. Lists available tool names without running any tools or accessing your saved data.")
            }
        }
        .scrollContentBackground(.hidden)
        .background((scheme == .dark ? QuietSignalPalette.night : QuietSignalPalette.paper).ignoresSafeArea())
        .navigationTitle("AI Connectors").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct PhoneMCPCheckScreen: View {
    @State private var address = ""
    @State private var checking = false
    @State private var confirm = false
    @State private var names: [String]?
    @State private var message: String?
    @State private var job: Task<Void, Never>?

    var body: some View {
        Form {
            Section {
                TextField("https://your-server.example/mcp", text: $address)
                    .textContentType(.URL).keyboardType(.URL).textInputAutocapitalization(.never)
                    .autocorrectionDisabled().disabled(checking)
                    .accessibilityLabel("MCP server URL")
                Button {
                    confirm = true
                } label: {
                    if checking { ProgressView("Checking…") }
                    else { Label("Check endpoint", systemImage: "checkmark.shield") }
                }.disabled(checking || PhoneMCPProbe.endpoint(address) == nil)
                if !address.isEmpty && PhoneMCPProbe.endpoint(address) == nil {
                    Text("Enter an HTTPS address without a password, query, or fragment.").font(.footnote)
                }
            } header: {
                Text("Trusted server URL")
            } footer: {
                Text("Use only an endpoint you trust. Don’t put credentials in the URL. This check doesn’t connect an AI account, perform sign-in, or run tools.")
            }
            if let names {
                Section("Tool catalog · first page") {
                    if names.isEmpty { Text("Server responded. No tools were listed.") }
                    ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                        Text(name).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    }
                }
            }
            if let message {
                Section("Result") {
                    Label(message, systemImage: "info.circle")
                }
            }
        }
        .navigationTitle("Check MCP endpoint").navigationBarTitleDisplayMode(.inline)
        .onChange(of: address) { _, _ in names = nil; message = nil }
        .onDisappear { job?.cancel(); job = nil; checking = false }
        .confirmationDialog("Contact this server?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Check endpoint") { start() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("UtterDraft will request a list of tools from \(PhoneMCPProbe.endpoint(address)?.host ?? "the server"). No notes, audio, or transcripts are sent.")
        }
    }

    private func start() {
        guard !checking, let url = PhoneMCPProbe.endpoint(address) else { return }
        names = nil
        message = nil
        checking = true
        job = Task {
            do {
                let result = try await PhoneMCPProbe.listTools(url)
                guard !Task.isCancelled else { return }
                names = result
                message = "MCP endpoint responded. No tools ran."
            } catch let error as PhoneMCPProbe.Issue {
                guard !Task.isCancelled else { return }
                message = error.userMessage
            } catch {
                guard !Task.isCancelled else { return }
                message = "Couldn’t reach that server securely. Check the URL and try again."
            }
            checking = false
            job = nil
        }
    }
}


private final class PhoneMCPNoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private enum PhoneMCPProbe {
    enum Issue: Error {
        case address, authentication, redirected, unavailable(Int), rpc(Int), invalid, tooLarge

        var userMessage: String {
            switch self {
            case .address: return "Enter an HTTPS endpoint without credentials or a query string."
            case .authentication: return "This server requires authentication. Set it up in the provider’s official connector settings; this check doesn’t sign in."
            case .redirected: return "That address redirects. Use the server’s exact HTTPS MCP endpoint."
            case .unavailable(let status): return "The server returned HTTP \(status). Check that this is the MCP endpoint."
            case .rpc: return "The server didn’t allow a tool-list check."
            case .invalid: return "The response wasn’t a supported MCP tool list."
            case .tooLarge: return "The server sent more data than this check can read."
            }
        }

        var allowsLegacy: Bool {
            switch self {
            case .unavailable(let status): return [400, 405, 406, 409, 415, 422].contains(status)
            case .rpc(let code): return [-32600, -32601, -32602, -32020].contains(code)
            default: return false
            }
        }
    }

    static let version = "2026-07-28"
    private static let legacyVersions = ["2025-11-25", "2025-06-18", "2025-03-26"]
    private static let maximum = 131_072

    static func endpoint(_ raw: String) -> URL? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.utf8.count <= 2048,
              value.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
              let c = URLComponents(string: value), c.scheme?.lowercased() == "https",
              let host = c.host, !host.isEmpty, c.user == nil, c.password == nil,
              c.query == nil, c.fragment == nil else { return nil }
        return c.url
    }

    static func listTools(_ url: URL) async throws -> [String] {
        guard let endpoint = endpoint(url.absoluteString) else { throw Issue.address }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        let client = URLSession(configuration: config, delegate: PhoneMCPNoRedirect(), delegateQueue: nil)
        defer { client.invalidateAndCancel() }
        do {
            let call = request(endpoint, method: "tools/list", id: "tools-current", protocolVersion: version, session: nil, params: [
                "_meta": ["io.modelcontextprotocol/clientInfo": ["name": "UtterDraft", "version": "1.0"]]
            ])
            let (result, _) = try await send(client, call, id: "tools-current")
            return try names(in: result)
        } catch let e as Issue where e.allowsLegacy {
            let initCall = request(endpoint, method: "initialize", id: "init", protocolVersion: nil, session: nil, params: [
                "protocolVersion": legacyVersions[0],
                "capabilities": [String: String](),
                "clientInfo": ["name": "UtterDraft", "version": "1.0"]
            ])
            let (info, session) = try await send(client, initCall, id: "init")
            guard let negotiated = info["protocolVersion"] as? String, legacyVersions.contains(negotiated) else { throw Issue.invalid }
            let notify = request(endpoint, method: "notifications/initialized", id: nil, protocolVersion: negotiated, session: session, params: nil)
            _ = try await send(client, notify, id: nil)
            let call = request(endpoint, method: "tools/list", id: "tools-legacy", protocolVersion: negotiated, session: session, params: nil)
            let (result, _) = try await send(client, call, id: "tools-legacy")
            return try names(in: result)
        }
    }

    static func request(_ url: URL, method: String, id: String?, protocolVersion: String?,
                        session: String?, params: [String: Any]?) -> URLRequest {
        var output = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        output.httpMethod = "POST"
        output.setValue("application/json", forHTTPHeaderField: "Content-Type")
        output.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let protocolVersion { output.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version") }
        if protocolVersion == version { output.setValue(method, forHTTPHeaderField: "Mcp-Method") }
        if let session { output.setValue(session, forHTTPHeaderField: "Mcp-Session-Id") }
        var body: [String: Any] = ["jsonrpc": "2.0", "method": method]
        if let id { body["id"] = id }
        if let params { body["params"] = params }
        output.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return output
    }

    private static func send(_ client: URLSession, _ request: URLRequest, id: String?) async throws -> ([String: Any], String?) {
        let (bytes, response) = try await client.bytes(for: request)
        guard let reply = response as? HTTPURLResponse else { throw Issue.invalid }
        switch reply.statusCode {
        case 200...299: break
        case 300...399: throw Issue.redirected
        case 401, 403: throw Issue.authentication
        default: throw Issue.unavailable(reply.statusCode)
        }
        let rawSession = reply.value(forHTTPHeaderField: "Mcp-Session-Id")
        let session = rawSession.flatMap { value in
            value.utf8.count <= 512 && value.utf8.allSatisfy { (0x21...0x7e).contains($0) } ? value : nil
        }
        guard let id else { return ([:], session) }
        let type = reply.mimeType?.lowercased()
        guard type == "application/json" || type == "text/event-stream" else { throw Issue.invalid }
        var body = Data(), pending = Data()
        var count = 0
        for try await byte in bytes {
            count += 1
            guard count <= maximum else { throw Issue.tooLarge }
            if type == "text/event-stream" {
                pending.append(byte)
                if pending.suffix(2).elementsEqual([10, 10]) || pending.suffix(4).elementsEqual([13, 10, 13, 10]) {
                    if let result = try serverEvent(pending, id: id) { return (result, session) }
                    pending.removeAll(keepingCapacity: true)
                }
            } else { body.append(byte) }
        }
        if type == "text/event-stream", let result = try serverEvent(pending, id: id) { return (result, session) }
        if type == "application/json", let result = try rpc(body, id: id) { return (result, session) }
        throw Issue.invalid
    }

    static func serverEvent(_ data: Data, id: String) throws -> [String: Any]? {
        guard let event = String(data: data, encoding: .utf8) else { throw Issue.invalid }
        let parts = event.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        let encoded = parts.compactMap { line -> String? in
            guard line.hasPrefix("data:") else { return nil }
            let value = line.dropFirst(5)
            return value.hasPrefix(" ") ? String(value.dropFirst()) : String(value)
        }.joined(separator: "\n")
        return encoded.isEmpty ? nil : try rpc(Data(encoded.utf8), id: id)
    }

    static func rpc(_ data: Data, id: String) throws -> [String: Any]? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              obj["jsonrpc"] as? String == "2.0" else { throw Issue.invalid }
        if let error = obj["error"] as? [String: Any], obj["id"] as? String == id || obj["id"] is NSNull {
            throw Issue.rpc(error["code"] as? Int ?? 0)
        }
        guard obj["id"] as? String == id else { return nil }
        guard let result = obj["result"] as? [String: Any] else { throw Issue.invalid }
        return result
    }

    static func names(in result: [String: Any]) throws -> [String] {
        guard let tools = result["tools"] as? [[String: Any]] else { throw Issue.invalid }
        let valid = tools.prefix(50).compactMap { tool -> String? in
            guard let name = tool["name"] as? String, !name.isEmpty, name.utf8.count <= 128,
                  name.unicodeScalars.allSatisfy({ (0x21...0x7e).contains($0.value) }) else { return nil }
            return name
        }
        guard valid.count == min(50, tools.count) else { throw Issue.invalid }
        return valid
    }
}

struct KeyboardGuide: View {
    var body: some View {
        List {
            Section("Set up the keyboard") {
                Text("1. Open Settings → General → Keyboard → Keyboards.")
                Text("2. Tap Add New Keyboard and select UtterDraft.")
                Text("3. In a text field, use the globe key to switch to UtterDraft.")
            }
            Section("Typing only") {
                Text("The keyboard doesn’t use the microphone or need Full Access. To dictate, open Dictation in the UtterDraft app, then copy or share your transcript.")
            }
        }
        .navigationTitle("Keyboard")
        .toolbar(.visible, for: .navigationBar)
    }
}

struct DictationScreen: View {
    @StateObject private var model = Dictation()
    @ObservedObject var history: TranscriptHistory
    @ObservedObject var tools: WritingTools
    var noteMode = false
    @State private var saveNoteSheet = false
    @State private var noteTitle = ""
    @State private var noteSaved = false
    @AppStorage("skilltype.transcriptStyle") private var transcriptStyle = "Original"
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmDiscard = false
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }
    private var card: Color { dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream }
    private var capturing: Bool { model.phase == .recording || model.phase == .paused }
    private var hasText: Bool { !model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var headline: String {
        switch model.phase {
        case .idle: return hasText ? "Review transcript" : "Ready to record"
        case .preparing: return "Getting ready"
        case .recording: return "Recording"
        case .paused: return "Recording paused"
        case .ready: return "Recording ready"
        case .transcribing: return "Transcribing"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(noteMode ? "MEETING CLIP" : "ON-DEVICE DICTATION")
                    .font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(dark ? QuietSignalPalette.lime : PhonePalette.teal)
                Text(headline).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                if noteMode {
                    Text("Record only with everyone’s consent. Clips are limited to about 55 seconds.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if capturing || !hasText || model.phase != .idle || model.error != nil { capturePanel }
                if !capturing {
                    if model.phase == .idle && hasText { transcriptPanel }
                    if model.phase == .idle && !noteMode {
                        NavigationLink("Saved transcripts") { HistoryScreen(history: history) }
                            .frame(minHeight: 44)
                        if let error = history.error { Text(error).font(.footnote).foregroundStyle(.red) }
                    }
                }
                if noteMode && noteSaved { Label("Saved to Notetaker", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
            }
            .frame(maxWidth: 500, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .background((dark ? QuietSignalPalette.night : QuietSignalPalette.paper).ignoresSafeArea())
        .navigationTitle(noteMode ? "Record a clip" : "Dictation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(capturing ? .hidden : .visible, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if capturing {
                VStack(spacing: 6) {
                    captureButton("Stop recording", icon: "stop.fill", primary: true) { model.stop() }
                    captureButton(model.phase == .paused ? "Resume recording" : "Pause recording",
                                  icon: model.phase == .paused ? "play.fill" : "pause.fill") {
                        if model.phase == .paused { model.resume() } else { model.pause() }
                    }
                }
                .frame(maxWidth: 500)
                .padding(.horizontal, 20).padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background((dark ? QuietSignalPalette.night : QuietSignalPalette.paper).ignoresSafeArea(edges: .bottom))
            }
        }
        .confirmationDialog("Discard this recording?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard recording", role: .destructive) { model.cancel() }
            Button("Keep recording", role: .cancel) {}
        } message: {
            Text("This removes only the current audio take. Your saved transcripts and notes won’t change.")
        }
            .sheet(isPresented: $saveNoteSheet) {
                NavigationStack {
                    Form {
                        TextField("Meeting title", text: $noteTitle)
                        if let error = tools.error { Text(error).foregroundStyle(.red) }
                    }
                    .navigationTitle("Save meeting note")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { saveNoteSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                if tools.add(noteTitle, model.text, kind: .notes) {
                                    noteSaved = true
                                    saveNoteSheet = false
                                }
                            }.disabled(noteTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                       model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
            .onChange(of: model.text) { _, _ in noteSaved = false }
            .onAppear {
                model.onFinalTranscript = noteMode ? nil : { text, locale in history.save(text, locale: locale) }
            }
            .onDisappear {
                model.leaveScreen()
            }
            .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.suspendForBackground() }
        }
    }

    private var capturePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if capturing || model.phase == .ready {
                VStack(alignment: .leading, spacing: 12) {
                    Label(model.phase == .recording ? "Mic active" : model.phase == .paused ? "Paused" : "Mic off",
                          systemImage: model.phase == .recording ? "mic.fill" : "mic.slash")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .foregroundStyle(QuietSignalPalette.lime)
                        .background(.black.opacity(0.24), in: Capsule())
                    Text(model.takeClock).font(.system(.largeTitle, design: .monospaced, weight: .bold))
                        .monospacedDigit().foregroundStyle(.white)
                        .accessibilityLabel("Elapsed time").accessibilityValue(model.takeClock)
                    QuietWaveform(level: model.level, active: model.phase == .recording)
                    Text(model.localeName).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                .background(QuietSignalPalette.console, in: RoundedRectangle(cornerRadius: 22))
            }
            if model.phase == .idle || model.phase == .ready { languagePicker }
            switch model.phase {
            case .idle:
                captureButton("Record", icon: "mic.fill", primary: true) { Task { await model.start() } }
            case .preparing:
                ProgressView(model.hasTake ? "Requesting Speech Recognition access" : "Requesting microphone access")
            case .recording:
                Text("Speak naturally. Stop when you’re ready to listen back.").font(.subheadline).foregroundStyle(.secondary)
            case .paused:
                Text("The microphone is paused. You can resume this take or stop.").font(.subheadline).foregroundStyle(.secondary)
            case .ready:
                Text("Listen back before you transcribe.").font(.subheadline).foregroundStyle(.secondary)
                captureButton(model.isPlaying ? "Stop preview" : "Play recording", icon: model.isPlaying ? "stop.fill" : "play.fill") { model.togglePlayback() }
                captureButton(model.needsRetry ? "Retry transcription" : "Transcribe on this iPhone", icon: "text.alignleft", primary: true) {
                    Task { await model.transcribe() }
                }
                Button("Discard recording", role: .destructive) { confirmDiscard = true }
                    .frame(minHeight: 44)
            case .transcribing:
                ProgressView("Transcribing on this iPhone")
            }
            if model.phase == .preparing || model.phase == .transcribing {
                Button("Cancel", role: .cancel) { model.cancelProcessing() }.frame(minHeight: 44)
            }
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(.primary).padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(card, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var languagePicker: some View {
        Picker("Speech language", selection: $model.locale) {
            Text("English (India)").tag("en-IN")
            Text("English (US)").tag("en-US")
            Text("English (UK)").tag("en-GB")
            Text("Hindi").tag("hi-IN")
            Text("Bengali").tag("bn-IN")
        }.pickerStyle(.menu)
            .frame(minHeight: 44)
            .accessibilityLabel("Speech language")
    }

    private func captureButton(_ title: String, icon: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(primary ? QuietSignalPalette.ink : (dark ? QuietSignalPalette.lime : PhonePalette.teal))
                .background(primary ? QuietSignalPalette.lime : card, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).accessibilityIdentifier("skilltype.action." + icon)
    }

    private var transcriptPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("EDITABLE DRAFT").font(.caption.weight(.bold)).tracking(1.2)
            TextEditor(text: $model.text).frame(minHeight: 140)
                .scrollContentBackground(.hidden).accessibilityLabel("Transcript")
            HStack(spacing: 20) {
                Button("Copy") { UIPasteboard.general.string = model.text }.frame(minHeight: 44)
                ShareLink(item: model.text) { Label("Share", systemImage: "square.and.arrow.up") }.frame(minHeight: 44)
            }
            if noteMode {
                captureButton(noteSaved ? "Save another note" : "Save as meeting note", icon: "square.and.pencil", primary: true) {
                    noteTitle = ""
                    saveNoteSheet = true
                }
            } else {
                captureButton("Save edited copy", icon: "checkmark", primary: true) { history.save(model.text, locale: model.locale) }
                captureButton("Record again", icon: "mic.fill") { Task { await model.start() } }
                Text("Finished transcripts are saved on this iPhone and may be included in device backups.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if transcriptStyle != "Original" {
                Button("Apply selected style") { model.text = PhoneTextTransform.clean(model.text, singleLine: transcriptStyle == "Single line") }
                    .frame(minHeight: 44)
            }
            NavigationLink("Preview a transform") { TransformScreen(source: model.text) { model.text = $0 } }.frame(minHeight: 44)
            if !tools.dictionary.isEmpty {
                Button("Apply dictionary corrections") { model.text = tools.apply(to: model.text) }.frame(minHeight: 44)
            }
        }
        .padding(16)
        .background(card, in: RoundedRectangle(cornerRadius: 20))
        .safeAreaPadding(.bottom, 4)
    }

}

@MainActor final class Dictation: ObservableObject {
    enum Phase { case idle, preparing, recording, paused, ready, transcribing }
    @Published var phase: Phase = .idle
    @Published var text = ""
    @Published var locale = "en-IN"
    @Published var error: String?
    var onFinalTranscript: ((String, String) -> Void)?
    @Published private(set) var isPlaying = false
    @Published private(set) var seconds: Double = 0
    @Published private(set) var level: CGFloat = 0
    @Published private(set) var needsRetry = false
    var hasTake: Bool { audioURL != nil }
    var takeClock: String {
        let whole = Int(seconds)
        return String(format: "%02d:%02d", whole / 60, whole % 60)
    }
    var localeName: String {
        switch locale {
        case "en-IN": return "English (India)"
        case "en-US": return "English (US)"
        case "en-GB": return "English (UK)"
        case "hi-IN": return "Hindi"
        case "bn-IN": return "Bengali"
        default: return locale
        }
    }
    private let captureLimit: Double = 55
    private var captured: Double = 0
    private var captureStarted: TimeInterval?
    private var meterTask: Task<Void, Never>?
    private var generation = UUID()
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var playbackDeadline: Task<Void, Never>?
    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var audioURL: URL?
    private var deadline: Task<Void, Never>?
    private var activeSession = false

    func start() async {
        guard phase == .idle else { return }
        phase = .preparing
        error = nil
        let id = generation
        let microphone = await AVAudioApplication.requestRecordPermission()
        guard id == generation else { return }
        guard microphone else { fail("Allow microphone access in Settings to record."); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            activeSession = true
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("skilltype-\(id).wav")
            audioURL = url
            let r = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16
            ])
            recorder = r
            r.isMeteringEnabled = true
            guard r.prepareToRecord(), r.record(forDuration: captureLimit) else {
                fail("The microphone could not start.")
                return
            }
            captured = 0
            seconds = 0
            needsRetry = false
            beginCapture()
        } catch { fail("The microphone could not start.") }
    }

    private func updateDuration() {
        if let captureStarted {
            seconds = min(captureLimit, captured + (ProcessInfo.processInfo.systemUptime - captureStarted))
        }
    }

    private func beginCapture() {
        phase = .recording
        captureStarted = ProcessInfo.processInfo.systemUptime
        meterTask?.cancel()
        meterTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.phase == .recording, let recorder = self.recorder else { return }
                self.updateDuration()
                guard recorder.isRecording, self.seconds < self.captureLimit else { self.stop(); return }
                recorder.updateMeters()
                self.level = CGFloat(max(0, min(1, (Double(recorder.averagePower(forChannel: 0)) + 58) / 52)))
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }
    }

    private func freezeCapture() {
        updateDuration()
        captured = seconds
        captureStarted = nil
        level = 0
        meterTask?.cancel()
        meterTask = nil
    }

    func pause() {
        guard phase == .recording else { return }
        recorder?.pause()
        freezeCapture()
        deactivate()
        phase = .paused
    }

    func resume() {
        guard phase == .paused, let recorder else { return }
        let remaining = captureLimit - captured
        guard remaining >= 0.25 else { stop(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            activeSession = true
            guard recorder.record(forDuration: remaining) else {
                stop()
                self.error = "Couldn’t resume. The part you recorded is still available."
                return
            }
            error = nil
            beginCapture()
        } catch {
            stop()
            self.error = "Couldn’t resume. The part you recorded is still available."
        }
    }

    func stop() {
        guard (phase == .recording || phase == .paused), audioURL != nil else { return }
        freezeCapture()
        recorder?.stop()
        recorder = nil
        deactivate()
        phase = .ready
    }

    func cancelProcessing() {
        if audioURL != nil && (phase == .preparing || phase == .transcribing) {
            generation = UUID()
            deadline?.cancel()
            deadline = nil
            recognition?.cancel()
            recognition = nil
            recognizer = nil
            phase = .ready
            error = nil
        } else if phase == .preparing {
            cancel()
        }
    }

    func suspendForBackground() {
        if phase == .recording || phase == .paused { stop() }
        if phase == .preparing || phase == .transcribing { cancelProcessing() }
        if isPlaying { stopPlayback() }
    }

    func leaveScreen() {
        if phase != .idle { cancel() }
    }

    func togglePlayback() {
        guard phase == .ready, let url = audioURL else { return }
        if isPlaying { stopPlayback(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: .mixWithOthers)
            try session.setActive(true)
            activeSession = true
            let output = try AVAudioPlayer(contentsOf: url)
            player = output
            guard output.play() else { throw CocoaError(.fileReadUnknown) }
            isPlaying = true
            error = nil
            playbackDeadline = Task { [weak self] in
                try? await Task.sleep(for: .seconds(output.duration))
                guard !Task.isCancelled else { return }
                self?.stopPlayback()
            }
        } catch {
            stopPlayback()
            self.error = "Couldn’t play the recording. Discard this take and record again."
        }
    }

    private func stopPlayback() {
        playbackDeadline?.cancel()
        playbackDeadline = nil
        player?.stop()
        player = nil
        if isPlaying || phase == .ready { deactivate() }
        isPlaying = false
    }

    func transcribe() async {
        guard phase == .ready, let url = audioURL else { return }
        stopPlayback()
        phase = .preparing
        error = nil
        let id = UUID()
        generation = id
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard id == generation else { return }
        guard speech == .authorized else {
            recognitionFailed("Allow Speech Recognition in Settings to transcribe.")
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            recognitionFailed("On-device recognition is unavailable for this language. Try another language without re-recording.")
            return
        }
        self.recognizer = recognizer
        phase = .transcribing
        let selectedLocale = locale
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, failure in
            let final = result?.isFinal == true ? result?.bestTranscription.formattedString : nil
            let errorMessage = failure.map { Self.recognitionMessage(for: $0 as NSError, locale: selectedLocale) }
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                if let final, !final.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.text = final
                    self.onFinalTranscript?(final, selectedLocale)
                    self.cancel()
                } else if let errorMessage {
                    self.recognitionFailed(errorMessage)
                } else if final != nil {
                    self.recognitionFailed("No speech detected. Play the recording to check the microphone.")
                }
            }
        }
        deadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, let self, self.generation == id else { return }
            self.recognitionFailed("Transcription timed out. Retry this recording.")
        }
    }

    private func recognitionFailed(_ message: String) {
        generation = UUID()
        deadline?.cancel()
        deadline = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        phase = .ready
        needsRetry = true
        error = message
    }

    func cancel() {
        freezeCapture()
        needsRetry = false
        error = nil
        stopPlayback()
        generation = UUID()
        deadline?.cancel()
        deadline = nil
        recorder?.stop()
        recorder = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
        audioURL = nil
        deactivate()
        phase = .idle
    }
    private func deactivate() {
        guard activeSession else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        activeSession = false
    }
    nonisolated private static func recognitionMessage(for error: NSError, locale: String) -> String {
        var current: NSError? = error
        for _ in 0..<4 {
            guard let issue = current else { break }
            if issue.domain == "kLSRErrorDomain", [101, 102].contains(issue.code) {
                let language = Locale(identifier: "en").localizedString(forIdentifier: locale) ?? locale
                #if targetEnvironment(simulator)
                return "The simulator is missing the on-device speech model for \(language). Try another language or test on a physical iPhone."
                #else
                return "The on-device speech model for \(language) isn’t available. Try another language."
                #endif
            }
            if issue.domain == "kAFAssistantErrorDomain", issue.code == 1101 {
                #if targetEnvironment(simulator)
                return "The simulator’s on-device speech service disconnected. You can still play this recording. Use a physical iPhone to test transcription."
                #else
                return "The on-device speech service disconnected. Your recording is still available. Try transcribing it again."
                #endif
            }
            if issue.domain == "kAFAssistantErrorDomain", issue.code == 1110 {
                return "No speech detected. Check the microphone and try again."
            }
            if issue.domain == "kLSRErrorDomain", issue.code == 201 {
                return "Speech recognition is disabled. Check your device’s Dictation settings."
            }
            current = issue.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return "On-device speech recognition failed. Try again or choose another language."
    }

    private func fail(_ message: String) { cancel(); error = message }
}
struct TranscriptEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let locale: String
    let text: String
}

@MainActor final class TranscriptHistory: ObservableObject {
    @Published private(set) var entries: [TranscriptEntry] = []
    @Published var error: String?
    private var fileURL: URL?
    private var canWrite = false
    init() {
        do {
            let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("SkillType", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("history.json")
            fileURL = url
            if FileManager.default.fileExists(atPath: url.path) {
                entries = try JSONDecoder().decode([TranscriptEntry].self, from: Data(contentsOf: url))
            }
            canWrite = true
        } catch {
            self.error = "History could not be opened. Existing data was not changed."
        }
    }
    
    func save(_ text: String, locale: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        commit([TranscriptEntry(id: UUID(), date: Date(), locale: locale, text: text)] + entries)
    }
    
    func delete(_ offsets: IndexSet) {
        var next = entries
        next.remove(atOffsets: offsets)
        commit(next)
    }
    
    private func commit(_ next: [TranscriptEntry]) {
        guard canWrite, let fileURL else { if error == nil { error = "History is unavailable." }; return }
        do {
            let data = try JSONEncoder().encode(next)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            entries = next
            error = nil
        } catch {
            self.error = "History could not be saved. Please try again."
        }
    }
}
struct HistoryScreen: View {
    @ObservedObject var history: TranscriptHistory
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let paper = dark ? QuietSignalPalette.night : QuietSignalPalette.paper
        let card = dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream
        let accent = dark ? QuietSignalPalette.lime : PhonePalette.teal
        List {
            VStack(alignment: .leading, spacing: 7) {
                Text("SAVED ON THIS IPHONE").font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(accent)
                Text("History").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text("Find earlier dictation without starting over.").font(.subheadline).foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            Section {
                if history.entries.isEmpty && history.error == nil {
                    Label("No saved transcripts yet.", systemImage: "waveform").foregroundStyle(.secondary)
                        .listRowBackground(card)
                }
                ForEach(history.entries) { entry in
                    NavigationLink { HistoryDetail(entry: entry) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.text).font(.body.weight(.medium)).lineLimit(2)
                            Text(entry.date, style: .date).font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 5)
                    }.listRowBackground(card)
                }.onDelete(perform: history.delete)
                if let error = history.error { Text(error).foregroundStyle(.red).listRowBackground(card) }
            } footer: {
                Text("Saved on this iPhone and may be included in device backups.").font(.footnote)
            }
        }
        .scrollContentBackground(.hidden)
        .background(paper.ignoresSafeArea())
        .navigationTitle("History").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
struct HistoryDetail: View {
    let entry: TranscriptEntry
    var body: some View {
        Form {
            Section("Transcript") { Text(entry.text).textSelection(.enabled) }
            Section { Button("Copy") { UIPasteboard.general.string = entry.text }; ShareLink(item: entry.text) { Label("Share", systemImage: "square.and.arrow.up") } }
            Section("Saved") { Text(entry.date, style: .date); Text(entry.locale).font(.caption) }
        }.navigationTitle("Transcript").toolbar(.visible, for: .navigationBar)
    }
}


struct WritingEntry: Identifiable, Codable {
    var id = UUID()
    let title: String
    let text: String
}

enum WritingKind {
    case dictionary, snippets, notes
    var title: String {
        switch self {
        case .dictionary: return "Dictionary"
        case .snippets: return "Snippets"
        case .notes: return "Notetaker"
        }
    }
    var titlePrompt: String {
        switch self {
        case .dictionary: return "Heard as"
        case .snippets: return "Name"
        case .notes: return "Meeting title"
        }
    }
    var bodyPrompt: String {
        switch self {
        case .dictionary: return "Replace with"
        case .snippets: return "Text to copy"
        case .notes: return "Notes and next steps"
        }
    }
}

@MainActor final class WritingTools: ObservableObject {
    private struct Content: Codable {
        var dictionary: [WritingEntry] = []
        var snippets: [WritingEntry] = []
        var notes: [WritingEntry]? = []
        var scratchpad = ""
    }

    @Published private var content = Content()
    @Published private(set) var error: String?
    private var file: URL?
    private var canSave = false
    var dictionary: [WritingEntry] { content.dictionary }
    var snippets: [WritingEntry] { content.snippets }
    var scratchpad: String { content.scratchpad }

    init() {
        do {
            let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
                .appendingPathComponent("SkillType", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("writing-tools.json")
            if FileManager.default.fileExists(atPath: url.path) {
                content = try JSONDecoder().decode(Content.self, from: Data(contentsOf: url))
            }
            file = url
            canSave = true
        } catch {
            self.error = "Writing tools could not be opened. Existing data was not changed."
        }
    }

    func items(_ kind: WritingKind) -> [WritingEntry] {
        switch kind {
        case .dictionary: return dictionary
        case .snippets: return snippets
        case .notes: return content.notes ?? []
        }
    }

    func add(_ title: String, _ text: String, kind: WritingKind) -> Bool {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !body.isEmpty else { return false }
        var next = content
        let entry = WritingEntry(title: key, text: body)
        if kind == .dictionary {
            next.dictionary.removeAll { $0.title.caseInsensitiveCompare(key) == .orderedSame }
            next.dictionary.insert(entry, at: 0)
        } else if kind == .notes {
            next.notes = [entry] + (next.notes ?? [])
        } else {
            next.snippets.insert(entry, at: 0)
        }
        return save(next)
    }

    func delete(_ entry: WritingEntry, kind: WritingKind) {
        var next = content
        if kind == .dictionary { next.dictionary.removeAll { $0.id == entry.id } }
        else if kind == .notes { next.notes?.removeAll { $0.id == entry.id } }
        else { next.snippets.removeAll { $0.id == entry.id } }
        _ = save(next)
    }

    func saveNote(_ text: String) -> Bool {
        var next = content
        next.scratchpad = text
        return save(next)
    }

    func apply(to text: String) -> String {
        let rules = dictionary.sorted { $0.title.count > $1.title.count }
        guard !rules.isEmpty else { return text }
        let terms = rules.map { NSRegularExpression.escapedPattern(for: $0.title) }.joined(separator: "|")
        guard let matcher = try? NSRegularExpression(
            pattern: "(?<![\\p{L}\\p{M}\\p{N}_])(?:" + terms + ")(?![\\p{L}\\p{M}\\p{N}_])",
            options: .caseInsensitive
        ) else { return text }
        var output = text
        for match in matcher.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let original = Range(match.range, in: text),
                  let range = Range(match.range, in: output),
                  let rule = rules.first(where: { $0.title.caseInsensitiveCompare(String(text[original])) == .orderedSame })
            else { continue }
            output.replaceSubrange(range, with: rule.text)
        }
        return output
    }

    private func save(_ next: Content) -> Bool {
        guard canSave, let file else { return false }
        do {
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
            content = next
            error = nil
            return true
        } catch {
            self.error = "Changes could not be saved. Please try again."
            return false
        }
    }
}

struct WritingLibrary: View {
    @ObservedObject var tools: WritingTools
    let kind: WritingKind
    @State private var title = ""
    @State private var text = ""
    @State private var search = ""

    var body: some View {
        List {
            Section {
                TextField(kind.titlePrompt, text: $title)
                TextField(kind.bodyPrompt, text: $text, axis: .vertical)
                Button("Save") {
                    if tools.add(title, text, kind: kind) { title = ""; text = "" }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if kind == .dictionary {
                Section { Text("In Dictation, choose Apply dictionary corrections to update the editable transcript. Original saved transcripts are unchanged.").font(.footnote) }
            }
            if kind == .notes {
                Section { Text("UtterDraft doesn’t join or record meetings automatically. Notes may be included in device backups.").font(.footnote) }
            }
            Section("Saved") {
                ForEach(tools.items(kind).filter {
                    search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) ||
                    $0.text.localizedCaseInsensitiveContains(search)
                }) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.title).font(.headline)
                        Text(entry.text).foregroundStyle(.secondary)
                        if kind != .dictionary {
                            Button("Copy") { UIPasteboard.general.string = entry.text }.buttonStyle(.borderless)
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { tools.delete(entry, kind: kind) }
                    }
                }
                if let error = tools.error { Text(error).foregroundStyle(.red) }
            }
        }
        .searchable(text: $search)
        .navigationTitle(kind.title)
        .toolbar(.visible, for: .navigationBar)
    }
}

struct ScratchpadScreen: View {
    @ObservedObject var tools: WritingTools
    @State private var draft = ""

    var body: some View {
        Form {
            Section("Quick note") {
                TextEditor(text: $draft).frame(minHeight: 220).accessibilityLabel("Quick note")
                Button("Save note") { _ = tools.saveNote(draft) }.disabled(draft == tools.scratchpad)
                Button("Copy") { UIPasteboard.general.string = draft }.disabled(draft.isEmpty)
                if let error = tools.error { Text(error).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Scratchpad")
        .toolbar(.visible, for: .navigationBar)
        .onAppear { draft = tools.scratchpad }
    }
}

struct InsightsScreen: View {
    @ObservedObject var history: TranscriptHistory

    var body: some View {
        List {
            Section("Saved on this iPhone") {
                LabeledContent("Transcripts", value: history.entries.count.formatted())
                LabeledContent("Words", value: history.entries.reduce(0) { total, item in
                    total + item.text.split(whereSeparator: \.isWhitespace).count
                }.formatted())
                LabeledContent("Days with saved transcripts", value: Set(history.entries.map {
                    Calendar.current.startOfDay(for: $0.date)
                }).count.formatted())
            }
            Section {
                Text("Counts are based on saved transcripts, including any edited copies you save.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Insights")
        .toolbar(.visible, for: .navigationBar)
    }
}


enum PhoneTextTransform {
    static func clean(_ text: String, singleLine: Bool) -> String {
        if singleLine { return text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let lines = text.components(separatedBy: .newlines).map { line in
            line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct TransformScreen: View {
    @State private var input: String
    @State private var singleLine = false
    @Environment(\.dismiss) private var dismiss
    private let onApply: ((String) -> Void)?

    init(source: String, onApply: ((String) -> Void)? = nil) {
        _input = State(initialValue: source)
        self.onApply = onApply
    }

    var body: some View {
        let preview = PhoneTextTransform.clean(input, singleLine: singleLine)
        Form {
            Section("Original") {
                TextEditor(text: $input).frame(minHeight: 112).accessibilityLabel("Original text")
            }
            Section("Transform") {
                Picker("Cleanup", selection: $singleLine) {
                    Text("Tidy spacing").tag(false)
                    Text("Single line").tag(true)
                }
            }
            Section("Preview") {
                Text(preview.isEmpty ? "Enter text to preview the result." : preview).textSelection(.enabled)
                Button("Copy preview") { UIPasteboard.general.string = preview }.disabled(preview.isEmpty)
                if let onApply {
                    Button("Apply to transcript") { onApply(preview); dismiss() }.disabled(preview.isEmpty)
                }
            }
        }
        .navigationTitle("Transforms")
        .toolbar(.visible, for: .navigationBar)
    }
}

struct PhoneStyleScreen: View {
    @AppStorage("skilltype.appearance") private var appearance = "System"
    @AppStorage("skilltype.transcriptStyle") private var style = "Original"

    var body: some View {
        Form {
            Section("Transcript style") {
                Picker("Formatting", selection: $style) {
                    Text("Original").tag("Original")
                    Text("Tidy spacing").tag("Tidy spacing")
                    Text("Single line").tag("Single line")
                }
                Text("Use Apply selected style in Dictation. Saved originals are not changed.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("System")
                    Text("Light").tag("Light")
                    Text("Dark").tag("Dark")
                }
            }
        }
        .navigationTitle("Style")
        .toolbar(.visible, for: .navigationBar)
    }
}


struct NotetakerHome: View {
    @ObservedObject var history: TranscriptHistory
    @ObservedObject var tools: WritingTools
    var meetingsTab = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let card = dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream
        List {
            if meetingsTab {
                VStack(alignment: .leading, spacing: 7) {
                    Text("NOTETAKER").font(.caption.weight(.bold)).tracking(1.2)
                        .foregroundStyle(dark ? QuietSignalPalette.lime : PhonePalette.teal)
                    Text("Meetings").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("Meeting notes and calendar in one place.").font(.subheadline).foregroundStyle(.secondary)
                }.listRowBackground(Color.clear).listRowSeparator(.hidden)
                PhoneMeetingProviderSection(tools: tools)
                PhoneCalendarSection()
            }
            Section("New meeting note") {
                NavigationLink {
                    DictationScreen(history: history, tools: tools, noteMode: true)
                } label: {
                    Label("Record a short meeting clip", systemImage: "mic")
                }.listRowBackground(card)
                NavigationLink {
                    WritingLibrary(tools: tools, kind: .notes)
                } label: {
                    Label("Write or browse notes", systemImage: "note.text")
                }.listRowBackground(card)
            }
            Section {
                Text("Record only with everyone’s consent. UtterDraft records in the foreground only and uses on-device transcription.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background((dark ? QuietSignalPalette.night : QuietSignalPalette.paper).ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(meetingsTab ? "Meetings" : "Notetaker")
        .toolbar(.visible, for: .navigationBar)
    }
}

private typealias PhoneMeetingLink = (provider: PhoneMeetingProvider, url: URL)

private enum PhoneMeetingProvider: String {
    case googleMeet = "Google Meet"
    case teams = "Teams"
    case zoom = "Zoom"
    case webex = "Webex"
    case goTo = "GoTo Meeting"

    var displayName: String { self == .teams ? "Microsoft Teams" : rawValue }
    var symbol: String { self == .teams ? "person.2" : "video" }

    func manualLink(_ input: String) -> PhoneMeetingLink? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 4096,
              trimmed.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if self == .googleMeet {
            let code = trimmed.lowercased()
            if Self.matches(code, pattern: #"^[a-z]{3}-[a-z]{4}-[a-z]{3}$"#) {
                return Self.validated(URL(string: "https://meet.google.com/" + code))
            }
            if Self.matches(code, pattern: #"^[a-z]{10}$"#) {
                let first = String(code.prefix(3))
                let middle = String(code.dropFirst(3).prefix(4))
                let last = String(code.suffix(3))
                return Self.validated(URL(string: "https://meet.google.com/\(first)-\(middle)-\(last)"))
            }
        }
        let lower = trimmed.lowercased()
        let recognized = ["meet.google.com/", "teams.microsoft.com/", "teams.cloud.microsoft/", "teams.live.com/"]
        let candidate = recognized.contains(where: { lower.hasPrefix($0) }) ? "https://" + trimmed : trimmed
        guard let url = URL(string: candidate),
              let validated = Self.validated(url), validated.provider == self else { return nil }
        return validated
    }

    private static func matches(_ value: String, pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }

    static func validated(_ raw: URL?) -> (provider: Self, url: URL)? {
        guard let raw, let c = URLComponents(url: raw, resolvingAgainstBaseURL: false),
              c.scheme?.lowercased() == "https", let host = c.host?.lowercased(),
              c.user == nil, c.password == nil, c.port == nil else { return nil }
        let path = c.percentEncodedPath
        let lowerPath = path.lowercased()
        guard !path.contains("\\") && !lowerPath.contains("%5c") else { return nil }
        if host == "meet.google.com", matches(lowerPath, pattern: #"^/[a-z]{3}-[a-z]{4}-[a-z]{3}/?$"#) {
            guard let canonical = URL(string: "https://meet.google.com/" + lowerPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) else { return nil }
            return (.googleMeet, canonical)
        }
        if ["teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft"].contains(host),
           matches(lowerPath, pattern: #"^/(l/meetup-join|meet)/[^/]+(?:/[^/]*)?/?$"#) {
            return (.teams, raw)
        }
        if matches(host, pattern: #"^(?:[a-z0-9-]+\.)*(?:zoom\.us|zoom\.com|zoomgov\.com)$"#),
           matches(lowerPath, pattern: #"^/(?:(?:j|wc/join)/[0-9]{9,12}|my/[a-z0-9._-]+)/?$"#) {
            return (.zoom, raw)
        }
        if matches(host, pattern: #"^(?:[a-z0-9-]+\.)*webex\.com$"#),
           matches(lowerPath, pattern: #"^/(?:(?:meet|join)/[a-z0-9._-]+|j\.php)/?$"#) {
            return (.webex, raw)
        }
        if ["meet.goto.com", "global.gotomeeting.com", "app.gotomeeting.com"].contains(host),
           matches(lowerPath, pattern: #"^/(?:join/)?[0-9]{9}/?$"#) {
            return (.goTo, raw)
        }
        return nil
    }

    static func eventLink(url: URL?, location: String?, notes: () -> String?) -> (provider: Self, url: URL)? {
        if let good = validated(url) { return good }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        func firstMatch(_ text: String?) -> (provider: PhoneMeetingProvider, url: URL)? {
            guard let text, !text.isEmpty, text.count <= 12_000 else { return nil }
            let span = NSRange(text.startIndex..<text.endIndex, in: text)
            return detector.matches(in: text, range: span).lazy.compactMap { validated($0.url) }.first
        }
        return firstMatch(location) ?? firstMatch(notes())
    }
}


private struct PhoneMeetingProviderSection: View {
    @ObservedObject var tools: WritingTools
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let card = scheme == .dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream
        Section {
            NavigationLink {
                PhoneManualMeeting(provider: .googleMeet, tools: tools)
            } label: {
                providerRow(.googleMeet, hint: "Use a meeting link or code")
            }.listRowBackground(card)
            NavigationLink {
                PhoneManualMeeting(provider: .teams, tools: tools)
            } label: {
                providerRow(.teams, hint: "Use a Teams invitation link")
            }.listRowBackground(card)
        } header: {
            Text("Join a meeting")
        } footer: {
            Text("No calendar connection required. UtterDraft opens the provider; it doesn’t join on your behalf.")
        }
    }

    private func providerRow(_ provider: PhoneMeetingProvider, hint: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: provider.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(scheme == .dark ? QuietSignalPalette.lime : PhonePalette.teal)
                .frame(width: 38, height: 38)
                .background(PhonePalette.teal.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(provider.displayName).font(.headline)
                Text(hint).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct PhoneManualMeeting: View {
    let provider: PhoneMeetingProvider
    @ObservedObject var tools: WritingTools
    @Environment(\.colorScheme) private var scheme
    @FocusState private var editing: Bool
    @State private var invite = ""
    private var isMeet: Bool { provider == .googleMeet }

    var body: some View {
        let card = scheme == .dark ? QuietSignalPalette.nightCard : QuietSignalPalette.cream
        let join = provider.manualLink(invite)
        Form {
            Section {
                TextField(isMeet ? "Meeting link or code" : "Teams invitation link", text: $invite)
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($editing)
                    .accessibilityIdentifier("skilltype.meeting.invite")
                PhoneMeetingJoinButton(join: join, label: "Open \(provider.displayName)") { editing = false }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("skilltype.meeting.openProvider")
            } footer: {
                if !invite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && join == nil {
                    Text(isMeet ? "Enter a Google Meet invite link or a code such as abc-defg-hij." :
                                  "Copy the Join link from your Microsoft Teams invitation. If you only have an ID and passcode, enter those directly in Teams.")
                        .accessibilityIdentifier("skilltype.meeting.inviteHint")
                } else {
                    Text("You’ll finish joining in \(provider.displayName) or your browser. This link isn’t saved by UtterDraft.")
                }
            }.listRowBackground(card)
            Section {
                NavigationLink {
                    WritingLibrary(tools: tools, kind: .notes)
                } label: {
                    Label("Write or browse meeting notes", systemImage: "note.text")
                }
            } footer: {
                Text("Notes are separate. UtterDraft doesn’t record audio from \(provider.displayName).")
            }.listRowBackground(card)
        }
        .scrollContentBackground(.hidden)
        .background((scheme == .dark ? QuietSignalPalette.night : QuietSignalPalette.paper).ignoresSafeArea())
        .navigationTitle(provider.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct PhoneMeetingJoinButton: View {
    let join: PhoneMeetingLink?
    let label: String
    var didPress: () -> Void = {}
    @Environment(\.openURL) private var openURL
    @AppStorage("skilltype.rememberedMeetingProviders") private var remembered = ""
    @State private var pendingJoin: PhoneMeetingLink?
    @State private var confirming = false
    @State private var openFailed = false

    private var trusted: Set<String> { Set(remembered.split(separator: "|").map(String.init)) }

    var body: some View {
        Button {
            guard let join else { return }
            didPress()
            if trusted.contains(join.provider.rawValue) { open(join) }
            else { pendingJoin = join; confirming = true }
        } label: {
            Label(label, systemImage: "arrow.up.right.square")
        }
        .disabled(join == nil)
        .confirmationDialog("Open meeting?", isPresented: $confirming, titleVisibility: .visible, presenting: pendingJoin) { next in
            Button("Open once") { open(next) }
            Button("Always allow for \(next.provider.displayName)") {
                remembered = trusted.union([next.provider.rawValue]).sorted().joined(separator: "|")
                open(next)
            }
            Button("Cancel", role: .cancel) { pendingJoin = nil }
        } message: { next in
            Text("This opens \(next.provider.displayName). You still choose whether to join. UtterDraft never starts a recording.")
        }
        .alert("Couldn’t open the meeting link", isPresented: $openFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Open the invitation in your browser or the provider’s app and try again.")
        }
    }

    private func open(_ next: PhoneMeetingLink) {
        pendingJoin = nil
        openURL(next.url) { accepted in if !accepted { openFailed = true } }
    }
}

private struct PhoneCalendarOption: Identifiable {
    let id: String
    let title: String
    let source: String
}

private struct PhoneMeeting: Identifiable {
    let id: String
    let title: String
    let start: Date
    let join: (provider: PhoneMeetingProvider, url: URL)?
}

@MainActor
private final class PhoneMeetingCalendar: ObservableObject {
    @Published private(set) var access = EKEventStore.authorizationStatus(for: .event)
    @Published private(set) var options: [PhoneCalendarOption] = []
    @Published private(set) var meetings: [PhoneMeeting] = []
    @Published private(set) var requesting = false
    @Published private(set) var error: String?
    private let store = EKEventStore()

    func connect(selected: String) async {
        guard !requesting else { return }
        error = nil
        requesting = true
        defer { requesting = false }
        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            self.error = "Calendar access couldn't be enabled. Check iPhone Settings and try again."
        }
        reload(selected: selected)
    }

    func reload(selected: String) {
        access = EKEventStore.authorizationStatus(for: .event)
        guard access == .fullAccess else { options = []; meetings = []; return }
        options = store.calendars(for: .event)
            .map { PhoneCalendarOption(id: $0.calendarIdentifier, title: $0.title, source: $0.source.title) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        guard !selected.isEmpty, let calendar = store.calendar(withIdentifier: selected),
              options.contains(where: { $0.id == selected }) else { meetings = []; return }
        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: 14, to: now) else { meetings = []; return }
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: [calendar])
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.status != .canceled && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(30)
        meetings = events.enumerated().map { index, event in
            PhoneMeeting(id: "\(event.eventIdentifier ?? "event")-\(event.startDate.timeIntervalSinceReferenceDate)-\(index)",
                         title: (event.title ?? "").isEmpty ? "Untitled meeting" : (event.title ?? ""),
                         start: event.startDate, join: PhoneMeetingProvider.eventLink(url: event.url, location: event.location) { event.notes })
        }
    }
}

private struct PhoneCalendarSection: View {
    @StateObject private var calendar = PhoneMeetingCalendar()
    @AppStorage("skilltype.selectedMeetingCalendar") private var selectedCalendar = ""
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AppStorage("skilltype.rememberedMeetingProviders") private var remembered = ""
    @AppStorage("skilltype.meetingReminderLead") private var reminderLead = 0
    @StateObject private var reminders = PhoneMeetingReminders()

    var body: some View {
        Section("Upcoming meetings") {
            Text("Apple Calendar")
                .font(.subheadline.weight(.semibold))
            switch calendar.access {
            case .fullAccess:
                if calendar.options.isEmpty {
                    Text("No calendars found. Add an account in iPhone Calendar settings.")
                } else {
                    Picker("Calendar", selection: $selectedCalendar) {
                        Text("Choose a calendar").tag("")
                        ForEach(calendar.options) { option in
                            Text("\(option.title) · \(option.source)").tag(option.id)
                        }
                    }
                    if selectedCalendar.isEmpty {
                        Text("Choose the calendar you want UtterDraft to read.")
                    } else if calendar.meetings.isEmpty {
                        Text("No timed meetings in the next 14 days.")
                    } else {
                        ForEach(calendar.meetings) { meeting in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(meeting.title).font(.headline)
                                Text(meeting.start.formatted(date: .abbreviated, time: .shortened))
                                    .font(.footnote).foregroundStyle(.secondary)
                                if let join = meeting.join {
                                    PhoneMeetingJoinButton(join: join, label: "Join \(join.provider.displayName)")
                                    .buttonStyle(.borderless)
                                    .font(.subheadline.weight(.semibold))
                                }
                            }.padding(.vertical, 3)
                        }
                    }
                }
            case .denied, .restricted:
                Text("Calendar access is off. You can change it in iPhone Settings.")
                if calendar.access == .denied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            default:
                Button {
                    Task { await calendar.connect(selected: selectedCalendar) }
                } label: {
                    if calendar.requesting { ProgressView("Requesting access…") }
                    else { Label("Connect Calendar", systemImage: "calendar") }
                }.disabled(calendar.requesting)
                Text("iOS asks for full Calendar access. UtterDraft only reads events from the calendar you choose. It never changes, joins or records meetings automatically.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !remembered.isEmpty {
                Button("Reset remembered join permissions") { remembered = "" }
                    .font(.footnote)
            }
            if let error = calendar.error { Text(error).font(.footnote).foregroundStyle(.secondary) }
        }
        Section("Meeting reminders") {
            Picker("Remind me", selection: $reminderLead) {
                Text("Off").tag(0)
                Text("10 minutes before").tag(10)
                Text("1 day before").tag(1_440)
            }
            .onChange(of: reminderLead) { _, lead in
                let meetings = calendar.meetings
                reminders.schedule(meetings, lead: lead, requestPermission: true)
            }
            Text("Reminders use the last events UtterDraft synced. Open Meetings again after a calendar change. A reminder never opens or records a meeting.")
                .font(.footnote).foregroundStyle(.secondary)
            if let message = reminders.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .task { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in refresh() }
        .onChange(of: selectedCalendar) { _, _ in refresh() }
        .onChange(of: scenePhase) { _, current in if current == .active { refresh() } }
    }

    private func refresh() {
        calendar.reload(selected: selectedCalendar)
        if calendar.access == .fullAccess && !selectedCalendar.isEmpty &&
            !calendar.options.contains(where: { $0.id == selectedCalendar }) {
            selectedCalendar = ""
        }
        reminders.schedule(calendar.meetings, lead: reminderLead)
    }
}

@MainActor
private final class PhoneMeetingReminders: ObservableObject {
    @Published private(set) var message: String?
    private let center = UNUserNotificationCenter.current()
    private static let prefix = "skilltype.meeting."
    private var sync: Task<Void, Never>?
    private var requesting = false

    func schedule(_ meetings: [PhoneMeeting], lead: Int, requestPermission: Bool = false) {
        // Scene changes during the system prompt must not cancel the permission request.
        if requesting && !requestPermission && lead != 0 { return }
        sync?.cancel()
        requesting = requestPermission && lead > 0
        sync = Task {
            defer { if !Task.isCancelled { requesting = false } }
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let existing = pending.filter { $0.identifier.hasPrefix(Self.prefix) }
            guard lead > 0 else {
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier))
                message = nil
                return
            }

            let settings = await center.notificationSettings()
            guard !Task.isCancelled else { return }
            var granted = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
            if settings.authorizationStatus == .notDetermined && requestPermission {
                granted = (try? await center.requestAuthorization(options: [.alert])) ?? false
            }
            guard !Task.isCancelled else { return }
            guard granted else {
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier))
                message = "Notifications are off. Allow UtterDraft notifications in iPhone Settings."
                return
            }

            message = nil
            let now = Date()
            let targets = meetings.compactMap { meeting -> (String, Date)? in
                guard meeting.start > now else { return nil }
                let fire = meeting.start.addingTimeInterval(-Double(lead) * 60)
                guard fire > now else { return nil }
                return (Self.prefix + String(lead) + "." + meeting.id, fire)
            }
            let wanted = Set(targets.map(\.0))
            center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { !wanted.contains($0) })
            let alreadyQueued = Set(existing.map(\.identifier))
            for (id, fire) in targets where !alreadyQueued.contains(id) {
                guard !Task.isCancelled else { return }
                let interval = fire.timeIntervalSinceNow
                guard interval > 0 else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Upcoming meeting"
                content.body = "Open UtterDraft to see your meeting details."
                do {
                    try await center.add(UNNotificationRequest(
                        identifier: id,
                        content: content,
                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                    ))
                } catch {
                    guard !Task.isCancelled else { return }
                    message = "A reminder couldn't be scheduled. Open Meetings again to retry."
                }
                if Task.isCancelled { return }
            }
        }
    }
}


private struct PhoneLiveAIScreen: View {
    @AppStorage("skilltype.ai.gateway") private var pairedAddress = ""
    @State private var address = ""
    @State private var code = ""
    @State private var provider = "claude"
    @State private var prompt = ""
    @State private var answer: String?
    @State private var message: String?
    @State private var sending = false
    @State private var confirm = false
    @State private var job: Task<Void, Never>?

    var body: some View {
        Form {
            if pairedAddress.isEmpty {
                Section("Private gateway pairing") {
                    TextField("https://your-gateway.example", text: $address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    SecureField("UtterDraft pairing code", text: $code)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Save pairing") { pair() }
                        .disabled(PhoneLiveAI.apiURL(address) == nil || !PhoneLiveAI.validCode(code))
                    Text("Pair once with your own HTTPS gateway. Use a UtterDraft pairing code, not a provider API key.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Section("Gateway") {
                    Label(PhoneLiveAI.apiURL(pairedAddress)?.host ?? "Invalid gateway", systemImage: "lock.shield")
                    Button("Forget pairing", role: .destructive) {
                        if PhoneLiveAI.replaceCode(nil) {
                            pairedAddress = ""; code = ""; answer = nil; message = nil
                        } else { message = "Couldn’t remove the pairing code from Keychain." }
                    }.disabled(sending)
                }
                Section("Send a prompt") {
                    Picker("Provider", selection: $provider) {
                        Text("Claude").tag("claude")
                        Text("OpenAI (GPT)").tag("openai")
                        Text("Gemini").tag("gemini")
                    }.disabled(sending)
                    TextField("Type a prompt", text: $prompt, axis: .vertical).lineLimit(3...6).disabled(sending)
                    Button("Use a sample prompt") { prompt = "Reply in one sentence: UtterDraft is connected." }.disabled(sending)
                    Button {
                        confirm = true
                    } label: {
                        if sending { ProgressView("Waiting for a reply…") } else { Text("Send prompt") }
                    }.disabled(sending || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || prompt.utf16.count > 1200)
                    Text("Only the text you enter here is sent. Requests may count toward your provider’s API usage.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let message { Section("Status") { Text(message) } }
            if let answer { Section("Reply") { Text(answer).textSelection(.enabled) } }
        }
        .navigationTitle("Live AI pilot").navigationBarTitleDisplayMode(.inline)
        .onDisappear { job?.cancel(); job = nil; sending = false }
        .confirmationDialog("Send this prompt to the selected provider?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Send prompt") { send() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your prompt goes via \(PhoneLiveAI.apiURL(pairedAddress)?.host ?? "your gateway"). No saved notes or recordings are included.")
        }
    }

    private func pair() {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PhoneLiveAI.apiURL(address) != nil, PhoneLiveAI.validCode(token) else { return }
        guard PhoneLiveAI.replaceCode(token) else { message = "Couldn’t save the pairing code securely."; return }
        pairedAddress = address
        code = ""
        message = "Pairing saved on this iPhone. Send a sample prompt to verify the connection."
    }

    private func send() {
        guard !sending, let url = PhoneLiveAI.apiURL(pairedAddress), let token = PhoneLiveAI.code() else {
            message = "This pairing is incomplete. Forget it and pair again."; return
        }
        let input = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, input.utf16.count <= 1200 else { return }
        let selected = provider
        answer = nil; message = nil; sending = true
        job = Task {
            do {
                let output = try await PhoneLiveAI.generate(url, token: token, provider: selected, text: input)
                guard !Task.isCancelled else { return }
                answer = output
                message = "Reply received."
            } catch {
                guard !Task.isCancelled else { return }
                message = (error as? PhoneLiveAI.Failure)?.message ?? "Couldn’t reach the gateway securely."
            }
            sending = false; job = nil
        }
    }
}

private enum PhoneLiveAI {
    struct Failure: Error { let message: String }
    struct Reply: Decodable { var text: String?; var error: String? }

    static func validCode(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) != nil
    }

    static func apiURL(_ value: String) -> URL? {
        guard var c = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              c.scheme?.lowercased() == "https", let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
              c.path.isEmpty || c.path == "/" else { return nil }
        c.path = "/v1/ai/generate"
        return c.url
    }

    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.eern10.skilltype.ios.live-ai",
        kSecAttrAccount as String: "gateway-pairing"
    ]

    static func replaceCode(_ value: String?) -> Bool {
        guard let value else {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data = Data(value.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var entry = query
        entry[kSecValueData as String] = data
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
    }

    static func code() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func generate(_ url: URL, token: String, provider: String, text: String) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 22
        config.timeoutIntervalForResource = 25
        let session = URLSession(configuration: config, delegate: PhoneMCPNoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["provider": provider, "text": text])
        let (stream, response) = try await session.bytes(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, !(300...399).contains(status) else {
            throw Failure(message: "Use the gateway’s exact HTTPS address, without redirects.")
        }
        var data = Data()
        for try await byte in stream {
            guard data.count < 65_536 else { throw Failure(message: "The reply was too large.") }
            data.append(byte)
        }
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        if status == 200, let text = reply?.text, !text.isEmpty { return text }
        switch reply?.error {
        case "invalid_pairing_code": throw Failure(message: "Pairing code rejected. Forget this pairing and use the current code.")
        case "provider_not_configured": throw Failure(message: "This provider’s API credentials or model aren’t configured on the gateway.")
        case "provider_auth_failed": throw Failure(message: "The provider rejected the gateway credentials.")
        case "provider_quota", "pilot_limit_reached": throw Failure(message: "The API quota or pilot limit was reached.")
        default: throw Failure(message: "No reply came back from this provider.")
        }
    }
}

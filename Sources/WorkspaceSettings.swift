import SwiftUI
import EventKit

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General", system = "System", notes = "Notetaker"
    case coding = "Vibe Coding", connectors = "Connectors", mcp = "MCP", team = "Team"
    var id: Self { self }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .system: return "desktopcomputer"
        case .notes: return "note.text"
        case .coding: return "chevron.left.forwardslash.chevron.right"
        case .connectors: return "point.3.connected.trianglepath.dotted"
        case .mcp: return "link"
        case .team: return "person.2"
        }
    }
}
struct WorkspaceSettings<SystemPane: View>: View {
    @ObservedObject var app: Studio
    let systemPane: () -> SystemPane
    @State private var section: SettingsSection = .general
    @StateObject private var calendar = CalendarSource()
    @AppStorage("skilltype.workspaceCalendarID") private var calendarID = ""
    @State private var calendarLines: [SourceLine]?
    @State private var calendarIssue = ""
    @State private var calendarBusy = false

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(SettingsSection.allCases) { item in
                    Button {
                        section = item
                    } label: {
                        Label(item.rawValue, systemImage: item.icon)
                            .font(.system(size: 13, weight: section == item ? .semibold : .regular))
                            .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                            .background(section == item ? Color.pale : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(section == item ? .isSelected : [])
                }
            }.frame(width: 135)
            Divider()
            if section == .system {
                systemPane()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(section.rawValue).font(.system(size: 23, weight: .medium, design: .serif))
                        if section == .general {
                            item("Appearance", "Choose a theme or follow your Mac’s appearance.")
                            Picker("Appearance", selection: $app.appearance) {
                                ForEach(SkillTypeAppearance.allCases) { theme in Text(theme.rawValue).tag(theme) }
                            }.pickerStyle(.segmented).frame(maxWidth: 340)
                            item("Your workspace", "Open SkillType Home or adjust recording and permissions.")
                            Button("Open Home") { app.page = .home }.buttonStyle(ActionStyle())
                            Button("Recording and permissions") { section = .system }.buttonStyle(ActionStyle())
                        } else if section == .notes {
                            item("Local notes", "Create, import, search and summarize saved notes. No meetings are joined or recorded automatically.")
                            Button("Open Notetaker") { app.page = .notetaker }.buttonStyle(ActionStyle())
                            Button("Calendar setup") { section = .connectors }.buttonStyle(ActionStyle())
                        } else if section == .coding {
                            item("Coding prompts", "Turn a rough coding request into a prompt you can review and copy. SkillType does not run it or access your editor workspace.")
                            Button("Open Transforms") { app.page = .transforms }.buttonStyle(ActionStyle())
                        } else if section == .connectors {
                            calendarSetup
                            SlackPilotCard(app: app)
                            ForEach(["Outlook", "Gmail", "Notion", "Fireflies"], id: \.self) { name in
                                item(name, "Not available in this build.")
                            }
                        } else if section == .mcp {
                            ClaudeMCPCard()
                            Text("MCP does not have access to your saved notes or dictations.")
                                .foregroundStyle(Color.muted)
                            ForEach(["ChatGPT", "Gemini", "Cursor"], id: \.self) { name in
                                item(name, "Not available in this build.")
                            }
                        } else {
                            item("Team sharing", "Invites and shared notes are not available in this build. Your workspace is local.")
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.onDisappear { calendarLines = nil; calendarIssue = "" }
    }

    private var calendarSetup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Google Calendar").font(.headline)
            Text("Use a Google calendar already synced to Apple Calendar. macOS may ask for full calendar access; SkillType only reads the calendar you select.")
                .font(.callout).foregroundStyle(Color.muted)
            Button(calendarBusy ? "Loading…" : "Load Mac calendars") {
                calendarBusy = true; calendarIssue = ""; calendarLines = nil
                Task {
                    defer { calendarBusy = false }
                    do {
                        try await calendar.connect()
                        if !calendar.calendars.contains(where: { $0.calendarIdentifier == calendarID }) { calendarID = "" }
                        if calendar.calendars.isEmpty { calendarIssue = "No calendars were found. Add your Google account in macOS Internet Accounts and turn on Calendars." }
                    } catch { calendarIssue = error.localizedDescription }
                }
            }.buttonStyle(ActionStyle(primary: true)).disabled(calendarBusy)
            if !calendar.calendars.isEmpty {
                Picker("Calendar", selection: $calendarID) {
                    Text("Choose a calendar").tag("")
                    ForEach(calendar.calendars, id: \.calendarIdentifier) { cal in
                        Text(cal.title + " · " + cal.source.title).tag(cal.calendarIdentifier)
                    }
                }.onChange(of: calendarID) { calendarLines = nil; calendarIssue = "" }
                Button("Test calendar access") {
                    calendarIssue = ""
                    do { calendarLines = try calendar.lines(calendarID: calendarID) }
                    catch { calendarLines = nil; calendarIssue = error.localizedDescription }
                }.buttonStyle(ActionStyle()).disabled(calendarID.isEmpty)
            }
            if let calendarLines {
                Text("Read access verified · \(calendarLines.count) events in the next 7 days")
                    .font(.callout).foregroundStyle(Color.muted)
            }
            if !calendarIssue.isEmpty { Text(calendarIssue).font(.callout).foregroundStyle(Color.ember) }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.rail, in: RoundedRectangle(cornerRadius: 10))
    }

    private func item(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline)
            Text(detail).font(.callout).foregroundStyle(Color.muted)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.rail, in: RoundedRectangle(cornerRadius: 10))
    }
}

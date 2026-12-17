import SwiftUI

struct SkillTypeHome: View {
    @ObservedObject var app: Studio
    let quickStart: () -> Void
    @State private var todayOnly = true

    private var recordings: [Draft] {
        app.drafts.filter { $0.source == "Microphone" && !$0.pending && !$0.text.isEmpty }
    }
    private var recent: [Draft] {
        Array(recordings.filter { !todayOnly || Calendar.current.isDateInToday($0.date) }.prefix(6))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 22) {
                    VStack(alignment: .leading, spacing: 11) {
                        Text("YOUR VOICE WORKSPACE")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(2)
                            .foregroundStyle(Color.white.opacity(0.75))
                        Text("Start with your voice.")
                            .font(.system(size: 35, weight: .medium, design: .serif))
                        Text("Dictate with " + app.shortcut.rawValue + ", or open Studio to record.")
                            .font(.callout).foregroundStyle(Color.white.opacity(0.86))
                        HStack {
                            Button {
                                app.page = .studio
                                app.toggle()
                            } label: { Label("Start", systemImage: "mic") }
                                .buttonStyle(ActionStyle(primary: true)).disabled(app.busy)
                            Button("Open Studio") { app.page = .studio }.buttonStyle(ActionStyle())
                            Button("Quick start", action: quickStart).buttonStyle(ActionStyle())
                        }.padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "waveform").font(.system(size: 50, weight: .light))
                        .foregroundStyle(Color.white.opacity(0.55)).accessibilityHidden(true)
                }
                .padding(24).foregroundStyle(.white)
                .background(LinearGradient(colors: [.bannerBase, Color(red: 0.12, green: 0.36, blue: 0.31)], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 18))

                HStack(spacing: 12) {
                    stat(String(recordings.reduce(0) { $0 + $1.words }), "Words dictated", "text.word.spacing")
                    stat(String(recordings.count), "Dictations saved", "waveform")
                    Button { app.page = .insights } label: {
                        stat("Insights", "Usage & streaks", "chart.bar.xaxis")
                    }.buttonStyle(.plain)
                }

                HStack {
                    Text("Recent dictations").font(.system(size: 23, weight: .medium, design: .serif))
                    Spacer()
                    Button("View History") { app.page = .library }.buttonStyle(ActionStyle())
                }
                Picker("Period", selection: $todayOnly) {
                    Text("Today").tag(true)
                    Text("Past").tag(false)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 146)

                if recent.isEmpty {
                    Text(todayOnly ? "No dictations yet today." : "Your completed microphone dictations will appear here.")
                        .foregroundStyle(Color.muted).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16).background(Color.rail, in: RoundedRectangle(cornerRadius: 11))
                } else {
                    VStack(spacing: 1) {
                        ForEach(recent) { draft in
                            Button {
                                app.selected = draft.id
                                app.message = nil
                                app.page = .studio
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "waveform").foregroundStyle(Color.muted)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(draft.text).lineLimit(1)
                                        Text(draft.date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption).foregroundStyle(Color.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.muted)
                                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.background(Color.rail, in: RoundedRectangle(cornerRadius: 11))
                }
                HStack(spacing: 10) {
                    Button("Notetaker") { app.page = .notetaker }.buttonStyle(ActionStyle())
                    Button("Scratchpad") { app.page = .scratchpad }.buttonStyle(ActionStyle())
                    Button("Dictionary") { app.page = .phrases }.buttonStyle(ActionStyle())
                }
            }.padding(.bottom, 5)
        }
    }

    private func stat(_ value: String, _ title: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.system(size: 24, weight: .medium, design: .serif)).lineLimit(1)
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.rail, in: RoundedRectangle(cornerRadius: 11))
    }
}

import Foundation
import AppKit
import ApplicationServices

func expect(_ condition: Bool, _ label: String) throws {
    guard condition else { throw AppIssue("FAIL · " + label) }
    print("PASS · " + label)
}

@main
struct Integration {
    @MainActor static func waitForIdle(_ studio: Studio) async throws {
        for _ in 0..<1200 {
            if !studio.busy { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw AppIssue("Recognition timed out")
    }

    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        let app = URL(fileURLWithPath: args[1])
        let temp = URL(fileURLWithPath: args[2])
        let engine = LocalEngine(executable: app.appendingPathComponent("Contents/Helpers/whisper-cli"),
                                 model: app.appendingPathComponent("Contents/Resources/ggml-base-q5_1.bin"))
        try expect(WritingProfile.classify("com.apple.mail") == .email && WritingProfile.classify("com.example.browser") == .other,
                   "App profiles classify known apps and leave browsers in Other")
        let importedTerms = try TermImport.parse("sip four eighty\tSIP 480\nNet call\tNetcall")
        try expect(importedTerms.count == 2 && importedTerms[0].1 == "SIP 480", "TSV vocabulary import parses complete rows")
        try expect((try? TermImport.parse("duplicate\tone\nDUPLICATE\ttwo")) == nil, "TSV vocabulary import rejects duplicate keys")
        let quietPreview = Data(repeating: 0, count: 640 * 8)
        let loudFrame = Data(repeating: 4, count: 640)
        try expect(!PreviewVoiceActivity.hasSustainedSignal(quietPreview), "Preview gate skips silence")
        try expect(!PreviewVoiceActivity.hasSustainedSignal(loudFrame + quietPreview), "Preview gate skips a single transient frame")
        try expect(PreviewVoiceActivity.hasSustainedSignal(loudFrame + loudFrame + loudFrame + quietPreview), "Preview gate accepts a sustained PCM signal")
        var reader = RecordingReader(app.appendingPathComponent("Contents/Resources/Sample.wav"))
        let initial = try reader.read()
        let partial = try LocalPreview.recognize(Data(initial.prefix(192000)), engine: engine, language: "en")
        try expect(!partial.isEmpty && initial.count <= 256000, "Bounded local PCM window yields a real preview")
        while !(try reader.read()).isEmpty {}
        let end = reader.position
        let exhausted = try reader.read()
        try expect(exhausted.isEmpty && reader.position == end, "Polling drains complete samples exactly once")
        try expect(LanguageChoice.needsScriptReview("ہماری",locale:"hi") && !LanguageChoice.needsScriptReview("हमारी बैठक",locale:"hi"), "Unexpected Arabic-script Hindi output requires review before insertion")
        let agentLibrary = try Library(temp.appendingPathComponent("command-history"))
        let legacy = ["skil type":"SkillType"]
        let store = try VocabularyStore(root:agentLibrary.root,legacy:legacy)
        try store.save(locale:"es",phrase:"uno",value:"1")
        try store.remove(locale:"*",phrase:"skil type")
        let migrated = try VocabularyStore(root:agentLibrary.root,legacy:legacy).entries()
        try expect(migrated.count == 1 && migrated.first?.locale == "es", "Opening migrated vocabulary preserves locale and does not restore deleted legacy entries")
        let reference = temp.appendingPathComponent("meeting.txt")
        try "Friday is the deadline.\nWednesday is the review.".write(to:reference,atomically:true,encoding:.utf8)
        let prepared = try CommandPlan(instruction:"find: Friday",source:"meeting.txt",query:"Friday",lines:CommandPlan.readTextFile(reference))
        var refused = false
        do { _ = try prepared.save(in:agentLibrary,approved:UUID()) } catch { refused = true }
        try expect(refused && (try? agentLibrary.all().isEmpty) == true, "Unapproved agent plan creates no draft")
        refused = false
        do { _ = try prepared.save(in:agentLibrary,approved:prepared.id,now:prepared.created.addingTimeInterval(301)) } catch { refused = true }
        try expect(refused, "Expired command approval is rejected")
        let receipt = try prepared.save(in:agentLibrary,approved:prepared.id)
        _ = try prepared.save(in:agentLibrary,approved:prepared.id)
        let receipts = try agentLibrary.all()
        try expect(receipts.count == 1 && receipts[0].id == receipt.id && receipt.text.contains("line 1") && !receipt.text.contains("Wednesday"), "Approved file search saves exactly one referenced draft across retries")
        let fake = LocalEngine(executable: temp.appendingPathComponent("missing"), model: engine.model)
        let suite = "SkillTypeTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = temp.appendingPathComponent("drafts")
        let source = temp.appendingPathComponent("spoken.m4a")
        let broken = Studio(root: root, engine: fake, defaults: defaults, billingConfig: BillingConfig(mode:"preview"))
        broken.importAudio(source)
        try expect(broken.page == .plans && broken.drafts.isEmpty, "Unpaid imports open Plans without recording")
        broken.billing.storePreview(plan:.basic)
        try expect(broken.billing.allows(.basic) && !broken.saveSnippet(name:"sample",body:"test"), "Basic excludes premium snippets")
        broken.billing.storePreview(plan:.classic)
        try expect(broken.billing.allows(.classic) && !broken.billing.allows(.standard), "Classic includes cleanup and excludes Standard features")
        broken.billing.storePreview(plan:.standard)
        broken.importAudio(source)
        try await waitForIdle(broken)
        guard let failed = broken.draft, let library = broken.library else { throw AppIssue("Missing draft") }
        try expect(failed.pending && failed.problem != nil && FileManager.default.fileExists(atPath: library.audio(failed.id).path),
                   "Failed recognition keeps retryable audio")
        let studio = Studio(root: root, engine: engine, defaults: defaults, billingConfig: BillingConfig(mode:"preview"))
        try expect(studio.draft?.id == failed.id, "Unfinished draft survives a relaunch")
        let clipboardVersion = NSPasteboard.general.changeCount
        let start = Date()
        studio.retry(failed)
        studio.importAudio(source)
        try await waitForIdle(studio)
        guard let complete = studio.draft, let original = complete.original else { throw AppIssue(studio.draft?.problem ?? "No transcript") }
        let normalize = { (text: String) in text.lowercased().split(whereSeparator: { !$0.isLetter }).joined(separator: " ") }
        try expect(normalize(original) == "please send the revised project notes before friday morning", "All nine spoken words recognized in order")
        print("Recognized “" + original + "” in " + String(format: "%.2f", Date().timeIntervalSince(start)) + " seconds.")
        try expect(complete.duration > 1 && complete.duration < 12 && complete.text == original, "Original and editable text agree on first save")
        try expect(studio.drafts.count == 1 && !FileManager.default.fileExists(atPath: library.audio(failed.id).path), "Retry uses the original draft and removes its audio after commit")
        try expect(FileManager.default.fileExists(atPath: source.path), "Original imported file remains intact")
        try expect(studio.edit(complete, text: "Please send the notes Friday."), "Transcript edit saved")
        let again = Studio(root: root, engine: engine, defaults: defaults, billingConfig: BillingConfig(mode:"preview"))
        try expect(again.draft?.original == original && again.draft?.text == "Please send the notes Friday.", "Editing preserves the original across relaunch")
        try expect(again.edit(again.draft!, text: original), "Original can be restored")
        try expect(NSPasteboard.general.changeCount == clipboardVersion, "Recognition, failure, retry, and editing leave the clipboard untouched")

        let hum = try library.create(source: "Microphone", language: "auto")
        try FileManager.default.copyItem(at: temp.appendingPathComponent("hum.wav"), to: library.audio(hum.id))
        again.retry(hum)
        try await waitForIdle(again)
        try expect(again.draft?.id == hum.id && again.draft?.pending == true &&
                   again.draft?.problem == LocalSpeechIssue.noSpeech.localizedDescription &&
                   FileManager.default.fileExists(atPath: library.audio(hum.id).path),
                   "Studio rejects audible hum and preserves the microphone take for retry")
        again.delete(hum)

        again.importAudio(temp.appendingPathComponent("silence.wav"))
        try await waitForIdle(again)
        guard let silent = again.draft else { throw AppIssue("No silent draft") }
        try expect(silent.pending && (silent.problem ?? "").contains("No audible signal"), "Silent input produces a recoverable error")
        again.delete(silent)
        try expect(!FileManager.default.fileExists(atPath: library.directory(silent.id).path), "Deleting a failed draft removes its audio")
        again.importAudio(temp.appendingPathComponent("broken.mp3"))
        try await waitForIdle(again)
        try expect(again.draft?.pending == true && again.draft?.problem != nil, "Undecodable audio leaves other drafts intact")
        again.delete(again.draft!)
        try expect(again.drafts.count == 1 && again.draft?.id == complete.id, "History reselects a surviving draft")
        let element = AXUIElementCreateApplication(getpid())
        try expect(InsertionTarget.secureFieldSubrole(kAXSecureTextFieldSubrole as String), "AX secure text field blocks shortcut capture")
        try expect(!InsertionTarget.secureFieldSubrole(nil) && !InsertionTarget.secureFieldSubrole("AXSearchField"), "Normal and unspecified subroles are not treated as passwords")
        let target = InsertionTarget(pid: getpid(), element: element, selection: CFRange(location: 4, length: 0))
        let moved = InsertionTarget(pid: getpid(), element: element, selection: CFRange(location: 5, length: 0))
        let changed = InsertionTarget(pid: getpid(), element: AXUIElementCreateSystemWide(), selection: target.selection)
        try expect(target.matches(target) && !target.matches(moved) && !target.matches(changed), "Changed cursor or field prevents insertion")
        var written: [String] = []
        let firstWindow = AXUIElementCreateApplication(getpid())
        let secondWindow = AXUIElementCreateSystemWide()
        let range = CFRange(location:4,length:3)
        let originalTarget = InsertionTarget(pid:getpid(), element:element, selection:range, window:firstWindow, selectedSnapshot:"old")
        let otherWindow = InsertionTarget(pid:getpid(), element:element, selection:range, window:secondWindow, selectedSnapshot:"old")
        let changedContent = InsertionTarget(pid:getpid(), element:element, selection:range, window:firstWindow, selectedSnapshot:"new")
        try expect(!originalTarget.matches(otherWindow), "A different window blocks insertion even when the field identity and range appear unchanged")
        try expect(!originalTarget.matches(changedContent), "A changed highlight blocks replacement even at the same range")
        let successful = target.apply("Hello.", language: "en", capture: { target }, neighbor: { _ in nil }) {
            written.append($0)
            return true
        }
        try expect(successful == .inserted && written == ["Hello."], "Guarded insertion writes once to the verified target")
        var captures = 0
        let stale = target.apply("Wrong field", language: "en", capture: {
            captures += 1
            return captures == 1 ? target : moved
        }, neighbor: { _ in nil }) {
            written.append($0)
            return true
        }
        try expect(stale == .targetChanged && written == ["Hello."], "A cursor change while preparing insertion prevents writing")
        let unavailable = target.apply("Hello.", language: "en", capture: { target }, neighbor: { _ in nil }, write: { _ in false })
        try expect(unavailable == .unavailable, "An AX write failure reports recovery instead of insertion success")
        try expect(InsertionTarget.spaced("Hello.", before: ".", after: "L", language: "en") == " Hello. ", "Insertion preserves word boundaries")
        try expect(InsertionTarget.spaced("你好", before: "你", after: "。", language: "zh") == "你好", "Chinese insertion avoids extra spaces")
        again.addSpelling(" dress house ", "Dresshaus")
        again.addSpelling("dress", "Dress")
        again.addSpelling("Dresshaus", "$studio")
        let reload = Studio(root: root, engine: engine, defaults: defaults, billingConfig: BillingConfig(mode:"preview"))
        try expect(PersonalSpelling.apply(reload.spellings, to: "DRESS HOUSE and dresses at Dresshaus.") == "Dresshaus and dresses at $studio.", "Personal spellings persist and apply once to whole phrases, longest first")
        again.removeSpelling("dress")
        try expect(again.spellings["dress"] == nil, "A personal spelling can be removed")
        let formatting = { (raw: String, language: String) in
            WritingTools.output(raw, language: language, style: .clean, spellings: [:], snippets: [:])
        }
        try expect(formatting("Um, please, uh, send 14 notes.", "en") == "Please send 14 notes.", "Light cleanup removes isolated fillers and preserves numbers")
        try expect(formatting("Uh-huh, I like the museum and UM.", "en") == "Uh-huh, I like the museum and UM.", "Cleanup preserves compounds, meaningful words and uppercase initials")
        try expect(formatting("Um, exemplo.", "pt") == "Um, exemplo.", "Non-English wording remains intact")
        try expect(WritingTools.output("Um, yes.", language: "en", style: .original, spellings: [:], snippets: [:]) == "Um, yes.", "Original mode retains all recognized words")
        let polish = { (raw: String, language: String) in
            WritingTools.output(raw, language: language, style: .polish, spellings: [:], snippets: [:])
        }
        try expect(polish("Um, check the logs , but don't open ticket SIP-480.", "en") == "Check the logs, but don't open ticket SIP-480.", "Polish keeps codes and negation")
        try expect(polish("Bitte nicht !", "de") == "Bitte nicht !", "Polish leaves other languages alone")
        try expect(polish("Keep v1.2 and help@example.com.", "en") == "Keep v1.2 and help@example.com.", "Polish keeps version numbers and addresses")
        let signature = "Kind regards,\nSam"
        try expect(again.saveSnippet(name: " MY   SIGNATURE ", body: signature), "Multiline snippet saved")
        again.writingStyle = .clean; again.holdToTalk = true
        let configured = Studio(root: root, engine: engine, defaults: defaults, billingConfig: BillingConfig(mode:"preview"))
        try expect(configured.holdToTalk && configured.writingStyle == .clean && configured.snippets["my signature"] == signature, "Shortcut mode, style and snippets survive relaunch")
        try expect(WritingTools.output("Please insert my signature.", language: "en", style: .original, spellings: [:], snippets: configured.snippets) == "Please insert my signature.", "Embedded mention of a command never expands")
        try expect(!configured.saveSnippet(name: " ", body: "value"), "Empty snippet trigger is rejected")
        configured.importAudio(temp.appendingPathComponent("command.aiff"))
        try await waitForIdle(configured)
        guard let expanded = configured.draft else { throw AppIssue("Missing snippet draft") }
        try expect(expanded.text == signature && expanded.original?.lowercased().contains("insert my signature") == true, "Real spoken snippet expands and preserves its raw transcript")
        configured.delete(expanded)
        configured.removeSnippet("my signature")
        try expect(configured.snippets.isEmpty, "Snippet removed")
        var keys = ShortcutGesture()
        try expect(keys.press(hold: true, idle: true, recording: false) == .start &&
                   keys.press(hold: true, idle: false, recording: true) == .none && keys.release() == .finish &&
                   keys.release() == .none, "Hold starts once, ignores repeats and finishes on release")
        try expect(keys.press(hold: false, idle: true, recording: false) == .start && keys.release() == .none &&
                   keys.press(hold: false, idle: false, recording: true) == .finish && keys.release() == .none,
                   "Toggle mode finishes on the next press")
        try expect(keys.press(hold: true, idle: false, recording: true) == .none && keys.release() == .none,
                   "A held shortcut cannot stop an unrelated button recording")
        let sample = app.appendingPathComponent("Contents/Resources/Sample.wav")
        configured.language = "fr"
        configured.importAudio(sample, languageOverride: "en", title: "Sample · JFK address")
        try await waitForIdle(configured)
        guard let sampleResult = configured.draft else { throw AppIssue("Missing sample draft") }
        try expect(sampleResult.text.lowercased().contains("what your country can do for you") &&
                   sampleResult.language == "en" && configured.language == "fr", "Bundled sample runs real recognition and preserves preferred language")
        configured.delete(sampleResult)
        let damaged = try library.create(source: "Test", language: "en")
        try Data("damaged metadata".utf8).write(to: library.metadata(damaged.id))
        let entries = try library.all()
        try expect(entries.count == 2 && entries.contains(where: { $0.id == damaged.id && $0.problem != nil }),
                   "Damaged metadata is isolated to its own draft")
        try library.remove(damaged.id)
        again.delete(again.draft!)
        try expect(try library.all().isEmpty, "Deleting a transcript persists across relaunch")
    }
}

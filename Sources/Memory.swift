import Foundation
import SQLite3

struct MemoryEntry: Identifiable {
    var id: String { locale + "\u{0}" + phrase }
    let locale: String
    let phrase: String
    let value: String
}

// Only vocabulary moves into this database. Draft JSON and pending audio retain
// their existing ownership and recovery lifecycle.
final class VocabularyStore {
    private var db: OpaquePointer?
    init(root: URL, legacy: [String:String]) throws {
        let path = root.appendingPathComponent("vocabulary.sqlite").path
        guard sqlite3_open_v2(path,&db,SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,nil) == SQLITE_OK
        else { sqlite3_close(db); db = nil; throw AppIssue("Could not open the vocabulary database.") }
        sqlite3_busy_timeout(db,3000)
        do {
            try execute("BEGIN IMMEDIATE")
            let version = try rows("PRAGMA user_version").first?.first
            guard version == "0" || version == "1" else { throw AppIssue("This vocabulary database requires a newer UtterDraft.") }
            if version == "0" {
                try execute("CREATE TABLE vocabulary(locale TEXT NOT NULL, phrase TEXT COLLATE NOCASE NOT NULL, value TEXT NOT NULL, PRIMARY KEY(locale,phrase))")
                for (phrase,value) in legacy { try execute("INSERT OR REPLACE INTO vocabulary VALUES(?,?,?)",["*",phrase,value]) }
                try execute("PRAGMA user_version=1")
            }
            try execute("COMMIT")
        } catch { try? execute("ROLLBACK"); throw error }
    }
    deinit { sqlite3_close(db) }
    private func rows(_ sql: String, _ values: [String] = []) throws -> [[String]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&statement,nil) == SQLITE_OK else { throw AppIssue("Could not prepare vocabulary storage.") }
        defer { sqlite3_finalize(statement) }
        for (i,value) in values.enumerated() {
            guard sqlite3_bind_text(statement,Int32(i+1),value,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) == SQLITE_OK
            else { throw AppIssue("Could not bind vocabulary data.") }
        }
        var result = [[String]]()
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE: return result
            case SQLITE_ROW:
                result.append((0..<sqlite3_column_count(statement)).map { String(cString:sqlite3_column_text(statement,$0)) })
            default: throw AppIssue("Vocabulary storage is unavailable. Please retry.")
            }
        }
    }
    private func execute(_ sql: String, _ values: [String] = []) throws { _ = try rows(sql,values) }
    func save(locale: String, phrase: String, value: String) throws {
        guard !phrase.isEmpty, !value.isEmpty, phrase.utf8.count <= 512, value.utf8.count <= 4096,
              !phrase.contains("\0"), !value.contains("\0") else { throw AppIssue("Use a nonempty phrase up to 512 bytes and replacement up to 4 KB.") }
        try execute("INSERT INTO vocabulary VALUES(?,?,?) ON CONFLICT(locale,phrase) DO UPDATE SET value=excluded.value",[locale,phrase,value])
    }
    func remove(locale: String, phrase: String) throws { try execute("DELETE FROM vocabulary WHERE locale=? AND phrase=?",[locale,phrase]) }
    func entries() throws -> [MemoryEntry] { try rows("SELECT locale,phrase,value FROM vocabulary ORDER BY locale,phrase").map { MemoryEntry(locale:$0[0],phrase:$0[1],value:$0[2]) } }
}

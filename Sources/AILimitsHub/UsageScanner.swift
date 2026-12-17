import Foundation
import SQLite3

final class UsageScanner: @unchecked Sendable {
    private struct CachedFile {
        let modDate: Date
        let size: UInt64
        let events: [UsageEvent]
        let serverQuota: ServerReportedQuota?
    }

    private var fileCache: [String: CachedFile] = [:]
    private let lock = NSLock()

    private let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    func parseDate(_ raw: Any?) -> Date? {
        if let str = raw as? String {
            if let d = isoFractional.date(from: str) { return d }
            if let d = isoStandard.date(from: str) { return d }
            if let num = Double(str) {
                return num > 10_000_000_000
                    ? Date(timeIntervalSince1970: num / 1000.0)
                    : Date(timeIntervalSince1970: num)
            }
        } else if let num = raw as? Double {
            return num > 10_000_000_000
                ? Date(timeIntervalSince1970: num / 1000.0)
                : Date(timeIntervalSince1970: num)
        } else if let num = raw as? Int {
            let d = Double(num)
            return d > 10_000_000_000
                ? Date(timeIntervalSince1970: d / 1000.0)
                : Date(timeIntervalSince1970: d)
        }
        return nil
    }

    struct RawScanResult: Sendable {
        let isDetected: Bool
        let sourceSummary: String
        let events: [UsageEvent]
        let serverQuota: ServerReportedQuota?

        init(
            isDetected: Bool,
            sourceSummary: String,
            events: [UsageEvent],
            serverQuota: ServerReportedQuota? = nil
        ) {
            self.isDetected = isDetected
            self.sourceSummary = sourceSummary
            self.events = events
            self.serverQuota = serverQuota
        }
    }

    func scan(provider: AIProviderID, now: Date = Date()) -> RawScanResult {
        switch provider {
        case .antigravity:
            return scanAntigravity(now: now)
        case .claude:
            return scanClaudeCode(now: now)
        case .cursor:
            return scanCursor(now: now)
        case .chatgpt:
            return scanCodex(now: now)
        case .gemini:
            return scanGeminiCLI(now: now)
        }
    }

    // MARK: - 1. Google Antigravity (~/.gemini/antigravity/brain/*/.system_generated/logs/transcript.jsonl)

    private func scanAntigravity(now: Date) -> RawScanResult {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let brainURL = home.appendingPathComponent(".gemini/antigravity/brain")
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: brainURL.path, isDirectory: &isDir), isDir.boolValue else {
            return RawScanResult(isDetected: false, sourceSummary: "Sin directorio local detectado", events: [])
        }

        let cutoff = now.addingTimeInterval(-32 * 86400)
        var allEvents: [UsageEvent] = []
        var activeConversations = 0

        var convDirs = (try? FileManager.default.contentsOfDirectory(
            at: brainURL,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        if convDirs.isEmpty,
           let currentConvId = ProcessInfo.processInfo.environment["ANTIGRAVITY_CONVERSATION_ID"],
           !currentConvId.isEmpty {
            convDirs = [brainURL.appendingPathComponent(currentConvId)]
        }

        for dir in convDirs {
            let transcriptURL = dir
                .appendingPathComponent(".system_generated/logs/transcript.jsonl")
            guard FileManager.default.fileExists(atPath: transcriptURL.path) else { continue }
            let events = readCachedOrParse(url: transcriptURL, cutoff: cutoff) { content in
                self.parseAntigravityTranscript(content)
            }
            if !events.isEmpty {
                activeConversations += 1
                allEvents.append(contentsOf: events)
            }
        }

        let summary = activeConversations > 0
            ? "\(activeConversations) conversacion(es) locales leídas"
            : "Antigravity detectado (sin actividad reciente)"
        return RawScanResult(isDetected: true, sourceSummary: summary, events: allEvents)
    }

    private func parseAntigravityTranscript(_ content: String) -> [UsageEvent] {
        var events: [UsageEvent] = []
        content.enumerateLines { line, _ in
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let date = self.parseDate(obj["created_at"]) else { return }

            let type = obj["type"] as? String ?? ""
            let source = obj["source"] as? String ?? ""

            if type == "USER_INPUT" || source == "USER_EXPLICIT" {
                events.append(UsageEvent(
                    timestamp: date,
                    isUserPrompt: true,
                    model: "",
                    inputTokens: 0,
                    outputTokens: 0,
                    cacheTokens: 0,
                    weight: 1.0
                ))
            } else if type == "PLANNER_RESPONSE" || obj["output_tokens"] != nil {
                let rawModel = (obj["model"] as? String) ?? ""
                let friendly = Self.normalizeAntigravityModel(rawModel)
                let inTok = (obj["input_tokens"] as? Int) ?? 0
                let outTok = (obj["output_tokens"] as? Int) ?? 0
                let cacheTok = (obj["cache_read_tokens"] as? Int) ?? 0
                let stepWeight = Self.antigravityStepWeight(rawModel)
                events.append(UsageEvent(
                    timestamp: date,
                    isUserPrompt: false,
                    model: friendly,
                    inputTokens: inTok,
                    outputTokens: outTok,
                    cacheTokens: cacheTok,
                    weight: stepWeight
                ))
            }
        }
        return events
    }

    private static func normalizeAntigravityModel(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("neon") { return "Gemini 4 Neon" }
        if lower.contains("carbon") { return "Gemini 4 Carbon" }
        if lower.contains("hydrogen") { return "Gemini 4 Hydrogen" }
        if lower.contains("claude") { return "Claude (AGY)" }
        if lower.isEmpty { return "Gemini 4" }
        return raw
    }

    private static func antigravityStepWeight(_ raw: String) -> Double {
        let lower = raw.lowercased()
        if lower.contains("neon") { return 0.45 }
        if lower.contains("carbon") { return 0.25 }
        if lower.contains("claude") { return 0.35 }
        return 0.12 // Hydrogen / lightweight step
    }

    // MARK: - 2. Claude Code (~/.claude/projects/**/*.jsonl)

    private func scanClaudeCode(now: Date) -> RawScanResult {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let claudeRoot = home.appendingPathComponent(".claude")
        let projectsRoot = claudeRoot.appendingPathComponent("projects")
        var isDir: ObjCBool = false
        let rootExists = FileManager.default.fileExists(atPath: claudeRoot.path, isDirectory: &isDir)
        guard rootExists else {
            return RawScanResult(isDetected: false, sourceSummary: "Modo híbrido web (sin ~/.claude)", events: [])
        }

        let cutoff = now.addingTimeInterval(-32 * 86400)
        var allEvents: [UsageEvent] = []
        var fileCount = 0

        if FileManager.default.fileExists(atPath: projectsRoot.path) {
            if let enumerator = FileManager.default.enumerator(
                at: projectsRoot,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let fileURL as URL in enumerator where fileURL.pathExtension == "jsonl" {
                    let events = readCachedOrParse(url: fileURL, cutoff: cutoff) { content in
                        self.parseClaudeCodeTranscript(content)
                    }
                    if !events.isEmpty {
                        fileCount += 1
                        allEvents.append(contentsOf: events)
                    }
                }
            }
        }

        let summary = fileCount > 0
            ? "\(fileCount) sesión(es) de Claude Code leídas"
            : "~/.claude detectado (0 sesiones recientes)"
        return RawScanResult(isDetected: true, sourceSummary: summary, events: allEvents)
    }

    private func parseClaudeCodeTranscript(_ content: String) -> [UsageEvent] {
        var userEvents: [UsageEvent] = []
        var assistantById: [String: UsageEvent] = [:]
        var anonCounter = 0

        content.enumerateLines { line, _ in
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

            let date = self.parseDate(obj["timestamp"])
                ?? self.parseDate((obj["message"] as? [String: Any])?["created_at"])
            guard let validDate = date else { return }

            let type = (obj["type"] as? String) ?? ""
            if type == "user" {
                // Exclude pure automatic tool_result turns so prompt count matches real human prompts
                var isToolResult = false
                if let msg = obj["message"] as? [String: Any],
                   let arr = msg["content"] as? [[String: Any]],
                   let firstType = arr.first?["type"] as? String,
                   firstType == "tool_result" {
                    isToolResult = true
                }
                if !isToolResult {
                    userEvents.append(UsageEvent(
                        timestamp: validDate,
                        isUserPrompt: true,
                        model: "",
                        inputTokens: 0,
                        outputTokens: 0,
                        cacheTokens: 0,
                        weight: 1.0
                    ))
                }
            } else if type == "assistant", let msg = obj["message"] as? [String: Any] {
                let rawModel = (msg["model"] as? String) ?? "Claude"
                let friendly = Self.normalizeClaudeModel(rawModel)
                let usage = (msg["usage"] as? [String: Any]) ?? [:]
                let inTok = (usage["input_tokens"] as? Int) ?? 0
                let outTok = (usage["output_tokens"] as? Int) ?? 0
                let cacheCreate = (usage["cache_creation_input_tokens"] as? Int) ?? 0
                let cacheRead = (usage["cache_read_input_tokens"] as? Int) ?? 0

                let msgId: String
                if let id = msg["id"] as? String, !id.isEmpty {
                    msgId = id
                } else {
                    anonCounter += 1
                    msgId = "anon_\(anonCounter)"
                }

                let ev = UsageEvent(
                    timestamp: validDate,
                    isUserPrompt: false,
                    model: friendly,
                    inputTokens: inTok + cacheCreate,
                    outputTokens: outTok,
                    cacheTokens: cacheRead,
                    weight: Self.claudeStepWeight(rawModel)
                )
                // Keep the latest streaming update with the highest output tokens
                if let prev = assistantById[msgId], prev.outputTokens > ev.outputTokens {
                    // keep prev
                } else {
                    assistantById[msgId] = ev
                }
            }
        }

        var combined = userEvents + Array(assistantById.values)
        combined.sort { $0.timestamp < $1.timestamp }
        return combined
    }

    private static func normalizeClaudeModel(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("opus") { return "Claude Opus" }
        if lower.contains("sonnet") { return "Claude Sonnet" }
        if lower.contains("haiku") { return "Claude Haiku" }
        return "Claude"
    }

    private static func claudeStepWeight(_ raw: String) -> Double {
        let lower = raw.lowercased()
        if lower.contains("opus") { return 0.16 }
        if lower.contains("haiku") { return 0.03 }
        return 0.08
    }

    // MARK: - 3. Cursor (~/Library/Application Support/Cursor & ~/.cursor)

    private func scanCursor(now: Date) -> RawScanResult {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let stateDB = home.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        let trackingDB = home.appendingPathComponent(".cursor/ai-tracking/ai-code-tracking.db")

        var events: [UsageEvent] = []
        var detected = false
        var notes: [String] = []

        if FileManager.default.fileExists(atPath: trackingDB.path) {
            detected = true
            let tracked = readCursorTrackingSQLite(path: trackingDB.path)
            if !tracked.isEmpty {
                events.append(contentsOf: tracked)
                notes.append("\(tracked.count) generaciones IA locales")
            }
        }

        if FileManager.default.fileExists(atPath: stateDB.path) {
            detected = true
            let promptCount = readCursorStatePromptHistory(path: stateDB.path, fallbackDate: now)
            if events.isEmpty && !promptCount.isEmpty {
                events.append(contentsOf: promptCount)
                notes.append("\(promptCount.count) prompts en historial")
            }
        }

        let summary: String
        if !detected {
            summary = "Seguimiento mensual / manual (Cursor no detectado)"
        } else if notes.isEmpty {
            summary = "Cursor detectado (usa Sincronizar para cuota exacta)"
        } else {
            summary = notes.joined(separator: " · ")
        }
        return RawScanResult(isDetected: detected, sourceSummary: summary, events: events)
    }

    private func readCursorTrackingSQLite(path: String) -> [UsageEvent] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db = db else { return [] }
        defer { sqlite3_close(db) }

        var results: [UsageEvent] = []
        let sql = "SELECT createdAt, model FROM ai_code_hashes WHERE createdAt IS NOT NULL ORDER BY createdAt DESC LIMIT 2000;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt = stmt {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                let rawTs = sqlite3_column_int64(stmt, 0)
                let modelStr: String
                if let cStr = sqlite3_column_text(stmt, 1) {
                    modelStr = String(cString: cStr)
                } else {
                    modelStr = "Cursor Agent"
                }
                if let date = parseDate(Double(rawTs)) {
                    results.append(UsageEvent(
                        timestamp: date,
                        isUserPrompt: true,
                        model: modelStr.isEmpty ? "Cursor Agent" : modelStr,
                        inputTokens: 0,
                        outputTokens: 0,
                        cacheTokens: 0,
                        weight: 1.0
                    ))
                }
            }
        }
        return results
    }

    private func readCursorStatePromptHistory(path: String, fallbackDate: Date) -> [UsageEvent] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db = db else { return [] }
        defer { sqlite3_close(db) }

        var events: [UsageEvent] = []
        let sql = "SELECT value FROM ItemTable WHERE key = 'aiService.prompts' LIMIT 1;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt = stmt {
            defer { sqlite3_finalize(stmt) }
            if sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
                let jsonStr = String(cString: cStr)
                if let data = jsonStr.data(using: .utf8),
                   let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    let modDate = (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? fallbackDate
                    for item in arr {
                        let date = parseDate(item["timestamp"] ?? item["createdAt"] ?? item["date"]) ?? modDate
                        events.append(UsageEvent(
                            timestamp: date,
                            isUserPrompt: true,
                            model: "Cursor Chat",
                            inputTokens: 0,
                            outputTokens: 0,
                            cacheTokens: 0,
                            weight: 1.0
                        ))
                    }
                }
            }
        }
        return events
    }

    // MARK: - 4. OpenAI Codex CLI & App (~/.codex/sessions/**/*.jsonl)

    private func scanCodex(now: Date) -> RawScanResult {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexDir = home.appendingPathComponent(".codex/sessions")
        guard FileManager.default.fileExists(atPath: codexDir.path) else {
            return RawScanResult(isDetected: false, sourceSummary: "Contador ChatGPT Web (+1 / Sync)", events: [])
        }

        let cutoff = now.addingTimeInterval(-32 * 86400)
        var allEvents: [UsageEvent] = []
        var latestQuota: ServerReportedQuota? = nil
        var files = 0

        if let enumerator = FileManager.default.enumerator(
            at: codexDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator where fileURL.pathExtension == "jsonl" {
                let (events, quota) = readCachedOrParseWithQuota(url: fileURL, cutoff: cutoff) { content in
                    self.parseCodexTranscript(content)
                }
                if !events.isEmpty || quota != nil {
                    files += 1
                    allEvents.append(contentsOf: events)
                    if let q = quota {
                        if let existing = latestQuota {
                            if q.timestamp > existing.timestamp {
                                latestQuota = q
                            }
                        } else {
                            latestQuota = q
                        }
                    }
                }
            }
        }

        let summary: String
        if latestQuota != nil {
            summary = "Cuota oficial OpenAI en vivo (\(files) sesiones)"
        } else if files > 0 {
            summary = "\(files) sesión(es) Codex + ChatGPT"
        } else {
            summary = "Codex detectado + ChatGPT Web"
        }
        return RawScanResult(
            isDetected: true,
            sourceSummary: summary,
            events: allEvents,
            serverQuota: latestQuota
        )
    }

    private func parseCodexTranscript(_ content: String) -> ([UsageEvent], ServerReportedQuota?) {
        var events: [UsageEvent] = []
        var latestQuota: ServerReportedQuota? = nil
        var detectedModel = "Codex / GPT"

        content.enumerateLines { line, _ in
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let date = self.parseDate(obj["timestamp"] ?? obj["created_at"]) else { return }

            let topType = (obj["type"] as? String) ?? ""
            let payload = (obj["payload"] as? [String: Any]) ?? [:]
            let payloadType = (payload["type"] as? String) ?? ""
            let role = (obj["role"] as? String) ?? (payload["role"] as? String) ?? ""

            // Detect model from developer prompt or session metadata if present
            if let modelStr = (payload["model"] as? String) ?? (obj["model"] as? String), !modelStr.isEmpty {
                detectedModel = modelStr
            } else if role == "developer",
                      let arr = payload["content"] as? [[String: Any]],
                      let txt = arr.first?["text"] as? String {
                if txt.contains("GPT-6") { detectedModel = "GPT-6 Codex" }
                else if txt.contains("GPT-5") { detectedModel = "GPT-5 Codex" }
            }

            if payloadType == "user_message" || (topType == "response_item" && role == "user") {
                // Only count response_item(role:user) so each user prompt is counted once,
                // skipping context Codex injects itself (environment, AGENTS.md, heartbeats, history)
                if topType == "response_item" && role == "user"
                    && Self.isHumanCodexPrompt(payload["content"]) {
                    events.append(UsageEvent(
                        timestamp: date,
                        isUserPrompt: true,
                        model: detectedModel,
                        inputTokens: 0,
                        outputTokens: 0,
                        cacheTokens: 0,
                        weight: 1.0
                    ))
                }
            } else if payloadType == "token_count" || topType == "token_count" {
                if let info = payload["info"] as? [String: Any],
                   let last = info["last_token_usage"] as? [String: Any] {
                    let inTok = (last["input_tokens"] as? Int) ?? 0
                    let cacheTok = (last["cached_input_tokens"] as? Int) ?? 0
                    let outTok = (last["output_tokens"] as? Int) ?? 0
                    let nonCachedIn = max(0, inTok - cacheTok)
                    events.append(UsageEvent(
                        timestamp: date,
                        isUserPrompt: false,
                        model: detectedModel,
                        inputTokens: nonCachedIn,
                        outputTokens: outTok,
                        cacheTokens: cacheTok,
                        weight: 0.08
                    ))
                }

                if let rl = payload["rate_limits"] as? [String: Any],
                   let primary = rl["primary"] as? [String: Any],
                   let primaryPct = (primary["used_percent"] as? Double) ?? (primary["used_percent"] as? Int).map(Double.init) {
                    let winMins = (primary["window_minutes"] as? Int) ?? 300
                    let primaryReset = self.parseDate(primary["resets_at"])
                    let secondary = rl["secondary"] as? [String: Any]
                    let secPct = (secondary?["used_percent"] as? Double) ?? (secondary?["used_percent"] as? Int).map(Double.init)
                    let secMins = secondary?["window_minutes"] as? Int
                    let secReset = self.parseDate(secondary?["resets_at"])
                    let planType = rl["plan_type"] as? String

                    latestQuota = ServerReportedQuota(
                        timestamp: date,
                        planType: planType,
                        primaryUsedPercent: primaryPct,
                        primaryWindowMinutes: winMins,
                        primaryResetsAt: primaryReset,
                        secondaryUsedPercent: secPct,
                        secondaryWindowMinutes: secMins,
                        secondaryResetsAt: secReset
                    )
                }
            }
        }
        return (events, latestQuota)
    }

    /// A Codex `role: user` message is a real prompt unless its first text block is
    /// context the client injected: XML-style blocks (`<environment_context>`,
    /// `<heartbeat>`, ...), AGENTS.md instructions, or a replayed agent history.
    static func isHumanCodexPrompt(_ rawContent: Any?) -> Bool {
        let blocks = (rawContent as? [[String: Any]]) ?? []
        guard let firstText = blocks.lazy.compactMap({ $0["text"] as? String }).first else {
            return !blocks.isEmpty // image-only prompt
        }
        let text = firstText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return false }
        if text.hasPrefix("<") { return false }
        if text.hasPrefix("# AGENTS.md instructions") { return false }
        if text.hasPrefix("The following is the Codex agent history") { return false }
        // Messages relayed between Codex agents: "[117] assistant: Agent message from ..."
        if text.hasPrefix("["), text.prefix(80).contains("Agent message from") { return false }
        return true
    }

    // MARK: - 5. Google Gemini CLI (~/.gemini/tmp/**/chats/session-*.json)

    private func scanGeminiCLI(now: Date) -> RawScanResult {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let geminiTmp = home.appendingPathComponent(".gemini/tmp")
        guard FileManager.default.fileExists(atPath: geminiTmp.path) else {
            return RawScanResult(isDetected: false, sourceSummary: "Contador Gemini Web / AI Studio", events: [])
        }

        let cutoff = now.addingTimeInterval(-32 * 86400)
        var allEvents: [UsageEvent] = []
        var files = 0

        if let enumerator = FileManager.default.enumerator(
            at: geminiTmp,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator
            where fileURL.pathExtension == "json" && fileURL.lastPathComponent.hasPrefix("session-") {
                let events = readCachedOrParse(url: fileURL, cutoff: cutoff) { content in
                    self.parseGeminiSessionJSON(content)
                }
                if !events.isEmpty {
                    files += 1
                    allEvents.append(contentsOf: events)
                }
            }
        }

        let summary = files > 0
            ? "\(files) sesión(es) Gemini CLI + Web"
            : "Gemini CLI detectado + contador diario"
        return RawScanResult(isDetected: true, sourceSummary: summary, events: allEvents)
    }

    private func parseGeminiSessionJSON(_ content: String) -> [UsageEvent] {
        guard let data = content.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let messages = obj["messages"] as? [[String: Any]] else { return [] }

        var events: [UsageEvent] = []
        for msg in messages {
            guard let date = parseDate(msg["timestamp"]) else { continue }
            let type = (msg["type"] as? String) ?? ""
            if type == "user" {
                events.append(UsageEvent(
                    timestamp: date,
                    isUserPrompt: true,
                    model: "",
                    inputTokens: 0,
                    outputTokens: 0,
                    cacheTokens: 0,
                    weight: 1.0
                ))
            } else if type == "gemini" {
                let model = (msg["model"] as? String) ?? "Gemini 2.5/3"
                let tokens = (msg["tokens"] as? [String: Any]) ?? [:]
                let inTok = (tokens["input"] as? Int) ?? 0
                let outTok = (tokens["output"] as? Int) ?? 0
                let cacheTok = (tokens["cached"] as? Int) ?? 0
                events.append(UsageEvent(
                    timestamp: date,
                    isUserPrompt: false,
                    model: model,
                    inputTokens: inTok,
                    outputTokens: outTok,
                    cacheTokens: cacheTok,
                    weight: 0.15
                ))
            }
        }
        return events
    }

    // MARK: - File Cache Helper

    private func readCachedOrParse(
        url: URL,
        cutoff: Date,
        parser: (String) -> [UsageEvent]
    ) -> [UsageEvent] {
        return readCachedOrParseWithQuota(url: url, cutoff: cutoff) { content in
            (parser(content), nil)
        }.0
    }

    private func readCachedOrParseWithQuota(
        url: URL,
        cutoff: Date,
        parser: (String) -> ([UsageEvent], ServerReportedQuota?)
    ) -> ([UsageEvent], ServerReportedQuota?) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modDate = attrs[.modificationDate] as? Date,
              modDate >= cutoff else {
            return ([], nil)
        }
        let size = (attrs[.size] as? UInt64) ?? 0
        let key = url.path

        lock.lock()
        if let cached = fileCache[key], cached.modDate == modDate && cached.size == size {
            lock.unlock()
            return (cached.events, cached.serverQuota)
        }
        lock.unlock()

        // Files are only re-read when they change; a 4 MB tail dropped early-week usage of long sessions
        let maxBytesToRead: UInt64 = 32_000_000
        let content: String
        if size > maxBytesToRead, url.pathExtension == "jsonl",
           let fh = try? FileHandle(forReadingFrom: url) {
            defer { try? fh.close() }
            try? fh.seek(toOffset: size - maxBytesToRead)
            let tailData = (try? fh.readToEnd()) ?? Data()
            var rawTail = String(decoding: tailData, as: UTF8.self)
            if let firstNewline = rawTail.firstIndex(of: "\n") {
                rawTail = String(rawTail[rawTail.index(after: firstNewline)...])
            }
            content = rawTail
        } else {
            guard let full = try? String(contentsOf: url, encoding: .utf8) else {
                return ([], nil)
            }
            content = full
        }
        let (parsedEvents, parsedQuota) = parser(content)

        lock.lock()
        fileCache[key] = CachedFile(modDate: modDate, size: size, events: parsedEvents, serverQuota: parsedQuota)
        lock.unlock()
        return (parsedEvents, parsedQuota)
    }
}

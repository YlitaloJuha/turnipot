import Foundation
import Combine

/// Shared by the three reply surfaces. A terminal acknowledgement clears only the submitted draft.
@MainActor
public final class ReplyDraft: ObservableObject {
    @Published public var text = ""
    @Published public fileprivate(set) var isSending = false
}

/// Single source of truth for the UI. All mutation happens on the main actor.
/// Monitors/bridges call the "Inputs" methods; views read the @Published properties
/// and call the "UI actions" methods.
@MainActor
public final class AppState: ObservableObject {

    // MARK: Published state

    /// Live sessions sorted by startedAt (oldest first).
    @Published public private(set) var sessions: [ClaudeSession] = []
    @Published public private(set) var usage: UsageSnapshot = .empty
    /// FIFO; the first element is the one shown in the permission drop-down.
    @Published public private(set) var pendingPermissions: [PermissionRequest] = []
    @Published public private(set) var events: [TransientEvent] = []
    /// Subagents (Agent-tool + workflow agents) per session id; only sessions that have any.
    @Published public private(set) var subagents: [String: SessionSubagents] = [:]
    /// Clock used for the last `updateSubagents` (row lists are built against it so the panel
    /// height and the rendered rows always agree).
    public private(set) var subagentsAsOf = Date()
    /// Current island presentation. Derived by `recomputeMode()`; do not set directly from views —
    /// use expand()/collapse()/setHovering().
    @Published public private(set) var mode: IslandMode = .collapsed
    /// True while the pointer is over the island (hover-expand).
    @Published public private(set) var isHovering: Bool = false
    /// True when the user explicitly expanded the panel by clicking.
    @Published public private(set) var isPinnedExpanded: Bool = false
    /// Near-limit levels acknowledged per window label (NearLimitRule). The app layer loads it at
    /// launch and saves it through `onNearLimitAckedChange`, so a restart doesn't show it again.
    @Published public var nearLimitAcked: [String: Int] = [:] {
        didSet { if nearLimitAcked != oldValue { onNearLimitAckedChange?(nearLimitAcked) } }
    }
    public var onNearLimitAckedChange: (([String: Int]) -> Void)?
    private var nearLimitExpiry: Task<Void, Never>?
    /// The rings reflect all windows. The banner only competes among unacknowledged levels.
    public var dueWindow: UsageWindow? {
        usage.windows.filter { NearLimitRule.due($0, acked: nearLimitAcked) }.max { $0.percent < $1.percent }
    }
    public var nearLimitDue: Bool { dueWindow != nil }
    /// Latest usage window reset to announce (cleared after UsageResetRule.lifetime / dismiss).
    @Published public private(set) var usageReset: UsageReset?
    private var usageResetExpiry: Task<Void, Never>?
    /// Resets that happened while the user was away (by window label, latest wins); they become
    /// rows of the "While you were away" summary instead of a drop-down nobody would see.
    private var awayResets: [String: UsageReset] = [:]

    /// Finished sessions the user hasn't looked at yet: sessionId -> when it went busy -> idle.
    /// Cleared by focus / reply / row hover / "mark all seen" / the session going busy again;
    /// dropped when the session ends. In memory only.
    @Published public private(set) var unseenFinishedAt: [String: Date] = [:]
    /// Last busy -> idle time per live session (kept after it was seen; orders the panel's
    /// highlighted rows while the panel stays open).
    public private(set) var lastFinishedAt: [String: Date] = [:]
    /// Sessions highlighted in the expanded panel: the unseen ones at the moment it opened plus
    /// any that finish while it is open. Frozen while the panel is open so rows don't jump or
    /// shrink under the pointer when one is marked seen; nil while the panel is closed.
    @Published public private(set) var panelHighlight: Set<String>?
    /// Set while the user is away (screen locked, asleep, idle >= 3 min): start of the away period.
    @Published public private(set) var awaySince: Date?
    /// "While you were away" drop-down content (shown until dismissed).
    @Published public private(set) var awaySummary: AwaySummary?
    /// Session whose reply reader is open (mode `.reader`); nil when closed. Pinned: hover-out
    /// doesn't close it; ✕ / esc / back / click outside do.
    @Published public private(set) var readerSessionId: String?
    /// Claude Desktop's session records (titles, side-session parents, which tab it shows).
    public private(set) var desktopSnapshot: ClaudeDesktopSessions.Snapshot = .empty
    /// Latest permission request time per session (for the away summary's "asked you something").
    private var lastAskedAt: [String: Date] = [:]
    /// Sessions whose terminal may be showing Claude's own permission / question / plan dialog
    /// (a request was handed back to the terminal). Quick reply is disabled for them.
    @Published public private(set) var terminalDialogs = TerminalDialogGuard() {
        didSet { if terminalDialogs.sessionIds != oldValue.sessionIds { sendGate?.setBlocked(terminalDialogs.sessionIds) } }
    }
    /// Shared with TerminalBridge so `send` refuses flagged sessions too.
    public var sendGate: TerminalSendGate? {
        didSet { sendGate?.setBlocked(terminalDialogs.sessionIds) }
    }

    // MARK: Dependencies

    private var drafts: [String: ReplyDraft] = [:]
    public func replyDraft(for sessionId: String) -> ReplyDraft {
        if let draft = drafts[sessionId] { return draft }
        let draft = ReplyDraft()
        drafts[sessionId] = draft
        return draft
    }

    /// A closed session's receipt must not change a new session that reused its ID.
    public func isCurrentDraft(_ draft: ReplyDraft, for sessionId: String) -> Bool {
        drafts[sessionId] === draft
    }

    public var terminal: TerminalControlling?
    private var permissionResponders: [UUID: (PermissionDecision) -> Void] = [:]
    private var permissionTimeouts: [UUID: Task<Void, Never>] = [:]
    private var eventExpiry: [UUID: Task<Void, Never>] = [:]
    /// Finished events whose time ran out while the pointer was on the island: kept (so a drop-down
    /// that arrived while you were reading another one is still there when you leave) and given
    /// `NotchConstants.finishedAfterHoverLifetime` once the pointer leaves.
    private var heldFinishedEvents: Set<UUID> = []

    public init(terminal: TerminalControlling? = nil) {
        self.terminal = terminal
    }

    // MARK: Derived

    public var busySessions: [ClaudeSession] { sessions.filter { $0.status == .busy } }
    public var isAnyBusy: Bool { sessions.contains { $0.status == .busy } }
    public var aggregateTokens: TokenTotals { sessions.reduce(.zero) { $0 + $1.tokens } }
    /// Sum of every session's current context window (latest main-chain message).
    public var aggregateContext: Int { sessions.reduce(0) { $0 + $1.tokens.lastContext } }
    public var currentPermission: PermissionRequest? { pendingPermissions.first }
    public var isNearLimit: Bool { usage.nearLimitWindow != nil }

    public func subagents(for sessionId: String) -> SessionSubagents { subagents[sessionId] ?? .empty }
    /// Rows of the expanded panel's subagent list under this session.
    public func subagentRows(for sessionId: String) -> [SessionSubagents.Row] {
        subagents[sessionId]?.rows(now: subagentsAsOf) ?? []
    }

    public func session(id: String) -> ClaudeSession? { sessions.first { $0.sessionId == id } }
    /// Claude may be showing a dialog in this session's terminal: quick reply is unavailable.
    public func terminalDialogMayBeOpen(_ sessionId: String) -> Bool { terminalDialogs.isOpen(sessionId) }
    /// Whether a quick reply can be typed into the session right now (terminal host, no dialog).
    public func canQuickReply(_ sessionId: String) -> Bool {
        guard let s = session(id: sessionId), s.host == .terminal else { return false }
        return !terminalDialogs.isOpen(sessionId) && drafts[sessionId]?.isSending != true
    }
    public func permission(id: UUID) -> PermissionRequest? { pendingPermissions.first { $0.id == id } }

    /// Sessions with a finished drop-down still alive, oldest first (one entry per session).
    /// The drop-down stacks them in this order, so a new one lands below those already shown
    /// instead of replacing them or pushing them down.
    public var finishedSessionIds: [String] {
        var ids: [String] = []
        for e in events {
            if case .sessionFinished(let sid) = e.kind, !ids.contains(sid) { ids.append(sid) }
        }
        return ids
    }

    /// Most recent finished event still alive.
    public var latestFinishedSessionId: String? {
        for e in events.reversed() {
            if case .sessionFinished(let sid) = e.kind { return sid }
        }
        return nil
    }

    /// needs you > finished drop-down > near limit > working > unseen (happy) > sleeping.
    public var mascotMood: MascotMood {
        if !pendingPermissions.isEmpty { return .shake }
        if latestFinishedSessionId != nil { return .hop }
        if isNearLimit { return .sweat }
        if isAnyBusy { return .bouncing }
        if hasUnseen { return .hop }
        return .sleeping
    }

    // MARK: Derived — unseen

    public var hasUnseen: Bool { !unseenFinishedAt.isEmpty }
    public func isUnseen(_ sessionId: String) -> Bool { unseenFinishedAt[sessionId] != nil }

    /// done / waiting, from the session's current last assistant text.
    public func unseenKind(for sessionId: String) -> UnseenKind {
        AttentionText.classify(session(id: sessionId)?.lastAssistantText)
    }

    /// Unseen sessions, waiting first, then done, newest first.
    public var unseenItems: [UnseenItem] {
        let items = unseenFinishedAt.map { UnseenItem(sessionId: $0.key, finishedAt: $0.value, kind: unseenKind(for: $0.key)) }
        return items.sorted {
            if $0.kind != $1.kind { return $0.kind == .waiting }
            if $0.finishedAt != $1.finishedAt { return $0.finishedAt > $1.finishedAt }
            return $0.sessionId < $1.sessionId
        }
    }
    public var unseenCounts: (waiting: Int, done: Int) {
        let items = unseenItems
        let w = items.filter { $0.kind == .waiting }.count
        return (w, items.count - w)
    }

    /// Sessions highlighted in the panel (see `panelHighlight`; the live unseen set while closed).
    public var panelHighlightIds: Set<String> { panelHighlight ?? Set(unseenFinishedAt.keys) }

    /// Expanded panel rows: highlighted rows first (waiting, then done, newest first), then the
    /// rest; Claude Desktop side sessions follow the session that started them (depth 1, 2, …).
    public var panelRows: [AttentionRules.PanelRow] {
        var map: [String: UnseenItem] = [:]
        for id in panelHighlightIds {
            guard let at = unseenFinishedAt[id] ?? lastFinishedAt[id] else { continue }
            map[id] = UnseenItem(sessionId: id, finishedAt: at, kind: unseenKind(for: id))
        }
        return AttentionRules.groupedBySpawn(AttentionRules.panelOrder(sessions, highlighted: map))
    }

    /// `panelRows` without the depths.
    public var panelSessions: [ClaudeSession] { panelRows.map(\.session) }

    // MARK: Inputs — SessionMonitor

    /// Replace the full set of live sessions. Preserves tokens/model/text already known for
    /// sessions whose incoming value is empty. Emits sessionFinished on busy -> idle,
    /// sessionStarted / sessionEnded on appearance / disappearance.
    public func updateSessions(_ incoming: [ClaudeSession], now: Date = Date()) {
        let old = Dictionary(sessions.map { ($0.sessionId, $0) }, uniquingKeysWith: { a, _ in a })
        var merged: [ClaudeSession] = []
        for var s in incoming {
            if s.host == .claudeDesktop {
                s.desktop = desktopSnapshot.info(cliSessionId: s.sessionId) ?? s.desktop ?? old[s.sessionId]?.desktop
            }
            if let prev = old[s.sessionId] {
                if s.tokens == .zero { s.tokens = prev.tokens }
                if s.model == nil { s.model = prev.model }
                if s.lastAssistantText == nil { s.lastAssistantText = prev.lastAssistantText }
                if s.lastAssistantAt == nil { s.lastAssistantAt = prev.lastAssistantAt }
                if s.lastPromptAt == nil { s.lastPromptAt = prev.lastPromptAt }
                if s.transcriptPath == nil { s.transcriptPath = prev.transcriptPath }
                if s.title == nil { s.title = prev.title }
                if s.shellPid == nil { s.shellPid = prev.shellPid }
                if prev.status == .busy && s.status == .idle && readerSessionId == s.sessionId {
                    // Finished while its reader is open: the user is looking at it already.
                    lastFinishedAt[s.sessionId] = now
                } else if prev.status == .busy && s.status == .idle {
                    unseenFinishedAt[s.sessionId] = now
                    lastFinishedAt[s.sessionId] = now
                    panelHighlight?.insert(s.sessionId)
                    // While away the drop-down would play to an empty room: hold it (the session
                    // just stays unseen and shows up in the "While you were away" summary).
                    if awaySince == nil {
                        addEvent(.sessionFinished(sessionId: s.sessionId), lifetime: NotchConstants.finishedDisplayDuration)
                    }
                } else if s.status == .busy && prev.status != .busy {
                    // Continued (e.g. answered in the terminal / Claude Desktop): no longer
                    // "unseen", and its finished drop-down has nothing left to ask.
                    markSeenInternal(s.sessionId)
                    events.removeAll { $0.kind == .sessionFinished(sessionId: s.sessionId) }
                }
            } else if !old.isEmpty || !sessions.isEmpty {
                addEvent(.sessionStarted(sessionId: s.sessionId), lifetime: 3)
            }
            merged.append(s)
        }
        let incomingIds = Set(incoming.map(\.sessionId))
        if !terminalDialogs.isEmpty {
            var g = terminalDialogs
            for s in incoming { g.status(sessionId: s.sessionId, s.status) }
            g.expire(now: now)
            for id in g.sessionIds where !incomingIds.contains(id) { g.sessionEnded(id) }
            if g != terminalDialogs { terminalDialogs = g }
        }
        for gone in old.keys where !incomingIds.contains(gone) {
            addEvent(.sessionEnded(sessionId: gone), lifetime: 3)
            // A vanished session can no longer answer; drop its finished events.
            events.removeAll { $0.kind == .sessionFinished(sessionId: gone) }
            unseenFinishedAt[gone] = nil
            lastFinishedAt[gone] = nil
            lastAskedAt[gone] = nil
            drafts[gone] = nil
            panelHighlight?.remove(gone)
            if readerSessionId == gone { readerSessionId = nil }
            if let a = awaySummary, a.items.contains(where: { $0.sessionId == gone }) { awaySummary = a.removing(sessionId: gone) }
        }
        merged.sort { $0.startedAt < $1.startedAt }
        if merged != sessions { sessions = merged }
        if subagents.keys.contains(where: { !incomingIds.contains($0) }) {
            subagents = subagents.filter { incomingIds.contains($0.key) }
        }
        recomputeMode()
    }

    // MARK: Inputs — Claude Desktop (via SessionMonitor / the app layer)

    /// Claude Desktop's session records changed (titles, parents). Nothing here marks a session
    /// seen: the done / waiting mark stays until it is cleared in Turnipot.
    public func updateDesktopSessions(_ snapshot: ClaudeDesktopSessions.Snapshot) {
        desktopSnapshot = snapshot
        var next = sessions
        for i in next.indices where next[i].host == .claudeDesktop {
            if let info = snapshot.info(cliSessionId: next[i].sessionId) { next[i].desktop = info }
        }
        if next != sessions { sessions = next }
        recomputeMode()
    }

    // MARK: Inputs — TranscriptReader (via SessionMonitor)

    public func updateTranscript(sessionId: String, summary: TranscriptSummary) {
        guard let i = sessions.firstIndex(where: { $0.sessionId == sessionId }) else { return }
        var s = sessions[i]
        s.tokens = summary.tokens
        if let m = summary.model { s.model = m }
        if let t = summary.lastAssistantText { s.lastAssistantText = t }
        if let d = summary.lastAssistantAt { s.lastAssistantAt = d }
        if let d = summary.lastPromptAt { s.lastPromptAt = d }
        if let t = summary.title { s.title = t }
        s.transcriptPath = summary.transcriptPath
        if s != sessions[i] { sessions[i] = s }
        // Answered in the terminal / Claude Desktop instead (the hook may not have been stopped):
        // drop the drop-down once the transcript shows the call's result or a newer prompt.
        for p in pendingPermissions where p.sessionId == sessionId && Self.answeredElsewhere(p, summary: summary) {
            resolvePermission(id: p.id, decision: .ask, handedBack: false)
        }
        if terminalDialogs.isOpen(sessionId) {
            let progress = [summary.lastAssistantAt, summary.lastToolResultAt].compactMap { $0 }.max()
            var g = terminalDialogs
            if g.transcriptProgress(sessionId: sessionId, at: progress) { terminalDialogs = g }
        }
    }

    // MARK: Inputs — SubagentScanner (via SessionMonitor)

    /// Replace the subagents of the given sessions (others untouched), keeping only what is
    /// visible at `now` (running, or done / stalled within the last 10 minutes) so an agent
    /// ageing out changes the published value. Empty results and unknown session ids are dropped.
    public func updateSubagents(_ bySession: [String: SessionSubagents], now: Date = Date()) {
        var next = subagents
        for (id, all) in bySession {
            let subs = all.visible(now: now)
            if subs.isEmpty || session(id: id) == nil { next[id] = nil } else { next[id] = subs }
        }
        subagentsAsOf = now
        if next != subagents { subagents = next }
    }

    // MARK: Inputs — UsageMonitor

    public func updateUsage(_ snapshot: UsageSnapshot, now: Date = Date()) {
        let wasNear = dueWindow
        let previous = usage.stale ? nil : usage
        usage = snapshot
        let resets = UsageResetRule.resets(old: previous, new: snapshot, now: now)
        if awaySince != nil {
            for r in resets { awayResets[r.window.label] = r }
        } else if let r = resets.first {
            usageReset = r   // its lifetime starts when the drop-down actually shows (recomputeMode)
            usageResetExpiry?.cancel()
            usageResetExpiry = nil
        }
        if !snapshot.stale {
            let pruned = NearLimitRule.pruned(nearLimitAcked, windows: snapshot.windows)
            if pruned != nearLimitAcked { nearLimitAcked = pruned }
        }
        if let w = dueWindow,
           wasNear.map({ NearLimitRule.level($0.percent) != NearLimitRule.level(w.percent) || $0.label != w.label }) ?? true {
            nearLimitExpiry?.cancel()
            nearLimitExpiry = nil
            addEvent(.usageNearLimit(label: w.label, percent: w.percent), lifetime: 8)
        }
        recomputeMode()
    }

    /// Keep last windows, set stale = true.
    public func markUsageStale() {
        guard !usage.stale else { return }
        usage.stale = true
    }

    // MARK: Inputs — HookServer

    /// Called by HookServer for each hook connection (types "permission", "question", "plan").
    /// Suspends until the user decides, the request is cancelled, or the kind's UI timeout
    /// (`permissionUITimeout` 55 s, `questionUITimeout` 565 s) elapses (-> "ask"). Questions /
    /// plans share the permission queue (oldest first).
    public func handleHookRequest(_ req: HookRequest) async -> HookResponse {
        guard ["permission", "question", "plan"].contains(req.type) else { return PermissionDecision.ask.hookResponse }
        let name = session(id: req.sessionId)?.name
        let pr = PermissionRequest(hook: req, sessionName: name)
        // Questions / plans the notch can't show (malformed input): leave them to the terminal.
        if (pr.kind == .question && pr.questions == nil) || (pr.kind == .plan && pr.plan == nil) {
            noteHandedBack(sessionId: pr.sessionId, requestAt: pr.receivedAt)
            return PermissionDecision.ask.hookResponse
        }
        let id = pr.id
        // If the hook disconnects early (user answered in the terminal, Claude killed the hook),
        // HookServer cancels this task: drop the drop-down instead of waiting for the timeout.
        let decision: PermissionDecision = await withTaskCancellationHandler {
            await withCheckedContinuation { cont in
                enqueuePermission(pr) { cont.resume(returning: $0) }
                // The hook may have disconnected before we enqueued (onCancel then found nothing).
                if Task.isCancelled { resolvePermission(id: id, decision: .ask) }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.resolvePermission(id: id, decision: .ask) }
        }
        return decision.hookResponse
    }

    /// Lower-level: add a request; `respond` is called exactly once.
    public func enqueuePermission(_ request: PermissionRequest, respond: @escaping (PermissionDecision) -> Void) {
        pendingPermissions.append(request)
        lastAskedAt[request.sessionId] = request.receivedAt
        permissionResponders[request.id] = respond
        let id = request.id
        permissionTimeouts[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(request.kind.uiTimeout * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.resolvePermission(id: id, decision: .ask)
        }
        recomputeMode()
    }

    // MARK: UI actions

    /// True when `summary` shows `request` was settled outside the notch: a result for a matching
    /// tool call written after the request arrived, or a new prompt typed since.
    nonisolated public static func answeredElsewhere(_ request: PermissionRequest, summary: TranscriptSummary) -> Bool {
        let since = request.receivedAt.addingTimeInterval(-1)
        if let p = summary.lastPromptAt, p > request.receivedAt { return true }
        return summary.recentToolCalls.contains {
            $0.name == request.toolName && ($0.resultAt.map { $0 > since } ?? false)
                && $0.input.sharesValues(with: request.toolInput)
        }
    }

    /// Answer a pending permission. No-op if already resolved. `handedBack: false` when it was
    /// already answered elsewhere (no Claude dialog is left open in the terminal).
    public func resolvePermission(id: UUID, decision: PermissionDecision, handedBack: Bool = true) {
        permissionTimeouts.removeValue(forKey: id)?.cancel()
        let responder = permissionResponders.removeValue(forKey: id)
        let request = permission(id: id)
        pendingPermissions.removeAll { $0.id == id }
        // Handed back to the terminal (timeout, "Open session", "Answer in terminal", the hook
        // disconnecting): Claude's own dialog may be up there now.
        if handedBack, let request, responder != nil, case .ask = decision {
            noteHandedBack(sessionId: request.sessionId, requestAt: request.receivedAt)
        }
        responder?(decision)
        recomputeMode()
    }

    private func noteHandedBack(sessionId: String, requestAt: Date) {
        var g = terminalDialogs
        g.handedBack(sessionId: sessionId, requestAt: requestAt, status: session(id: sessionId)?.status)
        terminalDialogs = g
    }

    /// "Open session": answer "ask" (Claude shows its terminal prompt) and focus the terminal.
    public func openPermissionInTerminal(id: UUID) {
        let sid = permission(id: id)?.sessionId
        resolvePermission(id: id, decision: .ask)
        if let sid { focusSession(id: sid) }
    }

    /// Answer every pending request with "ask" (call on app termination).
    public func cancelAllPermissions() {
        for p in pendingPermissions { resolvePermission(id: p.id, decision: .ask) }
    }

    public func focusSession(id: String, now: Date = Date()) {
        markSeen(sessionId: id)
        if terminalDialogs.isOpen(id) {
            var g = terminalDialogs
            g.focused(sessionId: id, at: now)
            terminalDialogs = g
        }
        guard let s = session(id: id), let terminal else { return }
        // Host-aware: Claude Desktop sessions activate Claude Desktop instead of an editor.
        Task { _ = await terminal.show(session: s) }
    }

    /// Returns true if the attempt started. Only the terminal can confirm delivery.
    @discardableResult
    public func sendReply(sessionId: String, text: String, completion: @escaping (Bool) -> Void = { _ in }) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, canQuickReply(sessionId), let s = session(id: sessionId), let terminal else { return false }
        let draft = replyDraft(for: sessionId)
        let finishedAt = lastFinishedAt[sessionId]
        draft.isSending = true
        Task {
            let sent = await terminal.send(session: s, text: trimmed)
            if sent && draft.text == text { draft.text = "" }
            draft.isSending = false
            // A later completion or a newly opened session must keep its own badge.
            if sent, isCurrentDraft(draft, for: sessionId), lastFinishedAt[sessionId] == finishedAt {
                markSeen(sessionId: sessionId)
                dismissFinished(sessionId: sessionId)
            }
            completion(sent)
        }
        return true
    }

    public func dismissFinished(sessionId: String? = nil) {
        events.removeAll {
            if case .sessionFinished(let sid) = $0.kind { return sessionId == nil || sid == sessionId }
            return false
        }
        recomputeMode()
    }

    // MARK: UI actions — unseen / away

    /// The user looked at this session (focus, reply, row hover, "open" in the away summary).
    public func markSeen(sessionId: String) {
        markSeenInternal(sessionId)
        recomputeMode()
    }

    /// "mark all seen" in the panel header.
    public func markAllSeen() {
        for id in Array(unseenFinishedAt.keys) { markSeenInternal(id) }
        recomputeMode()
    }

    private func markSeenInternal(_ sessionId: String) {
        if unseenFinishedAt[sessionId] != nil { unseenFinishedAt[sessionId] = nil }
        if let a = awaySummary, a.items.contains(where: { $0.sessionId == sessionId }) {
            awaySummary = a.removing(sessionId: sessionId)
        }
    }

    /// Away detection (app layer) says the user left at `since` (lock / sleep / idle; idle is
    /// back-dated to the last input). Finished drop-downs are held until they return.
    public func setAway(since: Date = Date()) {
        guard awaySince == nil else { return }
        awaySince = since
    }

    /// The user is back (unlock / wake / first input after idle): show one "While you were away"
    /// summary if anything finished or asked for permission meanwhile.
    public func setReturned(now: Date = Date()) {
        guard let since = awaySince else { return }
        awaySince = nil
        let live = Set(sessions.map(\.sessionId))
        let resets = Array(awayResets.values)
        awayResets = [:]
        if let s = AwaySummary.build(awaySince: since, returnedAt: now, unseen: unseenItems,
                                     asked: lastAskedAt, liveSessionIds: live, resets: resets) {
            awaySummary = awaySummary.map { $0.merged(with: s) } ?? s
        }
        recomputeMode()
    }

    public func dismissAwaySummary() {
        guard awaySummary != nil else { return }
        awaySummary = nil
        recomputeMode()
    }

    /// "open ↗" in the summary: focus the session (marks it seen, removing its item).
    public func openAwayItem(sessionId: String) {
        if sessionId.hasPrefix("usage-reset:") {   // reset row: show the usage bars in the panel
            awaySummary = nil
            expand()
            return
        }
        focusSession(id: sessionId)
        if let a = awaySummary { awaySummary = a.removing(sessionId: sessionId) }
        recomputeMode()
    }

    // MARK: UI actions — reply reader

    /// Open the session's reply reader (marks it seen; drops its finished drop-down).
    public func openReader(sessionId: String) {
        guard session(id: sessionId) != nil else { return }
        markSeenInternal(sessionId)
        events.removeAll { $0.kind == .sessionFinished(sessionId: sessionId) }
        readerSessionId = sessionId
        recomputeMode()
    }

    /// ✕ / esc / click outside: close the reader and the panel.
    public func closeReader() {
        guard readerSessionId != nil else { return }
        readerSessionId = nil
        isPinnedExpanded = false
        isHovering = false
        releaseHeldFinished()
        recomputeMode()
    }

    /// "‹ Sessions" / overscroll at the top: back to the (pinned) session list.
    public func readerBack() {
        readerSessionId = nil
        isPinnedExpanded = true
        recomputeMode()
    }

    /// Auto-dismiss of the usage-reset drop-down; paused while the pointer is over it.
    private func startUsageResetExpiry(after seconds: TimeInterval) {
        usageResetExpiry?.cancel()
        usageResetExpiry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.dismissUsageReset()
        }
    }

    public func dismissUsageReset() {
        usageResetExpiry?.cancel()
        usageReset = nil
        recomputeMode()
    }

    /// "Got it" / timed out: acknowledge the shown window's current level.
    public func dismissNearLimit() {
        nearLimitExpiry?.cancel()
        nearLimitExpiry = nil
        if let w = dueWindow, let l = NearLimitRule.level(w.percent) {
            nearLimitAcked[w.label] = max(nearLimitAcked[w.label] ?? -1, l)
        }
        recomputeMode()
    }

    private func startNearLimitExpiry(after seconds: TimeInterval) {
        nearLimitExpiry?.cancel()
        nearLimitExpiry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.dismissNearLimit()
        }
    }

    public func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        // Hovering keeps the usage-reset drop-down (like the near-limit banner); leaving gives it
        // a few more seconds.
        if mode == .usageReset {
            if hovering { usageResetExpiry?.cancel(); usageResetExpiry = nil }
            else { startUsageResetExpiry(after: UsageResetRule.afterHoverLifetime) }
        }
        if mode == .nearLimit {
            if hovering { nearLimitExpiry?.cancel(); nearLimitExpiry = nil }
            else { startNearLimitExpiry(after: NearLimitRule.afterHoverLifetime) }
        }
        if !hovering { releaseHeldFinished() }
        recomputeMode()
    }

    /// The pointer left: finished drop-downs that ran out of time meanwhile get a few more seconds.
    private func releaseHeldFinished() {
        guard !heldFinishedEvents.isEmpty else { return }
        let held = heldFinishedEvents
        heldFinishedEvents = []
        for id in held where events.contains(where: { $0.id == id }) {
            scheduleExpiry(id, after: NotchConstants.finishedAfterHoverLifetime)
        }
    }

    public func expand() { isPinnedExpanded = true; recomputeMode() }
    public func collapse() {
        isPinnedExpanded = false; isHovering = false; readerSessionId = nil
        releaseHeldFinished()
        recomputeMode()
    }
    public func toggleExpanded() { isPinnedExpanded ? collapse() : expand() }

    // MARK: Mode

    /// Priority: permission > reader > away summary > finished > usage reset > pinned expanded >
    /// nearLimit > hover expanded > collapsed. Hover never replaces the near-limit banner or the
    /// usage-reset drop-down: reaching for their buttons would open the panel under the pointer
    /// (clicking them still does). A pinned panel hides the usage-reset drop-down (it comes back
    /// when the panel closes, if it hasn't expired).
    public func recomputeMode() {
        let newMode: IslandMode
        if let p = pendingPermissions.first {
            newMode = .permission(requestId: p.id)
        } else if let rid = readerSessionId {
            newMode = .reader(sessionId: rid)
        } else if awaySummary != nil {
            newMode = .awaySummary
        } else if let sid = latestFinishedSessionId {
            newMode = .finished(sessionId: sid)
        } else if usageReset != nil && !isPinnedExpanded {
            newMode = .usageReset
        } else if isPinnedExpanded {
            newMode = .expanded
        } else if nearLimitDue {
            newMode = .nearLimit
        } else if isHovering {
            newMode = .expanded
        } else {
            newMode = .collapsed
        }
        // Freeze the panel's highlighted rows while it is open.
        if newMode == .expanded && mode != .expanded {
            panelHighlight = Set(unseenFinishedAt.keys)
        } else if newMode != .expanded && panelHighlight != nil {
            panelHighlight = nil
        }
        // The usage-reset drop-down's lifetime runs only while it is on screen (it may wait
        // behind a finished / permission drop-down).
        // Same for the near-limit banner.
        if newMode == .nearLimit && nearLimitExpiry == nil {
            if !isHovering { startNearLimitExpiry(after: NearLimitRule.lifetime) }
        } else if newMode != .nearLimit && mode == .nearLimit {
            nearLimitExpiry?.cancel()
            nearLimitExpiry = nil
        }
        if newMode == .usageReset && mode != .usageReset {
            if !isHovering { startUsageResetExpiry(after: UsageResetRule.lifetime) }
        } else if newMode != .usageReset && mode == .usageReset {
            usageResetExpiry?.cancel()
            usageResetExpiry = nil
        }
        if newMode != mode { mode = newMode }
    }

    // MARK: Events

    private func addEvent(_ kind: TransientEvent.Kind, lifetime: TimeInterval) {
        let e = TransientEvent(kind: kind, lifetime: lifetime)
        events.append(e)
        scheduleExpiry(e.id, after: lifetime)
    }

    private func scheduleExpiry(_ id: UUID, after lifetime: TimeInterval) {
        eventExpiry[id]?.cancel()
        eventExpiry[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(lifetime * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.eventExpiry.removeValue(forKey: id)
            if self.isHovering, let e = self.events.first(where: { $0.id == id }),
               case .sessionFinished = e.kind {
                self.heldFinishedEvents.insert(id)   // expires once the pointer leaves
                return
            }
            self.events.removeAll { $0.id == id }
            self.recomputeMode()
        }
    }
}

import AppKit
import ApplicationServices
import OSLog

private let log = Logger(subsystem: "com.notchhub.app", category: "ai-chats")

/// An AI chat site NotchHub watches in browser tabs.
struct AIChatSite: Sendable {
    let name: String
    /// Substrings of the tab URL that mean "this tab is this chat".
    let urlPatterns: [String]

    static let all: [AIChatSite] = [
        AIChatSite(name: "ChatGPT", urlPatterns: ["chatgpt.com", "chat.openai.com"]),
        AIChatSite(name: "Claude", urlPatterns: ["claude.ai"]),
        AIChatSite(name: "Gemini", urlPatterns: ["gemini.google.com"]),
        AIChatSite(name: "AI Studio", urlPatterns: ["aistudio.google.com"]),
        AIChatSite(name: "Perplexity", urlPatterns: ["perplexity.ai"]),
        AIChatSite(name: "Grok", urlPatterns: ["grok.com", "x.com/i/grok"]),
        AIChatSite(name: "Copilot", urlPatterns: ["copilot.microsoft.com", "m365.cloud.microsoft/chat"]),
        AIChatSite(name: "DeepSeek", urlPatterns: ["chat.deepseek.com"]),
        AIChatSite(name: "Le Chat", urlPatterns: ["chat.mistral.ai"]),
        AIChatSite(name: "Meta AI", urlPatterns: ["meta.ai"]),
        AIChatSite(name: "Poe", urlPatterns: ["poe.com"]),
        AIChatSite(name: "Qwen", urlPatterns: ["chat.qwen.ai"]),
        AIChatSite(name: "Kimi", urlPatterns: ["kimi.com"]),
        AIChatSite(name: "HuggingChat", urlPatterns: ["huggingface.co/chat"]),
        AIChatSite(name: "T3 Chat", urlPatterns: ["t3.chat"]),
    ] + testSites

    #if DEBUG
    /// A local page for trying this out (Tools/ai-chat-test.html, served on localhost).
    private static let testSites = [AIChatSite(name: "Test Chat", urlPatterns: ["localhost"])]
    #else
    private static let testSites: [AIChatSite] = []
    #endif

    /// Matches the host ("claude.ai" also matches "www.claude.ai") and, for patterns with a
    /// path, the start of the path.
    static func matching(_ url: String) -> AIChatSite? {
        guard let components = URLComponents(string: url), let host = components.host?.lowercased() else { return nil }
        let path = components.path
        return all.first { site in
            site.urlPatterns.contains { pattern in
                let parts = pattern.split(separator: "/", maxSplits: 1).map(String.init)
                let patternHost = parts[0]
                guard host == patternHost || host.hasSuffix("." + patternHost) else { return false }
                return parts.count == 1 || path.hasPrefix("/" + parts[1])
            }
        }
    }
}

/// An AI chat Mac app NotchHub watches through Accessibility.
struct AIChatApp: Sendable {
    let name: String
    let bundleIdentifier: String

    static let all: [AIChatApp] = [
        AIChatApp(name: "ChatGPT", bundleIdentifier: "com.openai.chat"),
        AIChatApp(name: "Claude", bundleIdentifier: "com.anthropic.claudefordesktop"),
        AIChatApp(name: "Perplexity", bundleIdentifier: "ai.perplexity.mac"),
        AIChatApp(name: "Copilot", bundleIdentifier: "com.microsoft.copilot-mac"),
    ]
}

/// Notices when an AI chatbot finishes answering (ChatGPT, Claude, Gemini and others, in a
/// browser tab or their Mac app) and you aren't looking at it.
///
/// While a chatbot is writing, its page or app shows a "Stop" button; when that button goes
/// away, the answer is done. Browser tabs are read with a tiny page script over AppleScript
/// (it needs the browser's "Allow JavaScript from Apple Events" option); Mac apps are read
/// through Accessibility. Nothing is read from the conversation except the tab's title.
@MainActor
final class AIChatWatcher {
    /// Called when a chat finishes while you're not looking at it.
    var onFinished: ((AIAlert) -> Void)?

    /// One chat (a browser tab or an app) as seen by one scan.
    private struct Observation: Sendable {
        var key: String
        var source: String
        var isGenerating: Bool
        var isVisible: Bool
        var title: String?
        var appBundleID: String
        var browser: MediaPlayer?
        var tab: BrowserTab?
    }

    private let runner = AppleScriptRunner()
    private let accessibilityQueue = DispatchQueue(label: "com.notchhub.ai-chats.ax", qos: .utility)
    private var timer: Timer?
    private var isScanning = false
    /// Last scan's chats that were writing, by key.
    private var generating: [String: Observation] = [:]
    /// When each app was last in front.
    private var lastInFront: [String: Date] = [:]
    private var scanCount = 0
    private var loggedFailures: Set<String> = []
    private let interval: TimeInterval = 2

    static let browsers: [MediaPlayer] = [.chrome, .safari, .arc, .brave, .edge]

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.5
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let settings = AppSettings.shared
        guard settings.aiAlerts, settings.aiChatAlerts else {
            generating.removeAll()
            return
        }
        guard !isScanning else { return }
        isScanning = true
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        Task {
            let (seen, failed) = await scan(frontmost: frontmost)
            update(with: seen, unreadable: failed)
            isScanning = false
        }
    }

    // MARK: - State

    /// `unreadable`: browsers or apps whose scan failed; their chats keep their last state.
    private func update(with observations: [Observation], unreadable: Set<String>) {
        let current = Dictionary(observations.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for (key, before) in generating {
            if unreadable.contains(before.appBundleID) { continue }
            // A tab that closed or left the site isn't "done".
            guard let now = current[key] else { continue }
            if !now.isGenerating, !now.isVisible {
                let alert = AIAlert(
                    source: now.source, kind: .done, message: "Finished responding",
                    project: now.title, appBundleID: now.appBundleID,
                    browser: now.browser, tab: now.tab
                )
                log.info("\(now.source, privacy: .public) finished in \(now.appBundleID, privacy: .public)")
                onFinished?(alert)
            }
        }
        var next = generating.filter { unreadable.contains($0.value.appBundleID) }
        for observation in observations where observation.isGenerating {
            if generating[observation.key] == nil {
                log.info("\(observation.source, privacy: .public) started answering in \(observation.appBundleID, privacy: .public)")
            }
            next[observation.key] = observation
        }
        generating = next
    }

    // MARK: - Scanning

    private func scan(frontmost: String?) async -> ([Observation], Set<String>) {
        var observations: [Observation] = []
        var failed: Set<String> = []

        for browser in Self.browsers where browser.isRunning {
            switch await runner.run(Self.scanScript(for: browser)) {
            case let .success(output, _):
                observations += Self.parse(output, browser: browser, frontmost: frontmost)
            case let .failure(code, message):
                failed.insert(browser.bundleIdentifier)
                // Once per browser and error, not every two seconds (e.g. Automation turned off).
                if code != AppleScriptRunner.appNotRunningError,
                   loggedFailures.insert("\(browser.bundleIdentifier)|\(code)").inserted {
                    log.error("AI chat scan of \(browser.displayName, privacy: .public) failed: \(code) \(message, privacy: .public)")
                }
            }
        }

        // An answer starts right after you send a message, so an app is only searched while
        // it's in front, for a little while after, and while it's answering.
        // Idle apps are searched every other scan, to keep the cost down.
        if let frontmost { lastInFront[frontmost] = Date() }
        scanCount += 1
        let apps = AIChatApp.all.compactMap { app -> (AIChatApp, pid_t)? in
            let recentlyInFront = lastInFront[app.bundleIdentifier].map { Date().timeIntervalSince($0) < 10 } ?? false
            let isAnswering = generating[app.bundleIdentifier] != nil
            guard isAnswering || (recentlyInFront && scanCount % 2 == 0) else { return nil }
            return NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleIdentifier)
                .first.map { (app, $0.processIdentifier) }
        }
        if !apps.isEmpty, AXIsProcessTrusted() {
            let reader = appReader
            let results = await withCheckedContinuation { continuation in
                accessibilityQueue.async {
                    continuation.resume(returning: apps.map { app, pid in (app, reader.isGenerating(pid: pid)) })
                }
            }
            for (app, isGenerating) in results {
                guard let isGenerating else {
                    failed.insert(app.bundleIdentifier)
                    continue
                }
                observations.append(Observation(
                    key: app.bundleIdentifier, source: app.name, isGenerating: isGenerating,
                    isVisible: frontmost == app.bundleIdentifier, title: nil,
                    appBundleID: app.bundleIdentifier
                ))
            }
        }
        return (observations, failed)
    }

    // MARK: - Browser tabs

    /// True while the page shows a visible "Stop" button (ChatGPT's "Stop streaming", Claude's
    /// and Gemini's "Stop response", …), ignoring read-aloud, voice and recording buttons.
    static let generatingJS = """
        (function(){var bs=document.querySelectorAll('button,[role=button]');\
        for(var i=0;i<bs.length;i++){var b=bs[i];\
        var l=((b.getAttribute('aria-label')||'')+' '+(b.getAttribute('title')||'')+' '+(b.getAttribute('data-testid')||'')).toLowerCase();\
        if(!/(^|[^a-z])stop([^a-z]|$)/.test(l)){continue;}\
        if(/read|speak|voice|audio|listen|record|dictat|video|share|timer/.test(l)){continue;}\
        if(b.disabled||b.getClientRects().length===0){continue;}\
        return '1';}return '0';})()
        """

    static func scanScript(for browser: MediaPlayer) -> String {
        let isSafari = browser == .safari
        let titleProperty = isSafari ? "name" : "title"
        let runJS = isSafari
            ? "do JavaScript \(literal(generatingJS)) in theTab"
            : "execute theTab javascript \(literal(generatingJS))"
        let activeIndex = isSafari ? "index of current tab of theWindow" : "active tab index of theWindow"
        let patterns = AIChatSite.all.flatMap(\.urlPatterns)
        let urlCondition = patterns.map { "tabURL contains \(literal($0))" }.joined(separator: " or ")
        return """
            tell application id "\(browser.bundleIdentifier)"
                set sepChar to character id 30
                set recChar to character id 31
                set collected to ""
                set windowOrder to 0
                repeat with theWindow in windows
                    try
                        set windowOrder to windowOrder + 1
                        set windowIdent to id of theWindow
                        set activeNumber to 0
                        try
                            set activeNumber to \(activeIndex)
                        end try
                        set urlList to URL of tabs of theWindow
                        repeat with tabNumber from 1 to count of urlList
                            set tabURL to item tabNumber of urlList
                            if tabURL is not missing value and (\(urlCondition)) then
                                set theTab to tab tabNumber of theWindow
                                set pageInfo to ""
                                try
                                    set pageInfo to \(runJS)
                                on error
                                    set pageInfo to "ERR"
                                end try
                                if pageInfo is missing value then set pageInfo to ""
                                set tabTitle to \(titleProperty) of theTab
                                if tabTitle is missing value then set tabTitle to ""
                                set isActive to "0"
                                if tabNumber = activeNumber then set isActive to "1"
                                set collected to collected & (windowIdent as string) & sepChar & (tabNumber as string) & sepChar & tabURL & sepChar & tabTitle & sepChar & pageInfo & sepChar & isActive & sepChar & (windowOrder as string) & recChar
                            end if
                        end repeat
                    end try
                end repeat
                return collected
            end tell
            """
    }

    private static func parse(_ output: String?, browser: MediaPlayer, frontmost: String?) -> [Observation] {
        guard let output, !output.isEmpty else { return [] }
        let browserInFront = frontmost == browser.bundleIdentifier
        return output.split(separator: Character(UnicodeScalar(31))).compactMap { record in
            let fields = record.split(separator: Character(UnicodeScalar(30)), omittingEmptySubsequences: false)
                .map(String.init)
            guard fields.count >= 7, let windowID = Int(fields[0]), let tabIndex = Int(fields[1]),
                  let site = AIChatSite.matching(fields[2])
            else { return nil }
            // "ERR": the browser's "Allow JavaScript from Apple Events" is off.
            let isGenerating = fields[4] == "1"
            let isVisible = browserInFront && fields[5] == "1" && fields[6] == "1"
            return Observation(
                key: "\(browser.bundleIdentifier)|\(windowID)|\(tabIndex)|\(site.name)",
                source: site.name, isGenerating: isGenerating, isVisible: isVisible,
                title: chatTitle(fields[3], site: site), appBundleID: browser.bundleIdentifier,
                browser: browser, tab: BrowserTab(windowID: windowID, tabIndex: tabIndex)
            )
        }
    }

    /// "Trip ideas - Claude" → "Trip ideas"; "ChatGPT" or "New chat" → nil.
    static func chatTitle(_ title: String, site: AIChatSite) -> String? {
        var result = title.trimmingCharacters(in: .whitespaces)
        if let range = result.range(of: #"^\(\d+\)\s*"#, options: .regularExpression) {
            result.removeSubrange(range)
        }
        let names = [site.name, "Google Gemini", "Google AI Studio", "Microsoft Copilot", "Grok"]
        for name in names {
            for separator in [" - ", " | ", " – ", " — ", " • "] {
                if result.hasSuffix(separator + name) { result.removeLast((separator + name).count) }
                if result.hasPrefix(name + separator) { result.removeFirst((name + separator).count) }
            }
        }
        result = result.trimmingCharacters(in: .whitespaces)
        let generic = Set(names.map { $0.lowercased() } + ["new chat", "new conversation", "home", ""])
        return generic.contains(result.lowercased()) ? nil : result
    }

    private static func literal(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // MARK: - Mac apps

    /// Reads Mac chat apps through Accessibility. Only used on `accessibilityQueue`.
    private let appReader = AppStopButtonReader()

}

/// Finds a chat app's "Stop" button through Accessibility. Not thread-safe: use from one queue.
private final class AppStopButtonReader: @unchecked Sendable {
    /// The Stop button found last time, per process: while it's still there and still says
    /// Stop, the app is writing, without walking the whole window again.
    private var lastButton: [pid_t: AXUIElement] = [:]

    private static let attributes = [
        kAXRoleAttribute, kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute,
        kAXIdentifierAttribute, kAXChildrenAttribute, kAXPositionAttribute, kAXSizeAttribute,
    ] as CFArray

    /// Whether the app's windows show a Stop button, or nil if that couldn't be told.
    func isGenerating(pid: pid_t) -> Bool? {
        if let button = lastButton[pid], Self.isStopButton(Self.values(of: button)) { return true }
        lastButton[pid] = nil

        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        // Electron apps (Claude) only build their accessibility tree when asked; others ignore it.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        // The window you're using (where you just sent a message); a Stop button found there
        // is then followed on its own, even after you switch windows.
        var windowValue: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &windowValue)
        if result == .noValue { return false } // no windows open
        guard result == .success, let windowValue, CFGetTypeID(windowValue) == AXUIElementGetTypeID() else { return nil }
        let windows = [windowValue as! AXUIElement]

        // Only what's on screen in each window is searched: a long chat's scrolled-away messages
        // are skipped whole. The composer, where the button lives, is near the end of the tree,
        // so children are visited last-first. A budget keeps this quick; running out of it
        // means "don't know", never "finished".
        let deadline = Date().addingTimeInterval(0.4)
        var visited = 0
        for window in windows {
            guard let windowValues = Self.values(of: window), let windowFrame = Self.frame(windowValues) else { continue }
            var stack = Self.children(windowValues)
            while let element = stack.popLast() {
                visited += 1
                if visited > 4000 || Date() > deadline {
                    log.debug("Accessibility scan of \(pid) gave up after \(visited) elements")
                    return nil
                }
                guard let values = Self.values(of: element) else { continue }
                if let frame = Self.frame(values), frame.width > 0, frame.height > 0,
                   !frame.intersects(windowFrame) { continue }
                if Self.isStopButton(values) {
                    lastButton[pid] = element
                    return true
                }
                stack.append(contentsOf: Self.children(values)) // the last child is popped first
            }
        }
        return false
    }

    private static func values(of element: AXUIElement) -> [Any]? {
        var valuesRef: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, attributes, [], &valuesRef) == .success,
              let values = valuesRef as? [Any], values.count == 8
        else { return nil }
        return values
    }

    private static func isStopButton(_ values: [Any]?) -> Bool {
        guard let values, (values[0] as? String) == kAXButtonRole else { return false }
        return AIChatWatcher.isStopLabel(label(values[1...4]))
    }

    private static func children(_ values: [Any]) -> [AXUIElement] {
        values[5] as? [AXUIElement] ?? []
    }

    private static func frame(_ values: [Any]) -> CGRect? {
        guard CFGetTypeID(values[6] as CFTypeRef) == AXValueGetTypeID(),
              CFGetTypeID(values[7] as CFTypeRef) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(values[6] as! AXValue, .cgPoint, &origin),
              AXValueGetValue(values[7] as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func label(_ values: ArraySlice<Any>) -> String {
        values.compactMap { $0 as? String }.joined(separator: " ").lowercased()
    }
}

extension AIChatWatcher {
    /// "Stop", "Stop generating", "Stop response", but not "Stop reading aloud" or "Stop recording".
    nonisolated static func isStopLabel(_ label: String) -> Bool {
        guard label.range(of: #"(^|[^a-z])stop([^a-z]|$)"#, options: .regularExpression) != nil else { return false }
        let excluded = ["read", "speak", "voice", "audio", "listen", "record", "dictat", "video", "share", "timer"]
        return !excluded.contains { label.contains($0) }
    }
}

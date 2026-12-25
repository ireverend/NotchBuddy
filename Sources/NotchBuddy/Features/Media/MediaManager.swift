import AppKit
import Darwin
import Foundation

struct NowPlayingInfo: Equatable, Sendable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var sourceName: String = ""
    var isPlaying: Bool = false

    var hasTrack: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Dynamic wrapper around MediaRemote.framework so the app builds cleanly with zero private headers
/// and degrades gracefully on macOS versions where MediaRemote access is restricted.
private final class MediaRemoteBridge: @unchecked Sendable {
    typealias GetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping (CFDictionary?) -> Void) -> Void
    typealias GetIsPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    typealias SendCommandFn = @convention(c) (UInt32, CFDictionary?) -> Bool

    private var handle: UnsafeMutableRawPointer?
    private var getNowPlayingInfoFn: GetNowPlayingInfoFn?
    private var getIsPlayingFn: GetIsPlayingFn?
    private var sendCommandFn: SendCommandFn?

    init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        guard let lib = dlopen(path, RTLD_LAZY) else { return }
        handle = lib

        if let sym = dlsym(lib, "MRMediaRemoteGetNowPlayingInfo") {
            getNowPlayingInfoFn = unsafeBitCast(sym, to: GetNowPlayingInfoFn.self)
        }
        if let sym = dlsym(lib, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") {
            getIsPlayingFn = unsafeBitCast(sym, to: GetIsPlayingFn.self)
        }
        if let sym = dlsym(lib, "MRMediaRemoteSendCommand") {
            sendCommandFn = unsafeBitCast(sym, to: SendCommandFn.self)
        }
    }

    deinit {
        if let handle {
            dlclose(handle)
        }
    }

    func fetchNowPlaying(queue: DispatchQueue, completion: @escaping @Sendable (NowPlayingInfo?) -> Void) {
        guard let getInfo = getNowPlayingInfoFn else {
            completion(nil)
            return
        }

        getInfo(queue) { [weak self] cfDict in
            guard let dict = cfDict as? [String: Any],
                  let title = dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String,
                  !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                completion(nil)
                return
            }

            let artist = (dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
            let album = (dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? ""
            let playbackRate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue

            if let getPlaying = self?.getIsPlayingFn {
                getPlaying(queue) { isPlaying in
                    let resolvedPlaying = isPlaying || ((playbackRate ?? 0) > 0.01)
                    completion(NowPlayingInfo(
                        title: title,
                        artist: artist,
                        album: album,
                        sourceName: "System",
                        isPlaying: resolvedPlaying
                    ))
                }
            } else {
                completion(NowPlayingInfo(
                    title: title,
                    artist: artist,
                    album: album,
                    sourceName: "System",
                    isPlaying: (playbackRate ?? 0) > 0.01
                ))
            }
        }
    }

    @discardableResult
    func sendCommand(_ command: UInt32) -> Bool {
        sendCommandFn?(command, nil) ?? false
    }
}

@MainActor
final class MediaManager: ObservableObject {
    @Published private(set) var nowPlaying = NowPlayingInfo()

    private let bridge = MediaRemoteBridge()
    private let queryQueue = DispatchQueue(label: "com.ireverend.notchbuddy.media", qos: .utility)
    private var pollTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var isExpanded = false
    private var isRefreshing = false

    // MediaRemote command IDs
    private let cmdTogglePlayPause: UInt32 = 2
    private let cmdNextTrack: UInt32 = 4
    private let cmdPreviousTrack: UInt32 = 5

    init() {
        registerDistributedNotifications()
    }

    deinit {
        pollTimer?.invalidate()
        let center = DistributedNotificationCenter.default()
        for obs in observers {
            center.removeObserver(obs)
        }
    }

    func setExpanded(_ expanded: Bool) {
        isExpanded = expanded
        if expanded {
            refreshNowPlaying()
            startActivePolling()
        } else {
            stopActivePolling()
        }
    }

    func togglePlayPause() {
        sendPlaybackAction(.playPause)
    }

    func nextTrack() {
        sendPlaybackAction(.next)
    }

    func previousTrack() {
        sendPlaybackAction(.previous)
    }

    private enum PlaybackAction {
        case playPause
        case next
        case previous
    }

    private func registerDistributedNotifications() {
        let center = DistributedNotificationCenter.default()

        let musicObs = center.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let userInfo = notification.userInfo
            let state = (userInfo?["Player State"] as? String) ?? ""
            let name = (userInfo?["Name"] as? String) ?? ""
            let artist = (userInfo?["Artist"] as? String) ?? ""
            let album = (userInfo?["Album"] as? String) ?? ""
            Task { @MainActor [weak self] in
                self?.applyPlayerNotification(
                    source: "Music",
                    state: state,
                    title: name,
                    artist: artist,
                    album: album
                )
            }
        }

        let spotifyObs = center.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let userInfo = notification.userInfo
            let state = (userInfo?["Player State"] as? String) ?? ""
            let name = (userInfo?["Name"] as? String) ?? ""
            let artist = (userInfo?["Artist"] as? String) ?? ""
            let album = (userInfo?["Album"] as? String) ?? ""
            Task { @MainActor [weak self] in
                self?.applyPlayerNotification(
                    source: "Spotify",
                    state: state,
                    title: name,
                    artist: artist,
                    album: album
                )
            }
        }

        observers = [musicObs, spotifyObs]
    }

    private func applyPlayerNotification(
        source: String,
        state: String,
        title: String,
        artist: String,
        album: String
    ) {
        if state.lowercased() == "stopped" {
            if nowPlaying.sourceName == source {
                nowPlaying = NowPlayingInfo()
            }
            return
        }

        nowPlaying = NowPlayingInfo(
            title: title,
            artist: artist,
            album: album,
            sourceName: source,
            isPlaying: state.lowercased() == "playing"
        )
    }

    private func startActivePolling() {
        guard pollTimer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNowPlaying()
            }
        }
        timer.tolerance = 0.5
        pollTimer = timer
    }

    private func stopActivePolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func refreshNowPlaying() {
        guard !isRefreshing else { return }
        isRefreshing = true

        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        )
        let currentSource = nowPlaying.sourceName
        let bridgeRef = bridge

        bridgeRef.fetchNowPlaying(queue: queryQueue) { [weak self] mrInfo in
            if let mrInfo, mrInfo.hasTrack {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isRefreshing = false
                    var merged = mrInfo
                    if !currentSource.isEmpty && currentSource != "System" {
                        merged.sourceName = currentSource
                    }
                    self.nowPlaying = merged
                }
                return
            }

            // Fallback: query running media apps via AppleScript on background queue (never launching closed apps)
            let fallback = Self.queryRunningAppsViaAppleScript(runningBundleIDs: runningBundleIDs)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isRefreshing = false
                if let fallback {
                    self.nowPlaying = fallback
                } else if !runningBundleIDs.contains("com.apple.Music")
                    && !runningBundleIDs.contains("com.spotify.client")
                    && self.nowPlaying.sourceName != "Browser" {
                    self.nowPlaying = NowPlayingInfo()
                }
            }
        }
    }

    private func sendPlaybackAction(_ action: PlaybackAction) {
        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        )
        let preferredSource = nowPlaying.sourceName
        let bridgeRef = bridge
        let mrCommand: UInt32 = {
            switch action {
            case .playPause: return cmdTogglePlayPause
            case .next: return cmdNextTrack
            case .previous: return cmdPreviousTrack
            }
        }()

        // Optimistic toggle for responsive UI feel
        if action == .playPause, nowPlaying.hasTrack {
            nowPlaying.isPlaying.toggle()
        }

        queryQueue.async { [weak self] in
            var handled = false

            if preferredSource == "Spotify" || (!runningBundleIDs.contains("com.apple.Music") && runningBundleIDs.contains("com.spotify.client")) {
                if runningBundleIDs.contains("com.spotify.client") {
                    handled = Self.runSpotifyCommand(action)
                }
            } else if preferredSource == "Music" || runningBundleIDs.contains("com.apple.Music") {
                if runningBundleIDs.contains("com.apple.Music") {
                    handled = Self.runMusicCommand(action)
                }
            }

            if !handled {
                handled = bridgeRef.sendCommand(mrCommand)
            }

            if !handled {
                Self.postHardwareMediaKey(action)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                Task { @MainActor [weak self] in
                    self?.refreshNowPlaying()
                }
            }
        }
    }

    private nonisolated static func queryRunningAppsViaAppleScript(runningBundleIDs: Set<String>) -> NowPlayingInfo? {
        if runningBundleIDs.contains("com.spotify.client") {
            let script = """
            tell application "Spotify"
                if player state is playing or player state is paused then
                    set st to (player state as string)
                    set nm to name of current track
                    set ar to artist of current track
                    set al to album of current track
                    return st & "|||" & nm & "|||" & ar & "|||" & al
                end if
            end tell
            """
            if let result = executeAppleScript(script), let parsed = parsePipeOutput(result, source: "Spotify") {
                return parsed
            }
        }

        if runningBundleIDs.contains("com.apple.Music") {
            let script = """
            tell application "Music"
                if player state is playing or player state is paused then
                    set st to (player state as string)
                    set nm to name of current track
                    set ar to artist of current track
                    set al to album of current track
                    return st & "|||" & nm & "|||" & ar & "|||" & al
                end if
            end tell
            """
            if let result = executeAppleScript(script), let parsed = parsePipeOutput(result, source: "Music") {
                return parsed
            }
        }

        if runningBundleIDs.contains("com.google.Chrome") {
            let script = """
            tell application "Google Chrome"
                if (count of windows) > 0 then
                    set t to title of active tab of front window
                    set u to URL of active tab of front window
                    return t & "|||" & u
                end if
            end tell
            """
            if let result = executeAppleScript(script),
               let parsed = parseBrowserTab(result, browserName: "Chrome") {
                return parsed
            }
        }

        if runningBundleIDs.contains("com.apple.Safari") {
            let script = """
            tell application "Safari"
                if (count of windows) > 0 then
                    set t to name of current tab of front window
                    set u to URL of current tab of front window
                    return t & "|||" & u
                end if
            end tell
            """
            if let result = executeAppleScript(script),
               let parsed = parseBrowserTab(result, browserName: "Safari") {
                return parsed
            }
        }

        return nil
    }

    private nonisolated static func parseBrowserTab(_ output: String, browserName: String) -> NowPlayingInfo? {
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 2 else { return nil }
        let rawTitle = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let url = parts[1].lowercased()
        guard !rawTitle.isEmpty else { return nil }

        let mediaHints: [(host: String, suffix: String, label: String)] = [
            ("youtube.com/watch", " - YouTube", "YouTube"),
            ("music.youtube.com", " - YouTube Music", "YT Music"),
            ("open.spotify.com", " | Spotify", "Spotify Web"),
            ("soundcloud.com", " by ", "SoundCloud"),
            ("music.apple.com", " - Apple Music", "Apple Music"),
            ("twitch.tv/", " - Twitch", "Twitch")
        ]

        for hint in mediaHints where url.contains(hint.host) {
            var cleaned = rawTitle
            if cleaned.hasSuffix(hint.suffix) {
                cleaned = String(cleaned.dropLast(hint.suffix.count))
            }
            return NowPlayingInfo(
                title: cleaned,
                artist: "\(hint.label) • \(browserName)",
                album: "",
                sourceName: "Browser",
                isPlaying: true
            )
        }
        return nil
    }

    private nonisolated static func parsePipeOutput(_ output: String, source: String) -> NowPlayingInfo? {
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 3 else { return nil }
        let state = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts.count > 3 ? parts[3].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        guard !title.isEmpty else { return nil }

        return NowPlayingInfo(
            title: title,
            artist: artist,
            album: album,
            sourceName: source,
            isPlaying: state == "playing"
        )
    }

    private nonisolated static func runSpotifyCommand(_ action: PlaybackAction) -> Bool {
        let verb: String
        switch action {
        case .playPause: verb = "playpause"
        case .next: verb = "next track"
        case .previous: verb = "previous track"
        }
        return executeAppleScript("tell application \"Spotify\" to \(verb)") != nil
    }

    private nonisolated static func runMusicCommand(_ action: PlaybackAction) -> Bool {
        let verb: String
        switch action {
        case .playPause: verb = "playpause"
        case .next: verb = "next track"
        case .previous: verb = "previous track"
        }
        return executeAppleScript("tell application \"Music\" to \(verb)") != nil
    }

    @discardableResult
    private nonisolated static func executeAppleScript(_ source: String) -> String? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var errorDict: NSDictionary?
        let descriptor = script.executeAndReturnError(&errorDict)
        if errorDict != nil {
            return nil
        }
        return descriptor.stringValue ?? ""
    }

    private nonisolated static func postHardwareMediaKey(_ action: PlaybackAction) {
        let keyCode: Int32
        switch action {
        case .playPause: keyCode = 16 // NX_KEYTYPE_PLAY
        case .next: keyCode = 17      // NX_KEYTYPE_NEXT
        case .previous: keyCode = 18  // NX_KEYTYPE_PREVIOUS
        }

        func send(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (down ? 0xa00 : 0xb00))
            guard let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { return }
            event.cgEvent?.post(tap: .cghidEventTap)
        }

        send(down: true)
        send(down: false)
    }
}

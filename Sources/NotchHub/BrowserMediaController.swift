import AppKit
import Foundation
import SwiftUI

struct MediaSiteBrand: Equatable {
    let displayName: String
    let sfSymbol: String
    let red: Double
    let green: Double
    let blue: Double

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    static func detect(from urlString: String) -> MediaSiteBrand {
        let lower = urlString.lowercased()
        let host = (URL(string: urlString)?.host ?? urlString).lowercased()

        if lower.hasPrefix("music://") || host.contains("music.apple.com") {
            return MediaSiteBrand(displayName: "APPLE MUSIC", sfSymbol: "music.note", red: 0.98, green: 0.18, blue: 0.36)
        }
        if lower.hasPrefix("spotify://") {
            return MediaSiteBrand(displayName: "SPOTIFY", sfSymbol: "music.note", red: 0.11, green: 0.73, blue: 0.33)
        }
        if host.contains("music.youtube.com") {
            return MediaSiteBrand(displayName: "YT MUSIC", sfSymbol: "music.note.circle.fill", red: 1.0, green: 0.18, blue: 0.33)
        }
        if host.contains("youtube.com") || host.contains("youtu.be") {
            return MediaSiteBrand(displayName: "YOUTUBE", sfSymbol: "play.rectangle.fill", red: 1.0, green: 0.12, blue: 0.12)
        }
        if host.contains("twitch.tv") {
            return MediaSiteBrand(displayName: "TWITCH", sfSymbol: "tv.fill", red: 0.57, green: 0.27, blue: 1.0)
        }
        if host.contains("soundcloud.com") {
            return MediaSiteBrand(displayName: "SOUNDCLOUD", sfSymbol: "cloud.fill", red: 1.0, green: 0.35, blue: 0.05)
        }
        if host.contains("spotify.com") {
            return MediaSiteBrand(displayName: "SPOTIFY", sfSymbol: "music.note", red: 0.11, green: 0.73, blue: 0.33)
        }
        if host.contains("netflix.com") {
            return MediaSiteBrand(displayName: "NETFLIX", sfSymbol: "film.fill", red: 0.90, green: 0.04, blue: 0.08)
        }
        if host.contains("quran.com") || host.contains("mp3quran") || host.contains("tanzil") {
            return MediaSiteBrand(displayName: "QURAN", sfSymbol: "book.closed.fill", red: 0.16, green: 0.80, blue: 0.58)
        }
        if host.contains("vimeo.com") {
            return MediaSiteBrand(displayName: "VIMEO", sfSymbol: "play.circle.fill", red: 0.10, green: 0.72, blue: 0.92)
        }
        if host.contains("dailymotion.com") {
            return MediaSiteBrand(displayName: "DAILYMOTION", sfSymbol: "play.tv.fill", red: 0.10, green: 0.52, blue: 0.96)
        }

        // Generic clean domain label (e.g. "www.franceinter.fr" -> "FRANCEINTER")
        let cleaned = host
            .replacingOccurrences(of: "www.", with: "")
            .split(separator: ".")
            .first
            .map { String($0).uppercased() } ?? "WEB"

        return MediaSiteBrand(displayName: cleaned.isEmpty ? "WEB" : cleaned, sfSymbol: "globe", red: 0.30, green: 0.64, blue: 1.0)
    }
}

struct BrowserMediaInfo: Equatable {
    let browserName: String
    let bundleID: String
    let tabTitle: String
    let tabURL: String
    let isPlaying: Bool
    let isMuted: Bool
    let isLooping: Bool
    let currentTime: Double
    let duration: Double
    let windowIndex: Int
    let tabIndex: Int

    init(
        browserName: String,
        bundleID: String,
        tabTitle: String,
        tabURL: String,
        isPlaying: Bool,
        isMuted: Bool,
        isLooping: Bool,
        currentTime: Double,
        duration: Double,
        windowIndex: Int = 1,
        tabIndex: Int = 1
    ) {
        self.browserName = browserName
        self.bundleID = bundleID
        self.tabTitle = tabTitle
        self.tabURL = tabURL
        self.isPlaying = isPlaying
        self.isMuted = isMuted
        self.isLooping = isLooping
        self.currentTime = currentTime
        self.duration = duration
        self.windowIndex = windowIndex
        self.tabIndex = tabIndex
    }

    var siteBrand: MediaSiteBrand {
        MediaSiteBrand.detect(from: tabURL)
    }

    var progress: Double {
        guard duration > 0, duration.isFinite, currentTime.isFinite else { return 0 }
        return max(0, min(1, currentTime / duration))
    }
}

struct PlaylistTrackItem: Identifiable, Equatable {
    let id: Int
    let index: Int
    let title: String
    let isCurrent: Bool
}

enum BrowserControlAction {
    case previousTrack
    case nextTrack
    case togglePlayPause
    case seekBackward
    case seekForward
    case seekToFraction(Double)
    case playPlaylistIndex(Int)
    case toggleLoop
    case toggleMute
    case focusBrowser
}

/// Controls media playback strictly inside web browsers (Safari, Chrome, Arc, Brave, Edge) — ignores Apple Music / Spotify.
final class BrowserMediaController {
    struct SupportedBrowser {
        let name: String
        let bundleID: String
        let isChromium: Bool
    }

    private let supportedBrowsers: [SupportedBrowser] = [
        SupportedBrowser(name: "Safari", bundleID: "com.apple.Safari", isChromium: false),
        SupportedBrowser(name: "Google Chrome", bundleID: "com.google.Chrome", isChromium: true),
        SupportedBrowser(name: "Brave Browser", bundleID: "com.brave.Browser", isChromium: true),
        SupportedBrowser(name: "Arc", bundleID: "company.thebrowser.Browser", isChromium: true),
        SupportedBrowser(name: "Microsoft Edge", bundleID: "com.microsoft.edgemac", isChromium: true)
    ]

    func fetchActiveBrowserMedia() -> BrowserMediaInfo? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var fallbackInfo: BrowserMediaInfo?

        for browser in supportedBrowsers where running.contains(browser.bundleID) {
            if let info = queryBrowser(browser) {
                if info.isPlaying {
                    return info
                }
                if fallbackInfo == nil {
                    fallbackInfo = info
                }
            }
        }

        // Native Spotify & Apple Music support
        if running.contains("com.spotify.client"), let sp = querySpotify() {
            if sp.isPlaying { return sp }
            if fallbackInfo == nil { fallbackInfo = sp }
        }
        if running.contains("com.apple.Music"), let am = queryAppleMusic() {
            if am.isPlaying { return am }
            if fallbackInfo == nil { fallbackInfo = am }
        }
        return fallbackInfo
    }

    private func querySpotify() -> BrowserMediaInfo? {
        let script = """
        tell application "Spotify"
            if player state is stopped then return ""
            set st to (player state is playing)
            set nm to name of current track
            set ar to artist of current track
            set pos to player position
            set dur to (duration of current track) / 1000.0
            return (st as string) & "|||" & nm & " — " & ar & "|||" & (pos as string) & "|||" & (dur as string)
        end tell
        """
        guard let out = runAppleScript(script), !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 4 else { return nil }
        let playing = parts[0].trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let cur = Double(parts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        return BrowserMediaInfo(
            browserName: "Spotify",
            bundleID: "com.spotify.client",
            tabTitle: title,
            tabURL: "spotify://app",
            isPlaying: playing,
            isMuted: false,
            isLooping: false,
            currentTime: cur,
            duration: dur
        )
    }

    private func queryAppleMusic() -> BrowserMediaInfo? {
        let script = """
        tell application "Music"
            if player state is stopped then return ""
            set st to (player state is playing)
            set nm to name of current track
            set ar to artist of current track
            set pos to player position
            set dur to duration of current track
            return (st as string) & "|||" & nm & " — " & ar & "|||" & (pos as string) & "|||" & (dur as string)
        end tell
        """
        guard let out = runAppleScript(script), !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 4 else { return nil }
        let playing = parts[0].trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let cur = Double(parts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        return BrowserMediaInfo(
            browserName: "Apple Music",
            bundleID: "com.apple.Music",
            tabTitle: title,
            tabURL: "music://app",
            isPlaying: playing,
            isMuted: false,
            isLooping: false,
            currentTime: cur,
            duration: dur
        )
    }

    func perform(_ action: BrowserControlAction, on info: BrowserMediaInfo) {
        if case .focusBrowser = action {
            if info.bundleID == "com.apple.Safari" {
                _ = runAppleScript("""
                tell application "Safari"
                    activate
                    if (count of windows) >= \(info.windowIndex) then
                        set w to window \(info.windowIndex)
                        if (count of tabs of w) >= \(info.tabIndex) then
                            set current tab of w to tab \(info.tabIndex) of w
                        end if
                        set index of w to 1
                    end if
                end tell
                """)
            } else if info.bundleID != "com.spotify.client" && info.bundleID != "com.apple.Music" {
                _ = runAppleScript("""
                tell application "\(info.browserName)"
                    activate
                    if (count of windows) >= \(info.windowIndex) then
                        set w to window \(info.windowIndex)
                        if (count of tabs of w) >= \(info.tabIndex) then
                            set active tab index of w to \(info.tabIndex)
                        end if
                        set index of w to 1
                    end if
                end tell
                """)
            } else if let app = NSRunningApplication.runningApplications(withBundleIdentifier: info.bundleID).first {
                app.activate()
            }
            return
        }

        if info.bundleID == "com.spotify.client" || info.bundleID == "com.apple.Music" {
            let appName = info.bundleID == "com.spotify.client" ? "Spotify" : "Music"
            switch action {
            case .togglePlayPause:
                _ = runAppleScript("tell application \"\(appName)\" to playpause")
            case .nextTrack:
                _ = runAppleScript("tell application \"\(appName)\" to next track")
            case .previousTrack:
                _ = runAppleScript("tell application \"\(appName)\" to previous track")
            case .seekBackward:
                let target = max(0, info.currentTime - 10)
                _ = runAppleScript("tell application \"\(appName)\" to set player position to \(target)")
            case .seekForward:
                let target = min(info.duration, info.currentTime + 10)
                _ = runAppleScript("tell application \"\(appName)\" to set player position to \(target)")
            case .seekToFraction(let f):
                let target = max(0, min(info.duration, info.duration * f))
                _ = runAppleScript("tell application \"\(appName)\" to set player position to \(target)")
            default:
                break
            }
            return
        }

        let js: String
        switch action {
        case .previousTrack:
            js = """
            (function(){
                var selectors = [
                    'a.ytp-prev-button',
                    'button.previous-button',
                    'button[aria-label*="Previous"]',
                    'button[aria-label*="Précédent"]',
                    '.skipControl__previous',
                    'button[data-testid="control-button-skip-back"]'
                ];
                for (var i = 0; i < selectors.length; i++) {
                    var btn = document.querySelector(selectors[i]);
                    if (btn && !btn.disabled && btn.getAttribute('aria-disabled') !== 'true') {
                        if (btn.tagName === 'A' && !btn.getAttribute('href')) continue;
                        btn.click();
                        return 'ok';
                    }
                }
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target && target.currentTime > 3) { target.currentTime = 0; return 'restart'; }
                window.history.back();
                return 'back';
            })();
            """
        case .nextTrack:
            js = """
            (function(){
                var selectors = [
                    'a.ytp-next-button',
                    'button.next-button',
                    'button[aria-label*="Next"]',
                    'button[aria-label*="Suivant"]',
                    '.skipControl__next',
                    'button[data-testid="control-button-skip-forward"]'
                ];
                for (var i = 0; i < selectors.length; i++) {
                    var btn = document.querySelector(selectors[i]);
                    if (btn && !btn.disabled && btn.getAttribute('aria-disabled') !== 'true') {
                        if (btn.tagName === 'A' && !btn.getAttribute('href')) continue;
                        btn.click();
                        return 'ok';
                    }
                }
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target && isFinite(target.duration) && target.duration > 0) {
                    target.currentTime = Math.max(0, target.duration - 0.5);
                }
                return 'end';
            })();
            """
        case .togglePlayPause:
            js = """
            (function(){
                var els = Array.from(document.querySelectorAll('video, audio'));
                var playing = els.find(function(e){ return !e.paused && !e.ended; });
                var target = playing || els[0];
                if (!target) return 'none';
                if (target.paused) { target.play(); return 'playing'; }
                else { target.pause(); return 'paused'; }
            })();
            """
        case .seekBackward:
            js = """
            (function(){
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target) { target.currentTime = Math.max(0, target.currentTime - 10); }
            })();
            """
        case .seekForward:
            js = """
            (function(){
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target) { target.currentTime = target.currentTime + 10; }
            })();
            """
        case .seekToFraction(let fraction):
            let clamped = max(0.0, min(1.0, fraction))
            js = """
            (function(){
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target && isFinite(target.duration) && target.duration > 0) {
                    target.currentTime = target.duration * \(clamped);
                }
            })();
            """
        case .playPlaylistIndex(let index):
            js = """
            (function(){
                var yt = Array.from(document.querySelectorAll('ytd-playlist-panel-video-renderer'));
                if (yt.length > \(index)) {
                    var link = yt[\(index)].querySelector('a#wc-endpoint') || yt[\(index)];
                    link.click();
                    return 'ok';
                }
                var ytm = Array.from(document.querySelectorAll('ytmusic-player-queue-item'));
                if (ytm.length > \(index)) {
                    var btn = ytm[\(index)].querySelector('.play-button') || ytm[\(index)];
                    btn.click();
                    return 'ok';
                }
                var sc = Array.from(document.querySelectorAll('.queueItemView'));
                if (sc.length > \(index)) {
                    var play = sc[\(index)].querySelector('.queueItemView__title, .sc-button-play') || sc[\(index)];
                    play.click();
                    return 'ok';
                }
                return 'none';
            })();
            """
        case .toggleLoop:
            js = """
            (function(){
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target) { target.loop = !target.loop; }
            })();
            """
        case .toggleMute:
            js = """
            (function(){
                var els = Array.from(document.querySelectorAll('video, audio'));
                var target = els.find(function(e){ return !e.paused; }) || els[0];
                if (target) { target.muted = !target.muted; }
            })();
            """
        case .focusBrowser:
            return
        }

        let escapedJS = js
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")

        let script: String
        if info.bundleID == "com.apple.Safari" {
            script = """
            tell application "Safari"
                if (count of windows) > 0 then
                    try
                        if (count of windows) >= \(info.windowIndex) and (count of tabs of window \(info.windowIndex)) >= \(info.tabIndex) then
                            do JavaScript "\(escapedJS)" in tab \(info.tabIndex) of window \(info.windowIndex)
                        else
                            do JavaScript "\(escapedJS)" in current tab of front window
                        end if
                    end try
                end if
            end tell
            """
        } else {
            script = """
            tell application "\(info.browserName)"
                if (count of windows) > 0 then
                    try
                        if (count of windows) >= \(info.windowIndex) and (count of tabs of window \(info.windowIndex)) >= \(info.tabIndex) then
                            execute tab \(info.tabIndex) of window \(info.windowIndex) javascript "\(escapedJS)"
                        else
                            execute active tab of front window javascript "\(escapedJS)"
                        end if
                    end try
                end if
            end tell
            """
        }

        _ = runAppleScript(script)
    }

    /// Extracts the current playlist / queue items from YouTube, YouTube Music, or SoundCloud in the active browser tab.
    func fetchPlaylistItems(for info: BrowserMediaInfo) -> [PlaylistTrackItem] {
        let js = """
        (function(){
            var out = [];
            var yt = Array.from(document.querySelectorAll('ytd-playlist-panel-video-renderer'));
            if (yt.length > 0) {
                yt.slice(0, 200).forEach(function(el, i){
                    var t = el.querySelector('#video-title');
                    var title = t ? (t.textContent || '').trim() : '';
                    var sel = el.hasAttribute('selected') ? '1' : '0';
                    if (title) out.push(i + '::' + sel + '::' + title.replace(/[\\n\\r]+/g, ' '));
                });
                return out.join('@@');
            }
            var ytm = Array.from(document.querySelectorAll('ytmusic-player-queue-item'));
            if (ytm.length > 0) {
                ytm.slice(0, 200).forEach(function(el, i){
                    var t = el.querySelector('.song-title');
                    var title = t ? (t.textContent || '').trim() : '';
                    var sel = el.hasAttribute('selected') ? '1' : '0';
                    if (title) out.push(i + '::' + sel + '::' + title.replace(/[\\n\\r]+/g, ' '));
                });
                return out.join('@@');
            }
            var sc = Array.from(document.querySelectorAll('.queueItemView'));
            if (sc.length > 0) {
                sc.slice(0, 200).forEach(function(el, i){
                    var t = el.querySelector('.queueItemView__title');
                    var title = t ? (t.textContent || '').trim() : '';
                    var sel = el.classList.contains('m-active') ? '1' : '0';
                    if (title) out.push(i + '::' + sel + '::' + title.replace(/[\\n\\r]+/g, ' '));
                });
                return out.join('@@');
            }
            return '';
        })();
        """

        let escapedJS = js
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")

        let script: String
        if info.bundleID == "com.apple.Safari" {
            script = """
            tell application "Safari"
                if (count of windows) = 0 then return ""
                try
                    if (count of windows) >= \(info.windowIndex) and (count of tabs of window \(info.windowIndex)) >= \(info.tabIndex) then
                        return do JavaScript "\(escapedJS)" in tab \(info.tabIndex) of window \(info.windowIndex)
                    end if
                    return do JavaScript "\(escapedJS)" in current tab of front window
                end try
                return ""
            end tell
            """
        } else {
            script = """
            tell application "\(info.browserName)"
                if (count of windows) = 0 then return ""
                try
                    if (count of windows) >= \(info.windowIndex) and (count of tabs of window \(info.windowIndex)) >= \(info.tabIndex) then
                        return execute tab \(info.tabIndex) of window \(info.windowIndex) javascript "\(escapedJS)"
                    end if
                    return execute active tab of front window javascript "\(escapedJS)"
                end try
                return ""
            end tell
            """
        }

        guard let output = runAppleScript(script), !output.isEmpty else { return [] }
        return output.components(separatedBy: "@@").compactMap { row in
            let parts = row.components(separatedBy: "::")
            guard parts.count >= 3, let idx = Int(parts[0]) else { return nil }
            let isCurrent = (parts[1] == "1")
            let title = parts[2...].joined(separator: "::").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return PlaylistTrackItem(id: idx, index: idx, title: title, isCurrent: isCurrent)
        }
    }

    // MARK: - Private Query Helpers

    private func queryBrowser(_ browser: SupportedBrowser) -> BrowserMediaInfo? {
        let stateJS = """
        (function(){
            var els = Array.from(document.querySelectorAll('video, audio'));
            var playing = els.find(function(e){ return !e.paused && !e.ended && e.readyState > 1; });
            var target = playing || els[0];
            if (!target) return '0|0|0|0|0|0';
            var cur = isFinite(target.currentTime) ? Math.floor(target.currentTime) : 0;
            var dur = isFinite(target.duration) ? Math.floor(target.duration) : 0;
            return (playing ? '1' : '0') + '|' + (target.muted ? '1' : '0') + '|' + cur + '|' + dur + '|' + (target.loop ? '1' : '0') + '|1';
        })();
        """
        let escapedJS = stateJS
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")

        let mediaFilterCheck = """
        (u contains "youtube.com" or u contains "youtu.be" or u contains "soundcloud.com" or u contains "spotify.com" or u contains "twitch.tv" or u contains "netflix.com" or u contains "vimeo.com" or u contains "dailymotion.com" or u contains "quran.com" or u contains "mp3quran" or u contains "tanzil" or u contains "music.apple.com" or u contains "deezer.com")
        """

        let script: String
        if !browser.isChromium {
            script = """
            tell application "Safari"
                if (count of windows) = 0 then return ""
                set bestPaused to ""
                set winCount to count of windows
                repeat with wi from 1 to winCount
                    set w to window wi
                    set tabCount to count of tabs of w
                    set curTab to missing value
                    try
                        set curTab to current tab of w
                    end try
                    repeat with ti from 1 to tabCount
                        try
                            set t to tab ti of w
                            set tURL to URL of t
                            if tURL is missing value then set tURL to ""
                            set u to tURL as string
                            set isCur to (wi = 1 and t is curTab)
                            if isCur or \(mediaFilterCheck) then
                                set mState to "0|0|0|0|0|0"
                                try
                                    set mState to do JavaScript "\(escapedJS)" in t
                                end try
                                if mState starts with "1|" then
                                    return (name of t) & "|||" & u & "|||" & mState & "|||" & wi & "|||" & ti
                                else if mState ends with "|1" and bestPaused is "" then
                                    set bestPaused to (name of t) & "|||" & u & "|||" & mState & "|||" & wi & "|||" & ti
                                end if
                            end if
                        end try
                    end repeat
                end repeat
                if bestPaused is not "" then return bestPaused
                return ""
            end tell
            """
        } else {
            script = """
            tell application "\(browser.name)"
                if (count of windows) = 0 then return ""
                set bestPaused to ""
                set winCount to count of windows
                repeat with wi from 1 to winCount
                    set w to window wi
                    set tabCount to count of tabs of w
                    set activeIdx to 1
                    try
                        set activeIdx to active tab index of w
                    end try
                    repeat with ti from 1 to tabCount
                        try
                            set t to tab ti of w
                            set tURL to URL of t
                            if tURL is missing value then set tURL to ""
                            set u to tURL as string
                            set isCur to (wi = 1 and ti = activeIdx)
                            if isCur or \(mediaFilterCheck) then
                                set mState to "0|0|0|0|0|0"
                                try
                                    set mState to execute t javascript "\(escapedJS)"
                                end try
                                if mState starts with "1|" then
                                    return (title of t) & "|||" & u & "|||" & mState & "|||" & wi & "|||" & ti
                                else if mState ends with "|1" and bestPaused is "" then
                                    set bestPaused to (title of t) & "|||" & u & "|||" & mState & "|||" & wi & "|||" & ti
                                end if
                            end if
                        end try
                    end repeat
                end repeat
                if bestPaused is not "" then return bestPaused
                return ""
            end tell
            """
        }

        guard let output = runAppleScript(script), !output.isEmpty else { return nil }
        let parts = output.components(separatedBy: "|||")
        guard parts.count >= 2 else { return nil }

        let title = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let url = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var isPlaying = false
        var isMuted = false
        var isLooping = false
        var curTime: Double = 0
        var durTime: Double = 0
        if parts.count >= 3 {
            let flags = parts[2].split(separator: "|")
            if flags.count >= 1 { isPlaying = (flags[0] == "1") }
            if flags.count >= 2 { isMuted = (flags[1] == "1") }
            if flags.count >= 3 { curTime = Double(flags[2]) ?? 0 }
            if flags.count >= 4 { durTime = Double(flags[3]) ?? 0 }
            if flags.count >= 5 { isLooping = (flags[4] == "1") }
        }
        let winIdx = parts.count >= 4 ? (Int(parts[3].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 1) : 1
        let tabIdx = parts.count >= 5 ? (Int(parts[4].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 1) : 1

        return BrowserMediaInfo(
            browserName: browser.name,
            bundleID: browser.bundleID,
            tabTitle: title,
            tabURL: url,
            isPlaying: isPlaying,
            isMuted: isMuted,
            isLooping: isLooping,
            currentTime: curTime,
            duration: durTime,
            windowIndex: winIdx,
            tabIndex: tabIdx
        )
    }

    private func runAppleScript(_ source: String) -> String? {
        var errorDict: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let descriptor = script.executeAndReturnError(&errorDict)
        if errorDict != nil { return nil }
        return descriptor.stringValue
    }
}

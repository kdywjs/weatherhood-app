import Foundation

@main
struct HomeForecastPlaybackChecks {
    static func main() {
        let formatter = ISO8601DateFormatter()
        func instant(_ iso: String) -> Date { formatter.date(from: iso)! }
        let initial = instant("2026-12-09T23:30:44+09:00")
        let minute = instant("2026-12-09T23:30:00+09:00")
        var playback = HomeForecastPlayback(now: initial)
        precondition(playback.followsNow)
        precondition(playback.start == minute && playback.selection == minute)
        precondition(playback.end == instant("2026-12-10T23:30:00+09:00"))

        let wallStart = instant("2026-12-09T23:31:12+09:00")
        playback.updateCurrentTime(wallStart)
        precondition(playback.selection == instant("2026-12-09T23:31:00+09:00"))
        playback.seek(to: instant("2026-12-10T07:31:53+09:00"))
        precondition(!playback.followsNow)
        precondition(playback.selection == instant("2026-12-10T07:31:00+09:00"))
        playback.seek(to: initial.addingTimeInterval(-3600))
        precondition(playback.selection == playback.start)
        playback.seek(to: playback.end.addingTimeInterval(120))
        precondition(playback.selection == playback.end)

        // A selected forecast stays put across clock updates and foreground refreshes.
        let end = playback.end
        let restart = instant("2026-12-10T00:19:58+09:00")
        playback.updateCurrentTime(restart)
        precondition(playback.selection == end && !playback.followsNow)
        playback.refreshWindow(now: restart)
        precondition(playback.selection == end && !playback.followsNow)
        playback.follow(now: restart.addingTimeInterval(120))
        precondition(playback.followsNow)
        precondition(playback.selection == instant("2026-12-10T00:21:00+09:00"))

        let morning = instant("2026-12-10T07:31:00+09:00")
        playback.seek(to: morning)
        playback.refreshWindow(now: instant("2026-12-10T01:00:15+09:00"))
        precondition(playback.start == instant("2026-12-10T01:00:00+09:00"))
        precondition(!playback.followsNow && playback.selection == morning)
        playback.refreshWindow(now: instant("2026-12-11T08:00:04+09:00"))
        precondition(playback.start == instant("2026-12-11T08:00:00+09:00"))
        precondition(playback.followsNow && playback.selection == playback.start)
        playback.advanceHour()
        precondition(playback.selection == playback.start.addingTimeInterval(3600) && !playback.followsNow)
        playback.seek(to: playback.end.addingTimeInterval(-900))
        playback.advanceHour()
        playback.advanceHour()
        precondition(playback.selection == playback.end)
        print("HomeForecastPlaybackChecks passed.")
    }
}

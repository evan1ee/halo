import Foundation

/// The `body` of a LifeShare message: one complete English line that every Matrix client shows (PROTOCOL §7). Text sent to
/// other people stays English (as Interactive Messages' bodies do), and numbers use fixed formatting so every device writes
/// the same body for the same snapshot.
public enum LifeFallbackText {
    public static func body(for snapshot: LifeSnapshot) -> String {
        let zone = snapshot.timeZone
        switch snapshot.payload {
        case .sleep(let sleep):
            return "😴 Slept \(duration(minutes: sleep.asleepMinutes)) · \(clock(sleep.start, zone))–\(clock(sleep.end, zone))"
                + stageSuffix(sleep)
        case .activity(let activity):
            let parts = activityParts(activity)
            return "🏃 Activity on \(dayName(snapshot.day))" + (parts.isEmpty ? "" : " · " + parts.joined(separator: " · "))
        case .workout(let workout):
            return "💪 " + workoutLine(workout)
        case .recap(let recap):
            var parts: [String] = []
            if let sleep = recap.sleep { parts.append("slept \(duration(minutes: sleep.asleepMinutes))") }
            if let activity = recap.activity { parts.append(contentsOf: activityParts(activity).prefix(2)) }
            if !recap.workouts.isEmpty { parts.append(recap.workouts.count == 1 ? "1 workout" : "\(recap.workouts.count) workouts") }
            if let place = recap.place { parts.append("in \(place)") }
            return "📅 Daily recap for \(dayName(snapshot.day))" + (parts.isEmpty ? "" : " · " + parts.joined(separator: " · "))
        }
    }

    static func stageSuffix(_ sleep: SleepSummary) -> String {
        var parts: [String] = []
        if let deep = sleep.deepMinutes { parts.append("deep \(duration(minutes: deep))") }
        if let rem = sleep.remMinutes { parts.append("REM \(duration(minutes: rem))") }
        if let core = sleep.coreMinutes { parts.append("core \(duration(minutes: core))") }
        return parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
    }

    static func activityParts(_ activity: ActivitySummary) -> [String] {
        var parts: [String] = []
        if let steps = activity.steps { parts.append("\(grouped(steps)) steps") }
        if let distance = activity.distanceMeters { parts.append(kilometres(distance)) }
        if let kcal = activity.activeKilocalories { parts.append("\(grouped(kcal)) kcal") }
        if let exercise = activity.exerciseMinutes { parts.append("\(exercise) min exercise") }
        return parts
    }

    public static func workoutLine(_ workout: WorkoutSummary) -> String {
        var parts = [workoutName(workout.kind), duration(seconds: workout.durationSeconds)]
        if let distance = workout.distanceMeters, workout.kind.hasDistance || distance > 0 { parts.append(kilometres(distance)) }
        if let kcal = workout.activeKilocalories { parts.append("\(grouped(kcal)) kcal") }
        if let heartRate = workout.averageHeartRate { parts.append("avg \(heartRate) bpm") }
        return parts.joined(separator: " · ")
    }

    /// English names, for the body only (the card localises its own).
    public static func workoutName(_ kind: WorkoutKind) -> String {
        switch kind {
        case .running: "Run"
        case .walking: "Walk"
        case .hiking: "Hike"
        case .cycling: "Ride"
        case .swimming: "Swim"
        case .rowing: "Rowing"
        case .elliptical: "Elliptical"
        case .stairs: "Stairs"
        case .strength: "Strength training"
        case .hiit: "HIIT"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .dance: "Dance"
        case .cooldown: "Cooldown"
        case .mindfulness: "Mind & body"
        case .soccer: "Soccer"
        case .basketball: "Basketball"
        case .tennis: "Tennis"
        case .badminton: "Badminton"
        case .golf: "Golf"
        case .skiing: "Skiing"
        case .snowboarding: "Snowboarding"
        case .climbing: "Climbing"
        case .boxing: "Boxing"
        case .martialArts: "Martial arts"
        case .other: "Workout"
        }
    }

    /// `7h 42m`, `45m`, `0m`.
    public static func duration(minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        return hours == 0 ? "\(rest)m" : rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }

    static func duration(seconds: Int) -> String { duration(minutes: Int((Double(seconds) / 60).rounded())) }

    /// `6.2 km` (one decimal), whatever the reader's units: the card converts, the body is fixed.
    static func kilometres(_ meters: Int) -> String {
        let tenths = Int((Double(meters) / 100).rounded())
        return "\(tenths / 10).\(tenths % 10) km"
    }

    /// `12,345`.
    static func grouped(_ value: Int) -> String {
        let digits = String(abs(value))
        var out = ""
        for (index, character) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 { out.append(",") }
            out.append(character)
        }
        return value < 0 ? "-" + out : out
    }

    /// `23:15` in the sender's time zone.
    static func clock(_ date: Date, _ zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0, minute = parts.minute ?? 0
        return (hour < 10 ? "0" : "") + "\(hour):" + (minute < 10 ? "0" : "") + "\(minute)"
    }

    /// `Wed 3 Dec`.
    static func dayName(_ day: LocalDay) -> String {
        let utc = TimeZone(identifier: "UTC") ?? .current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let weekday = calendar.component(.weekday, from: day.start(in: utc, plusHours: 12))
        let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(weekdays[(weekday - 1) % 7]) \(day.day) \(months[(day.month - 1) % 12])"
    }
}

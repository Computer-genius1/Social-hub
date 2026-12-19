import SwiftUI
import CryptoKit
import LocalAuthentication
import Security

enum AppLock: Equatable {
    case passcode, bedtime, timeLimit
}

/// Daily time limit, hourly break reminders, bedtime lock, parental passcode and
/// Face ID / passcode lock — the iOS version of the Android app's settings.
@MainActor
final class WellbeingManager: ObservableObject {
    private enum Key {
        static let limit = "wb.timeLimitMinutes"
        static let breaks = "wb.breakReminders"
        static let bedtime = "wb.bedtimeLock"
        static let bedStart = "wb.bedtimeStart"
        static let bedEnd = "wb.bedtimeEnd"
        static let passcodeLock = "wb.passcodeLock"
        static let usage = "wb.usageSeconds"
        static let usageDay = "wb.usageDay"
        static let bonus = "wb.bonusSeconds"
        static let overrideDay = "wb.limitOverrideDay"
        static let bedtimeOverride = "wb.bedtimeOverrideUntil"
        static let parentalKeychain = "socialhub.parental-passcode"
        static let failedAttempts = "wb.parentalFailedAttempts"
        static let lockoutUntil = "wb.parentalLockoutUntil"
            }

    private let defaults = UserDefaults.standard

    // Settings
    @Published private(set) var timeLimitMinutes: Int
    @Published private(set) var breakReminders: Bool
    @Published private(set) var bedtimeLock: Bool
    /// Minutes after midnight.
    @Published private(set) var bedtimeStart: Int
    @Published private(set) var bedtimeEnd: Int
    @Published private(set) var passcodeLockEnabled: Bool
    @Published private(set) var hasParentalPasscode: Bool

    // State
    /// Counted every second but not published: publishing it re-rendered every
    /// screen once a second. Screens read `usageMinutes`, which changes once a minute.
    private var usageSeconds: Int {
        didSet {
            let minutes = usageSeconds / 60
            if minutes != usageMinutes { usageMinutes = minutes }
        }
    }
    @Published private(set) var usageMinutes = 0
    @Published private(set) var lock: AppLock?
    @Published var showBreakReminder = false
    @Published private(set) var passcodeLocked: Bool

    private var usageDay: String
    private var bonusSeconds: Int
    private var limitOverrideDay: String
    private var bedtimeOverrideUntil: Date
    private var sessionSeconds = 0
    private var isActive = true
    private var backgroundedAt: Date?
    private var isAuthenticating = false
    private var timer: Timer?

    init() {
        let d = UserDefaults.standard
        timeLimitMinutes = d.integer(forKey: Key.limit)
        breakReminders = d.object(forKey: Key.breaks) as? Bool ?? true
        bedtimeLock = d.bool(forKey: Key.bedtime)
        bedtimeStart = d.object(forKey: Key.bedStart) as? Int ?? 22 * 60
        bedtimeEnd = d.object(forKey: Key.bedEnd) as? Int ?? 7 * 60
        passcodeLockEnabled = d.bool(forKey: Key.passcodeLock)
        hasParentalPasscode = Keychain.read(Key.parentalKeychain) != nil
        usageSeconds = d.integer(forKey: Key.usage)
        _usageMinutes = Published(initialValue: d.integer(forKey: Key.usage) / 60)
        usageDay = d.string(forKey: Key.usageDay) ?? Self.todayString()
        bonusSeconds = d.integer(forKey: Key.bonus)
        limitOverrideDay = d.string(forKey: Key.overrideDay) ?? ""
        bedtimeOverrideUntil = d.object(forKey: Key.bedtimeOverride) as? Date ?? .distantPast
        passcodeLocked = d.bool(forKey: Key.passcodeLock)
        lock = nil

        rollDayIfNeeded()
        evaluate()

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        // Lets iOS batch the wake-ups with other work, which saves battery.
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // MARK: Time tracking

    private func tick() {
        guard isActive else { return }
        rollDayIfNeeded()
        if lock == nil {
            usageSeconds += 1
            sessionSeconds += 1
            if breakReminders && sessionSeconds % 3600 == 0 && !showBreakReminder {
                showBreakReminder = true
            }
            if usageSeconds % 10 == 0 { defaults.set(usageSeconds, forKey: Key.usage) }
        }
        evaluate()
    }

    func sceneChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            isActive = false
            backgroundedAt = Date()
            defaults.set(usageSeconds, forKey: Key.usage)
            if passcodeLockEnabled { passcodeLocked = true }
            evaluate()
        case .active:
            isActive = true
            // Five minutes away from the app counts as a break.
            if let away = backgroundedAt, Date().timeIntervalSince(away) > 300 { sessionSeconds = 0 }
            backgroundedAt = nil
            rollDayIfNeeded()
            evaluate()
            if lock == .passcode { authenticate() }
        default:
            break
        }
    }

    private func rollDayIfNeeded() {
        let today = Self.todayString()
        // Days only move forward: turning the clock back can't hand out a fresh allowance.
        guard today > usageDay else { return }
        usageDay = today
        usageSeconds = 0
        bonusSeconds = 0
        sessionSeconds = 0
        defaults.set(today, forKey: Key.usageDay)
        defaults.set(0, forKey: Key.usage)
        defaults.set(0, forKey: Key.bonus)
    }

    private func evaluate() {
        let newLock: AppLock?
        if passcodeLocked {
            newLock = .passcode
        } else if bedtimeLock && isBedtime(Date()) && bedtimeOverrideUntil < Date() {
            newLock = .bedtime
        } else if timeLimitMinutes > 0 && limitOverrideDay != usageDay
                    && usageSeconds >= timeLimitMinutes * 60 + bonusSeconds {
            newLock = .timeLimit
        } else {
            newLock = nil
        }
        if newLock != lock { lock = newLock }
    }

    func isBedtime(_ date: Date) -> Bool {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if bedtimeStart == bedtimeEnd { return false }
        if bedtimeStart < bedtimeEnd { return now >= bedtimeStart && now < bedtimeEnd }
        return now >= bedtimeStart || now < bedtimeEnd
    }

    var remainingMinutes: Int? {
        guard timeLimitMinutes > 0, limitOverrideDay != usageDay else { return nil }
        return max(0, (timeLimitMinutes * 60 + bonusSeconds - usageSeconds + 59) / 60)
    }

    // MARK: Unlocking

    func grantExtraTime(minutes: Int) {
        let limitSeconds = timeLimitMinutes * 60
        bonusSeconds = max(bonusSeconds, usageSeconds - limitSeconds) + minutes * 60
        defaults.set(bonusSeconds, forKey: Key.bonus)
        evaluate()
    }

    func ignoreLimitToday() {
        limitOverrideDay = usageDay
        defaults.set(limitOverrideDay, forKey: Key.overrideDay)
        evaluate()
    }

    func unlockBedtimeTonight() {
        let end = DateComponents(hour: bedtimeEnd / 60, minute: bedtimeEnd % 60)
        bedtimeOverrideUntil = Calendar.current.nextDate(after: Date(), matching: end, matchingPolicy: .nextTime)
            ?? Date().addingTimeInterval(8 * 3600)
        defaults.set(bedtimeOverrideUntil, forKey: Key.bedtimeOverride)
        evaluate()
    }

    var deviceAuthAvailable: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    func authenticate() {
        guard passcodeLocked, !isAuthenticating else { return }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No Face ID, Touch ID or device passcode is set up, so there is nothing to check.
            passcodeLocked = false
            evaluate()
            return
        }
        isAuthenticating = true
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Social Hub") { success, _ in
            Task { @MainActor in
                self.isAuthenticating = false
                if success {
                    self.passcodeLocked = false
                    self.evaluate()
                }
            }
        }
    }

    // MARK: Parental passcode

    /// Checks the parental passcode. After five wrong tries, further tries are refused
    /// for a while (30 seconds, doubling each time, up to 15 minutes), so the four
    /// digits can't simply be guessed one after another.
    func verifyParentalPasscode(_ code: String) -> Bool {
        guard let stored = Keychain.read(Key.parentalKeychain), parentalLockoutText == nil else { return false }
        if stored == Self.hash(code) {
            defaults.set(0, forKey: Key.failedAttempts)
            defaults.removeObject(forKey: Key.lockoutUntil)
            return true
        }
        let failures = defaults.integer(forKey: Key.failedAttempts) + 1
        defaults.set(failures, forKey: Key.failedAttempts)
        if failures >= 5 {
            let seconds = min(30 * pow(2, Double(failures - 5)), 900)
            defaults.set(Date().addingTimeInterval(seconds), forKey: Key.lockoutUntil)
        }
        return false
    }

    /// Why the passcode can't be tried right now, or nil when it can.
    var parentalLockoutText: String? {
        guard let until = defaults.object(forKey: Key.lockoutUntil) as? Date else { return nil }
        let remaining = until.timeIntervalSinceNow
        // A lockout far in the future means the clock was moved; cap it.
        guard remaining > 0 else { return nil }
        let wait = Int(min(remaining, 900).rounded(.up))
        return wait >= 60
            ? "Too many wrong tries. Try again in \((wait + 59) / 60) min."
            : "Too many wrong tries. Try again in \(wait) s."
    }

    func setParentalPasscode(_ code: String?) {
        if let code {
            Keychain.write(Self.hash(code), for: Key.parentalKeychain)
        } else {
            Keychain.delete(Key.parentalKeychain)
        }
        hasParentalPasscode = code != nil
        defaults.set(0, forKey: Key.failedAttempts)
        defaults.removeObject(forKey: Key.lockoutUntil)
    }

    // MARK: Settings

    func apply(timeLimitMinutes: Int, breakReminders: Bool, bedtimeLock: Bool,
               bedtimeStart: Int, bedtimeEnd: Int, passcodeLock: Bool) {
        if timeLimitMinutes != self.timeLimitMinutes {
            // A new limit starts fresh rather than inheriting earlier extra time.
            bonusSeconds = 0
            defaults.set(0, forKey: Key.bonus)
            limitOverrideDay = ""
            defaults.set("", forKey: Key.overrideDay)
        }
        if bedtimeLock != self.bedtimeLock || bedtimeStart != self.bedtimeStart || bedtimeEnd != self.bedtimeEnd {
            bedtimeOverrideUntil = .distantPast
            defaults.set(bedtimeOverrideUntil, forKey: Key.bedtimeOverride)
        }
        self.timeLimitMinutes = timeLimitMinutes
        self.breakReminders = breakReminders
        self.bedtimeLock = bedtimeLock
        self.bedtimeStart = bedtimeStart
        self.bedtimeEnd = bedtimeEnd
        self.passcodeLockEnabled = passcodeLock
        defaults.set(timeLimitMinutes, forKey: Key.limit)
        defaults.set(breakReminders, forKey: Key.breaks)
        defaults.set(bedtimeLock, forKey: Key.bedtime)
        defaults.set(bedtimeStart, forKey: Key.bedStart)
        defaults.set(bedtimeEnd, forKey: Key.bedEnd)
        defaults.set(passcodeLock, forKey: Key.passcodeLock)
        evaluate()
    }

    // MARK: Helpers

    static func todayString(_ date: Date = Date()) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func timeText(minutesAfterMidnight minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    private static func hash(_ code: String) -> String {
        SHA256.hash(data: Data(("socialhub:" + code).utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Minimal Keychain wrapper for the parental passcode hash.
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.computergenius.socialhub",
         kSecAttrAccount as String: key]
    }

    static func read(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String, for key: String) {
        delete(key)
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func delete(_ key: String) {
        SecItemDelete(query(key) as CFDictionary)
    }

    /// Removes everything this app stored in the Keychain.
    static func deleteAll() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: "com.computergenius.socialhub"] as CFDictionary)
    }

    /// Keychain items survive deleting the app, but settings don't. On the first launch
    /// after an install, clear leftovers so a previous owner's sign-ins and tokens
    /// don't come back.
    static func clearIfFreshInstall() {
        let marker = "socialhub.installed"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: marker) else { return }
        // People updating from an earlier build already have saved hubs: keep their data.
        if defaults.object(forKey: "socialhub.hubs.v1") == nil { deleteAll() }
        defaults.set(true, forKey: marker)
    }
}

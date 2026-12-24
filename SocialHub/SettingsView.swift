import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var wellbeing: WellbeingManager
    @EnvironmentObject private var store: HubStore
    @EnvironmentObject private var accounts: DirectAccounts
    @State private var showOneTap = false
    @Environment(\.dismiss) private var dismiss

    @State private var limitText = ""
    @State private var breakReminders = true
    @State private var bedtimeLock = false
    @State private var bedtimeStart = Date()
    @State private var bedtimeEnd = Date()
    @State private var passcodeLock = false
    @State private var newPasscode = ""
    @State private var parentUnlocked = false
    @State private var unlockCode = ""
    @State private var unlockFailed = false
    @State private var errorMessage: String?
    @State private var confirmSignOutAll = false
    @State private var confirmRemovePasscode = false
    @State private var loaded = false
    @State private var openInNativeApps = false
    @AppStorage(HubOpenPreference.key) private var savedOpenInNativeApps = false
    @FocusState private var limitFocused: Bool

    /// Wellbeing and parental settings can only be changed with the parental passcode.
    private var protectedLocked: Bool { wellbeing.hasParentalPasscode && !parentUnlocked }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 28) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 20, weight: .regular))
                }
                .accessibilityLabel("Close")
                Text("Settings").font(.system(size: 24, weight: .regular))
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            ScrollView {
                VStack(spacing: 20) {
                    // Same order as the Android app, then the iPhone-only settings.
                    if protectedLocked { parentGate }
                    digitalWellbeing
                    wellness
                    parentalControls
                    security
                    hubs
                    oneTapPosting
                    about
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)

            Button("Save Settings", action: save)
                .buttonStyle(PrimaryCapsuleButtonStyle())
                .padding(.horizontal, 20)
                .readableWidth()
                .padding(.vertical, 12)
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .tint(Color.hubAccent)
        .onAppear(perform: load)
        .alert("Can't save", isPresented: Binding(get: { errorMessage != nil },
                                                  set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .confirmationDialog("Sign out of every hub?", isPresented: $confirmSignOutAll, titleVisibility: .visible) {
            Button("Sign Out of All Hubs", role: .destructive) { store.clearAllWebsiteData() }
        } message: {
            Text("This deletes all cookies and website data stored by Social Hub on this iPhone.")
        }
        .confirmationDialog("Remove the parental passcode?", isPresented: $confirmRemovePasscode, titleVisibility: .visible) {
            Button("Remove Passcode", role: .destructive) {
                wellbeing.setParentalPasscode(nil)
                parentUnlocked = false
            }
        } message: {
            Text("Time limits and bedtime lock can then be skipped without a passcode.")
        }
    }

    // MARK: Cards

    private var parentGate: some View {
        HubCard("Protected by a parent") {
            Text("Enter the parental passcode to change Digital Wellbeing and Parental Controls.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            HStack(spacing: 12) {
                SecureField("Passcode", text: $unlockCode)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.hubField))
                    .onChange(of: unlockCode) { newValue in
                        let digits = String(newValue.filter(\.isNumber).prefix(4))
                        if digits != newValue { unlockCode = digits }
                        unlockFailed = false
                    }
                Button("Unlock") {
                    if wellbeing.verifyParentalPasscode(unlockCode) {
                        parentUnlocked = true
                    } else {
                        unlockFailed = true
                    }
                    unlockCode = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(unlockCode.count != 4)
            }
            if unlockFailed {
                Text(wellbeing.parentalLockoutText ?? "That passcode isn't right.").font(.footnote).foregroundStyle(.red)
            }
        }
    }

    private var hubs: some View {
        HubCard("Hubs") {
            Toggle(isOn: $openInNativeApps) {
                Text("Open in installed apps").foregroundStyle(.white)
            }
            Text(openInNativeApps
                 ? "Tapping a tile opens the platform's iPhone app if you have it, or its website in Social Hub if you don't. Time spent in other apps doesn't count toward your time limit."
                 : "Tapping a tile opens the platform's website inside Social Hub, where you stay signed in. Turn this on to use the platforms' own apps when they're installed.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
        }
        .disabled(protectedLocked)
        .opacity(protectedLocked ? 0.5 : 1)
    }

    private var oneTapPosting: some View {
        HubCard("One-tap posting") {
            Text("Mega Post sends to these instantly, with your text, photos and video.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
            ForEach(DirectService.available) { service in
                HStack {
                    Text(service.displayName).foregroundStyle(.white)
                    Spacer()
                    Text(accounts.accountLabel(service) ?? "Not set up")
                        .font(.subheadline)
                        .foregroundStyle(accounts.isConnected(service) ? Color.hubConnected : Color.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
            Button { showOneTap = true } label: {
                Label("Manage one-tap posting", systemImage: "bolt.fill")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .sheet(isPresented: $showOneTap) {
            OneTapAccountsView()
                .environmentObject(accounts)
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color.hubAccent)
        }
    }

    private var digitalWellbeing: some View {
        HubCard("Digital Wellbeing") {
            VStack(alignment: .leading, spacing: 8) {
                OutlinedField(label: "Daily Time Limit (mins)", focused: limitFocused) {
                    TextField("0", text: $limitText)
                        .keyboardType(.numberPad)
                        .focused($limitFocused)
                        .onChange(of: limitText) { newValue in
                            let digits = String(newValue.filter(\.isNumber).prefix(4))
                            if digits != newValue { limitText = digits }
                        }
                }
                Text("Minutes (0 for no limit)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .padding(.leading, 16)
            }
            usageSummary
        }
        .disabled(protectedLocked)
        .opacity(protectedLocked ? 0.5 : 1)
    }

    private var usageSummary: some View {
        HStack {
            Label("Used today", systemImage: "chart.bar.fill")
            Spacer()
            if let remaining = wellbeing.remainingMinutes {
                Text("\(wellbeing.usageMinutes) min · \(remaining) left")
            } else {
                Text("\(wellbeing.usageMinutes) min")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.8))
    }

    private var wellness: some View {
        HubCard("Wellness") {
            Toggle(isOn: $breakReminders) {
                Text("Break Reminders").font(.body).foregroundStyle(.white)
            }
            Text("Remind me to stretch every hour")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
        }
        .disabled(protectedLocked)
        .opacity(protectedLocked ? 0.5 : 1)
    }

    private var parentalControls: some View {
        HubCard("Parental Controls") {
            SecureField(wellbeing.hasParentalPasscode ? "Change Parental Passcode (4 digits)" : "Set Parental Passcode (4 digits)",
                        text: $newPasscode)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.title3)
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.45), lineWidth: 1))
                .onChange(of: newPasscode) { newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(4))
                    if digits != newValue { newPasscode = digits }
                }
            if wellbeing.hasParentalPasscode && !protectedLocked {
                Button("Remove parental passcode", role: .destructive) { confirmRemovePasscode = true }
                    .font(.subheadline)
            }
            Toggle(isOn: $bedtimeLock) {
                Text("Bedtime Lock").foregroundStyle(.white)
            }
            if bedtimeLock {
                BedtimePill(title: "Closes at:", systemImage: "clock", time: $bedtimeStart)
                BedtimePill(title: "Reopens at:", systemImage: "alarm", time: $bedtimeEnd)
            }
        }
        .disabled(protectedLocked)
        .opacity(protectedLocked ? 0.5 : 1)
    }

    private var security: some View {
        HubCard("Security & Privacy") {
            Toggle(isOn: $passcodeLock) {
                Text("Passcode Lock").foregroundStyle(.white)
            }
            Text("Require Face ID, Touch ID or your iPhone passcode to open Social Hub")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
            Divider().overlay(Color.white.opacity(0.1))
            Button(role: .destructive) { confirmSignOutAll = true } label: {
                Label("Sign out of all hubs", systemImage: "rectangle.portrait.and.arrow.right")
            }
        }
    }

    private var about: some View {
        HubCard("About") {
            Text("Social Hub keeps your sign-ins on this iPhone only. Your hubs open in a built-in browser, and Mega Post never posts anything until you tap the site's own Post button.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    // MARK: Load / save

    private func load() {
        guard !loaded else { return }
        loaded = true
        limitText = String(wellbeing.timeLimitMinutes)
        breakReminders = wellbeing.breakReminders
        bedtimeLock = wellbeing.bedtimeLock
        bedtimeStart = Self.date(fromMinutes: wellbeing.bedtimeStart)
        bedtimeEnd = Self.date(fromMinutes: wellbeing.bedtimeEnd)
        passcodeLock = wellbeing.passcodeLockEnabled
        openInNativeApps = savedOpenInNativeApps
    }

    private func save() {
        let limit = Int(limitText) ?? 0
        guard limit <= 24 * 60 else {
            errorMessage = "The time limit can be at most 1440 minutes (24 hours)."
            return
        }
        if !newPasscode.isEmpty && newPasscode.count != 4 {
            errorMessage = "The parental passcode must be exactly 4 digits."
            return
        }
        if passcodeLock && !wellbeing.passcodeLockEnabled && !wellbeing.deviceAuthAvailable {
            errorMessage = "To use Passcode Lock, first turn on Face ID, Touch ID or a passcode in the iPhone Settings app."
            return
        }
        if !protectedLocked {
            savedOpenInNativeApps = openInNativeApps
        }
        if !protectedLocked && newPasscode.count == 4 {
            wellbeing.setParentalPasscode(newPasscode)
        }
        wellbeing.apply(timeLimitMinutes: protectedLocked ? wellbeing.timeLimitMinutes : limit,
                        breakReminders: protectedLocked ? wellbeing.breakReminders : breakReminders,
                        bedtimeLock: protectedLocked ? wellbeing.bedtimeLock : bedtimeLock,
                        bedtimeStart: protectedLocked ? wellbeing.bedtimeStart : Self.minutes(from: bedtimeStart),
                        bedtimeEnd: protectedLocked ? wellbeing.bedtimeEnd : Self.minutes(from: bedtimeEnd),
                        passcodeLock: passcodeLock)
        dismiss()
    }

    private static func date(fromMinutes minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    private static func minutes(from date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

/// "Closes at: 10:00 PM" pill, like the Android app's bedtime buttons. Tapping the
/// time opens the iOS time picker.
struct BedtimePill: View {
    let title: String
    let systemImage: String
    @Binding var time: Date

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 24)
            Spacer(minLength: 0)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            DatePicker(title, selection: $time, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .colorScheme(.dark)
            Spacer(minLength: 24)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.12)))
    }
}

/// Material-style outlined text field with the label sitting on the border.
struct OutlinedField<Field: View>: View {
    let label: String
    let focused: Bool
    @ViewBuilder var field: Field

    init(label: String, focused: Bool, @ViewBuilder field: () -> Field) {
        self.label = label
        self.focused = focused
        self.field = field()
    }

    var body: some View {
        field
            .font(.title3)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 22)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(focused ? Color.hubAccent : Color.white.opacity(0.45), lineWidth: focused ? 2.5 : 1)
            )
            .overlay(alignment: .topLeading) {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(focused ? Color.hubAccent : Color.white.opacity(0.7))
                    .padding(.horizontal, 6)
                    .background(Color.hubCard)
                    .offset(x: 12, y: -10)
            }
            .padding(.top, 8)
    }
}

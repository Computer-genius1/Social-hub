import SwiftUI

/// Covers any screen with the active lock (passcode, bedtime, time limit) and shows
/// the hourly stretch reminder. Applied to the root and to every sheet, because
/// sheets are drawn above the root view.
struct WellbeingGuard: ViewModifier {
    @EnvironmentObject private var wellbeing: WellbeingManager
    @Environment(\.scenePhase) private var scenePhase

    /// With Passcode Lock on, hide the screen whenever the app isn't in front, so the
    /// app switcher's snapshot doesn't show feeds or messages.
    private var showPrivacyCover: Bool {
        wellbeing.passcodeLockEnabled && scenePhase != .active && wellbeing.lock == nil
    }

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(wellbeing.lock != nil || showPrivacyCover)
            .overlay {
                if let lock = wellbeing.lock {
                    LockScreenView(lock: lock)
                        .transition(.opacity)
                } else if showPrivacyCover {
                    PrivacyCover()
                }
            }
            .overlay(alignment: .top) {
                if wellbeing.showBreakReminder && wellbeing.lock == nil {
                    BreakReminderBanner()
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: wellbeing.lock)
            .animation(.spring(), value: wellbeing.showBreakReminder)
    }
}

/// Plain cover shown in the app switcher when Passcode Lock is on.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color.hubBackground
            Image(systemName: "lock.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Color.hubAccent)
        }
        .ignoresSafeArea()
    }
}

struct BreakReminderBanner: View {
    @EnvironmentObject private var wellbeing: WellbeingManager

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "figure.walk")
                .font(.title)
                .foregroundStyle(Color.hubAccent)
            VStack(alignment: .leading, spacing: 4) {
                Text("Time for a stretch break").font(.headline)
                Text("You've been on Social Hub for an hour. Stand up, stretch and rest your eyes.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }
            Spacer(minLength: 0)
            Button("OK") { wellbeing.showBreakReminder = false }
                .font(.headline)
                .foregroundStyle(Color.hubAccent)
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.hubCard)
            .shadow(color: .black.opacity(0.5), radius: 16, y: 6))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

struct LockScreenView: View {
    let lock: AppLock
    @EnvironmentObject private var wellbeing: WellbeingManager
    @State private var code = ""
    @State private var parentApproved = false
    @State private var wrongCode = false
    @FocusState private var codeFocused: Bool

    @State private var cardShown = false

    private var isBedtime: Bool { lock == .bedtime }
    /// The Android app's bedtime colours: near-black navy, with a blue accent.
    private static let bedtimeBlue = Color(hex: "4D6AFF")

    var body: some View {
        ZStack {
            (isBedtime ? Color(hex: "0A0A12") : Color.hubBackground).ignoresSafeArea()
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        Image(systemName: icon)
                            .font(.system(size: isBedtime ? 84 : 64, weight: isBedtime ? .regular : .semibold))
                            .foregroundStyle(isBedtime ? Self.bedtimeBlue : Color.hubAccent)
                            .padding(.bottom, 28)
                        Text(title)
                            .font(isBedtime ? .system(size: 32, weight: .bold) : .system(size: 28, weight: .bold))
                            .tracking(isBedtime ? 3 : 0)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 20)
                        Text(message)
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                            .padding(.bottom, isBedtime ? 24 : 28)
                        if isBedtime {
                            Text("Reopens at: \(WellbeingManager.timeText(minutesAfterMidnight: wellbeing.bedtimeEnd))")
                                .font(.headline)
                                .foregroundStyle(Self.bedtimeBlue)
                                .padding(.bottom, 28)
                        }
                        actions
                    }
                    .foregroundStyle(.white)
                    .padding(36)
                    .frame(maxWidth: .infinity)
                    // A rounded card in the middle of the screen, as on Android.
                    .background(
                        RoundedRectangle(cornerRadius: 32, style: .continuous)
                            .fill(isBedtime ? Color(hex: "1A1A2E") : Color.hubCard)
                            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                    )
                    .padding(24)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                    .scaleEffect(cardShown ? 1 : 0.9)
                    .opacity(cardShown ? 1 : 0)
                    // Centred when it fits; scrolls when it doesn't (large text sizes).
                    .frame(minHeight: geometry.size.height)
                }
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.4)) { cardShown = true }
            if lock == .passcode { wellbeing.authenticate() }
        }
    }

    private var icon: String {
        switch lock {
        case .passcode: return "lock.fill"
        case .bedtime: return "power"
        case .timeLimit: return "hourglass"
        }
    }

    private var title: String {
        switch lock {
        case .passcode: return "Social Hub is Locked"
        case .bedtime: return "TIME FOR BED"
        case .timeLimit: return "Time's up for today"
        }
    }

    private var message: String {
        switch lock {
        case .passcode:
            return "Unlock with Face ID, Touch ID or your iPhone passcode."
        case .bedtime:
            return "It is time for bed. This app is now locked until morning to help you get some rest."
        case .timeLimit:
            return "You've used Social Hub for \(wellbeing.usageMinutes) minutes today. Your daily limit is \(wellbeing.timeLimitMinutes) minutes."
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch lock {
        case .passcode:
            Button("Unlock") { wellbeing.authenticate() }
                .buttonStyle(PrimaryCapsuleButtonStyle(cornerRadius: 16))
        case .bedtime, .timeLimit:
            if wellbeing.hasParentalPasscode && !parentApproved {
                parentCodeEntry
            } else {
                overrideButtons
            }
        }
    }

    private var parentCodeEntry: some View {
        VStack(spacing: 14) {
            Text("A parent can unlock with the parental passcode.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
            SecureField("Parental passcode", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .multilineTextAlignment(.center)
                .font(.title2.monospacedDigit())
                .focused($codeFocused)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.hubField))
                .overlay(RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(wrongCode ? Color.red : Color.hubAccent.opacity(0.6), lineWidth: 1.5))
                .onChange(of: code) { newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(4))
                    if digits != newValue { code = digits }
                    wrongCode = false
                    if digits.count == 4 { check() }
                }
            if wrongCode {
                Text(wellbeing.parentalLockoutText ?? "That passcode isn't right.").font(.footnote).foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder
    private var overrideButtons: some View {
        VStack(spacing: 12) {
            if lock == .timeLimit {
                Button(parentApproved ? "Add 15 minutes" : "5 more minutes") {
                    wellbeing.grantExtraTime(minutes: parentApproved ? 15 : 5)
                    reset()
                }
                .buttonStyle(PrimaryCapsuleButtonStyle())
                Button("Turn off the limit for today") {
                    wellbeing.ignoreLimitToday()
                    reset()
                }
                .foregroundStyle(Color.hubAccent)
            } else {
                Button("Unlock until morning") {
                    wellbeing.unlockBedtimeTonight()
                    reset()
                }
                .buttonStyle(PrimaryCapsuleButtonStyle())
            }
            if !wellbeing.hasParentalPasscode {
                Text("Tip: set a parental passcode in Settings so these limits can't be skipped.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func check() {
        if wellbeing.verifyParentalPasscode(code) {
            parentApproved = true
            codeFocused = false
        } else {
            wrongCode = true
            code = ""
        }
    }

    private func reset() {
        code = ""
        parentApproved = false
    }
}


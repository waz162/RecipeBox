import SwiftUI
import UserNotifications

/// A compact countdown timer for a recipe step. Tracks the end time by wall
/// clock so time keeps passing while the app is backgrounded, and schedules a
/// local notification so the user hears about it even outside the app.
struct StepTimerView: View {
    let minutes: Int

    @State private var remaining: Int
    /// Wall-clock moment the timer will hit zero; nil while paused.
    @State private var endDate: Date?
    @State private var didFinish = false
    /// Identifier for this timer's pending notification.
    @State private var notificationID = UUID().uuidString

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var isRunning: Bool { endDate != nil }

    init(minutes: Int) {
        self.minutes = minutes
        _remaining = State(initialValue: max(0, minutes) * 60)
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                if didFinish { reset() }
                if isRunning { pause() } else { start() }
            } label: {
                Image(systemName: isRunning ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)

            Text(timeString)
                .font(.headline.monospacedDigit())
                .foregroundStyle(didFinish ? Color.accentColor : .primary)

            if didFinish {
                Text("Done")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            if remaining != minutes * 60 || isRunning {
                Button {
                    reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12))
        .clipShape(Capsule())
        .onReceive(ticker) { _ in
            tick()
        }
        .onDisappear {
            cancelNotification()
        }
    }

    private var timeString: String {
        let minutes = remaining / 60
        let seconds = remaining % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    // MARK: - Timer control

    private func start() {
        guard remaining > 0 else { return }
        endDate = Date().addingTimeInterval(TimeInterval(remaining))
        scheduleNotification(after: remaining)
    }

    private func pause() {
        syncRemaining()
        endDate = nil
        cancelNotification()
    }

    private func reset() {
        remaining = max(0, minutes) * 60
        didFinish = false
        endDate = nil
        cancelNotification()
    }

    private func tick() {
        guard isRunning else { return }
        syncRemaining()
        if remaining == 0 {
            endDate = nil
            didFinish = true
            #if canImport(UIKit)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
        }
    }

    /// Recompute the countdown from the wall clock, so time spent in the
    /// background (when the ticker is suspended) is accounted for.
    private func syncRemaining() {
        guard let endDate else { return }
        remaining = max(0, Int(endDate.timeIntervalSinceNow.rounded()))
    }

    // MARK: - Notifications

    private func scheduleNotification(after seconds: Int) {
        guard seconds > 0 else { return }
        let center = UNUserNotificationCenter.current()
        Task {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Timer's up! ⏰"
            content.body = "Your \(minutes)-minute step timer is done. Back to the kitchen! 🍳"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: TimeInterval(seconds),
                repeats: false
            )
            try? await center.add(
                UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger)
            )
        }
    }

    private func cancelNotification() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notificationID])
    }
}

#Preview {
    StepTimerView(minutes: 1)
        .padding()
}

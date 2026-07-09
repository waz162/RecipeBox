import SwiftUI

/// A compact, in-app countdown timer for a recipe step. Live only — it counts
/// down while the app is open (no background notifications).
struct StepTimerView: View {
    let minutes: Int

    @State private var remaining: Int
    @State private var isRunning = false
    @State private var didFinish = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(minutes: Int) {
        self.minutes = minutes
        _remaining = State(initialValue: max(0, minutes) * 60)
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                if didFinish { reset() }
                isRunning.toggle()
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
            guard isRunning, remaining > 0 else { return }
            remaining -= 1
            if remaining == 0 {
                isRunning = false
                didFinish = true
                #if canImport(UIKit)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif
            }
        }
    }

    private var timeString: String {
        let minutes = remaining / 60
        let seconds = remaining % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    private func reset() {
        remaining = max(0, minutes) * 60
        didFinish = false
        isRunning = false
    }
}

#Preview {
    StepTimerView(minutes: 1)
        .padding()
}

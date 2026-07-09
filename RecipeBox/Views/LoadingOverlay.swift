import SwiftUI

/// Full-screen dimmed overlay with a spinner and a short status label.
/// Shared by the import flow and the AI transform/tagging flows.
struct LoadingOverlay: View {
    let label: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                Text(label)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
    }
}

#Preview {
    LoadingOverlay(label: "Reading the page… 📖")
}

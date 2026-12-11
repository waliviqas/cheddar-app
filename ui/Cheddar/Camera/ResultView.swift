import SwiftUI

/*
This view's only job is: tell a Pro player no shots were found in their recording, and let them film again with the same
corners.
*/
struct ResultView: View {
    let onAgain: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("No shots found")
                .font(.title.bold())
            Button("Try Again", action: onAgain)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)
        }
        .padding(32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

#Preview {
    ResultView {}
}

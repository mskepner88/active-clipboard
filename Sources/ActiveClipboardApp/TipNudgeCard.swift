import ActiveClipboardCore
import SwiftUI

struct TipNudgeCard: View {
    var onLeaveTip: () -> Void
    var onNotNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TipNudge.message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(TipNudge.tipButtonTitle, action: onLeaveTip)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button(TipNudge.dismissButtonTitle, action: onNotNow)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.12))
        )
    }
}

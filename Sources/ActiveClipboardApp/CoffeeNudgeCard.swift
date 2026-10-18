import ActiveClipboardCore
import SwiftUI

struct CoffeeNudgeCard: View {
    var onBuy: () -> Void
    var onNotNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TipJarNudge.message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(TipJarNudge.buyButtonTitle, action: onBuy)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button(TipJarNudge.dismissButtonTitle, action: onNotNow)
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

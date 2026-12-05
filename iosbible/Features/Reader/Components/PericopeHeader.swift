import BibleKit
import SwiftUI

/// A section heading above a verse.
struct PericopeHeader: View {
    let block: PericopeBlock
    let style: ReaderStyle

    var body: some View {
        VStack(spacing: 2) {
            Text(block.title)
                .font(style.bodyFont(scale: 0.95, weight: .bold))
                .foregroundStyle(style.theme.text)
            if !block.parallels.isEmpty {
                Text(block.parallels.joined(separator: "; "))
                    .font(.system(size: style.textSize * 0.7))
                    .foregroundStyle(style.theme.secondaryText)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
    }
}

import SwiftUI

/// Original placeholder brand mark: a stylized soundwave inside a soft gradient
/// tile. Swap for a real asset later by replacing this view.
public struct LogoMark: View {
    public var size: CGFloat
    public init(size: CGFloat = 26) { self.size = size }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.45, green: 0.50, blue: 1.0),
                             Color(red: 0.62, green: 0.36, blue: 0.96)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            HStack(spacing: size * 0.095) {
                bar(0.42); bar(0.78); bar(1.0); bar(0.64); bar(0.34)
            }
        }
        .frame(width: size, height: size)
    }

    private func bar(_ h: CGFloat) -> some View {
        Capsule()
            .fill(.white)
            .frame(width: size * 0.11, height: size * 0.6 * h)
    }
}

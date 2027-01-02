import SwiftUI

/// A card's action (2027-01-02): a quiet capsule, or a bright one for the
/// answer a click on the card is mostly for. Fills its share of the row.
struct CardButton: View {
    static let height: CGFloat = 26

    let title: String
    var isProminent = false
    let contentColor: Color
    let reduceMotion: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isProminent ? Color.black : contentColor)
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
                .background(Capsule().fill(contentColor.opacity(isProminent ? 0.92 : 0.15)))
                .contentShape(Capsule())
        }
        .buttonStyle(ListRowButtonStyle(reduceMotion: reduceMotion))
    }
}

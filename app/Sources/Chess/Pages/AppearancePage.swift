import SwiftUI

/// Settings: its own page, not the board page with other cards. The
/// choices sit in a column on the left; the right is a preview board that
/// shows them as you pick.
struct AppearancePage: View {
    var body: some View {
        HStack(alignment: .top, spacing: 32) {
            AppearancePanel().frame(width: 380)
            SettingsPreview()
        }
        .padding(.vertical, 20)
        .frame(maxWidth: 1180, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
    }
}

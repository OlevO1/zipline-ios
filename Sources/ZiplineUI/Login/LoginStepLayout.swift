import SwiftUI
import UIKit

/// Shared layout of the sign-in steps: a readable column, vertically centered in the space above the keyboard.
struct LoginStepLayout<Content: View>: View {
    var title: String?
    var subtitle: String?
    /// Shows the app icon above the title (first step only).
    var showsAppMark = false
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: Theme.spacing) {
                    header
                    content
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 24)
                .padding(.vertical, Theme.spacing)
                // At least as tall as the screen, so the column sits in the middle instead of under the top bar.
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground)
    }

    @ViewBuilder private var header: some View {
        if showsAppMark || title != nil || subtitle != nil {
            VStack(spacing: Theme.smallSpacing) {
                // The rendered Liquid Glass mark (rounded corners built in), from this module's resources.
                if showsAppMark, let icon = UIImage(named: "LoginMark", in: .module, with: nil) {
                    Image(uiImage: icon)
                        .resizable()
                        .frame(width: 84, height: 84)
                        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                        .padding(.bottom, Theme.smallSpacing)
                        .accessibilityHidden(true)
                }
                if let title {
                    Text(title)
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, Theme.spacing)
        }
    }
}

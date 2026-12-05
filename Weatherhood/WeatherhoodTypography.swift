import SwiftUI
import CoreText
import UIKit

/// Pixel display typography with a readable Korean text face for paragraphs and inputs.
enum WeatherhoodTypography {
    enum Family { case standard, weeklyPixel }
    enum Weight { case regular, bold }
    static let regularName = "LINESeedSansKR-Regular"
    static let boldName = "LINESeedSansKR-Bold"
    static let pixelRegularName = "Galmuri11-Regular"
    static let pixelBoldName = "Galmuri11-Bold"

    private static func isReadingStyle(_ style: Font.TextStyle, weight: Weight) -> Bool {
        guard weight == .regular else { return false }
        switch style {
        case .body, .callout, .subheadline: return true
        default: return false
        }
    }

    static func font(_ style: Font.TextStyle = .body, weight: Weight = .regular,
                     family: Family = .standard) -> Font {
        let size: CGFloat
        switch style {
        case .largeTitle: size = 34
        case .title: size = 28
        case .title2: size = 22
        case .title3: size = 20
        case .headline, .body: size = 17
        case .callout: size = 16
        case .subheadline: size = 15
        case .footnote: size = 13
        case .caption: size = 12
        case .caption2: size = 11
        @unknown default: size = 17
        }
        if family == .weeklyPixel {
            return .custom(weight == .bold ? pixelBoldName : pixelRegularName,
                           size: style == .largeTitle ? 36 : max(12, size), relativeTo: style)
        }
        if isReadingStyle(style, weight: weight) {
            return .custom(regularName, size: size, relativeTo: style)
        }
        return font(size: size, relativeTo: style, weight: weight)
    }

    static func font(size: CGFloat, relativeTo style: Font.TextStyle = .body,
                     weight: Weight = .regular) -> Font {
        .custom(weight == .bold ? pixelBoldName : pixelRegularName, size: max(14, size), relativeTo: style)
    }

    /// Only for sizes already scaled with @ScaledMetric. Avoids applying Dynamic Type twice.
    static func scaledFont(size: CGFloat, weight: Weight = .regular) -> Font {
        .custom(weight == .bold ? pixelBoldName : pixelRegularName, fixedSize: size)
    }

    @MainActor static func registerFonts() {
        for (file, name) in [("LINESeedKR-Rg", regularName), ("LINESeedKR-Bd", boldName),
                             ("Galmuri11", pixelRegularName), ("Galmuri11-Bold", pixelBoldName)] {
            guard UIFont(name: name, size: 17) == nil else { continue }
            guard let url = Bundle.main.url(forResource: file, withExtension: "ttf", subdirectory: "Fonts") else {
                preconditionFailure("Missing bundled font: \(file)")
            }
            var error: Unmanaged<CFError>?
            let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
            precondition(registered && UIFont(name: name, size: 17) != nil,
                         "Font registration failed: \(String(describing: error))")
        }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline)
            .scaledFont(for: UIFont(name: pixelBoldName, size: 17)!)]
        appearance.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle)
            .scaledFont(for: UIFont(name: pixelBoldName, size: 34)!)]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }
}

import AppKit
import CoreText
import SwiftUI

/// Satoshi is bundled with the app and set for every label except the combo
/// burst, which keeps its own lettering.
enum Satoshi {
    private static let registered: Void = {
        let bundle: Bundle = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        let urls = bundle.urls(forResourcesWithExtension: "otf", subdirectory: "Artwork/Fonts") ?? []
        // Fails harmlessly if the same face is already installed for the user.
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
    }()

    private static func name(_ weight: NSFont.Weight) -> String {
        switch weight.rawValue {
        case ..<NSFont.Weight.medium.rawValue: "Satoshi-Regular"
        case ..<NSFont.Weight.semibold.rawValue: "Satoshi-Medium"
        default: "Satoshi-Bold"
        }
    }

    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular, tabularDigits: Bool = false) -> NSFont {
        _ = registered
        guard var font = NSFont(name: name(weight), size: size) else {
            return tabularDigits ? .monospacedDigitSystemFont(ofSize: size, weight: weight)
                                 : .systemFont(ofSize: size, weight: weight)
        }
        if tabularDigits {
            let descriptor = font.fontDescriptor.addingAttributes([.featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector,
            ]]])
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        return font
    }

    static func swiftUI(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> Font {
        Font(font(size, weight))
    }
}

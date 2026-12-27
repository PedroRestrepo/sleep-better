import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Nightlock

/// iOS paints system controls (alerts, toggles, the Settings back button) with the asset
/// catalogs' `AccentColor`; everything we draw uses `Theme.accent`. They must be the same colour.
struct ThemeTests {
    /// The repo root, found from this file's path at build time.
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    func components(of catalog: String) throws -> [Double] {
        let url = root.appendingPathComponent("\(catalog)/Assets.xcassets/AccentColor.colorset/Contents.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let colors = try #require(json?["colors"] as? [[String: Any]])
        let color = try #require(colors.first?["color"] as? [String: Any])
        let parts = try #require(color["components"] as? [String: String])
        return try ["red", "green", "blue"].map { try #require(Double(parts[$0] ?? "")) }
    }

    func themeAccent() -> [Double] {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(Theme.accent).getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b].map(Double.init)
    }

    @Test(arguments: ["App", "Watch"])
    func accentColorAssetMatchesTheme(catalog: String) throws {
        let asset = try components(of: catalog)
        for (x, y) in zip(asset, themeAccent()) {
            #expect(abs(x - y) < 0.002, "\(catalog) AccentColor differs from Theme.accent")
        }
    }
}

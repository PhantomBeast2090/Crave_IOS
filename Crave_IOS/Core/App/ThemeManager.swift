import Foundation
import Observation
import SwiftUI

/// App-wide appearance preference (mirrors Android ThemeMode SYSTEM/LIGHT/DARK)
/// paired with Crave Campus Street Market Day / Night Market branding.
nonisolated enum AppThemeMode: String, Sendable, CaseIterable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var marketDisplayName: String {
        switch self {
        case .system: return "Auto (Campus Time)"
        case .light: return "Day Market"
        case .dark: return "Night Market"
        }
    }

    var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
@Observable
final class ThemeManager {
    static let shared = ThemeManager()

    private static let storageKey = "crave.themeMode"

    var mode: AppThemeMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: Self.storageKey)
        }
    }

    /// Monotonic token observed by `MarketThemeTransitionOverlay` to trigger a
    /// brief animated Day ↔ Night atmospheric sweep on manual toggles.
    private(set) var transitionID: Int = 0
    private(set) var transitionToNight: Bool = false

    private init() {
        // QA/UI-test override: `-crave-appearance light|dark|system`.
        // Documented for screenshots and automated verification; the stored
        // preference wins when no launch argument is present.
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-crave-appearance"),
           args.indices.contains(index + 1),
           let forced = AppThemeMode(rawValue: args[index + 1].uppercased()) {
            self.mode = forced
            return
        }
        let raw = UserDefaults.standard.string(forKey: Self.storageKey) ?? ""
        self.mode = AppThemeMode(rawValue: raw) ?? .system
    }

    var colorScheme: ColorScheme? { mode.colorScheme }

    func isNightMarket(for currentScheme: ColorScheme) -> Bool {
        switch mode {
        case .dark: return true
        case .light: return false
        case .system: return currentScheme == .dark
        }
    }

    /// One-tap Day Market ↔ Night Market toggle with atmospheric sweep token.
    func toggleDayNight(currentScheme: ColorScheme) {
        let goingNight = !isNightMarket(for: currentScheme)
        transitionToNight = goingNight
        transitionID &+= 1
        mode = goingNight ? .dark : .light
    }

    /// Explicit mode selection with animated sweep when shifting light/dark polarity.
    func setMode(_ newMode: AppThemeMode, currentScheme: ColorScheme) {
        guard newMode != mode else { return }
        transitionToNight = (newMode == .dark) || (newMode == .system && currentScheme == .light)
        transitionID &+= 1
        mode = newMode
    }
}

import UIKit

/// The iPad's menu bar: the four ways into the app that every screen already offers by touch. The commands travel the
/// responder chain to the root container, so a screen that is not showing leaves its command dimmed instead of
/// advertising a key that does nothing.
@MainActor
enum MainMenu {
    static let playMenuIdentifier = UIMenu.Identifier("cc.midgarcorp.appofthedead.menu.play")

    static func install(in builder: UIMenuBuilder) {
        guard builder.system == .main else { return }
        installPlayMenu(in: builder)
        installSettings(in: builder)
    }

    private static func installPlayMenu(in builder: UIMenuBuilder) {
        let play = UIMenu(title: String(localized: "Play"), identifier: playMenuIdentifier, children: [
            command(
                String(localized: "The Judgment"),
                input: "j",
                action: #selector(AdaptiveNavigationContainer.showJudgmentFromMenu(_:))
            ),
            command(
                String(localized: "Today's Omen"),
                input: "d",
                modifiers: [.command, .shift],
                action: #selector(AdaptiveNavigationContainer.showDailyOmenFromMenu(_:))
            ),
            command(
                String(localized: "Oracle"),
                input: "o",
                modifiers: [.command, .shift],
                action: #selector(AdaptiveNavigationContainer.showOracleFromMenu(_:))
            ),
        ])
        if builder.menu(for: .view) != nil {
            builder.insertSibling(play, afterMenu: .view)
        } else {
            builder.insertChild(play, atStartOfMenu: .application)
        }
    }

    private static func installSettings(in builder: UIMenuBuilder) {
        let settings = UICommand(
            title: String(localized: "Settings…"),
            action: #selector(AdaptiveNavigationContainer.showSettingsFromMenu(_:))
        )
        let menu = UIMenu(options: .displayInline, children: [settings])
        if builder.menu(for: .preferences) != nil {
            builder.replace(menu: .preferences, with: menu)
        } else {
            builder.insertChild(menu, atStartOfMenu: .application)
        }
    }

    private static func command(
        _ title: String,
        input: String,
        modifiers: UIKeyModifierFlags = .command,
        action: Selector
    ) -> UIKeyCommand {
        UIKeyCommand(title: title, action: action, input: input, modifierFlags: modifiers)
    }
}

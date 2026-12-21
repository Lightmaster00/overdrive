import XCTest
@testable import Overdrive

final class PaletteAndConfigTests: XCTestCase {
    private let entries = [
        PaletteSearch.Entry(id: "hidden", title: "Afficher les fichiers cachés", detail: "Affiche ou masque les fichiers cachés.", category: "Finder"),
        PaletteSearch.Entry(id: "dark", title: "Mode sombre", detail: "Bascule l'apparence.", category: "Affichage et apparence"),
        PaletteSearch.Entry(id: "center", title: "Centrer la fenêtre", detail: "La place au milieu de son écran.", category: "Fenêtres"),
        PaletteSearch.Entry(id: "terminal", title: "Ouvrir le Terminal ici", detail: "Ouvre le Terminal dans le dossier.", category: "Finder"),
    ]

    private func ids(_ query: String) -> [String] { PaletteSearch.rank(entries, query: query).map(\.id) }

    func testFindsByTitleWordsAccentsAndCategory() {
        XCTAssertEqual(ids("mode").first, "dark")
        XCTAssertEqual(ids("caches").first, "hidden")          // "cachés", accent typed or not
        XCTAssertEqual(ids("FENETRE"), ["center"])
        XCTAssertEqual(ids("terminal ouvrir"), ["terminal"])   // words in any order
        XCTAssertEqual(Set(ids("finder")), ["hidden", "terminal"])
        XCTAssertEqual(ids("xyzzy"), [])
        XCTAssertEqual(ids("").count, entries.count)
    }

    func testTitleStartBeatsAWordInside() {
        let list = [
            PaletteSearch.Entry(id: "inside", title: "Ouvrir le Terminal", detail: "", category: ""),
            PaletteSearch.Entry(id: "start", title: "Terminal à la volée", detail: "", category: ""),
        ]
        XCTAssertEqual(PaletteSearch.rank(list, query: "term").map(\.id), ["start", "inside"])
    }

    private func suite() -> UserDefaults {
        let name = "overdrive.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        addTeardownBlock { d.removePersistentDomain(forName: name) }
        return d
    }

    func testSettingsFileRoundTrip() throws {
        let from = suite()
        from.set(true, forKey: "tool.finder.cutPaste")
        from.set(42, forKey: "option.dock.delay")
        from.set(["com.apple.Safari"], forKey: "option.appLaunchers")
        from.set("49:6400", forKey: "shortcut.palette")
        from.set(true, forKey: "shortcuts.playSound")
        from.set("Dark", forKey: "SomethingElse")

        let settings = try ConfigFile.read(ConfigFile.export(from: from))
        XCTAssertNil(settings["SomethingElse"])
        XCTAssertEqual(settings.count, 5)

        let to = suite()
        to.set(true, forKey: "tool.old.tweak")
        to.set("kept", forKey: "NotOurs")
        ConfigFile.apply(settings, to: to)
        XCTAssertEqual(to.object(forKey: "tool.finder.cutPaste") as? Bool, true)
        XCTAssertEqual(to.object(forKey: "option.dock.delay") as? Int, 42)
        XCTAssertEqual(to.stringArray(forKey: "option.appLaunchers"), ["com.apple.Safari"])
        XCTAssertEqual(to.string(forKey: "shortcut.palette"), "49:6400")
        XCTAssertNil(to.object(forKey: "tool.old.tweak"), "replaced, not merged")
        XCTAssertEqual(to.string(forKey: "NotOurs"), "kept")
    }

    func testRefusesWhatIsNotASettingsFile() throws {
        XCTAssertThrowsError(try ConfigFile.read(Data("hello".utf8)))
        let other = try PropertyListSerialization.data(fromPropertyList: ["app": "Other", "settings": [:]], format: .xml, options: 0)
        XCTAssertThrowsError(try ConfigFile.read(other))
        // Foreign keys and odd values inside a real file are left out.
        let mixed = try PropertyListSerialization.data(fromPropertyList: [
            "app": "Overdrive", "version": 1,
            "settings": ["tool.a": true, "AppleInterfaceStyle": "Dark", "option.b": ["x": 1], "option.c": [1, 2]],
        ], format: .xml, options: 0)
        XCTAssertEqual(Array(try ConfigFile.read(mixed).keys), ["tool.a"])
    }
}

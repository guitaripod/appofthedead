import AppOfTheDeadCore
import Foundation

/// What the sidebar tells about the person, read from the database in one go off the main thread: where they are on every
/// path, the lesson that is next, the books they are in the middle of, the guides they asked, and what they got wrong.
nonisolated struct AotdSidebarRecord: Equatable, Sendable {
    var level = 1
    var streak = 0
    /// Every tradition: the walked ones first, the one touched last at the front, then the rest in the app's order.
    var paths: [Path] = []
    var books: [Book] = []
    /// Every guide of the Oracle: the ones asked first, the one asked last at the front, then the rest by name.
    var guides: [Guide] = []
    var mistakes: Mistakes?
    /// What the database wrote down as bought, which opens a path on Home whatever the store answers.
    var purchases: Set<ProductIdentifier> = []

    var ownsEverything: Bool { purchases.contains(.ultimateEnlightenment) }

    func owns(path id: String) -> Bool {
        ownsEverything || purchases.contains { $0.beliefSystemId == id }
    }

    struct Path: Equatable, Sendable {
        var id: String
        var name: String
        var icon: String
        var color: String
        var done = 0
        var lessons = 0
        var isStarted = false
        var isMastered = false
        /// The lesson to do next and its place among them; nil once every lesson is done.
        var next: Lesson?

        var progress: Double { lessons > 0 ? Double(done) / Double(lessons) : 0 }
    }

    struct Lesson: Equatable, Sendable {
        var number: Int
        var title: String
    }

    struct Book: Equatable, Sendable {
        var id: String
        var pathId: String
        var title: String
        var progress: Double
    }

    struct Guide: Equatable, Sendable {
        var id: String
        var name: String
        var isAsked = false
    }

    /// Answers waiting to be tried again, and the path that holds most of them.
    struct Mistakes: Equatable, Sendable {
        var count: Int
        var pathId: String
        var pathName: String
    }

    static let booksShown = 2
    private static let guidesRemembered = 3

    @concurrent
    static func read(from database: DatabaseManager = .shared) async -> AotdSidebarRecord {
        make(from: database, deities: AotdSidebarArt.deities)
    }

    static func make(from database: DatabaseManager, deities: [String: Deity]) -> AotdSidebarRecord {
        var record = AotdSidebarRecord()
        let traditions = database.loadBeliefSystems()
        guard let user = database.fetchUser() else {
            record.paths = paths(traditions, progress: [])
            record.guides = guides(deities, asked: [])
            return record
        }
        record.level = user.currentLevel
        record.streak = user.currentStreak
        do {
            record.paths = paths(traditions, progress: try database.getUserProgress(userId: user.id))
            record.books = try database.getOpenBooks(userId: user.id, limit: booksShown).map {
                Book(id: $0.id, pathId: $0.beliefSystemId, title: $0.title, progress: $0.readingProgress)
            }
            record.guides = guides(deities, asked: try database.getConsultedDeities(userId: user.id, limit: guidesRemembered))
            record.mistakes = mistakes(try database.getMistakeCounts(userId: user.id), in: traditions)
            record.purchases = try database.getRecordedPurchases(userId: user.id)
        } catch {
            Diagnostics.logError(error, context: "Reading what the sidebar lists", category: .database)
        }
        return record
    }

    static func paths(_ traditions: [BeliefSystem], progress: [Progress]) -> [Path] {
        let byTradition = Dictionary(grouping: progress, by: \.beliefSystemId)
        let known = Dictionary(traditions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let walked = Progress.pathsLatestFirst(in: progress).filter { known[$0] != nil }
        let ahead = traditions.map(\.id).filter { byTradition[$0] == nil }
        return (walked + ahead).compactMap { id in
            known[id].map { path($0, records: byTradition[id] ?? []) }
        }
    }

    private static func path(_ tradition: BeliefSystem, records: [Progress]) -> Path {
        let map = PathMapViewModel(beliefSystem: tradition) { records }
        var path = Path(id: tradition.id, name: tradition.name, icon: tradition.icon, color: tradition.color)
        path.done = map.completedCount
        path.lessons = map.nodes.count
        path.isStarted = !records.isEmpty
        if case .mastered = map.crown { path.isMastered = true }
        path.next = map.focusIndex.map { Lesson(number: $0 + 1, title: map.nodes[$0].title) }
        return path
    }

    static func guides(_ deities: [String: Deity], asked: [String]) -> [Guide] {
        let remembered = asked.compactMap { deities[$0] }
        let rest = deities.values.filter { !asked.contains($0.id) }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        return remembered.map { Guide(id: $0.id, name: $0.name, isAsked: true) }
            + rest.map { Guide(id: $0.id, name: $0.name) }
    }

    static func mistakes(_ counts: [String: Int], in traditions: [BeliefSystem]) -> Mistakes? {
        let known = traditions.filter { counts[$0.id, default: 0] > 0 }
        guard let heaviest = known.max(by: { counts[$0.id, default: 0] < counts[$1.id, default: 0] }) else { return nil }
        return Mistakes(count: known.reduce(0) { $0 + counts[$1.id, default: 0] }, pathId: heaviest.id, pathName: heaviest.name)
    }
}

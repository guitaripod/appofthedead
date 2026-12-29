import AppOfTheDeadCore
import XCTest
@testable import aotd

@MainActor final class AotdSidebarRecordTests: XCTestCase {
    private var database: DatabaseManager!
    private let deities = AotdSidebarArt.deities

    override func setUp() async throws {
        try await super.setUp()
        database = DatabaseManager(inMemory: true)
        database.setContentLoader(ContentLoader())
    }

    override func tearDown() async throws {
        database = nil
        try await super.tearDown()
    }

    private func finish(_ lesson: String, of path: String, by user: String, at time: TimeInterval) throws {
        var progress = Progress(userId: user, beliefSystemId: path, lessonId: lesson)
        progress.markCompleted(score: 100)
        progress.updatedAt = Date(timeIntervalSince1970: time)
        let record = progress
        try database.dbQueue.write { db in
            var record = record
            try record.insert(db)
        }
    }

    private func read(_ id: String, of path: String, by user: String, share: Double, at time: TimeInterval, isCompleted: Bool = false) throws {
        let moment = Date(timeIntervalSince1970: time)
        try database.saveBook(Book(
            id: id, beliefSystemId: path, title: id, author: "", chapters: [], totalWords: 0, estimatedReadingTime: 0,
            createdAt: moment, updatedAt: moment))
        let progress = BookProgress(
            id: id, userId: user, bookId: id, readingProgress: share, lastReadAt: moment, isCompleted: isCompleted,
            createdAt: moment, updatedAt: moment)
        try database.dbQueue.write { try progress.insert($0) }
    }

    private func ask(_ deity: String, by user: String, at time: TimeInterval) throws {
        var consultation = OracleConsultation(userId: user, deityId: deity)
        consultation.consultationDate = Date(timeIntervalSince1970: time)
        consultation.createdAt = consultation.consultationDate
        try database.saveOracleConsultation(consultation)
    }

    func testSomeoneNewSeesEveryTraditionAndEveryGuide() {
        let record = AotdSidebarRecord.make(from: database, deities: deities)
        XCTAssertEqual(record.paths.map(\.id), database.loadBeliefSystems().map(\.id))
        XCTAssertEqual(record.guides.count, deities.count)
        XCTAssertTrue(record.guides.allSatisfy { !$0.isAsked })
        XCTAssertTrue(record.books.isEmpty)
        XCTAssertNil(record.mistakes)
    }

    func testThePathTouchedLastLeadsAndKnowsItsNextLesson() throws {
        let user = try database.createAnonymousUser()
        let traditions = database.loadBeliefSystems()
        let first = try XCTUnwrap(traditions.first { $0.id == "judaism" })
        let last = try XCTUnwrap(traditions.first { $0.id == "norse" })
        try finish(first.lessons[0].id, of: first.id, by: user.id, at: 10)
        try finish(last.lessons[0].id, of: last.id, by: user.id, at: 20)
        let record = AotdSidebarRecord.make(from: database, deities: deities)
        XCTAssertEqual(record.paths.prefix(2).map(\.id), ["norse", "judaism"])
        XCTAssertEqual(record.paths.count, traditions.count)
        XCTAssertEqual(record.paths[0].done, 1)
        XCTAssertEqual(record.paths[0].lessons, last.lessons.count)
        XCTAssertEqual(record.paths[0].next?.number, 2)
        XCTAssertFalse(record.paths[0].isMastered)
        XCTAssertFalse(record.paths[2].isStarted)
    }

    func testTheBooksInTheMiddleComeLastReadFirst() throws {
        let user = try database.createAnonymousUser()
        try read("old", of: "norse", by: user.id, share: 0.2, at: 10)
        try read("newest", of: "judaism", by: user.id, share: 0.6, at: 40)
        try read("newer", of: "islam", by: user.id, share: 0.1, at: 30)
        try read("finished", of: "shinto", by: user.id, share: 1, at: 50, isCompleted: true)
        try read("untouched", of: "taoism", by: user.id, share: 0, at: 60)
        try read("someone else's", of: "sikhism", by: "another", share: 0.5, at: 70)
        let books = AotdSidebarRecord.make(from: database, deities: deities).books
        XCTAssertEqual(books, [
            .init(id: "newest", pathId: "judaism", title: "newest", progress: 0.6),
            .init(id: "newer", pathId: "islam", title: "newer", progress: 0.1),
        ])
    }

    func testTheGuidesAskedLastComeFirstAndOnlyOnce() throws {
        let user = try database.createAnonymousUser()
        var stranger = User()
        stranger.id = "another"
        let another = stranger
        try database.dbQueue.write { db in
            var record = another
            try record.insert(db)
        }
        let ids = deities.keys.sorted()
        try ask(ids[4], by: user.id, at: 10)
        try ask(ids[2], by: user.id, at: 20)
        try ask(ids[4], by: user.id, at: 30)
        try ask(ids[0], by: "another", at: 40)
        XCTAssertEqual(try database.getConsultedDeities(userId: user.id, limit: 3), [ids[4], ids[2]])
        let guides = AotdSidebarRecord.make(from: database, deities: deities).guides
        XCTAssertEqual(guides.filter(\.isAsked).map(\.id), [ids[4], ids[2]])
        XCTAssertEqual(guides.prefix(2).map(\.id), [ids[4], ids[2]])
        XCTAssertEqual(Set(guides.map(\.id)).count, deities.count)
    }

    func testTheMistakesCountEveryPathAndLeadToTheHeaviest() throws {
        let user = try database.createAnonymousUser()
        for question in ["a", "b"] {
            try database.saveMistake(userId: user.id, beliefSystemId: "norse", questionId: question, incorrectAnswer: "x", correctAnswer: "y")
        }
        try database.saveMistake(userId: user.id, beliefSystemId: "judaism", questionId: "c", incorrectAnswer: "x", correctAnswer: "y")
        let mistakes = try XCTUnwrap(AotdSidebarRecord.make(from: database, deities: deities).mistakes)
        XCTAssertEqual(mistakes.count, 3)
        XCTAssertEqual(mistakes.pathId, "norse")
        XCTAssertNil(AotdSidebarRecord.mistakes(["atlantis": 4], in: database.loadBeliefSystems()), "a path the app no longer has is not named")
    }

    private func buy(_ product: ProductIdentifier, by user: String, isActive: Bool = true) throws {
        var purchase = Purchase(userId: user, productId: product.rawValue, transactionId: product.rawValue)
        purchase.isActive = isActive
        let record = purchase
        try database.dbQueue.write { db in
            var record = record
            try record.insert(db)
        }
    }

    func testAPathBoughtBeforeTheStoreAnsweredIsOwned() throws {
        let user = try database.createAnonymousUser()
        try buy(.norse, by: user.id)
        try buy(.greek, by: user.id, isActive: false)
        let record = AotdSidebarRecord.make(from: database, deities: deities)
        XCTAssertTrue(record.owns(path: "norse"))
        XCTAssertFalse(record.owns(path: "greek-underworld"))
        XCTAssertFalse(record.ownsEverything)
    }

    func testTheUltimateUnlockOwnsEveryPath() throws {
        let user = try database.createAnonymousUser()
        try buy(.ultimateEnlightenment, by: user.id)
        let record = AotdSidebarRecord.make(from: database, deities: deities)
        XCTAssertTrue(record.ownsEverything)
        XCTAssertTrue(record.paths.allSatisfy { record.owns(path: $0.id) })
    }
}

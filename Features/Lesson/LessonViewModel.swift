import UIKit
import MidgarCore
import AppOfTheDeadCore

protocol LessonViewModelDelegate: AnyObject {
    func lessonViewModelDidRequestQuiz(_ viewModel: LessonViewModel, questions: [Question])
    func lessonViewModelDidRequestExit(_ viewModel: LessonViewModel)
}

final class LessonViewModel {
    
    weak var delegate: LessonViewModelDelegate?
    
    private let lesson: Lesson
    private let beliefSystem: BeliefSystem
    private let currentLessonIndex: Int
    private let totalLessons: Int
    
    var lessonTitle: String {
        lesson.title
    }
    
    var lessonContent: String {
        lesson.content
    }
    
    var keyTerms: [String] {
        lesson.keyTerms
    }
    
    var progress: Float {
        Float(currentLessonIndex) / Float(totalLessons)
    }
    
    var beliefSystemColor: UIColor? {
        PapyrusDesignSystem.Colors.tradition(beliefSystem.color)
    }
    
    var beliefSystemId: String {
        beliefSystem.id
    }

    var beliefSystemName: String {
        beliefSystem.name
    }

    /// "Lesson 2 of 8", for the eyebrow over the first card.
    var lessonPosition: String {
        String(localized: "Lesson \(currentLessonIndex + 1) of \(totalLessons)")
    }

    /// The lesson's text in short cards of a few sentences, read one at a time.
    lazy var cards: [String] = Self.cards(from: lesson.content)

    /// Groups whole sentences into cards of about `targetLength` characters; a sentence longer than that gets a card
    /// of its own. Without a length, a card holds about 280 characters of a spaced script and half that of Chinese or
    /// Japanese, whose characters each carry a word or more, and those sentences join without a space.
    static func cards(from content: String, targetLength: Int? = nil) -> [String] {
        var sentences: [String] = []
        content.enumerateSubstrings(in: content.startIndex..., options: .bySentences) { substring, _, _, _ in
            let sentence = (substring ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty { sentences.append(sentence) }
        }
        let dense = isDenseScript(content)
        let limit = targetLength ?? (dense ? 140 : 280)
        let separator = dense ? "" : " "
        var cards: [String] = []
        var current = ""
        for sentence in sentences {
            if current.isEmpty {
                current = sentence
            } else if current.count + sentence.count + separator.count <= limit {
                current += separator + sentence
            } else {
                cards.append(current)
                current = sentence
            }
        }
        if !current.isEmpty { cards.append(current) }
        return cards.isEmpty ? [content] : cards
    }

    /// Whether most of `content` is Chinese characters or Japanese kana.
    private static func isDenseScript(_ content: String) -> Bool {
        let letters = content.unicodeScalars.filter { $0.properties.isAlphabetic }
        let dense = letters.filter { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) }
        return !letters.isEmpty && dense.count * 2 > letters.count
    }

    init(lesson: Lesson, beliefSystem: BeliefSystem, currentLessonIndex: Int, totalLessons: Int) {
        self.lesson = lesson
        self.beliefSystem = beliefSystem
        self.currentLessonIndex = currentLessonIndex
        self.totalLessons = totalLessons
    }
    
    func continueToQuiz() {
        delegate?.lessonViewModelDidRequestQuiz(self, questions: lesson.questions)
    }
    
    func exitLearningPath() {
        MidgarLog.debug("LessonViewModel - exitLearningPath called", metadata: ["delegateExists": delegate != nil], category: .viewModel)
        delegate?.lessonViewModelDidRequestExit(self)
        MidgarLog.debug("LessonViewModel - Called delegate.lessonViewModelDidRequestExit", category: .viewModel)
    }
}


import Foundation
import MidgarCore
import os
import AppOfTheDeadCore

/// Loads the bundled belief systems, achievements and deities and keeps them in memory.
///
/// The loader is shared between the main thread and the background book generation, so the three caches sit behind
/// one lock, which is what makes it `Sendable`.
nonisolated final class ContentLoader: Sendable {
    private struct Cache {
        var beliefSystems: [BeliefSystem]?
        var achievements: [Achievement]?
        var deities: [String: Deity]?
        var pathPreviews: [String: PathPreview]?
    }

    private let cache = OSAllocatedUnfairLock(initialState: Cache())

    nonisolated struct DeityData: Codable {
        let deities: [String: Deity]
    }
    
    func loadBeliefSystems() -> [BeliefSystem] {
        if let cached = cache.withLock({ $0.beliefSystems }) {
            return cached
        }
        
        var beliefSystems: [BeliefSystem] = []
        
        
        let beliefSystemIds = [
            "egyptian-afterlife", "greek-underworld", "norse", "aztec-mictlan",
            "judaism", "christianity", "islam", "hinduism", "buddhism",
            "zoroastrianism", "shinto", "taoism", "sikhism",
            "mandaeism", "wicca", "bahai", "tenrikyo", "aboriginal-dreamtime",
            "native-american-visions", "anthroposophy", "theosophy", "swedenborgian-visions"
        ]
        
        
        let bundle = Bundle(for: type(of: self))
        
        for beliefSystemId in beliefSystemIds {
            if let url = Self.contentURL(beliefSystemId, in: bundle),
               let jsonData = try? Data(contentsOf: url) {
                do {
                    let decoder = JSONDecoder()
                    let beliefSystem = try decoder.decode(BeliefSystem.self, from: jsonData)
                    beliefSystems.append(beliefSystem)
                } catch {
                    Diagnostics.logError(error, context: "ContentLoader.loadBeliefSystems",
                                     category: .content,
                                     additionalInfo: ["beliefSystemId": beliefSystemId])
                }
            }
        }
        
        
        
        let loaded = beliefSystems
        cache.withLock { $0.beliefSystems = loaded }
        return beliefSystems
    }
    
    func loadAchievements() -> [Achievement] {
        if let cached = cache.withLock({ $0.achievements }) {
            return cached
        }
        
        let bundle = Bundle(for: type(of: self))
        
        guard let url = Self.contentURL("achievements", in: bundle),
              let jsonData = try? Data(contentsOf: url) else {
            MidgarLog.error("Could not find achievements.json file in bundle", category: .content)
            return []
        }
        
        do {
            let decoder = JSONDecoder()
            let achievements = try decoder.decode([Achievement].self, from: jsonData)
            cache.withLock { $0.achievements = achievements }
            return achievements
        } catch {
            Diagnostics.logError(error, context: "ContentLoader.loadAchievements", category: .content)
            return []
        }
    }
    
    /// The language the lessons, quizzes, achievements and path previews are read in: the app's own localization when
    /// their translation ships in the bundle (`Resources/content-l10n/<language>/<name>.<language>.json`), else nil
    /// for the English originals.
    static var contentLanguage: String? {
        guard let language = Bundle.main.preferredLocalizations.first, language != "en",
              Bundle.main.url(forResource: "path_previews.\(language)", withExtension: "json") != nil else { return nil }
        return language
    }

    /// The bundled JSON named `name`, in the content language when it has been translated, else the English original.
    static func contentURL(_ name: String, in bundle: Bundle, language: String? = contentLanguage) -> URL? {
        if let language, let translated = bundle.url(forResource: "\(name).\(language)", withExtension: "json") {
            return translated
        }
        return bundle.url(forResource: name, withExtension: "json")
    }

    func reloadContent() {
        cache.withLock { $0 = Cache() }
    }
    
    func loadDeities() -> [String: Deity] {
        if let cached = cache.withLock({ $0.deities }) {
            return cached
        }
        
        
        var bundle = Bundle.main
        var path = bundle.path(forResource: "deity_prompts", ofType: "json")
        
        if path == nil {
            
            bundle = Bundle(for: type(of: self))
            path = bundle.path(forResource: "deity_prompts", ofType: "json")
        }
        
        guard let validPath = path,
              let jsonData = NSData(contentsOfFile: validPath) as Data? else {
            MidgarLog.error("Could not find deity_prompts.json file in any bundle", category: .content)
            return [:]
        }
        
        do {
            let decoder = JSONDecoder()
            let deityData = try decoder.decode(DeityData.self, from: jsonData)
            cache.withLock { $0.deities = deityData.deities }
            return deityData.deities
        } catch {
            Diagnostics.logError(error, context: "ContentLoader.loadDeities", category: .content)
            return [:]
        }
    }
    
    func getDeityForBeliefSystem(_ beliefSystemId: String) -> Deity? {
        let deities = loadDeities()
        
        
        return deities["the_eternal"] ?? deities["anubis"] 
    }

    /// The path previews the Home cards show, decoded once and kept with the rest of the bundle content.
    func loadPathPreviews() -> [String: PathPreview] {
        if let cached = cache.withLock({ $0.pathPreviews }) {
            return cached
        }
        guard let url = Self.contentURL("path_previews", in: .main),
              let data = try? Data(contentsOf: url),
              let previews = try? JSONDecoder().decode([String: PathPreview].self, from: data) else {
            MidgarLog.error("Failed to load path previews", category: .content)
            return [:]
        }
        cache.withLock { $0.pathPreviews = previews }
        return previews
    }
}
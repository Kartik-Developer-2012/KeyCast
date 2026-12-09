import Foundation

/// Fuzzy + prefix + initials + frecency search scorer modeled after Raycast's root search ranking.
public final class SearchEngine {
    public static let shared = SearchEngine()
    private var frecency: [String: FrecencyRecord]

    public init() {
        self.frecency = PersistenceStore.shared.load([String: FrecencyRecord].self, from: "frecency.json", defaultValue: [:])
    }

    public func recordUsage(id: String) {
        var rec = frecency[id] ?? FrecencyRecord(count: 0, lastUsed: Date())
        rec.count += 1
        rec.lastUsed = Date()
        frecency[id] = rec
        PersistenceStore.shared.saveAsync(frecency, to: "frecency.json")
    }

    public func frecencyBoost(for id: String) -> Double {
        guard let rec = frecency[id] else { return 0 }
        let hoursSince = max(0.1, Date().timeIntervalSince(rec.lastUsed) / 3600.0)
        let recencyWeight = 100.0 / (1.0 + hoursSince / 24.0)
        let freqWeight = min(80.0, Double(rec.count) * 8.0)
        return recencyWeight + freqWeight
    }

    public func score(query: String, item: RootCommandItem, alias: String?, isFavorite: Bool) -> Double? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            let favBoost = isFavorite ? 1000.0 : 0.0
            return favBoost + frecencyBoost(for: item.id)
        }

        var best: Double = -1

        // Exact alias match gets top priority
        if let alias = alias?.lowercased(), !alias.isEmpty {
            if alias == q { best = max(best, 1200) }
            else if alias.hasPrefix(q) { best = max(best, 900) }
        }

        let title = item.title.lowercased()
        if title == q {
            best = max(best, 1000)
        } else if title.hasPrefix(q) {
            best = max(best, 800 - Double(title.count - q.count) * 0.5)
        } else if title.contains(" \(q)") {
            best = max(best, 680)
        } else if title.contains(q) {
            best = max(best, 550)
        } else if matchesInitials(query: q, text: title) {
            best = max(best, 520)
        } else if let fuzzy = fuzzyScore(query: q, target: title) {
            best = max(best, 300 + fuzzy)
        }

        // Keywords & subtitle
        for kw in item.keywords {
            let k = kw.lowercased()
            if k == q { best = max(best, 650) }
            else if k.hasPrefix(q) { best = max(best, 500) }
            else if k.contains(q) { best = max(best, 380) }
        }

        let sub = item.subtitle.lowercased()
        if sub.contains(q) {
            best = max(best, 260)
        }

        guard best >= 0 else { return nil }
        let favBoost = isFavorite ? 120.0 : 0.0
        return best + favBoost + frecencyBoost(for: item.id) * 0.35
    }

    public func fuzzyMatch(query: String, text: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return true }
        let t = text.lowercased()
        if t.contains(q) { return true }
        return fuzzyScore(query: q, target: t) != nil
    }

    private func matchesInitials(query: String, text: String) -> Bool {
        let words = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        guard words.count >= query.count else { return false }
        let initials = String(words.compactMap { $0.first }).lowercased()
        return initials.hasPrefix(query)
    }

    private func fuzzyScore(query: String, target: String) -> Double? {
        var qIdx = query.startIndex
        var tIdx = target.startIndex
        var consecutive = 0
        var score: Double = 0
        var lastMatchWasBoundary = false

        while qIdx < query.endIndex && tIdx < target.endIndex {
            if query[qIdx] == target[tIdx] {
                consecutive += 1
                score += 10.0 + Double(consecutive) * 5.0
                if tIdx == target.startIndex || lastMatchWasBoundary {
                    score += 15.0
                }
                qIdx = query.index(after: qIdx)
            } else {
                consecutive = 0
            }
            let ch = target[tIdx]
            lastMatchWasBoundary = (ch == " " || ch == "-" || ch == "_" || ch == ".")
            tIdx = target.index(after: tIdx)
        }

        return qIdx == query.endIndex ? score - Double(target.count) * 0.2 : nil
    }
}

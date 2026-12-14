import Foundation

/// Telegram uses UTF-16 offsets. Never scale them by the translated length:
/// words may move, repeat, or disappear entirely.
struct SGTranslationRanges {
    let source: String
    let translated: String

    func resolve(_ range: Range<Int>, allowFullText: Bool) -> Range<Int>? {
        guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= source.utf16.count,
              let original = Range(NSRange(range), in: source), !translated.isEmpty else { return nil }
        if source.utf16.elementsEqual(translated.utf16) { return range }
        if allowFullText && range == 0..<source.utf16.count {
            return 0..<translated.utf16.count
        }
        let piece = String(source[original])
        guard !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let found = translated.range(of: piece, options: .literal),
              translated.range(of: piece, options: [.literal, .backwards]) == found,
              source.range(of: piece, options: .literal) == original,
              source.range(of: piece, options: [.literal, .backwards]) == original else { return nil }
        // Never attach an old link, mention or style inside a new word.
        if found.lowerBound != translated.startIndex {
            let previous = translated[translated.index(before: found.lowerBound)]
            if previous.isLetter || previous.isNumber || previous == "_" { return nil }
        }
        if found.upperBound != translated.endIndex {
            let next = translated[found.upperBound]
            if next.isLetter || next.isNumber || next == "_" { return nil }
        }
        let match = NSRange(found, in: translated)
        return match.location..<(match.location + match.length)
    }
}

import Foundation
import CoreGraphics

/// Groups individual Vision OCR lines into coherent comic speech bubbles before translation.
enum BubbleGrouper {

    static func group(
        lines: [OCRLine],
        imageSize: CGSize,
        aggressiveness: Double = 1.0
    ) -> [SpeechBubble] {
        guard !lines.isEmpty else { return [] }

        let factor = CGFloat(max(0.5, min(1.6, aggressiveness)))
        let count = lines.count
        var parent = Array(0..<count)

        func find(_ x: Int) -> Int {
            var cur = x
            while parent[cur] != cur {
                parent[cur] = parent[parent[cur]]
                cur = parent[cur]
            }
            return cur
        }

        func union(_ a: Int, _ b: Int) {
            let ra = find(a)
            let rb = find(b)
            if ra != rb {
                parent[rb] = ra
            }
        }

        for i in 0..<count {
            for j in (i + 1)..<count {
                if shouldMerge(lines[i], lines[j], factor: factor) {
                    union(i, j)
                }
            }
        }

        // Collect clusters
        var clusters: [Int: [OCRLine]] = [:]
        for i in 0..<count {
            let root = find(i)
            clusters[root, default: []].append(lines[i])
        }

        var bubbles: [SpeechBubble] = []
        bubbles.reserveCapacity(clusters.count)

        for (_, clusterLines) in clusters {
            let ordered = orderLinesForReading(clusterLines)
            let joined = joinComicLines(ordered.map(\.text))
            guard !joined.isEmpty else { continue }

            // Skip isolated lone punctuation bubbles (e.g. a lone stray "!") only if nothing alphanumeric exists.
            let hasAlnum = joined.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
            if !hasAlnum && joined.count < 2 {
                continue
            }

            let unionRect = ordered.dropFirst().reduce(ordered[0].rect) { $0.union($1.rect) }
            // Ignore tiny single-character artifacts
            if unionRect.width < 10 || unionRect.height < 10 { continue }

            let cleanedText = normalizeAllCapsForTranslation(joined)
            bubbles.append(SpeechBubble(
                lines: ordered,
                unionRect: unionRect,
                originalText: cleanedText
            ))
        }

        // Sort bubbles in Western comic reading order: top-to-bottom bands, left-to-right within each band.
        let bandHeight = max(40, imageSize.height * 0.08)
        bubbles.sort { a, b in
            let bandA = Int((a.unionRect.midY / bandHeight).rounded(.down))
            let bandB = Int((b.unionRect.midY / bandHeight).rounded(.down))
            if bandA != bandB {
                return bandA < bandB
            }
            return a.unionRect.minX < b.unionRect.minX
        }

        return bubbles
    }

    private static func shouldMerge(_ a: OCRLine, _ b: OCRLine, factor: CGFloat) -> Bool {
        let hA = a.lineHeight
        let hB = b.lineHeight
        let minH = min(hA, hB)
        let maxH = max(hA, hB)
        let avgH = (hA + hB) * 0.5

        // Avoid merging tiny captions/UI labels with huge sound-effect headers.
        if maxH / minH > 1.95 {
            return false
        }

        let vOverlap = min(a.rect.maxY, b.rect.maxY) - max(a.rect.minY, b.rect.minY)
        let vGap = max(0, max(a.rect.minY, b.rect.minY) - min(a.rect.maxY, b.rect.maxY))

        let hOverlap = min(a.rect.maxX, b.rect.maxX) - max(a.rect.minX, b.rect.minX)
        let hGap = max(0, max(a.rect.minX, b.rect.minX) - min(a.rect.maxX, b.rect.maxX))

        let centerDistX = abs(a.midX - b.midX)
        let maxWidth = max(a.rect.width, b.rect.width)

        // Case 1: Same horizontal line split into two fragments.
        if vOverlap >= minH * 0.52 && hGap <= avgH * 1.4 * factor {
            return true
        }

        // Case 2: Vertically stacked lines inside a speech bubble.
        let maxAllowedVGap = avgH * 1.12 * factor
        if vGap <= maxAllowedVGap {
            if hOverlap > 0 {
                // Strong overlap or centered comic oval shape.
                let overlapRatio = hOverlap / min(a.rect.width, b.rect.width)
                if overlapRatio >= 0.25 || centerDistX <= maxWidth * 0.45 {
                    return true
                }
            } else if hGap <= avgH * 0.4 && centerDistX <= maxWidth * 0.28 {
                return true
            }
        }

        return false
    }

    private static func orderLinesForReading(_ lines: [OCRLine]) -> [OCRLine] {
        guard lines.count > 1 else { return lines }
        return lines.sorted { a, b in
            let vOverlap = min(a.rect.maxY, b.rect.maxY) - max(a.rect.minY, b.rect.minY)
            let minH = min(a.lineHeight, b.lineHeight)
            if vOverlap > minH * 0.45 {
                return a.rect.minX < b.rect.minX
            }
            return a.rect.minY < b.rect.minY
        }
    }

    private static func joinComicLines(_ rawLines: [String]) -> String {
        var result = ""
        for raw in rawLines {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if result.isEmpty {
                result = trimmed
            } else if result.hasSuffix("-") && !result.hasSuffix(" -") && !result.hasSuffix("--") {
                // De-hyphenate wrapped comic words: "SOME-" + "THING" -> "SOMETHING"
                result.removeLast()
                result += trimmed
            } else {
                result += " " + trimmed
            }
        }

        // Collapse duplicate spaces.
        while result.contains("  ") {
            result = result.replacingOccurrences(of: "  ", with: " ")
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Comics are almost always ALL-CAPS; gentle lowercasing improves machine translation quality.
    static func normalizeAllCapsForTranslation(_ text: String) -> String {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard letters.count >= 4 else { return text }

        let upperCount = letters.filter { CharacterSet.uppercaseLetters.contains($0) }.count
        let ratio = Double(upperCount) / Double(letters.count)
        guard ratio >= 0.88 else { return text }

        let lower = text.lowercased()
        // Restore pronoun "I" and contractions like "I'm", "I'll", "I've", "I'd".
        let pattern = #"\bi(?=('m|'ll|'ve|'d|'s)?\b)"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
            let range = NSRange(lower.startIndex..., in: lower)
            var fixed = regex.stringByReplacingMatches(in: lower, options: [], range: range, withTemplate: "I")
            // Capitalize first letter of sentences.
            fixed = capitalizeSentenceStarts(fixed)
            return fixed
        }
        return capitalizeSentenceStarts(lower)
    }

    private static func capitalizeSentenceStarts(_ text: String) -> String {
        var chars = Array(text)
        var shouldCap = true
        for i in chars.indices {
            let c = chars[i]
            if shouldCap && c.isLetter {
                chars[i] = Character(c.uppercased())
                shouldCap = false
            } else if c == "." || c == "!" || c == "?" || c == "\n" {
                shouldCap = true
            }
        }
        return String(chars)
    }
}

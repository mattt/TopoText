import Foundation

/// The text that a search matches in a note's contents,
/// with the location in the note that each part of the text comes from.
///
/// A search matches the query against ``text``, and reports the locations of the parts that a match covers,
/// so the text and the locations come from one source.
struct SearchableText {
    typealias Location = Store.SearchResult.MatchLocations

    /// The text, in which a match can span parts from different locations.
    private(set) var text = ""
    /// The parts of the text that come from the note, as ranges of UTF-16 offsets.
    /// The separators between parts belong to no location.
    private var parts: [(range: Range<Int>, location: Location)] = []
    /// The length of the text in UTF-16 code units, kept so that appending doesn't count the text again.
    private var length = 0

    init() {}

    /// Text from one location.
    init(_ text: String, location: Location) {
        self.text = text
        length = text.utf16.count
        if length > 0 {
            parts = [(0 ..< length, location)]
        }
    }

    /// Appends text that belongs to no location.
    mutating func append(_ separator: String) {
        text += separator
        length += separator.utf16.count
    }

    /// Appends other searchable text, keeping its locations.
    mutating func append(_ other: SearchableText) {
        let offset = length
        text += other.text
        length += other.length
        parts += other.parts.map { (($0.range.lowerBound + offset) ..< ($0.range.upperBound + offset), $0.location) }
    }

    /// Joins searchable texts with a separator.
    init(joining texts: [SearchableText], separator: String) {
        for (index, other) in texts.enumerated() {
            if index > 0 {
                append(separator)
            }
            append(other)
        }
    }

    /// Returns the locations of the parts that some occurrence of the query covers,
    /// matching without regard to case or diacritics.
    func locations(of query: String) -> Location {
        var locations: Location = []
        var start = text.startIndex
        while start < text.endIndex,
            let match = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: start ..< text.endIndex)
        {
            let lower = text.utf16.distance(from: text.utf16.startIndex, to: match.lowerBound)
            let upper = text.utf16.distance(from: text.utf16.startIndex, to: match.upperBound)
            for part in parts where part.range.overlaps(lower ..< upper) {
                locations.insert(part.location)
            }
            // Occurrences can overlap, so the next one can start within this one.
            start = text.index(after: match.lowerBound)
        }
        return locations
    }
}

extension Note.Content {
    /// The text that a search matches: the paragraphs, one per line,
    /// with the text of each attachment in place of its object replacement character.
    var searchableText: SearchableText {
        SearchableText(
            joining: paragraphs.map { SearchableText(joining: $0.runs.map(\.searchableText), separator: "") },
            separator: "\n"
        )
    }
}

extension Note.TextRun {
    /// The text of the run, or of its attachment, with line separators as line feeds.
    var searchableText: SearchableText {
        guard let attachment else {
            let text = text.replacingOccurrences(of: "\u{FFFC}", with: "").replacingOccurrences(of: "\u{2028}", with: "\n")
            return SearchableText(text, location: .contents)
        }
        // Inline attachments read as part of the line; others stand on lines of their own.
        let text = attachment.searchableText
        guard !attachment.kind.isInline, !text.text.isEmpty else {
            return text
        }
        var lines = SearchableText()
        lines.append("\n")
        lines.append(text)
        lines.append("\n")
        return lines
    }
}

extension Note.Attachment {
    /// The text of an attachment that a search matches:
    /// the text of an inline attachment, the cells of a table, the title and URL of a link card,
    /// or the title and file name of another attachment,
    /// followed by any text that Notes recognizes in it.
    var searchableText: SearchableText {
        func contents(_ text: String?) -> SearchableText? {
            text.map { SearchableText($0, location: .contents) }
        }
        var parts: [SearchableText?]
        switch kind {
        case .hashtag, .mention, .noteLink, .calculation, .inlineText:
            parts = [contents(displayText)]
        case .table:
            let cells = table.map { table in
                SearchableText(
                    joining: table.rows.map { SearchableText(joining: $0.map(\.searchableText), separator: "\t") },
                    separator: "\n"
                )
            }
            parts = [cells ?? contents(summary)]
        case .webLink:
            parts = [contents(title), contents(url?.absoluteString)]
        default:
            parts = [contents(title), contents(fileName)]
        }
        parts += [
            recognizedText.map { SearchableText($0, location: .recognizedText) },
            handwritingText.map { SearchableText($0, location: .handwritingText) },
        ]
        return SearchableText(joining: parts.compactMap { $0 }.filter { !$0.text.isEmpty }, separator: " ")
    }
}

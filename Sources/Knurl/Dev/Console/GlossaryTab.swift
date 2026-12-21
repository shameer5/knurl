#if DEBUG
import SwiftUI

/// The shared vocabulary, drawn from `Glossary` as it stands: sections of terms, then the long-form notes.
struct ConsoleGlossaryView: View {
    @Binding var search: String

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespaces)
        let sections = Glossary.sections.compactMap { section -> (section: Glossary.Section, terms: [Glossary.Term])? in
            let terms = section.terms.filter { Self.matches($0, query) }
            return terms.isEmpty ? nil : (section, terms)
        }
        let notes = Glossary.notes.filter { note in
            query.isEmpty || note.title.localizedCaseInsensitiveContains(query) || note.body.localizedCaseInsensitiveContains(query)
        }
        let shown = sections.reduce(0) { $0 + $1.terms.count }
        let total = Glossary.sections.reduce(0) { $0 + $1.terms.count }

        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                ConsoleField(prompt: "Search terms", symbol: "magnifyingglass", text: $search)
                    .frame(maxWidth: 320)
                Text(query.isEmpty ? "\(total) terms" : "\(shown) of \(total) terms")
                    .font(Theme.Typeface.mono(11))
                    .foregroundStyle(Theme.Palette.textSecondary)
                Spacer(minLength: 0)
                ConsoleConfirmingButton(title: "Copy as Markdown") { Console.copy(Glossary.markdown) }
            }
            .padding(.horizontal, Theme.Space.l)
            .frame(height: 44)
            ConsoleRule()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    ForEach(sections, id: \.section.id) { match in
                        section(match.section, terms: match.terms)
                    }
                    ForEach(notes) { note in
                        self.note(note)
                    }
                    if sections.isEmpty, notes.isEmpty {
                        Text("Nothing matches “\(query)”")
                            .font(Theme.Typeface.body)
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                // A measure that stays readable in a wide window.
                .frame(maxWidth: 860, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Space.l)
                .tint(Theme.Palette.textPrimary)
                .textSelection(.enabled)
            }
        }
    }

    /// Search looks at the name, the everyday ways of saying it, and the meaning.
    private static func matches(_ term: Glossary.Term, _ query: String) -> Bool {
        query.isEmpty || ([term.name, term.meaning] + term.alsoSaid).contains { $0.localizedCaseInsensitiveContains(query) }
    }

    // MARK: Terms

    private func section(_ section: Glossary.Section, terms: [Glossary.Term]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(section.title)
                .font(Theme.Typeface.heading)
                .foregroundStyle(Theme.Palette.textPrimary)
            Text(Self.inline(section.blurb))
                .font(Theme.Typeface.body)
                .foregroundStyle(Theme.Palette.textSecondary)
                .padding(.top, Theme.Space.xs)
                .padding(.bottom, Theme.Space.m)
            ForEach(terms) { term in
                ConsoleRule()
                self.term(term)
                    .padding(.vertical, Theme.Space.m)
            }
        }
    }

    private func term(_ term: Glossary.Term) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(term.name)
                    .font(Theme.Typeface.body.weight(.medium))
                    .foregroundStyle(Theme.Palette.textPrimary)
                if !term.alsoSaid.isEmpty {
                    Text("also: " + term.alsoSaid.joined(separator: ", "))
                        .font(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
            }
            .frame(width: 200, alignment: .leading)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text(Self.inline(term.meaning))
                    .font(Theme.Typeface.body)
                    .foregroundStyle(Theme.Palette.textPrimary)
                if let text = term.whereToLook { field("Where to look", Text(Self.inline(text))) }
                if let reference = term.seenIn {
                    if let url = URL(string: reference.url) {
                        field("Seen in", Link(destination: url) { Text(reference.title).underline() }.help(reference.url))
                    } else {
                        field("Seen in", Text(reference.title))
                    }
                }
                if let text = term.askFor { field("Ask for", Text(Self.inline(text))) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func field<Value: View>(_ label: String, _ value: Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text(label)
                .font(Theme.Typeface.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: 88, alignment: .leading)
            value
                .font(Theme.Typeface.body)
                .foregroundStyle(Theme.Palette.textPrimary)
        }
    }

    // MARK: Notes

    private func note(_ note: Glossary.Note) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(note.title)
                .font(Theme.Typeface.heading)
                .foregroundStyle(Theme.Palette.textPrimary)
            ForEach(Array(Self.blocks(of: note.body).enumerated()), id: \.offset) { _, block in
                switch block {
                case let .paragraph(text):
                    Text(Self.inline(text))
                case let .bullet(text):
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                        Text("–").foregroundStyle(Theme.Palette.textSecondary)
                        Text(Self.inline(text))
                    }
                }
            }
            .font(Theme.Typeface.body)
            .foregroundStyle(Theme.Palette.textPrimary)
        }
    }

    enum Block: Equatable {
        case paragraph(String)
        case bullet(String)
    }

    /// A note's body as blocks: blank lines separate paragraphs, and a line starting with "- " is a bullet.
    static func blocks(of body: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        func closeParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            paragraph = []
        }
        for line in body.components(separatedBy: .newlines) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                closeParagraph()
            } else if line.hasPrefix("- ") {
                closeParagraph()
                blocks.append(.bullet(String(line.dropFirst(2))))
            } else {
                paragraph.append(line)
            }
        }
        closeParagraph()
        return blocks
    }

    /// Inline Markdown only (bold, code, links), with links underlined so they read as links without the accent.
    static func inline(_ markdown: String) -> AttributedString {
        var text = (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
        for run in text.runs where run.link != nil {
            text[run.range].underlineStyle = .single
        }
        return text
    }
}
#endif

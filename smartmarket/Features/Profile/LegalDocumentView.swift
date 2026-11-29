import SwiftUI

/// A bundled Markdown document (Privacy, Support, Acknowledgements), laid out for reading:
/// the title, the "last updated" line, sections with headings, bullet lists and paragraphs.
/// Lines wrapped in the file are joined, so text flows to the screen's width.
struct LegalDocumentView: View {
    let resource: String
    let title: String

    var body: some View {
        let blocks = LegalDocument.blocks(resource: resource)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if blocks.isEmpty {
                    ContentUnavailableView("Document unavailable", systemImage: "doc.text",
                                           description: Text("Please try reopening the app."))
                } else {
                    ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                        view(for: block, after: index > 0 ? blocks[index - 1] : nil)
                    }
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func view(for block: LegalDocument.Block, after previous: LegalDocument.Block?) -> some View {
        switch block {
        case .title(let text):
            Text(text)
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(Color.labelPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Spacing.xs)
        case .heading(let text, let level):
            Text(text)
                .font(level <= 2 ? .title3.weight(.semibold) : .headline)
                .foregroundStyle(Color.labelPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, previous == nil ? 0 : (level <= 2 ? Spacing.xl : Spacing.lg))
                .padding(.bottom, Spacing.sm)
        case .meta(let text):
            Text(markdown(text))
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .padding(.bottom, Spacing.lg)
        case .paragraph(let text):
            Text(markdown(text))
                .font(.body)
                .foregroundStyle(Color.labelPrimary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(.top, { if case .bullet = previous { return Spacing.sm } else { return 0 } }())
                .padding(.bottom, Spacing.md)
        case .bullet(let text, let number):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: number.map { "\($0)." } ?? "•")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.labelSecondary)
                    .frame(minWidth: 14, alignment: .leading)
                    .accessibilityHidden(true)
                Text(markdown(text))
                    .font(.body)
                    .foregroundStyle(Color.labelPrimary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .padding(.leading, Spacing.xs)
            .padding(.bottom, Spacing.sm)
        case .rule:
            Divider().padding(.vertical, Spacing.lg)
        }
    }

    /// Inline Markdown (bold, italics, links, code); plain text when it can't be read.
    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// Reads the small part of Markdown the documents use into blocks.
enum LegalDocument {
    enum Block: Equatable {
        case title(String)
        case heading(String, level: Int)
        /// A line that is all italics right under the title ("_Last updated: …_").
        case meta(String)
        case paragraph(String)
        /// A list item; `number` for "1." lists.
        case bullet(String, number: Int?)
        case rule
    }

    static func blocks(resource: String) -> [Block] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "md"),
              let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(content)
    }

    static func parse(_ content: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var item: (lines: [String], number: Int?)?

        func flush() {
            if let current = item {
                blocks.append(.bullet(current.lines.joined(separator: " "), number: current.number))
                item = nil
            }
            if !paragraph.isEmpty {
                let text = paragraph.joined(separator: " ")
                let isMeta = blocks.count == 1 && (text.hasPrefix("_") || text.hasPrefix("*")) && (text.hasSuffix("_") || text.hasSuffix("*"))
                blocks.append(isMeta ? .meta(text) : .paragraph(text))
                paragraph = []
            }
        }

        for raw in content.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("#") {
                flush()
                let level = line.prefix(while: { $0 == "#" }).count
                let text = line.drop(while: { $0 == "#" || $0 == " " })
                blocks.append(level == 1 && blocks.isEmpty ? .title(String(text)) : .heading(String(text), level: level))
                continue
            }
            if line == "---" || line == "***" { flush(); blocks.append(.rule); continue }
            if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                flush()
                item = ([String(line.dropFirst(2))], nil)
                continue
            }
            if let dot = line.firstIndex(of: "."), let number = Int(line[..<dot]),
               line[line.index(after: dot)...].hasPrefix(" ") {
                flush()
                item = ([String(line[line.index(dot, offsetBy: 2)...])], number)
                continue
            }
            // A wrapped line continues the list item or paragraph it belongs to.
            if item != nil, raw.hasPrefix(" ") || raw.hasPrefix("\t") {
                item?.lines.append(line)
            } else if item != nil {
                flush()
                paragraph.append(line)
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks
    }
}

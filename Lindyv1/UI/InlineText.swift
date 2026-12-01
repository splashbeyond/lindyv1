import SwiftUI

enum Inline {
    static let holeScheme = "lindy"

    /// Inline Markdown with `[[terms]]` turned into tappable accent-underlined links.
    static func attributed(_ raw: String, accent: Color) -> AttributedString {
        var text = raw
        // While streaming, hide an unclosed trailing "[[term" so raw brackets never flash.
        if let open = text.range(of: "[[", options: .backwards), !text[open.upperBound...].contains("]]") {
            text = String(text[..<open.lowerBound]) + String(text[open.upperBound...])
        }
        text = linkify(text)
        var out = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(raw)
        for run in out.runs where run.link != nil {
            out[run.range].foregroundColor = accent
            out[run.range].underlineStyle = .init(pattern: .solid, color: accent.opacity(0.55))
        }
        return out
    }

    private static func linkify(_ text: String) -> String {
        guard let re = try? NSRegularExpression(pattern: #"\[\[([^\]|]+)(?:\|([^\]]+))?\]\]"#) else { return text }
        let ns = text as NSString
        var out = ""
        var cursor = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let target = ns.substring(with: m.range(at: 1))
            let shown = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : target
            let enc = target.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? target
            out += "[\(shown)](\(holeScheme)://hole?t=\(enc))"
            cursor = m.range.location + m.range.length
        }
        return out + ns.substring(from: cursor)
    }

    static func term(from url: URL) -> String? {
        guard url.scheme == holeScheme, url.host == "hole" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "t" }?.value
    }
}

struct RichText: View {
    let raw: String
    let style: TypeStyle
    let accent: Color
    var body: some View {
        Text(Inline.attributed(raw, accent: accent))
            .lindyText(style)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

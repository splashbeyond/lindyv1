// Run: swiftc -parse-as-library tests/ParserCheck.swift Lindyv1/AI/BlockStreamParser.swift -o /tmp/pc && /tmp/pc
import Foundation

@main struct Check {
    static var failures = 0
    static func expect(_ ok: Bool, _ msg: String) { if !ok { failures += 1; print("FAIL:", msg) } else { print("ok:", msg) } }

    static func run(_ chunks: [String]) -> [BlockStreamParser.Event] {
        var p = BlockStreamParser(); var out: [BlockStreamParser.Event] = []
        for c in chunks { out += p.feed(c) }
        return out + p.finish()
    }
    static func finals(_ e: [BlockStreamParser.Event]) -> [BlockStreamParser.Event] {
        e.filter { if case .reply(_, false) = $0 { return false }; if case .block(_, false) = $0 { return false }; return true }
    }

    static func main() {
        let full = #"<reply>Hi there.</reply><meta title="T" subtitle="S" glyph="sun.max"/><insert after="prev" kind="paragraph">Hello [[World]].</insert><insert after="b_ab12" kind="callout" style="analogy">{"title":"A","text":"B"}</insert><rabbit_holes>[{"term":"X","teaser":"Y"}]</rabbit_holes><summary>Sum.</summary><sparks>["a","b","c"]</sparks>"#
        // 1. one big chunk
        let whole = finals(run([full]))
        expect(whole.count == 7, "whole stream yields 7 final events, got \(whole.count)")
        // 2. split at every possible position gives identical finals
        var allSame = true
        for i in 1..<full.count {
            let idx = full.index(full.startIndex, offsetBy: i)
            if finals(run([String(full[..<idx]), String(full[idx...])])) != whole { allSame = false; print("  differs at split", i); break }
        }
        expect(allSame, "every 2-way chunk split gives the same final events")
        // 3. one character at a time
        expect(finals(run(full.map { String($0) })) == whole, "char-by-char streaming matches")
        // 4. unknown tags ignored
        let unk = finals(run([#"<thinking>hmm</thinking><reply>ok</reply>"#]))
        expect(unk == [.reply("ok", done: true)], "unknown tag ignored")
        // 5. cut off mid-block: partial kept as final
        let cut = run([#"<insert after="prev" kind="paragraph">Half a sent"#])
        if case .block(let op, true)? = cut.last { expect(op.body == "Half a sent", "cut-off block kept: \(op.body)") } else { expect(false, "cut-off block final missing") }
        // 6. partial text never leaks a partial closing tag
        var p = BlockStreamParser()
        let ev = p.feed(#"<insert kind="paragraph">Text</ins"#)
        if case .block(let op, false)? = ev.last { expect(op.body == "Text", "closing-tag prefix held back: \(op.body)") } else { expect(false, "expected partial") }
        // 7. malformed JSON becomes a paragraph (applier side is tested in-app); parser keeps raw body
        let bad = finals(run([#"<insert kind="callout">{"title": oops</insert>"#]))
        if case .block(let op, true)? = bad.first { expect(op.body.contains("oops"), "malformed body preserved") } else { expect(false, "malformed block missing") }
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}

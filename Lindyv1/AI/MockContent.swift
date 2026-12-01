import Foundation

/// Canned lessons in the real stream format, used when no API key is set.
nonisolated enum MockContent {
    static func script(for r: LessonRequest) -> String {
        switch r.intent {
        case .createPage:
            let key = r.pageTitle.lowercased()
            if key.contains("sky") && key.contains("blue") { return skyBlue }
            if key.contains("rayleigh") { return rayleigh }
            return generic(title: r.pageTitle)
        case .ask: return ask(r)
        case .rewrite: return rewrite(r)
        case .explainSelection: return explain(r)
        }
    }

    private static let demoNote = #"<insert after="prev" kind="callout" style="insight">{"title":"Demo mode","text":"This page was written by Lindy's offline demo writer. Add an OpenRouter key in Settings to get real lessons on any topic."}</insert>"#

    static let skyBlue = #"""
    <reply>Here is your page on the blue sky. Tap any underlined term to go deeper.</reply>
    <meta title="Why is the sky blue?" subtitle="Sunlight is every color, and the air quietly sorts it" glyph="sun.max"/>
    <insert after="prev" kind="paragraph">Look up on a clear day and you are staring through about a hundred kilometers of air. That air is invisible, and yet it paints the entire sky one color. The trick is that sunlight is not really yellow-white. It is a stack of every color at once, and the atmosphere handles each color differently.</insert>
    <insert after="prev" kind="heading" level="2">Sunlight is a mix of colors</insert>
    <insert after="prev" kind="paragraph">A prism splits white light into a rainbow because each color is a different wavelength. Red waves are long and lazy. Blue and violet waves are short and quick. When that light plunges into the atmosphere, it meets trillions of nitrogen and oxygen molecules, each far smaller than a wavelength of light.</insert>
    <insert after="prev" kind="heading" level="2">Small things scatter short waves</insert>
    <insert after="prev" kind="paragraph">When light hits a particle much smaller than its wavelength, it gets bounced in all directions. This is [[Rayleigh scattering]], and it is brutally biased: shorter wavelengths scatter far more strongly than longer ones. Blue light is scattered about ten times more than red light.</insert>
    <insert after="prev" kind="callout" style="analogy">{"title":"Think of it like...","text":"Imagine rolling marbles of different sizes through a field of tiny posts. Small marbles ricochet everywhere, big ones plow straight through. Blue light is the small marble. Red light barely notices the posts."}</insert>
    <insert after="prev" kind="comparison">{"columns":["Color","Wavelength","How strongly air scatters it"],"rows":[["Red","about 700 nm","1x (baseline)"],["Green","about 530 nm","about 3x"],["Blue","about 450 nm","about 6x"],["Violet","about 400 nm","about 9x"]]}</insert>
    <insert after="prev" kind="heading" level="2">So why is the sky not violet?</insert>
    <insert after="prev" kind="paragraph">Violet scatters even more than blue, so this is a fair question. Three things cut violet down: the Sun puts out less of it, some is absorbed high in the atmosphere, and our eyes are much less sensitive to it. The mix that reaches your retina is dominated by blue, and your brain files it under "sky".</insert>
    <insert after="prev" kind="callout" style="did_you_know">{"title":"Did you know?","text":"Some birds and insects can see ultraviolet light. To them the sky is probably a different, richer color than anything we can imagine."}</insert>
    <insert after="prev" kind="key_terms">[{"term":"Wavelength","definition":"The distance between two peaks of a light wave. It sets the color you see."},{"term":"Scattering","definition":"Light being redirected in many directions after hitting a particle."},{"term":"Photon","definition":"A single packet of light energy."}]</insert>
    <insert after="prev" kind="quote">The sky is the daily bread of the eyes.</insert>
    <rabbit_holes>[{"term":"Rayleigh scattering","teaser":"The physics of why small particles favor blue light"},{"term":"Why sunsets are red","teaser":"The same trick, run in reverse over a longer path"},{"term":"Mie scattering","teaser":"Why clouds are white instead of blue"},{"term":"Color perception","teaser":"How three kinds of cone cells build every color you know"}]</rabbit_holes>
    <summary>Sunlight contains every color. Air molecules scatter short blue wavelengths much more than long red ones, so blue light reaches your eyes from every direction of the sky.</summary>
    <sparks>["Why are sunsets red?","What color is the sky on Mars?","Why are clouds white?"]</sparks>
    """#

    static let rayleigh = #"""
    <reply>I wrote up Rayleigh scattering for you. It is the engine behind the blue sky.</reply>
    <meta title="Rayleigh scattering" subtitle="Why tiny particles bounce short wavelengths around" glyph="atom"/>
    <insert after="prev" kind="paragraph">In the 1870s, John William Strutt, Lord Rayleigh, worked out why the sky is blue by studying how light bounces off particles far smaller than its wavelength. His result is one of the cleanest scaling laws in optics.</insert>
    <insert after="prev" kind="heading" level="2">The fourth-power rule</insert>
    <insert after="prev" kind="paragraph">The amount of scattering is proportional to one divided by the wavelength to the fourth power. Halve the wavelength and the scattering jumps sixteen times. That steep curve is why blue is thrown across the sky while red sails through.</insert>
    <insert after="prev" kind="math">I \propto \frac{1}{\lambda^{4}}</insert>
    <insert after="prev" kind="callout" style="insight">{"title":"Why it only works for small particles","text":"The rule needs particles much smaller than the wavelength. Larger droplets, like those in clouds, scatter every color about equally, which is why clouds look white."}</insert>
    <insert after="prev" kind="diagram">graph TD; A[Sunlight] --> B[Air molecule]; B --> C[Blue scattered widely]; B --> D[Red passes through]</insert>
    <rabbit_holes>[{"term":"Mie scattering","teaser":"What happens when particles are about as big as the wavelength"},{"term":"Light polarization","teaser":"Why polarized sunglasses darken the sky"}]</rabbit_holes>
    <summary>Rayleigh scattering is the redirection of light by particles much smaller than its wavelength, with strength proportional to one over wavelength to the fourth power.</summary>
    <sparks>["What is Mie scattering?","Why does the sky look darker through polarized glasses?","Does Mars have a blue sky?"]</sparks>
    """#

    static func generic(title: String) -> String {
        let t = title.replacingOccurrences(of: "\"", with: "'")
        return #"""
        <reply>I started a page on \#(t). Tap any underlined term to go deeper.</reply>
        <meta title="\#(t)" subtitle="A first look, written to be followed down the rabbit hole" glyph="sparkles"/>
        <insert after="prev" kind="paragraph">Every big subject starts as a small question. \#(t) is a good one, because the more you pull on it, the more it connects to things you already know. This page is a first map of the territory: the core idea, the pieces worth knowing, and the doors that lead further in.</insert>
        <insert after="prev" kind="heading" level="2">The core idea</insert>
        <insert after="prev" kind="paragraph">Start with the simplest version of the idea and ask what it explains and what it leaves out. Good [[first principles]] let you rebuild the rest from scratch, and the places where experts disagree are usually where the most interesting [[open questions]] hide.</insert>
        <insert after="prev" kind="callout" style="did_you_know">{"title":"Did you know?","text":"Most breakthroughs in any field began as someone noticing that a familiar thing did not quite make sense."}</insert>
        <insert after="prev" kind="heading" level="2">Where to look next</insert>
        <insert after="prev" kind="paragraph">Pick the word on this page that you understand least and follow it. Each underlined term opens its own page, with a trail back here, so you can wander as far as you like and always find your way home.</insert>
        \#(demoNote)
        <rabbit_holes>[{"term":"First principles","teaser":"Reasoning from the ground up instead of by analogy"},{"term":"Open questions","teaser":"What nobody has figured out yet"}]</rabbit_holes>
        <summary>A first-pass overview of \#(t) with pointers to deeper topics.</summary>
        <sparks>["What is the history of this?","What do experts disagree about?","How could I see this in everyday life?"]</sparks>
        """#
    }

    private static func ask(_ r: LessonRequest) -> String {
        let q = r.userMessage.replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\n", with: " ")
        let after = r.anchorAlias ?? lastContentAlias(r) ?? "prev"
        let heading = String(q.prefix(48)).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return #"""
        <reply>Good question. I added a new section to the page just for it.</reply>
        <insert after="\#(after)" kind="heading" level="2">\#(heading.isEmpty ? "A closer look" : heading.prefix(1).uppercased() + heading.dropFirst())</insert>
        <insert after="prev" kind="paragraph">You asked: "\#(q)". Questions like this are where a page grows. The short version is that the answer connects back to the core idea above, but with a twist worth exploring on its own, so it is worth following the [[thread behind this question]] a little further.</insert>
        <insert after="prev" kind="callout" style="insight">{"title":"Demo mode","text":"In demo mode Lindy cannot answer new questions for real. Add an OpenRouter key in Settings and this section will be written by the model, using the whole page as context."}</insert>
        <sparks>["How does this connect to the main idea?","What is a common misconception here?","Where can I see this in real life?"]</sparks>
        """#
    }

    private static func rewrite(_ r: LessonRequest) -> String {
        let mode = r.userMessage.lowercased()
        let flavor = mode.contains("simpler") ? "simpler" : mode.contains("detail") ? "more detailed" : "more visual"
        let target = r.outline.first(where: { $0.contains("| paragraph |") })?.split(separator: " ").first.map(String.init)
        guard let id = target else { return "<reply>There is nothing to rewrite yet.</reply>" }
        return #"""
        <reply>I made the opening \#(flavor). Say the word if you want the whole page redone.</reply>
        <replace id="\#(id)" kind="paragraph">Here is the same idea, in a \#(flavor) way: start with the one thing that matters, then add detail only when you ask for it. (Demo mode: connect a model key in Settings for a real rewrite.)</replace>
        <sparks>["Show me an everyday example","What is the main idea in one line?","What should I read next?"]</sparks>
        """#
    }

    private static func explain(_ r: LessonRequest) -> String {
        let after = r.anchorAlias ?? "prev"
        let anchor = (r.anchor ?? "this").prefix(60).replacingOccurrences(of: "\"", with: "'")
        return #"""
        <reply>Added a plain-language note right under that passage.</reply>
        <insert after="\#(after)" kind="callout" style="analogy">{"title":"In plain words","text":"Take the passage \"\#(anchor)...\" and shrink it to a single picture: it is the same idea, with the jargon peeled off. (Demo mode: a model writes the real explanation.)"}</insert>
        """#
    }

    private static func lastContentAlias(_ r: LessonRequest) -> String? {
        r.outline.last(where: { !$0.contains("| rabbit_holes |") })?.split(separator: " ").first.map(String.init)
    }
}

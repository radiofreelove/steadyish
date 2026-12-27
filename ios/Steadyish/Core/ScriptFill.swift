import Foundation

/// A run of text, or one blank.
struct ScriptPiece: Equatable, Sendable {
    let text: String
    var token: ScriptToken?
    var filled = false
}

/// Fills boundary texts on the device. Nothing here is ever sent anywhere.
struct FilledScript: Equatable, Sendable {
    let pieces: [ScriptPiece]
    let missing: [ScriptToken]
    /// The whole text, ready to copy.
    let text: String

    /// Replaces each blank once. A blank with no value stays as it is.
    init(body: String, values: [ScriptToken: String]) {
        let cleaned = values.mapValues(ScriptFill.clean)
        var pieces: [ScriptPiece] = []
        var missing: [ScriptToken] = []
        var plain = ""
        var joined = ""
        joined.reserveCapacity(body.utf8.count)
        var rest = Substring(body)
        while let first = rest.first {
            guard first == "[",
                  let token = ScriptToken.allCases.first(where: { rest.hasPrefix($0.placeholder) })
            else {
                plain.append(first)
                rest.removeFirst()
                continue
            }
            if !plain.isEmpty {
                pieces.append(ScriptPiece(text: plain))
                joined.append(plain)
            }
            plain = ""
            rest.removeFirst(token.placeholder.count)
            let value = cleaned[token] ?? ""
            if value.isEmpty, !missing.contains(token) { missing.append(token) }
            let pieceText = value.isEmpty ? token.placeholder : value
            pieces.append(
                ScriptPiece(
                    text: pieceText,
                    token: token,
                    filled: !value.isEmpty
                )
            )
            joined.append(pieceText)
        }
        if !plain.isEmpty {
            pieces.append(ScriptPiece(text: plain))
            joined.append(plain)
        }
        self.pieces = pieces
        self.missing = missing
        self.text = joined
    }
}

/// Cleans what a person typed.
enum ScriptFill {
    /// Whether `text` has no non-whitespace characters left to copy or share.
    static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Placeholders still present in `text`, in order of first appearance.
    static func remainingTokens(in text: String) -> [ScriptToken] {
        FilledScript(body: text, values: [:]).missing
    }

    /// Syncs updated `Blanks` values into an active draft.
    ///
    /// If the reader has not altered the filled template, refreshes the full
    /// draft from `template`. Otherwise replaces only placeholders that remain
    /// in `draft`, leaving custom edits intact.
    static func syncDraft(
        _ draft: String,
        template: String,
        previousValues: [ScriptToken: String],
        newValues: [ScriptToken: String]
    ) -> String {
        let previousFilled = FilledScript(body: template, values: previousValues).text
        if draft == previousFilled {
            return FilledScript(body: template, values: newValues).text
        }
        return FilledScript(body: draft, values: newValues).text
    }

    /// Folds spaces, drops invisible characters and cuts to forty characters.
    static func clean(_ value: String) -> String {
        var scalars: [Unicode.Scalar] = []
        for scalar in singleLine(value).unicodeScalars {
            if scalar == " ", scalars.isEmpty || scalars.last == " " { continue }
            scalars.append(scalar)
        }
        if scalars.last == " " { scalars.removeLast() }
        scalars = Array(scalars.prefix(WireLimits.maxFillScalars))
        while let last = scalars.last, last.value == 0x200D || last == " " { scalars.removeLast() }
        return string(scalars)
    }

    /// One safe line of at most 120 characters. Spaces at the end survive, so
    /// typing feels normal.
    static func clip(_ value: String) -> String {
        string(singleLine(value).unicodeScalars.prefix(WireLimits.maxLineScalars))
    }

    /// Turns any white space into a plain space and drops control, zero-width
    /// and text-direction characters.
    static func singleLine(_ value: String) -> String {
        string(value.unicodeScalars.compactMap { scalar in
            if isSpace(scalar.value) { return " " }
            return isInvisible(scalar.value) ? nil : scalar
        })
    }

    private static func string(_ scalars: some Sequence<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    private static func isSpace(_ c: UInt32) -> Bool {
        switch c {
        case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A,
             0x2028, 0x2029, 0x202F, 0x205F, 0x3000: true
        default: false
        }
    }

    // Joiners U+200C and U+200D stay: some scripts and emoji need them.
    private static func isInvisible(_ c: UInt32) -> Bool {
        switch c {
        case 0..<0x20, 0x7F...0x9F, 0xAD, 0x200B, 0x200E, 0x200F,
             0x202A...0x202E, 0x2060...0x2069, 0xFEFF: true
        default: false
        }
    }
}

extension String {
    /// Puts `values` into the `{}` blanks, in order.
    func filling(_ values: any CustomStringConvertible...) -> String {
        let parts = components(separatedBy: "{}")
        assert(parts.count == values.count + 1, "wrong number of blanks in \(self)")
        return zip(parts, values.map(\.description) + [""]).map { $0 + $1 }.joined()
    }
}

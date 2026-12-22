import Foundation

/// Trims shop listing noise from a product name so the words that identify the food come first.
///
/// Shop names run to 80 characters and beyond, and what makes them long is mostly things shown
/// elsewhere (brand, pack size) or never useful (`63.`, `| Multi`, `(Serves 6)`).
public enum DisplayName {
    public static func tidy(_ name: String, brand: String? = nil) -> String {
        let original = collapse(decodeEntities(name))
        var result = original

        result = result.replacing(#/^\d+\.\s+/#, with: "")
        result = result.replacing(#/\s*\|.*$/#, with: "")

        var previous: String
        repeat {
            previous = result
            result = result.replacing(#/\s*\((?:serves|pack of)\s*[\d\-–]+\)$/#.ignoresCase(), with: "")
            result = result.replacing(
                #/[\s,]+(?:\d+\s*x\s*)?\d+(?:[.,]\d+)?\s*(?:kg|g|ml|cl|litres?|l|pints?|pack|pk)$/#.ignoresCase(),
                with: "")
        } while result != previous

        if let brand {
            result = dropBrand(brand, from: result)
        }

        result = collapse(result)
        return result.contains(where: \.isLetter) ? result : original
    }

    private static func dropBrand(_ brand: String, from name: String) -> String {
        let brand = collapse(brand)
        guard !brand.isEmpty else { return name }

        let bracketed = name.replacingOccurrences(of: "(\(brand))", with: "", options: [.caseInsensitive])
        guard let range = bracketed.range(of: brand, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) else {
            return bracketed
        }

        let rest = bracketed[range.upperBound...]
        // "Tesco Milk" becomes "Milk", but "Coopers Ale" from "Coop" stays whole.
        guard rest.first?.isWhitespace == true else { return bracketed }
        return String(rest)
    }

    private static func collapse(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let entities = [
            "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&amp;": "&",
        ]
        return entities.sorted { $0.key != "&amp;" && $1.key == "&amp;" }
            .reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
    }
}

public extension Product {
    /// The name without the brand or pack size, for places that show those separately or lack room.
    var displayName: String {
        DisplayName.tidy(name, brand: brand.name)
    }
}

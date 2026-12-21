/// One piece of page text to translate: a text node's core text (whitespace trimmed) or a text attribute.
/// `id` is the page script's handle for the node; it goes to the Translation framework as the request's
/// `clientIdentifier` and comes back with the result, so answers can arrive in any order.
struct PageTextSegment: Codable, Sendable, Equatable {
    var id: String
    var text: String
}

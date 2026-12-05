import Foundation

/// A name that sorts in the order that Finder uses for file names.
///
/// Names compare with `localizedStandardCompare(_:)`,
/// so the order follows the current locale and compares runs of digits by their value,
/// such as "Item 2" before "Item 10".
/// In most locales, case and diacritics change the order
/// only between names that are otherwise the same.
/// A missing name sorts as an empty name, before every other name.
///
/// Two names are equal only if `localizedStandardCompare(_:)` finds them the same,
/// which for most names means that they are the same string.
/// Sort by a tuple that ends with a unique value, such as an identifier,
/// so that the order is the same on every call.
struct NameOrder: Comparable {
    let name: String

    init(_ name: String?) {
        self.name = name ?? ""
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedSame
    }
}

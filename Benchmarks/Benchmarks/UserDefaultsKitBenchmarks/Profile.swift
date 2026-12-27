//
//  Profile.swift
//  UserDefaultsKitBenchmarks
//

/// A value with no property-list form of its own, which the kit therefore has to encode into one.
///
/// The same shape as the fixture the tests use, which is `package` there and so out of reach from
/// here: a dictionary, a nested array, and an optional the encoder leaves out when it is `nil`.
struct Profile: Codable, Equatable, Sendable {
    /// The person's name.
    var name: String
    /// The person's age.
    var age: Int
    /// The person's tags.
    var tags: [String]
    /// A name the person may also go by.
    var nickname: String?
}

extension Profile {
    /// The dictionary the kit stores one as, written out by hand so that a benchmark that reads
    /// one is not handed a fixture by the setter it is measured beside.
    var propertyList: [String: Any] {
        var propertyList: [String: Any] = ["name": name, "age": age, "tags": tags]

        if let nickname {
            propertyList["nickname"] = nickname
        }

        return propertyList
    }
}

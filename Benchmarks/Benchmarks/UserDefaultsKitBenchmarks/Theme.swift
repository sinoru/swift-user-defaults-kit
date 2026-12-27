//
//  Theme.swift
//  UserDefaultsKitBenchmarks
//

/// A value the kit stores as the string it is backed by, and has to decode to read back.
///
/// The same shape as the fixture the tests use, which is `package` there and so out of reach from
/// here.
enum Theme: String, Codable, Sendable {
    /// The light appearance.
    case light
    /// The dark appearance.
    case dark
}

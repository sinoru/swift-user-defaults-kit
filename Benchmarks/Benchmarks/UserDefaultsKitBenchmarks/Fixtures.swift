//
//  Fixtures.swift
//  UserDefaultsKitBenchmarks
//

import Foundation

/// The key a stored fixture is read from.
let fixtureKey = "value"

/// Why a benchmark was not given the value it reads.
enum FixtureError: Error, CustomStringConvertible {
    /// The value did not come back out of the bytes it was serialized into.
    case cannotDeserialize
    /// The suite does not hold the value just stored in it.
    case cannotReadBack
    /// A way of reading the value hands back something other than what the benchmark is of.
    case readsDifferently(String)
    /// A key the benchmark reads as absent is answered for from somewhere.
    case isNotAbsent(String)

    var description: String {
        switch self {
        case .cannotDeserialize:
            "A fixture did not come back out of the property list it was serialized into."
        case .cannotReadBack:
            "The suite did not hand back the fixture just stored in it."
        case .readsDifferently(let reading):
            "The fixture does not read as the value the benchmark is of through \(reading)."
        case .isNotAbsent(let key):
            """
            The key \(key) was meant to hold nothing, and something in the search list answers \
            for it.
            """
        }
    }
}

/// What a collection fixture is made of: one maker for each kind of leaf a property list has,
/// handing back a different value at each index.
///
/// A string is long enough to need storage of its own rather than fitting inline, as the ones the
/// writing benchmarks store are, and a date and a real carry a fraction so that neither is a
/// value an integer could stand in for.
enum Leaf {
    static func bool(_ index: Int) -> Bool {
        index.isMultiple(of: 2)
    }

    static func int(_ index: Int) -> Int {
        index
    }

    static func double(_ index: Int) -> Double {
        Double(index) + 0.5
    }

    static func string(_ index: Int) -> String {
        "the \(index)th element of the collection"
    }

    static func date(_ index: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(index) + 0.5)
    }

    static func data(_ index: Int) -> Data {
        Data(repeating: UInt8(truncatingIfNeeded: index), count: 16)
    }
}

/// An array of `count` elements, each made from its index.
func array<Element>(of count: Int, _ element: (Int) -> Element) -> [Element] {
    (0 ..< count).map(element)
}

/// A dictionary of `count` values, each made from its index and under a key of its own. The keys
/// are long enough to need storage of their own, as the strings are.
func dictionary<Value>(of count: Int, _ value: (Int) -> Value) -> [String: Value] {
    Dictionary(
        uniqueKeysWithValues: (0 ..< count).map { ("the \($0)th key of the dictionary", value($0)) }
    )
}

/// Stores a property list under ``fixtureKey`` as a process that did not write it finds it.
///
/// What `object(forKey:)` hands back depends on where the value came from, and on Darwin the two
/// are not the same objects. A value this process stored keeps the strings it was stored with: a
/// Swift string comes back as the Swift-native object it was bridged to, inside a collection
/// Foundation copied. A value read from the defaults database — which is what an app reads when
/// it launches — is one Foundation built out of a property list's bytes, and its strings and
/// collections are CoreFoundation's own. Bridging and hashing a string costs differently for the
/// two, so a benchmark that stored its fixture as a Swift value would measure the reading of a
/// value just written and report it as the reading of a stored one.
///
/// Sending the value through `PropertyListSerialization` first is what gets the second kind in a
/// process that has only just stored it: the objects that come back are the classes a process
/// started afterwards finds under the same key, which was checked by starting one.
///
/// Inside a single-element array on the way, because a serializer is not obliged to take a
/// fragment as the root of a property list and a fixture may be one.
///
/// - Parameters:
///   - propertyList: The value to store. Anything `PropertyListSerialization` can write.
///   - userDefaults: The suite to store it in.
func storeFixture(_ propertyList: Any, in userDefaults: UserDefaults) throws {
    let data = try PropertyListSerialization.data(
        fromPropertyList: [propertyList],
        format: .binary,
        options: 0
    )

    guard
        let list = try unsafe PropertyListSerialization.propertyList(from: data, format: nil)
            as? [Any],
        let deserialized = list.first
    else {
        throw FixtureError.cannotDeserialize
    }

    userDefaults.set(deserialized, forKey: fixtureKey)

    guard userDefaults.object(forKey: fixtureKey) != nil else {
        throw FixtureError.cannotReadBack
    }
}

//
//  ReadingBenchmarks.swift
//  UserDefaultsKitBenchmarks
//

import Benchmark
import Foundation
import UserDefaultsKit

/// Registers the benchmarks that read a value through the subscript, each beside the way
/// Foundation reads the same key without it wherever there is one.
///
/// What they measure is what the subscript costs to read a value, next to what the same costs
/// without it. The question is one the subscript's own history raises. Reading used to be a
/// ladder of `as?` casts over `object(forKey:)`; it now goes through a decoder, which builds a
/// value tree out of the stored object and dispatches through `Decodable`. That is more work, and
/// how much more depends on what is stored: a scalar is one node of a tree, and a collection is a
/// node for every element, built and then decoded again.
///
/// So the values are spread over what a property list can hold rather than chosen for one case —
/// every kind of leaf, alone and in each of the two collections, collections of three sizes and
/// of two depths — and over what it cannot: the values the kit encodes, which nothing but the
/// decoder reads. The cast beside each is what a reader without the kit would write. It is not
/// always the same answer — it reads a stored `<true/>` as a number, which the subscript refuses —
/// but for each value here the two hand back the same thing, and a benchmark does not start
/// unless they do.
func registerReadingBenchmarks() {
    registerIntegerReadingBenchmarks()
    registerScalarReadingBenchmarks()
    registerCollectionReadingBenchmarks()
    registerEncodedValueReadingBenchmarks()
    registerMissedReadingBenchmarks()
}

/// Registers the benchmarks that read one stored value: through the subscript, and through the
/// `object(forKey:)` cast a reader without it would write.
///
/// Both are checked against `value` before either is measured. A reading that came back `nil`
/// or as something else would still be timed, and the number would be of a miss.
///
/// - Parameters:
///   - name: What is read, as the benchmarks' names say it.
///   - value: The value the stored one reads as.
///   - propertyList: What is stored, for a value that is not a property list itself. `nil` stores
///     `value` as it is.
///   - besideCast: Whether to measure the cast as well. `false` for a value the kit encoded,
///     which no cast reads.
private func registerReadingBenchmarks<T>(
    of name: String,
    _ value: T,
    storedAs propertyList: Any? = nil,
    besideCast: Bool = true
) where T: Codable & Equatable {
    let storeForSubscript = { (userDefaults: UserDefaults) throws -> Void in
        try storeFixture(propertyList ?? value, in: userDefaults)

        guard userDefaults[fixtureKey, type: T.self] == value else {
            throw FixtureError.readsDifferently("the subscript")
        }
    }

    registerBenchmark(
        "Read \(name) through the subscript",
        seed: storeForSubscript
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults[fixtureKey, type: T.self])
        }
    }

    guard besideCast else { return }

    let storeForCast = { (userDefaults: UserDefaults) throws -> Void in
        try storeFixture(propertyList ?? value, in: userDefaults)

        guard userDefaults.object(forKey: fixtureKey) as? T == value else {
            throw FixtureError.readsDifferently("a cast of object(forKey:)")
        }
    }

    registerBenchmark(
        "Read \(name) through object(forKey:)",
        seed: storeForCast
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults.object(forKey: fixtureKey) as? T)
        }
    }
}

/// Registers the benchmarks that read an `Int`: through the subscript, and the two ways
/// Foundation reads the same key without it.
///
/// The oldest of these, and the ones a number from before the rest were added is compared
/// against, so they read the key every suite starts with and are spelled as they were.
///
/// `integer(forKey:)` is here as a floor: Foundation's own accessor for the same key, doing the
/// least any of them can.
private func registerIntegerReadingBenchmarks() {
    registerBenchmark("Read an Int through the subscript") { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults["count", default: 0])
        }
    }

    // The shape the ladder had before the decoder took the branch over.
    registerBenchmark("Read an Int through object(forKey:)") { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole((userDefaults.object(forKey: "count") as? Int) ?? 0)
        }
    }

    // Foundation's own accessor, as a floor.
    registerBenchmark("Read an Int through integer(forKey:)") { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults.integer(forKey: "count"))
        }
    }
}

/// Registers the benchmarks that read each of the other kinds of scalar.
///
/// They do not all take the same way through the getter. A `Bool`, a `Double` and a `Date` go
/// through the decoder as an `Int` does. A `String`, `Data` and a `URL` are handed to Foundation's
/// own accessor, whose coercions the subscript inherits, and never reach it — so those three are
/// what the subscript costs where it builds nothing.
private func registerScalarReadingBenchmarks() {
    registerReadingBenchmarks(of: "a Bool", true)
    registerReadingBenchmarks(of: "a Double", 2.5)
    registerReadingBenchmarks(of: "a String", "a string long enough to need storage of its own")
    registerReadingBenchmarks(of: "a Date", Leaf.date(0))
    registerReadingBenchmarks(of: "Data", Leaf.data(0))

    // A `URL` is not a property list, so it is neither stored nor cast as the others are: what
    // is beside the subscript is `url(forKey:)`, which is also what the subscript calls. A file
    // URL, because that is the one both Foundations hand back as it was stored.
    let url = URL(fileURLWithPath: "/benchmarks/fixture.plist")

    let storeURL = { (userDefaults: UserDefaults) throws -> Void in
        userDefaults.set(url, forKey: fixtureKey)

        guard let stored = userDefaults.object(forKey: fixtureKey) else {
            throw FixtureError.cannotReadBack
        }

        try storeFixture(stored, in: userDefaults)

        guard userDefaults.url(forKey: fixtureKey) == url else {
            throw FixtureError.readsDifferently("url(forKey:)")
        }
    }

    registerBenchmark(
        "Read a URL through the subscript",
        seed: storeURL
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults[fixtureKey, type: URL.self])
        }
    }

    registerBenchmark(
        "Read a URL through url(forKey:)",
        seed: storeURL
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults.url(forKey: fixtureKey))
        }
    }
}

/// Registers the benchmarks that read a collection of leaves.
///
/// An array and a dictionary of each kind of leaf, a hundred elements each. The kinds are not
/// interchangeable here. A collection of strings, dates or data reads the same through a cast as
/// through the decoder; one of numbers or booleans does not, since the cast takes a stored
/// `<true/>` for a number and the documented rules refuse it. Any shortcut for the first group is
/// therefore closed to the second, and the two have to be read apart.
///
/// Two of the arrays are read at a tenth and at ten times the size as well, which is what
/// separates the part of a read that is paid once from the part paid for every element. And two
/// collections hold collections — the same hundred leaves, a level further down.
private func registerCollectionReadingBenchmarks() {
    let count = 100

    registerReadingBenchmarks(of: "an array of \(count) Bools", array(of: count, Leaf.bool))
    registerReadingBenchmarks(of: "an array of \(count) Ints", array(of: count, Leaf.int))
    registerReadingBenchmarks(of: "an array of \(count) Doubles", array(of: count, Leaf.double))
    registerReadingBenchmarks(of: "an array of \(count) Strings", array(of: count, Leaf.string))
    registerReadingBenchmarks(of: "an array of \(count) Dates", array(of: count, Leaf.date))
    registerReadingBenchmarks(of: "an array of \(count) Data values", array(of: count, Leaf.data))

    registerReadingBenchmarks(
        of: "a dictionary of \(count) Bools",
        dictionary(of: count, Leaf.bool)
    )
    registerReadingBenchmarks(
        of: "a dictionary of \(count) Ints",
        dictionary(of: count, Leaf.int)
    )
    registerReadingBenchmarks(
        of: "a dictionary of \(count) Doubles",
        dictionary(of: count, Leaf.double)
    )
    registerReadingBenchmarks(
        of: "a dictionary of \(count) Strings",
        dictionary(of: count, Leaf.string)
    )
    registerReadingBenchmarks(
        of: "a dictionary of \(count) Dates",
        dictionary(of: count, Leaf.date)
    )
    registerReadingBenchmarks(
        of: "a dictionary of \(count) Data values",
        dictionary(of: count, Leaf.data)
    )

    for count in [10, 1_000] {
        registerReadingBenchmarks(of: "an array of \(count) Ints", array(of: count, Leaf.int))
        registerReadingBenchmarks(of: "an array of \(count) Strings", array(of: count, Leaf.string))
    }

    registerReadingBenchmarks(
        of: "a dictionary of 10 arrays of 10 Strings",
        dictionary(of: 10) { _ in array(of: 10, Leaf.string) }
    )
    registerReadingBenchmarks(
        of: "an array of 10 dictionaries of 10 Ints",
        array(of: 10) { _ in dictionary(of: 10, Leaf.int) }
    )
}

/// Registers the benchmarks that read a value the kit encoded: an enumeration stored as the
/// string behind it, a structure stored as a dictionary, an array of those, and an array with
/// the sentinel a `nil` inside one is written as.
///
/// Nothing is beside them. No cast reads any of these, and what a reader without the kit would
/// write instead is a different initializer for each type rather than a line to measure.
///
/// Each is stored as the property list the kit writes for it, spelled out here: a benchmark that
/// reads is not handed its fixture by the setter, and the check that the stored value reads back
/// as the one meant is what says the spelling is right.
private func registerEncodedValueReadingBenchmarks() {
    registerReadingBenchmarks(
        of: "an enumeration",
        Theme.dark,
        storedAs: Theme.dark.rawValue,
        besideCast: false
    )

    let profile = Profile(name: "Kim", age: 30, tags: ["swift", "defaults"])

    registerReadingBenchmarks(
        of: "a structure",
        profile,
        storedAs: profile.propertyList,
        besideCast: false
    )

    // One in two leaves its optional out, so both halves of what the decoder does with it are in
    // every read.
    let profiles = array(of: 100) { index in
        Profile(
            name: Leaf.string(index),
            age: index,
            tags: ["swift", "defaults"],
            nickname: index.isMultiple(of: 2) ? nil : "the \(index)th nickname"
        )
    }

    registerReadingBenchmarks(
        of: "an array of 100 structures",
        profiles,
        storedAs: profiles.map(\.propertyList),
        besideCast: false
    )

    // One in ten is a `nil`, which a property list has no way to hold and the kit writes as
    // the string `$null`.
    let optionalStrings = array(of: 100) { index in
        index.isMultiple(of: 10) ? nil : Leaf.string(index)
    }

    registerReadingBenchmarks(
        of: "an array of 100 optional Strings",
        optionalStrings,
        storedAs: optionalStrings.map { $0 ?? "$null" },
        besideCast: false
    )
}

/// Registers the benchmarks that read nothing: a key that was never written, and a key holding a
/// value of another kind than the one asked for.
///
/// The first is the read a default answers, which for a key nobody has changed yet is every read
/// of it. The second is the only one here where the decoder refuses, and a refusal is an error
/// thrown and caught — which is not what a cast that fails does.
private func registerMissedReadingBenchmarks() {
    let absentKey = "absent"

    // A suite nothing was written to is no promise that the key is absent. A read goes on from
    // the suite through the rest of the search list, so the global domain or a default registered
    // in this process can answer for the same name — and the benchmark would then time a read
    // that found something under a name that says it found nothing.
    let requireAbsence = { (userDefaults: UserDefaults) throws -> Void in
        guard userDefaults.object(forKey: absentKey) == nil else {
            throw FixtureError.isNotAbsent(absentKey)
        }
    }

    registerBenchmark(
        "Read an absent key through the subscript",
        seed: requireAbsence
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults[absentKey, type: Int.self])
        }
    }

    registerBenchmark(
        "Read an absent key through object(forKey:)",
        seed: requireAbsence
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults.object(forKey: absentKey) as? Int)
        }
    }

    let storeString = { (userDefaults: UserDefaults) throws -> Void in
        try storeFixture("forty-two", in: userDefaults)

        guard
            userDefaults[fixtureKey, type: Int.self] == nil,
            userDefaults.object(forKey: fixtureKey) as? Int == nil
        else {
            throw FixtureError.readsDifferently("a reading that was meant to miss")
        }
    }

    registerBenchmark(
        "Read a String as an Int through the subscript",
        seed: storeString
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults[fixtureKey, type: Int.self])
        }
    }

    registerBenchmark(
        "Read a String as an Int through object(forKey:)",
        seed: storeString
    ) { benchmark, userDefaults in
        for _ in benchmark.scaledIterations {
            blackHole(userDefaults.object(forKey: fixtureKey) as? Int)
        }
    }
}

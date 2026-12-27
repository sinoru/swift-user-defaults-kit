//
//  UserDefaultsTests+Decodable.swift
//  UserDefaultsKit
//
//  Created by Kang Jaehong on 7/12/26.
//

import Foundation
import Testing
import UserDefaultsKitTestSupport

import UserDefaultsKitCore

/// What the kit's subscript *reads*, set up with Foundation's own writers wherever Foundation has a
/// native representation. A value the kit both wrote and read back proves nothing about whether the
/// two agree with the rest of the system.
///
/// `Profile` and `Theme` have no *native* property-list form, so the kit encodes them into one.
/// Those are checked both ways: written by the kit and read back, and written by Foundation in the
/// shape the kit encodes to and read as the Swift type.
@Suite("UserDefaults + Decodable")
final class UserDefaultsDecodableTests: UserDefaultsTestCase {
    @Test
    func readsPropertyListNativeValuesWrittenByFoundation() {
        userDefaults.set(true, forKey: "bool")
        userDefaults.set(42, forKey: "int")
        userDefaults.set(Float(1.5), forKey: "float")
        userDefaults.set(3.25, forKey: "double")
        userDefaults.set("hello", forKey: "string")
        userDefaults.set(Data([0x01, 0x02]), forKey: "data")
        userDefaults.set(["a", "b"], forKey: "stringArray")

        #expect(userDefaults["bool", type: Bool.self] == true)
        #expect(userDefaults["int", type: Int.self] == 42)
        #expect(userDefaults["float", type: Float.self] == 1.5)
        #expect(userDefaults["double", type: Double.self] == 3.25)
        #expect(userDefaults["string", type: String.self] == "hello")
        #expect(userDefaults["data", type: Data.self] == Data([0x01, 0x02]))
        #expect(userDefaults["stringArray", type: [String].self] == ["a", "b"])
    }

    // swift-corelibs-foundation's `set(_ url:forKey:)` stores only `url.path`, so the scheme and
    // host are gone before either side of this can be exercised; see the note on the subscript.
    #if canImport(ObjectiveC)
    @Test
    func readsURLWrittenByFoundation() throws {
        let url = try #require(URL(string: "https://swift.org/blog"))

        userDefaults.set(url, forKey: "url")

        #expect(userDefaults["url", type: URL.self] == url)
    }

    @Test
    func readsURLWrittenByTheKit() throws {
        let url = try #require(URL(string: "https://swift.org/blog"))

        userDefaults["url"] = url

        #expect(userDefaults["url", type: URL.self] == url)
    }
    #else
    // What survives there, and why the note on the subscript stops where it does.
    // swift-corelibs-foundation stores `url.path` and reads it back with `URL(fileURLWithPath:)`,
    // so a file URL loses nothing it had — the scheme and host it drops were never set. This pins
    // the half of the contract that holds rather than the half that is upstream's to fix.
    @Test
    func readsFileURLWrittenByTheKit() throws {
        let url = URL(fileURLWithPath: "/tmp/user-defaults-kit/settings.json")

        userDefaults["url"] = url

        #expect(userDefaults["url", type: URL.self] == url)
    }

    // And what a non-file URL turns into, pinned so the loss is a stated result rather than a
    // surprise. `set(_ url:forKey:)` keeps `url.path` — `/blog` — and `url(forKey:)` reads it back
    // as a file path. Nothing here can intervene: the scheme and host are gone before the value
    // reaches this package.
    @Test
    func losesTheSchemeAndHostOfANonFileURL() throws {
        let url = try #require(URL(string: "https://swift.org/blog"))

        userDefaults["url"] = url

        #expect(userDefaults["url", type: URL.self] == URL(fileURLWithPath: "/blog"))
    }
    #endif

    // The way around it, on both platforms: a `URL` inside a value is encoded rather than handed to
    // `set(_:forKey:)`, so it keeps everything.
    @Test
    func readsANonFileURLInsideAValue() throws {
        let url = try #require(URL(string: "https://swift.org/blog"))

        userDefaults["pages"] = [url]

        #expect(userDefaults["pages", type: [URL].self] == [url])
    }

    @Test
    func readsEncodedValuesWrittenByTheKit() throws {
        let profile = Profile(name: "Jane Doe", age: 30, tags: ["swift", "macOS"])

        userDefaults["profile"] = profile
        userDefaults["theme"] = Theme.dark

        #expect(userDefaults["profile", type: Profile.self] == profile)
        #expect(userDefaults["theme", type: Theme.self] == .dark)
    }

    // The other direction of the same claim, and the one an archive could never satisfy: a value
    // another writer put there in property-list form reads back as the Swift type. This is what
    // makes the stored shape a contract rather than an implementation detail.
    @Test
    func readsValuesWrittenByFoundationInTheShapeTheKitEncodesTo() {
        userDefaults.set(["name": "Jane Doe", "age": 30, "tags": ["swift"]], forKey: "profile")
        userDefaults.set("dark", forKey: "theme")

        #expect(userDefaults["profile", type: Profile.self] == Profile(name: "Jane Doe", age: 30, tags: ["swift"]))
        #expect(userDefaults["theme", type: Theme.self] == .dark)
    }

    @Test
    func returnsNilWhenTheKeyIsAbsent() {
        #expect(userDefaults["absent", type: Int.self] == nil)
    }

    @Test
    func fallsBackToTheDefaultValueWhenTheKeyIsAbsent() {
        #expect(userDefaults["absent", default: 7] == 7)
    }

    @Test
    func returnsNilWhenTheStoredValueIsOfAnotherType() {
        userDefaults.set("not a profile", forKey: "profile")

        #expect(userDefaults["profile", type: Profile.self] == nil)
    }

    // MARK: - Numeric storage

    // The ends of the range, which is where the platforms stop spelling a stored number the same
    // way. swift-corelibs-foundation unboxes one into whichever Swift type
    // `NSNumber._swiftValueOfOptimalType` picks, and for a 64-bit signed value that is
    // `int64Value < Int.max ? Int(int64Value) : int64Value` — an `Int64` at exactly `Int.max`, which
    // is a separate type that an `as? Int` does not match. `Int.max` did read back as missing there
    // before the `FixedWidthInteger` cases went in, and the two ends are the only arguments here
    // that reach them.
    @Test(arguments: [Int.min, -1, 0, 1, Int.max])
    func readsBackEveryIntWrittenByFoundation(_ value: Int) {
        userDefaults.set(value, forKey: "int")

        #expect(userDefaults["int", type: Int.self] == value)
        #expect(userDefaults["int", type: Double.self] == Double(value))
        #expect(userDefaults["int", type: Float.self] == Float(value))
    }

    // A property list keeps no `Float`/`Double` distinction — both land as `<real>`. Demanding an
    // exact `Float` back would reject `1.1`, which has no binary32 form, and quietly substitute the
    // default for anything another writer stored as a `Double`.
    @Test
    func readsAFloatWrittenAsADouble() {
        userDefaults.set(1.1, forKey: "double")

        #expect(userDefaults["double", type: Float.self] == Float(1.1))
    }

    @Test
    func readsADoubleWrittenAsAnInt() {
        userDefaults.set(42, forKey: "int")

        #expect(userDefaults["int", type: Double.self] == 42)
    }

    // The other three rungs of the same ladders, and the ones nothing else reaches. Like the
    // numeric cases under `Bool`, each is dead on Darwin — `object(forKey:)` returns an `NSNumber`
    // and the first case has already matched — and live on Linux, where it returns a plain `Float`
    // or `Int`. Removing any of the three breaks only these expectations, and only there.
    @Test
    func readsAnIntWrittenAsAFloat() {
        userDefaults.set(Float(3.5), forKey: "float")

        #expect(userDefaults["float", type: Int.self] == 3)
    }

    @Test
    func readsAFloatWrittenAsAnInt() {
        userDefaults.set(42, forKey: "int")

        #expect(userDefaults["int", type: Float.self] == 42)
    }

    @Test
    func readsADoubleWrittenAsAFloat() {
        userDefaults.set(Float(1.5), forKey: "float")

        #expect(userDefaults["float", type: Double.self] == 1.5)
    }

    // The same reasoning in the other direction. `<real>` is what `defaults(1)` writes for any
    // fractional literal, so rejecting it when an `Int` is asked for would drop a value another
    // writer meant as a number. Truncating toward zero is what `integer(forKey:)` does with the
    // same storage.
    @Test
    func readsAnIntWrittenAsADouble() {
        userDefaults.set(3.5, forKey: "double")

        #expect(userDefaults["double", type: Int.self] == 3)
    }

    // `Int(_:)` traps on a magnitude it cannot hold, and `UserDefaults` is writable from outside
    // the process — `defaults write <domain> huge 1e300` is enough to reach this. It has to read
    // back as missing rather than take the process down.
    @Test
    func fallsBackToTheDefaultValueWhenANumberIsTooLargeForAnInt() {
        userDefaults.set(1e300, forKey: "huge")

        #expect(userDefaults["huge", type: Int.self] == nil)
        #expect(userDefaults["huge", default: 7] == 7)

        // The optional spelling is the one that breaks if the failed conversion is cast rather than
        // unwrapped: `Int?.none as? Int?` succeeds and produces a result that is present and nil,
        // which the `??` reads as a value and the caller's default never replaces.
        #expect(userDefaults["huge", default: Int?(7)] == 7)
    }

    // `Bool` is deliberately narrower than `bool(forKey:)`, which reports any non-zero number as
    // `true`. A property list means one of two things by a boolean, and a number that is neither
    // is a mismatch — which this reads as missing rather than flattening.
    @Test
    func readsABoolWrittenAsZeroOrOne() {
        userDefaults.set(1, forKey: "one")
        userDefaults.set(0, forKey: "zero")
        userDefaults.set(1.0, forKey: "realOne")
        userDefaults.set(Float(0), forKey: "realZero")

        #expect(userDefaults["one", type: Bool.self] == true)
        #expect(userDefaults["zero", type: Bool.self] == false)

        // A property list keeps no `Int`/`real` distinction, so these have to read the same way.
        // On Darwin the `Bool` case has already matched by here; the numeric cases exist for
        // swift-corelibs-foundation, which hands back a plain `Double` or `Float`, and these two
        // expectations are the only thing that exercises them anywhere.
        #expect(userDefaults["realOne", type: Bool.self] == true)
        #expect(userDefaults["realZero", type: Bool.self] == false)
    }

    // A property list has no null, so `PropertyListEncoder` writes one as the string `$null`. The
    // stored `("a", "$null", "b")` casts cleanly to `[String?]`, which would hand that sentinel
    // back as a value — so the decoder has to see the stored object before the cast does.
    @Test
    func readsNilElementsBackAsNil() {
        userDefaults["names"] = ["a", nil, "b"] as [String?]

        #expect(userDefaults["names", type: [String?].self] == ["a", nil, "b"])
    }

    // A stored sentinel standing where a whole value should be reads as *missing*, not as a value
    // that is present and nil. The optional spellings are what break if it does not: a decoded
    // `.none` returned as `T?` becomes `.some(.none)`, which the `??` in
    // ``subscript(_:type:default:)`` takes for a value and never replaces.
    @Test
    func fallsBackToTheDefaultValueWhenTheWholeStoredValueIsTheNullSentinel() {
        userDefaults.set("$null", forKey: "sentinel")

        #expect(userDefaults["sentinel", type: Int?.self] == nil)
        #expect(userDefaults["sentinel", default: Int?(7)] == 7)
        #expect(userDefaults["sentinel", default: Bool?(true)] == true)
        #expect(userDefaults["sentinel", default: 7] == 7)
    }

    // A `Codable` type is allowed to mean something concrete by `encodeNil()`, and the sentinel is
    // how that reaches storage. Reading it back as missing would be reading the *encoder's* meaning
    // rather than the type's — so only a `T` that has nothing else to make of it, which is
    // `Optional` and nothing else, is answered before the decoder is asked.
    @Test
    func readsBackATypeThatMeansSomethingByEncodingNil() {
        userDefaults["value"] = NilEncodingValue.absent

        #expect(userDefaults.object(forKey: "value") as? String == "$null")
        #expect(userDefaults["value", type: NilEncodingValue.self] == .absent)
        #expect(userDefaults["value", default: NilEncodingValue.present(99)] == .absent)
    }

    // And the other side of it: a string that genuinely is `$null` has to survive. Decoding one
    // into a non-optional `String` fails, which is what hands the stored value to the cast.
    @Test
    func readsAStringThatMatchesTheNullSentinel() {
        userDefaults["names"] = ["a", "$null"]

        #expect(userDefaults["names", type: [String].self] == ["a", "$null"])
    }

    // The other direction, which does not hold: a property list distinguishes `<true/>` from
    // `<integer>1</integer>`, so a stored boolean asked for as a number is a mismatch rather than a
    // `1`. `integer(forKey:)` would say `1`.
    @Test
    func doesNotReadABooleanAsANumber() {
        userDefaults.set(true, forKey: "flag")

        #expect(userDefaults["flag", type: Int.self] == nil)
        #expect(userDefaults["flag", type: Double.self] == nil)
        #expect(userDefaults["flag", default: 7] == 7)
    }

    @Test
    func returnsNilWhenABoolIsStoredAsAnotherNumber() {
        userDefaults.set(2, forKey: "two")

        #expect(userDefaults["two", type: Bool.self] == nil)
    }

    // Reading across kinds is where the default has to win: unlike `integer(forKey:)`, which
    // flattens a mismatch into `0`, a non-numeric value has to read back as missing.
    @Test
    func fallsBackToTheDefaultValueWhenTheStoredValueIsNotANumber() {
        userDefaults.set("not a number", forKey: "int")
        userDefaults.set("not a number", forKey: "float")

        #expect(userDefaults["int", default: 7] == 7)
        #expect(userDefaults["float", default: Float(2.5)] == 2.5)
    }

    // MARK: - Collections

    // A stored array or dictionary is handed to the decoder as the object it is, and where there is
    // an Objective-C runtime one of strings, numbers, booleans, dates or data is read without a
    // tree made of it. Every kind is here, in both collections, because each is read by code of its
    // own there.
    @Test
    func readsCollectionsOfPropertyListNativeValuesWrittenByFoundation() {
        let date = Date(timeIntervalSinceReferenceDate: 1_000)
        let data = Data([0x01, 0x02])

        userDefaults.set([true, false], forKey: "bools")
        userDefaults.set([1, -2], forKey: "ints")
        userDefaults.set([1.5, -2.25], forKey: "doubles")
        userDefaults.set(["a", "b"], forKey: "strings")
        userDefaults.set([date], forKey: "dates")
        userDefaults.set([data], forKey: "data")

        #expect(userDefaults["bools", type: [Bool].self] == [true, false])
        #expect(userDefaults["ints", type: [Int].self] == [1, -2])
        #expect(userDefaults["doubles", type: [Double].self] == [1.5, -2.25])
        #expect(userDefaults["strings", type: [String].self] == ["a", "b"])
        #expect(userDefaults["dates", type: [Date].self] == [date])
        #expect(userDefaults["data", type: [Data].self] == [data])

        userDefaults.set(["on": true, "off": false], forKey: "boolsByName")
        userDefaults.set(["one": 1, "two": -2], forKey: "intsByName")
        userDefaults.set(["half": 0.5], forKey: "doublesByName")
        userDefaults.set(["a": "b"], forKey: "stringsByName")
        userDefaults.set(["then": date], forKey: "datesByName")
        userDefaults.set(["bytes": data], forKey: "dataByName")

        #expect(userDefaults["boolsByName", type: [String: Bool].self] == ["on": true, "off": false])
        #expect(userDefaults["intsByName", type: [String: Int].self] == ["one": 1, "two": -2])
        #expect(userDefaults["doublesByName", type: [String: Double].self] == ["half": 0.5])
        #expect(userDefaults["stringsByName", type: [String: String].self] == ["a": "b"])
        #expect(userDefaults["datesByName", type: [String: Date].self] == ["then": date])
        #expect(userDefaults["dataByName", type: [String: Data].self] == ["bytes": data])
    }

    @Test
    func readsEmptyCollections() {
        userDefaults.set([Any](), forKey: "array")
        userDefaults.set([String: Any](), forKey: "dictionary")

        #expect(userDefaults["array", type: [Int].self] == [])
        #expect(userDefaults["array", type: [String].self] == [])
        #expect(userDefaults["dictionary", type: [String: Date].self] == [:])
    }

    @Test
    func readsCollectionsOfCollectionsAndOfEncodedValues() {
        let profile = Profile(name: "Jane Doe", age: 30, tags: ["swift"])

        userDefaults.set([["a", "b"], []], forKey: "rows")
        userDefaults.set(["odd": [1, 3], "even": [2]], forKey: "numbersByName")
        userDefaults["profiles"] = [profile]

        #expect(userDefaults["rows", type: [[String]].self] == [["a", "b"], []])
        #expect(
            userDefaults["numbersByName", type: [String: [Int]].self] == ["odd": [1, 3], "even": [2]]
        )
        #expect(userDefaults["profiles", type: [Profile].self] == [profile])
        #expect(userDefaults["rows", type: [[String]]?.self] == [["a", "b"], []])
    }

    // The numeric rules hold inside a collection as they do at the top, which is what the
    // subscript's documentation promises of them.
    @Test
    func readsNumbersInACollectionAsOneAnother() {
        userDefaults.set([1, 0], forKey: "ints")
        userDefaults.set([1.5, 2.5], forKey: "doubles")
        userDefaults.set(["one": 1, "half": 0.5], forKey: "numbersByName")

        #expect(userDefaults["ints", type: [Double].self] == [1, 0])
        #expect(userDefaults["ints", type: [Bool].self] == [true, false])
        #expect(userDefaults["doubles", type: [Int].self] == [1, 2])
        #expect(userDefaults["doubles", type: [Float].self] == [1.5, 2.5])
        #expect(userDefaults["doubles", type: [Bool].self] == nil)
        #expect(userDefaults["numbersByName", type: [String: Double].self] == ["one": 1, "half": 0.5])
        #expect(userDefaults["numbersByName", type: [String: Int].self] == ["one": 1, "half": 0])
    }

    // And so does the one that does not hold. The cast is where this would go wrong: on Darwin a
    // stored `(true, false)` casts to `[Int]` as `[1, 0]`, so a refusal that is not about the
    // sentinel has to end at the decoder for a collection as it does for a single value.
    @Test
    func doesNotReadBooleansInACollectionAsNumbers() {
        userDefaults.set([true, false], forKey: "flags")
        userDefaults.set(["on": true], forKey: "flagsByName")

        #expect(userDefaults["flags", type: [Int].self] == nil)
        #expect(userDefaults["flags", type: [Double].self] == nil)
        #expect(userDefaults["flagsByName", type: [String: Int].self] == nil)
        #expect(userDefaults["flags", type: [Int].self, default: [7]] == [7])
    }

    @Test
    func returnsNilWhenACollectionHoldsAValueOfAnotherType() {
        userDefaults.set([1, "two"], forKey: "mixed")
        userDefaults.set(["one": 1, "two": "two"], forKey: "mixedByName")

        #expect(userDefaults["mixed", type: [Int].self] == nil)
        #expect(userDefaults["mixed", type: [String].self] == nil)
        #expect(userDefaults["mixedByName", type: [String: Int].self] == nil)
        #expect(userDefaults["mixed", type: [Int].self, default: [7]] == [7])
    }

    // What `fallsBackToTheDefaultValueWhenANumberIsTooLargeForAnInt` holds for a number on its own.
    // Here the number is an element, and that is what keeps this apart from a stored object that is
    // no property list at all, which is the one thing a collection is cast for.
    @Test
    func fallsBackToTheDefaultValueWhenANumberInACollectionIsTooLargeForAnInt() {
        userDefaults.set([1, 1e300], forKey: "huge")

        #expect(userDefaults["huge", type: [Int].self] == nil)
        #expect(userDefaults["huge", type: [Int].self, default: [7]] == [7])
        #expect(userDefaults["huge", default: [Int]?([7])] == [7])
    }

    // The sentinel pair of the tests above, in a dictionary.
    @Test
    func readsNilValuesInADictionaryBackAsNil() {
        userDefaults["names"] = ["a": "x", "b": nil] as [String: String?]

        #expect(userDefaults["names", type: [String: String?].self] == ["a": "x", "b": nil])
    }

    @Test
    func readsAStringInADictionaryThatMatchesTheNullSentinel() {
        userDefaults["names"] = ["a": "x", "b": "$null"]

        #expect(userDefaults["names", type: [String: String].self] == ["a": "x", "b": "$null"])
    }

    // A type that reads a whole collection and then turns it down says so the way the decoder says
    // a stored object is no property list: corrupted data, at a coding path that is empty. The
    // object is a property list here, so there is nothing for a cast to answer and the read is
    // `nil`.
    @Test
    func returnsNilWhenATypeRefusesTheCollectionItIsStoredAs() {
        userDefaults.set([1, 2, 3], forKey: "version")
        userDefaults.set([1, 2], forKey: "short")

        #expect(userDefaults["version", type: Version.self] == Version(components: [1, 2, 3]))
        #expect(userDefaults["short", type: Version.self] == nil)
        #expect(userDefaults["short", default: Version(components: [0, 0, 0])].components == [0, 0, 0])
    }

    // A type that holds no reference is never asked whether what is stored for it is a
    // collection, since no array and no dictionary is one. It can still be stored as one, or be
    // asked for where one is stored, and both are read by the tree as they always were.
    @Test
    func readsATypeThatHoldsNoReferenceFromAStoredCollection() {
        userDefaults.set(["x": 1, "y": 2], forKey: "point")
        userDefaults.set([1, 2], forKey: "numbers")

        #expect(userDefaults["point", type: Point.self] == Point(x: 1, y: 2))
        #expect(userDefaults["numbers", type: Point.self] == nil)
        #expect(userDefaults["numbers", type: Int.self] == nil)
        #expect(userDefaults["numbers", default: 7] == 7)
    }

    // MARK: - Optional value types

    // An absent key has to read back as a *missing* value, not as a present-but-nil one. If
    // `subscript(_:type:)` hands back `.some(.none)`, the `??` in `subscript(_:type:default:)`
    // never fires and the caller's default is silently discarded — which only shows up when the
    // default is non-nil, so a `defaultValue: nil` test would not catch it.
    @Test
    func fallsBackToTheDefaultValueForAnAbsentOptionalString() {
        #expect(userDefaults["absent", default: String?("fallback")] == "fallback")
    }

    @Test
    func fallsBackToTheDefaultValueForAnAbsentOptionalInt() {
        #expect(userDefaults["absent", default: Int?(7)] == 7)
    }

    @Test
    func fallsBackToTheDefaultValueForAnAbsentOptionalURL() throws {
        let fallback = try #require(URL(string: "https://swift.org"))

        #expect(userDefaults["absent", default: URL?(fallback)] == fallback)
    }

    @Test
    func fallsBackToTheDefaultValueForAnAbsentOptionalProfile() {
        let fallback = Profile(name: "fallback", age: 0, tags: [])

        #expect(userDefaults["absent", default: Profile?(fallback)] == fallback)
    }

    @Test
    func readsOptionalValuesThatArePresent() throws {
        userDefaults.set("hello", forKey: "string")
        userDefaults.set(42, forKey: "int")

        #expect(userDefaults["string", type: String?.self] == "hello")
        #expect(userDefaults["int", type: Int?.self] == 42)

        #if canImport(ObjectiveC)
        let url = try #require(URL(string: "https://swift.org/blog"))
        userDefaults.set(url, forKey: "url")

        #expect(userDefaults["url", type: URL?.self] == url)
        #endif
    }
}

/// Two numbers and nothing else, so a value of it holds no reference.
private struct Point: Codable, Equatable {
    /// The horizontal coordinate.
    var x: Int
    /// The vertical coordinate.
    var y: Int
}

/// Three numbers, stored as an array of them and refused when there are not three.
///
/// A type that reads a whole collection through a single-value container and then judges it. Its
/// refusal is the one a type can make that looks, to a caller of the decoder, like the decoder
/// turning down the stored object itself.
private struct Version: Codable, Equatable {
    /// The major, minor and patch numbers, in that order.
    var components: [Int]

    /// Creates a version from its three numbers.
    init(components: [Int]) {
        self.components = components
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let components = try container.decode([Int].self)

        guard components.count == 3 else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "A version is three numbers, and \(components.count) were stored."
            )
        }

        self.components = components
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()

        try container.encode(components)
    }
}

//
//  UserDefaultsTests+InvalidPropertyList.swift
//  UserDefaultsKit
//

import Foundation
import Testing
import UserDefaultsKitTestSupport

import UserDefaultsKitCore

/// What the subscript reads when `object(forKey:)` hands back an object that is not valid as a
/// property list, the way `PropertyListSerialization.propertyList(_:isValidFor:)` means it: `nil`,
/// whatever a cast of it would have made.
///
/// Foundation's own `UserDefaults` stores no such object, and a subclass is free to hand one back.
/// A cast is not tried on it, because a cast asks an object what it is and every object inside it,
/// and one of them can be a proxy. A proxy answers a message by forwarding it or by raising, and
/// what it raises is an `NSException`, which Swift cannot catch: the question alone is enough to
/// take the process down.
@Suite("UserDefaults + Invalid Property List")
struct UserDefaultsInvalidPropertyListTests {
    /// The defaults under test, which answer each key with the object the key names.
    private let userDefaults = ObjectVendingDefaults()

    // What a cast would have read, and Foundation's accessors do not: `array(forKey:)` reads a set
    // as `nil`, and `stringArray(forKey:)` an array of anything but strings.
    @Test
    func readsAnInvalidPropertyListAsNil() {
        #expect(userDefaults["set", type: Set<String>.self] == nil)
        #expect(userDefaults["set", type: [String].self] == nil)
        #expect(userDefaults["arrayOfAURL", type: [URL].self] == nil)
        #expect(userDefaults["arrayOfAURL", type: [String].self] == nil)
        #expect(userDefaults["dictionaryOfASet", type: [String: Set<String>].self] == nil)
        #expect(userDefaults["set", type: Int.self] == nil)
    }

    @Test
    func fallsBackToTheDefaultValueForAnInvalidPropertyList() {
        #expect(userDefaults["set", type: Set<String>.self, default: ["b"]] == ["b"])
        #expect(userDefaults["set", default: 7] == 7)
        #expect(userDefaults["arrayOfAURL", default: [String]?(["a"])] == ["a"])
    }

    // `NSProtocolChecker` is the proxy these are made of, and only macOS's Foundation has it.
    // `NSProxy` is on every Apple platform and cannot be subclassed from Swift to stand in, having
    // no initializer to call. What the tests hold is code the other platforms compile unchanged.
    #if os(macOS)
    // The proxy that forwards nothing a cast asks. `isKindOfClass:` is not among what `NSCopying`
    // declares, so the first question raises.
    @Test
    func readsAProxyThatRefusesEveryQuestionAsNil() {
        #expect(userDefaults["refusing", type: Int.self] == nil)
        #expect(userDefaults["refusing", type: Date.self] == nil)
        #expect(userDefaults["refusing", type: Profile.self] == nil)
        #expect(userDefaults["refusing", type: Theme.self] == nil)
        #expect(userDefaults["refusing", type: [String].self] == nil)
        #expect(userDefaults["refusing", type: [String: Int].self] == nil)
        #expect(userDefaults["refusing", type: [String]?.self] == nil)
    }

    @Test
    func fallsBackToTheDefaultValueForAProxy() {
        #expect(userDefaults["refusing", default: 7] == 7)
        #expect(userDefaults["refusing", type: [String].self, default: ["a"]] == ["a"])
        #expect(userDefaults["refusing", default: Int?(7)] == 7)
    }

    // The proxy that says it is what stands behind it. Its class is still a proxy's, which is what
    // is asked, so it is read as no more of a collection or a number than the other one.
    @Test
    func readsAProxyThatForwardsToAPropertyListObjectAsNil() {
        #expect(userDefaults["forwardingToAnArray", type: [String].self] == nil)
        #expect(userDefaults["forwardingToAnArray", type: Profile.self] == nil)
        #expect(userDefaults["forwardingToANumber", type: Int.self] == nil)
        #expect(userDefaults["forwardingToANumber", default: 7] == 7)
    }

    // Everywhere a cast of a collection would have gone looking: among an array's elements, among
    // a dictionary's values, behind a key, in a set, and further in than the first level.
    @Test
    func readsACollectionThatHoldsAProxyAsNil() {
        #expect(userDefaults["arrayOfAProxy", type: [String].self] == nil)
        #expect(userDefaults["arrayOfAProxy", type: [Profile].self] == nil)
        #expect(userDefaults["dictionaryOfAProxy", type: [String: Int].self] == nil)
        #expect(userDefaults["dictionaryOfAProxy", type: Profile.self] == nil)
        #expect(userDefaults["proxyTwoLevelsIn", type: [[String: [String]]].self] == nil)
        #expect(userDefaults["dictionaryKeyedByAnArrayOfAProxy", type: [[String]: Int].self] == nil)
        #expect(userDefaults["dictionaryKeyedByAnArrayOfAProxy", type: [String: Int].self] == nil)
        #expect(userDefaults["arrayOfASetOfAProxy", type: [Set<String>].self] == nil)
        #expect(userDefaults["arrayOfAProxy", type: [String].self, default: ["a"]] == ["a"])

        // A type that holds no reference never takes the road a collection does, and is asked for
        // here where one is stored.
        #expect(userDefaults["arrayOfAProxy", type: Int.self] == nil)
        #expect(userDefaults["dictionaryOfAProxy", type: Date.self] == nil)
    }
    #endif
}

#if !canImport(ObjectiveC)
/// What swift-corelibs-foundation lets in that Darwin's Foundation turns away.
///
/// `register(defaults:)` asks for property lists and there takes whatever it is handed, where on
/// Darwin the same call raises. A value registered as it is, rather than as the property list it
/// encodes to, comes back out of `object(forKey:)` as the value it was, and a cast would read it.
/// It reads as `nil` here as everywhere else.
@Suite("UserDefaults + Registered Invalid Property List")
final class UserDefaultsRegisteredInvalidPropertyListTests: UserDefaultsTestCase {
    @Test
    func readsARegisteredInvalidPropertyListAsNil() {
        userDefaults.register(defaults: [
            "UserDefaultsKitTests.registeredProfile": Profile(name: "Jane Doe", age: 30, tags: []),
            "UserDefaultsKitTests.registeredSet": Set(["a"]),
            "UserDefaultsKitTests.registeredNumbers": [1, 2],
        ])

        #expect(userDefaults["UserDefaultsKitTests.registeredProfile", type: Profile.self] == nil)
        #expect(userDefaults["UserDefaultsKitTests.registeredSet", type: Set<String>.self] == nil)
        #expect(userDefaults["UserDefaultsKitTests.registeredNumbers", type: [Int].self] == [1, 2])
    }
}
#endif

/// A `UserDefaults` that stores nothing and answers each key with the object the key names.
private final class ObjectVendingDefaults: UserDefaults {
    override func object(forKey defaultName: String) -> Any? {
        switch defaultName {
        case "set":
            return NSSet(object: "a")
        case "arrayOfAURL":
            return NSArray(object: NSURL(string: "https://swift.org/blog") as Any)
        case "dictionaryOfASet":
            return NSDictionary(object: NSSet(object: "a"), forKey: "names" as NSString)
        default:
            #if os(macOS)
            return proxy(forKey: defaultName)
            #else
            return nil
            #endif
        }
    }

    #if os(macOS)
    /// The proxy, or the collection holding one, that a key names.
    private func proxy(forKey defaultName: String) -> Any? {
        /// A proxy that forwards what `NSCopying` declares and raises for anything else.
        let refusing = NSProtocolChecker(target: NSObject(), protocol: (any NSCopying).self)

        switch defaultName {
        case "refusing":
            return refusing
        case "forwardingToAnArray":
            return NSProtocolChecker(
                target: ["a", "b"] as NSArray,
                protocol: (any NSObjectProtocol).self
            )
        case "forwardingToANumber":
            return NSProtocolChecker(target: 42 as NSNumber, protocol: (any NSObjectProtocol).self)
        case "arrayOfAProxy":
            return NSArray(array: ["a", refusing])
        case "dictionaryOfAProxy":
            return NSDictionary(object: refusing, forKey: "name" as NSString)
        case "proxyTwoLevelsIn":
            return NSArray(
                object: NSDictionary(object: NSArray(object: refusing), forKey: "names" as NSString)
            )
        case "dictionaryKeyedByAnArrayOfAProxy":
            return NSDictionary(object: 1, forKey: NSArray(object: refusing))
        case "arrayOfASetOfAProxy":
            // The one a set's elements are asked through: it says it is a string and answers
            // nothing a string is asked.
            return NSArray(
                object: NSSet(
                    object: NSProtocolChecker(
                        target: "a" as NSString,
                        protocol: (any NSObjectProtocol).self
                    )
                )
            )
        default:
            return nil
        }
    }
    #endif
}

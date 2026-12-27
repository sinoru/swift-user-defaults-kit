# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- Reading a stored array or dictionary takes a fraction of what it did, and less than an `as?` cast of the same object where it holds strings, numbers, Booleans, dates or data. [Issue 1](https://github.com/sinoru/swift-user-defaults-kit/issues/1) reported a hundred-entry `[String: Date]` read through the subscript at about four times that cast. Two things changed underneath, both in [swift-property-list](https://github.com/sinoru/swift-property-list). Its decoder now builds an array, a dictionary and an optional itself, rather than through the containers the standard library asks for an element at a time. And on Apple platforms it reads a collection of those five kinds of value straight out of the stored object, with no value tree made of it first, which is what a read of a stored collection here now asks it for; away from them a read still walks the object into a tree and gets the first of the two alone. What a read returns is unchanged: the numeric types still read one another at every depth, a Boolean still is not a number, and a `nil` written inside a collection still reads back as `nil`. A value on its own reads in about what it did.

  Instructions at the median, on one Mac with Swift 6.4.4, beside `object(forKey:) as? T`:

  | A hundred of     |  1.1.0 |    Now | `as?` |
  | ---------------- | -----: | -----: | ----: |
  | `[String: Date]` | 1,785K |   310K |  456K |
  | `[String: Int]`  | 1,792K |   295K |  511K |
  | `[String]`       |   577K |   150K |  230K |
  | `[Int]`          |   346K |    55K |  195K |
  | `[Date]`         |   361K |    58K |  157K |
  | structures       | 4,417K | 2,514K |     — |
  | one `Int`        |   9.8K |   8.5K |  8.4K |
  | one `Date`       |   9.0K |   8.9K |  8.0K |

- An object that is not a property list reads as `nil`, where it was cast to the type asked for. Foundation stores no such object: `set(_:forKey:)` refuses one on every platform, on Apple platforms `register(defaults:)` does as well, and a property list read back from storage holds no number wider than the 64 bits this package reads. So the change reaches two things. One is a subclass of `UserDefaults` that hands such an object back from `object(forKey:)`: an `NSSet` no longer reads as a `Set`, nor an array of `NSURL` as `[URL]`, which none of Foundation's own accessors read them as either. The other is swift-corelibs-foundation, whose `register(defaults:)` takes whatever it is handed: a structure or a `Set` registered there as it is, rather than as the property list it encodes to, was read back through the cast and is not now. The same call on an Apple platform raises an exception.

### Fixed

- Reading a key that a subclass of `UserDefaults` answers with an `NSProxy`, or with a collection that holds one, gives `nil` rather than ending the process. A value the decoder could make nothing of was cast to the type asked for, and a cast asks an object what it is and every object inside it: messages, which a proxy forwards or answers with an exception Swift cannot catch. Nothing is sent to such an object now, as the entry above says. This holds for every type but `String`, `Data` and `URL`, which are read through `string(forKey:)`, `data(forKey:)` and `url(forKey:)` and end as those do. Foundation's own `UserDefaults` hands back no proxy, so nothing stored through it was affected.

## [1.1.0] - 2026-11-15

### Added

- `UserDefault` and `UserDefaultStorage` take a suite by name — `@UserDefaultStorage("username", suiteName: "group.com.example.app")` — alongside the instance they already took as `store:`. `UserDefaults(suiteName:)` returns a new instance on every call, so a `UserDefaultStorage` handed one built in its declaration tore its observation down and made it again each time the view was rebuilt; given the name, it compares the name and keeps the observation it has. A name Foundation refuses to open, `UserDefaults.globalDomain` among them, traps rather than falling back to `standard`.

## [1.0.0] - 2026-10-06

The first stable release. The API is what 0.0.4 shipped, except that the `SwiftUI` trait no longer brings `Combine` with it, and from here a breaking change means a major version.

### Changed

- The `SwiftUI` trait no longer enables the `Combine` trait. A `UserDefaultStorage` now hears of a change from the observation underneath `publisher` rather than from `publisher` itself, so nothing in it needs that target — and it no longer reads and decodes the value on every change only to refresh a view that reads it again. A consumer that enables `SwiftUI` alone and uses `publisher` has to enable `Combine` as well; the default set already has both.
- The package now requires [swift-property-list](https://github.com/sinoru/swift-property-list) 1.0.0 or later, up from 0.1.0. That is its first stable release, and the one where, on Apple platforms, a stored object is told apart once by its CoreFoundation type ID rather than by a ladder of casts — which every read here goes through. With it comes [swift-core-foundation-kit](https://github.com/sinoru/swift-core-foundation-kit), which a consumer now sees resolving alongside the other two; it is built on Apple platforms alone. The public surface is unchanged.
- The package now enables only the `Mutex` trait of [swift-synchronization-kit](https://github.com/sinoru/swift-synchronization-kit), where it enabled `Mutex` and `RWLock`. An observation has one handler now, given when it is made, and a `Mutex` guards it — so the reader-writer lock and the atomics under it are no longer part of a consumer's build. The required version is still 1.1.2 or later, and the public surface is unchanged.

## [0.0.4] - 2026-09-28

### Changed

- The package now requires [swift-synchronization-kit](https://github.com/sinoru/swift-synchronization-kit) 1.1.2 or later, up from 1.0.0. From 1.0.1 through 1.1.1, a value copied out of an `RWLock` read could be freed by a writer before the reader had retained it, and the handlers an observation calls on each change are read exactly that way — so a subscription, stream, or view attaching or going away while another thread delivered a change could crash the process or leave it holding freed memory. The range also leaves out 1.0.0 and 1.0.1, whose atomics, built by Xcode with Swift 6.3 for an iPhone, trapped on an A9 or A10 device, which the iOS 15 minimum includes. The public surface is unchanged.
- The package now requires [swift-property-list](https://github.com/sinoru/swift-property-list) 0.1.0 or later, below 0.2.0, up from 0.0.1, and enables its `ValueFoundation` trait alongside the defaults. From 0.1.0 that package imports FoundationEssentials rather than Foundation away from Apple platforms, and the bridge between a stored object and its value tree — which every read and write here goes through — needs that trait there. `UserDefaults` is part of Foundation, so a consumer links nothing it did not already link; on Apple platforms the trait changes nothing. The public surface is unchanged.

## [0.0.3] - 2026-09-12

### Changed

- The package now requires [swift-synchronization-kit](https://github.com/sinoru/swift-synchronization-kit) 1.0.0 or later, up from 0.0.2, and enables only the `Mutex` and `RWLock` traits it uses rather than the default set. 1.0.0 is that package's first stable release, and the one where `RWLock`'s uncontended take and release inline into their caller, so the lock guarding each observation's handlers is compiled for a consumer's deployment target rather than the dependency's minimum. Narrowing the traits leaves the asynchronous primitives and their wait queue out of a consumer's build; nothing here is public through either type, so the public surface is unchanged.

## [0.0.2] - 2026-08-16

### Changed

- The property-list value tree and the coder pair that reads and writes one now come from [swift-property-list](https://github.com/sinoru/swift-property-list) rather than from a target inside this package. Nothing in them was ever about `UserDefaults`: what they model is the format, which a stored value happens to be in — so they moved to where something other than this package can use them. Behaviour is unchanged, and so is the public surface, since the dependency is an `internal import` and no signature here mentions it. What a consumer sees is one more package resolving alongside `swift-synchronization-kit`.

## [0.0.1] - 2026-08-03

### Added

- `UserDefault`, a property wrapper reading and writing any `Codable` value in `UserDefaults`. Unlike `@AppStorage`, `Value` is not limited to the property-list types — a struct, an enum, or anything else that conforms. Nothing is cached, so a read can never be stale, and nothing is written back on a read, so a key stays absent from the database until something assigns to it. The wrapper is `Sendable` and a suite can be passed to share a value with an app extension or another app-group member.
- Subscripts on `UserDefaults` taking a `Codable` type, with and without a default: `defaults["username", type: String.self]` and `defaults["launchCount", default: 0]`. The wrapper is a thin layer over these and either can be used on its own.
- Property-list storage rather than archives. A value with no property-list form of its own is encoded *into* one — a struct as a dictionary, a `String`-backed enum as a string — rather than being handed to `NSKeyedArchiver` and stored as bytes. That is what keeps a value written through this package legible to `defaults(1)`, to `@AppStorage`, and to any other process sharing the domain. A property left `nil` is left out rather than written as a null.
- Writes that are all-or-nothing. Assigning `nil` to a key removes it rather than storing a null, and a value that fails to encode is ignored — the key keeps what it held rather than being left half-written. A property-wrapper setter cannot throw, so that failure is silent; in debug it trips an assertion carrying the `codingPath` that says which property refused.
- Reading rules that follow the defaults system's storage model rather than Swift's type identity, and that hold at every depth rather than only at the top, but for the one pair Foundation owns. The numeric types read one another, since a property list keeps no `Float`/`Double`/`Int` distinction to enforce; a fractional value read as an integer truncates toward zero, and one too large to represent reads as `nil` rather than trapping. `Bool` reads `true`/`false` or a number that is exactly `0` or `1`, and not the reverse — a stored `<true/>` asked for as a number reads as `nil`, because a property list does tell those apart. A value of an unrelated kind reads as `nil` and the caller's default takes over, which is deliberately stricter than `integer(forKey:)` and its siblings flattening a mismatch into `0`. The pair that does not reach past the top is `String` and `URL`, which inherit the coercions of `string(forKey:)` and `url(forKey:)` — Foundation's accessors rather than this package's, with no accessor to inherit from inside a collection. A stored `123` read as a `String` yields `"123"`, while a stored `[123]` read as `[String]` yields `nil`.
- A top-level `URL` handed to Foundation as it is rather than encoded, so that `url(forKey:)` and `@AppStorage` can still read it. On Darwin that means a non-file URL is stored as a keyed archive — the one opaque thing a key written through this package can hold — and on swift-corelibs-foundation it means only a file URL survives the round trip at all, since `set(_:forKey:)` there keeps `url.path` and drops the scheme and host before anything here can see them. A `URL` *inside* a value takes the ordinary path and loses nothing on either platform.
- A property-list encoder and decoder that work on a value tree directly rather than on `Data`. Foundation exposes no coder that takes a property list object — the one it has internally is compiled into the Darwin framework alone — so reading meant serializing the stored object and scanning it back first, and writing meant the reverse. Neither hop remains, and with them go `PropertyListEncoder`'s refusal of a top-level fragment, which a `String`-backed enum is, and its numeric coercions applying only at the top. Neither coder is part of the public surface: the target is left out of `products` and everything in it is `package` rather than `public`. What it supports is the subscripts above.
- Change observation on Apple platforms, in three shapes over one backend: `publisher` (Combine), `values` (`AsyncStream`), and `UserDefaultStorage`, a SwiftUI `DynamicProperty` whose projected value is a `Binding` and whose view refreshes when the value changes — including when the change was made by another process sharing the suite. Each subscription, stream, and view owns its own observation and unregisters when it goes away, so none of this is process-lifetime state. `UserDefault.binding` is the non-refreshing binding for a value declared outside a view.
- A fallback for the keys Key-Value Observing cannot take. KVO reads a key as a *key path*, so an empty key raises at registration and one holding `.` or `@` raises inside delivery — both `NSException`, which Swift cannot catch, and neither confined to debug. Such a key falls back to `didChangeNotification`, which is strictly weaker: it names no key, so the fallback compares the stored value against the last one it saw, and it is not posted for another process's write, so only this app's own changes are delivered.
- Package traits `Combine` and `SwiftUI`, both enabled by default, so a client can leave out the surfaces it does not use. `SwiftUI` enables `Combine` with it, since the view's refresh is driven by the publisher. Both targets are Apple-only regardless of the trait set; turning both off leaves the wrapper, the subscripts, and `values`, which is everything the package offers elsewhere.
- Support for macOS 12, Mac Catalyst 15, iOS 15, tvOS 15, watchOS 8, and visionOS 1 or later, and for every other platform Foundation builds for. Reading and writing works wherever Foundation does; observing is Darwin-only and absent elsewhere rather than present and silent, since swift-corelibs-foundation has no KVO and posts `didChangeNotification` only for whole-domain changes. Building the package requires Swift 6.3 or later.

[unreleased]: https://github.com/sinoru/swift-user-defaults-kit/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/sinoru/swift-user-defaults-kit/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/sinoru/swift-user-defaults-kit/compare/v0.0.4...v1.0.0
[0.0.4]: https://github.com/sinoru/swift-user-defaults-kit/compare/v0.0.3...v0.0.4
[0.0.3]: https://github.com/sinoru/swift-user-defaults-kit/compare/v0.0.2...v0.0.3
[0.0.2]: https://github.com/sinoru/swift-user-defaults-kit/compare/v0.0.1...v0.0.2
[0.0.1]: https://github.com/sinoru/swift-user-defaults-kit/releases/tag/v0.0.1

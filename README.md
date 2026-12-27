# UserDefaultsKit

[![GitHub Actions — Swift](https://github.com/sinoru/swift-user-defaults-kit/actions/workflows/swift.yml/badge.svg)](https://github.com/sinoru/swift-user-defaults-kit/actions/workflows/swift.yml)
[![GitHub Actions — Apple Platforms](https://github.com/sinoru/swift-user-defaults-kit/actions/workflows/apple-platforms.yml/badge.svg)](https://github.com/sinoru/swift-user-defaults-kit/actions/workflows/apple-platforms.yml)

[![Swift Package Index — Swift Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fsinoru%2Fswift-user-defaults-kit%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/sinoru/swift-user-defaults-kit)
[![Swift Package Index — Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fsinoru%2Fswift-user-defaults-kit%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/sinoru/swift-user-defaults-kit)

**UserDefaultsKit** stores any `Codable` value in `UserDefaults` — encoded *into* a property list rather than archived into a blob. A struct lands as a dictionary and a `String`-backed enum as a string, so a value written through this package stays as legible to `defaults(1)`, to `@AppStorage`, and to any other process sharing the domain as a `String` or an `Int` would.

## Table of Contents

* [Getting Started](#getting-started)
* [Reading and Writing](#reading-and-writing)
* [Observing Changes](#observing-changes)
* [Platform Support](#platform-support)
* [Using UserDefaultsKit in Your Project](#using-userdefaultskit-in-your-project)
* [Contributing](#contributing)
* [License](#license)

## Getting Started

```swift
import UserDefaultsKit

struct Appearance: Codable, Sendable {
    enum Theme: String, Codable, Sendable {
        case system, light, dark
    }

    var theme: Theme = .system
    var accentColor: String?
}

final class Settings {
    @UserDefault("appearance") var appearance = Appearance()
    @UserDefault("launchCount") var launchCount = 0
}

let settings = Settings()
settings.appearance.theme = .dark
```

`@AppStorage` would not take `Appearance` at all, and `NSKeyedArchiver` would take it as bytes. This stores the shape:

```sh
$ defaults read com.example.app appearance
{
    theme = dark;
}
```

A property left `nil` is left out rather than written as a null, which is what a synthesized `Encodable` asks for and what keeps an unset value legible as unset to everything else reading the domain.

Nothing is cached: every read goes to `UserDefaults`, so a value can never be stale, and every write goes through at once. Reading a key does not create it — the default lives in the declaration and is never written back.

## Reading and Writing

The wrapper is a thin layer over a subscript on `UserDefaults`, which is usable on its own:

```swift
UserDefaults.standard["username"] = "anonymous"

let name = UserDefaults.standard["username", type: String.self]  // String?
let launches = UserDefaults.standard["launchCount", default: 0]  // Int
```

Assigning `nil` removes the key rather than storing a null. A value that fails to encode is ignored and the key keeps what it held — a write is all-or-nothing. A property-wrapper setter cannot throw, so that failure is silent; in debug it trips an assertion.

Reading follows the defaults system's storage model rather than Swift's type identity:

* **Numbers read one another, at any depth.** A property list keeps no `Float`/`Double`/`Int` distinction, so refusing a `Double` asked for as a `Float` would reject a value the defaults system never promised to keep apart. A fractional value read as an `Int` truncates toward zero; one too large to represent — or a NaN — reads as `nil` rather than trapping.
* **`Bool` reads what a property list can mean by it:** `true`/`false`, or a number that is exactly `0` or `1`. This does not run the other way — a stored `<true/>` asked for as a number reads as `nil`, because a property list does keep those apart and `defaults(1)` prints them differently.
* **A value of an unrelated kind reads as `nil`,** letting the default take over. Deliberately stricter than `integer(forKey:)` and its siblings, which flatten a mismatch into `0`.
* **`String` and `URL` inherit the coercions of `string(forKey:)` and `url(forKey:)`, and only at the top.** Those are Foundation's accessors rather than this package's, and there is no accessor to inherit from inside a collection: a stored `123` read as a `String` yields `"123"`, while a stored `[123]` read as `[String]` yields `nil`.

A top-level `URL` is the one value handed to Foundation as it is rather than encoded, so that `url(forKey:)` and `@AppStorage` can still read it. On Darwin that means a non-file URL is stored as a keyed archive — the one opaque thing a key written through this package can hold — and on swift-corelibs-foundation it means only a file URL survives the round trip at all, since `set(_:forKey:)` there keeps `url.path` and drops the rest. A `URL` *inside* a value takes the ordinary path and loses nothing on either platform.

## Observing Changes

The projected value is the wrapper itself, so the observation surfaces hang off `$`:

```swift
@UserDefault("username") var username = "anonymous"

$username.publisher.sink { ... }             // Combine
for await name in $username.values { ... }   // AsyncStream
TextField("Name", text: $username.binding)   // SwiftUI
```

In a SwiftUI view, declare the value with `UserDefaultStorage` instead. It is the `Codable` analogue of `@AppStorage`: SwiftUI owns the observation for the lifetime of the view, its projected value is a `Binding`, and the view refreshes when the value changes — including when the change was made by another process sharing the suite.

```swift
struct SettingsView: View {
    @UserDefaultStorage("username") var username = "anonymous"

    var body: some View {
        TextField("Name", text: $username)
    }
}
```

To share a value with an app extension or another member of an app group, name the suite:

```swift
@UserDefaultStorage("username", suiteName: "group.com.example.app") var username = "anonymous"
```

`@UserDefault` takes `suiteName:` too, and both also take an instance as `store:`, the way `@AppStorage` does. In a view the name is the one to reach for: `UserDefaults(suiteName:)` returns a new instance on every call, so one built in the declaration has the observation torn down and made again each time the view is rebuilt, while a name can be compared and the observation stays put. A name Foundation will not open, `UserDefaults.globalDomain` among them, traps.

Nothing here is process-lifetime state. Each subscription, stream, and view creates and holds its own observation and unregisters when it goes away.

Key-Value Observing is what carries the cross-process promise, and it reads a key as a *key path* — so an empty key, or one containing `.` or `@`, cannot be observed as the literal key it is. Such a key still reads and writes correctly and its changes are still delivered, but by a weaker fallback that sees only this process. Prefer a key without `.`/`@` for anything that has to follow an app extension or another app-group member.

## Platform Support

The package supports macOS 12, Mac Catalyst 15, iOS 15, tvOS 15, watchOS 8, and visionOS 1 or later, along with every platform Foundation builds for. Storage works everywhere; observation does not:

| Platform | Reading and writing | Observing |
| --- | --- | --- |
| Apple platforms | Supported | Key-Value Observing, which reports a change whichever process made it — falling back to `didChangeNotification` for a key KVO cannot take |
| Linux, Windows, and elsewhere | Supported | Absent |

swift-corelibs-foundation has no KVO, and its `UserDefaults` posts `didChangeNotification` only for whole-domain changes rather than for a `set(_:forKey:)` write — so neither backend exists there. `publisher`, `values`, and `UserDefaultStorage` are absent on those platforms rather than present and silent.

Building the package requires Swift 6.3 or later.

### Running the tests

`swift test` needs no arguments and takes no environment variables. On Linux, add `--no-parallel`: Foundation there can lose a `UserDefaults` write when two threads use it at once, even on separate suites ([swiftlang/swift-corelibs-foundation#5581](https://github.com/swiftlang/swift-corelibs-foundation/issues/5581)), so tests running in parallel fail now and then for no fault of their own.

CI builds and tests in both configurations with Swift 6.3 and 6.4, on macOS, on Linux and Windows — each on x86_64 and arm64 — and on Android on an emulator; it builds for musl, for WebAssembly and for Android on arm64 without running anything there. On WebAssembly that is Foundation's doing: its `UserDefaults` traps on writing an array there ([swiftlang/swift-corelibs-foundation#5580](https://github.com/swiftlang/swift-corelibs-foundation/issues/5580)). macOS and Linux also run the tests under ThreadSanitizer and under AddressSanitizer. Release is what ships and the only configuration Swift's default cross-module optimization applies to — every read and write here crosses a module boundary. Debug is where `assertionFailure` still exists: it is compiled out under `-O`, which was measured rather than assumed, so the encode failure the setter reports is reachable in that configuration alone.

`swift build` compiles for the host and nothing else, so a separate workflow drives the same manifest through the Xcode build system for every Apple platform the manifest claims — device and simulator each, since those are separate SDKs and separate target triples that fail independently.

### Running the benchmarks

The measurements are a package of their own, under `Benchmarks`, so that the harness they run on — [Benchmark](https://github.com/ordo-one/benchmark) — is never among what a consumer of this one resolves. They read a value through the subscript beside the `object(forKey:)` cast the decoder took over from, for each kind of value a property list holds: every scalar, an array and a dictionary of each, at three sizes and at two depths. They read the values the kit encodes — an enumeration, a structure — which no cast stands beside, and the two reads that find nothing. An `Int` is also read through `integer(forKey:)`, which is Foundation's own accessor for the same key and stands as a floor. They also write a scalar, an array and a structure through the subscript, beside `set(_:forKey:)` wherever Foundation has one. Each runs against a `UserDefaults` suite of its own, emptied when it finishes.

A value to be read is stored as Foundation builds one out of a property list's bytes, since that is what a process finds that did not write it. A value the same process has just set comes back as other objects on macOS — its strings still the Swift ones it was set with — and reading those is not what an app does when it launches.

```sh
cd Benchmarks
swift package --disable-sandbox benchmark
```

`--disable-sandbox` is not optional on macOS. SwiftPM runs a plugin in a sandbox that cannot write to `~/Library/Preferences`, and the defaults daemon turns down a write from a process that could not have made it itself — silently, the value still reading back from the process's own cache. A write measured that way is a refusal — for a scalar, nearly twice the instructions of one that is kept — so the benchmarks check for it and stop rather than report it.

Read the numbers; nothing there fails on a regression, because a number means something next to the number beside it, or next to a baseline from the same machine, rather than next to one from another machine. A baseline is how a change is held against what came before it: record one, make the change, and compare.

```sh
swift package --disable-sandbox benchmark baseline update before
swift package --disable-sandbox benchmark baseline compare before
```

On macOS each run leaves an empty property list behind for every benchmark, one per suite: removing a suite takes its keys out, and the defaults daemon keeps an empty file where it was and puts it back if a process deletes it straight away. They are 42 bytes each and safe to delete afterwards:

```sh
rm ~/Library/Preferences/UserDefaultsKitBenchmarks.*.plist
```

CI runs them with Swift 6.3 and 6.4 on macOS and on Linux, and puts the table in the job's summary.

## Using UserDefaultsKit in Your Project

To use this package in a SwiftPM project, add the following to your `Package.swift`:

```swift
dependencies: [
    .package(
        url: "https://github.com/sinoru/swift-user-defaults-kit.git",
        from: "1.1.0"
    ),
]
```

Then add `UserDefaultsKit` as a dependency of your target:

```swift
.target(
    name: "MyTarget",
    dependencies: [
        .product(name: "UserDefaultsKit", package: "swift-user-defaults-kit"),
    ]
),
```

The Combine and SwiftUI surfaces each live behind a [package trait](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0450-swiftpm-package-traits.md) of the same name, both enabled by default. To leave one out, enable traits explicitly:

```swift
.package(
    url: "https://github.com/sinoru/swift-user-defaults-kit.git",
    from: "1.1.0",
    traits: ["Combine"]
),
```

`Combine` provides `publisher`. `SwiftUI` provides `binding` and `UserDefaultStorage`, and stands on its own: the view's refresh is driven by the observation underneath the publisher rather than by the publisher. Turning both off leaves the wrapper, the subscripts, and `values` — which is everything the package offers away from Apple platforms anyway, where the two targets are not built regardless of the trait set.

## Contributing

Bug reports, feature ideas, and pull requests are welcome on [GitHub](https://github.com/sinoru/swift-user-defaults-kit).

## License

[Apache License 2.0](LICENSE)

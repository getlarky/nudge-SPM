// swift-tools-version:6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
import Foundation

// The "Geo" trait compiles in location/geofencing (nudgeGeo). It's on by default so normal SPM
// consumption matches CocoaPods/existing behavior. A client that needs a location-free build
// disables default traits on its dependency:
//     .package(url: "...", from: "4.2.3", traits: [])
// When building this package directly (e.g. build_xcframework.sh), NUDGE_GEO_ENABLED=0 in the
// environment turns the default off instead.
let geoEnabledByDefault = ProcessInfo.processInfo.environment["NUDGE_GEO_ENABLED"] != "0"

let package = Package(
    name: "Nudge",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "Nudge",
            type: .dynamic,
            targets: ["Nudge"]),
    ],
    traits: [
        .trait(name: "Geo",
               description: "Location and geofencing support (nudgeGeo). Disable for a build with no location code."),
        .default(enabledTraits: geoEnabledByDefault ? ["Geo"] : []),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "Nudge",
            path: "Sources/Nudge",
            // SPM wraps this in a Nudge_Nudge.bundle; build_xcframework.sh also copies it to the
            // root of Nudge.framework, where Xcode looks for an SDK's privacy manifest.
            resources: [.copy("PrivacyInfo.xcprivacy")],
            swiftSettings: [.define("GEO_ENABLED", .when(traits: ["Geo"]))]),
        .testTarget(
            name: "NudgeTests",
            dependencies: ["Nudge"]
        ),
    ]
)

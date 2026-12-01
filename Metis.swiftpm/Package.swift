// swift-tools-version: 5.9
// Swift Playgrounds normally manages this manifest.
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Metis",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "Metis",
            targets: ["MetisApp"],
            bundleIdentifier: "com.metis.studentplanner",
            teamIdentifier: "",
            displayVersion: "0.3.15",
            bundleVersion: "45",
            appIcon: .asset("AppIcon"),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [.phone, .pad],
            supportedInterfaceOrientations: [.portrait, .portraitUpsideDown, .landscapeRight, .landscapeLeft],
            appCategory: .education
        )
    ],
    targets: [.executableTarget(name: "MetisApp", path: "Sources/MetisApp")]
)


// swift-tools-version: 5.9
// Swift Playgrounds normally manages this manifest.
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Metis",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "Metis 0.3.2",
            targets: ["MetisApp"],
            bundleIdentifier: "com.metis.studentplanner",
            teamIdentifier: "",
            displayVersion: "0.3.2",
            bundleVersion: "32",
            appIcon: .placeholder(icon: .openBook),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [.phone, .pad],
            supportedInterfaceOrientations: [.portrait, .landscapeRight, .landscapeLeft],
            appCategory: .education
        )
    ],
    targets: [.executableTarget(name: "MetisApp", path: "Sources/MetisApp")]
)

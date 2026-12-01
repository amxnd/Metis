// swift-tools-version: 5.9
// Swift Playgrounds normally manages this manifest.
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Metis",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "Metis 0.2.0",
            targets: ["MetisApp"],
            bundleIdentifier: "com.metis.studentplanner",
            teamIdentifier: "",
            displayVersion: "0.2.0",
            bundleVersion: "20",
            appIcon: .placeholder(icon: .openBook),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [.phone, .pad],
            supportedInterfaceOrientations: [.portrait, .landscapeRight, .landscapeLeft],
            appCategory: .education
        )
    ],
    targets: [.executableTarget(name: "MetisApp", path: "Sources/MetisApp")]
)

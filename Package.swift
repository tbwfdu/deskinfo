// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DeskInfo",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "DeskInfo",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)

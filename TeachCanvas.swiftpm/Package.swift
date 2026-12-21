// swift-tools-version: 5.9

// TeachCanvas v1.0.0 — Native iPadOS Swift Playgrounds App Project
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "TeachCanvas",
    platforms: [
        .iOS("16.0")
    ],
    products: [
        .iOSApplication(
            name: "TeachCanvas",
            targets: ["AppModule"],
            bundleIdentifier: "com.biogram44.teachcanvas",
            teamIdentifier: "",
            displayVersion: "1.2.1",
            bundleVersion: "4",
            appIcon: .placeholder(icon: .pencil),
            accentColor: .presetColor(.indigo),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            capabilities: [
                .fileAccess(.userSelectedFiles, mode: .readWrite)
            ],
            appCategory: .education
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "Sources"
        )
    ]
)

// EOF: Package.swift (TeachCanvas v1.2.1)

// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LayoutSwitcher",
    platforms: [.macOS(.v13)],
    targets: [
        // Чистая логика: буфер слова, одиночный Option, перевод RU↔EN. Без системных вызовов.
        .target(name: "SwitcherCore"),
        // Системная часть: перехват клавиатуры, раскладки, Accessibility, набор текста.
        .target(name: "SwitcherKit", dependencies: ["SwitcherCore"]),
        .executableTarget(name: "LayoutSwitcher", dependencies: ["SwitcherKit"]),
        .testTarget(name: "SwitcherCoreTests", dependencies: ["SwitcherCore", "SwitcherKit"]),
    ],
    swiftLanguageModes: [.v5]
)

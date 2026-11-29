// swift-tools-version:5.9
import PackageDescription

// 三个目标：
// QuoteKit      主程序和小组件共用的语录模型、配色、肖像加载、小组件卡片视图与轮换算法；
//               小组件扩展只能调用扩展安全的接口，所以这里按扩展的标准编译。
// FamousPeople  主程序（窗口、菜单栏、设置）。
// QuoteWidget   桌面小组件扩展，由 scripts/build_app.sh 组装进 .app/Contents/PlugIns。
let extensionSafe: [SwiftSetting] = [.unsafeFlags(["-application-extension"])]

let package = Package(
    name: "FamousPeople",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "QuoteKit",
            path: "Sources/QuoteKit",
            swiftSettings: extensionSafe
        ),
        .executableTarget(
            name: "FamousPeople",
            dependencies: ["QuoteKit"],
            path: "Sources/FamousPeople"
        ),
        .executableTarget(
            name: "QuoteWidget",
            dependencies: ["QuoteKit"],
            path: "Sources/QuoteWidget",
            swiftSettings: extensionSafe,
            linkerSettings: [.unsafeFlags(["-Xlinker", "-application_extension"])]
        ),
    ]
)

// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "LiveWallpaperCore",
    targets: [
        .target(
            name: "PlaybackCoordinator",
            path: "Sources",
            sources: ["PlaybackCoordinator.swift", "PowerPausePolicy.swift", "PlaybackRebuildPolicy.swift", "VideoEngine.swift", "SingleInstanceLock.swift", "AerialSync.swift", "ParentBoundProcess.swift", "SaverInstaller.swift"]
        ),
        .testTarget(
            name: "PlaybackCoordinatorTests",
            dependencies: ["PlaybackCoordinator"],
            path: "Tests"
        )
    ]
)

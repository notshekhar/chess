// swift-tools-version: 5.10
import PackageDescription

// Chess: a chess analysis board for macOS. No dependencies; the chess rules
// and Stockfish live in the Go backend (../cmd/chess-engine), run as a child.
let package = Package(
    name: "Chess",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Chess", path: "Sources/Chess", linkerSettings: [.linkedLibrary("sqlite3")])
    ]
)

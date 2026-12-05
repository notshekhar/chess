import Foundation

@main
enum Main {
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--selfcheck" {
            exit(MainActor.assumeIsolated { SelfCheck.run() })
        }
        ChessApp.main()
    }
}

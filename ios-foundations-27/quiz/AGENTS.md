# Quiz navigation

Use a SwiftUI [NavigationStack](https://developer.apple.com/documentation/swiftui/navigationstack) with the quiz picker as its root. Each `NavigationLink` opens one question screen; keep the native Back control and bind the destination to its picker-owned quiz machine so returning to the picker preserves each quiz’s progress.

Resolve Swift package resources with [`Bundle.module.url(forResource:withExtension:)`](https://developer.apple.com/documentation/xcode/bundling-resources-with-a-swift-package). The quiz list machine owns loading: its async entry point reads and decodes off the main actor, then delivers the result as an event. Keep its [transition function](https://stately.ai/docs/pure-transitions) pure; the screen starts the load and renders the resulting state.

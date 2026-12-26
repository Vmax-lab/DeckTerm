#if os(macOS)
  import SwiftUI
  import AppKit
  import DeckUI

  @main struct DeckTermApp: App {
    var body: some Scene {
      WindowGroup("DeckTerm") {
        DeckRoot().frame(minWidth: 365, minHeight: 370)
      }.defaultSize(width: 980, height: 710)
    }
  }
#endif

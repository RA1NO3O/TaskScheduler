import AppKit
import SwiftUI

struct UserGuideView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                Text(HelpOpener.userGuideMarkdown)
                    .font(.system(.body, design: .default))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .navigationTitle(L10n.string("help.link.user_guide"))
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button(L10n.string("help.open_in_finder")) {
                        if let url = HelpOpener.userGuideURL {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                    .disabled(HelpOpener.userGuideURL == nil)
                }
                ToolbarItem(placement: .automatic) {
                    Button(L10n.string("help.open_externally")) {
                        _ = HelpOpener.openUserGuide()
                    }
                    .disabled(HelpOpener.userGuideURL == nil)
                }
            }
        }
        .frame(minWidth: 560, minHeight: 420)
    }
}

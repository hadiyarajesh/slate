import SlateCore
import SlateResources
import SwiftUI

/// The text tools, grouped, for the toolbar button and the Text menu. The command palette lists the
/// same tools.
public struct TextToolsMenu: View {
    let workspace: Workspace

    public init(workspace: Workspace) {
        self.workspace = workspace
    }

    public var body: some View {
        ForEach(Array(TextTransform.groups.enumerated()), id: \.offset) { index, group in
            if index > 0 { Divider() }
            ForEach(group, id: \.self) { transform in
                Button(transform.title) { workspace.runTextTool(named: transform.rawValue) }
                    .disabled(!isEnabled(transform))
            }
        }
    }

    private func isEnabled(_ transform: TextTransform) -> Bool {
        guard workspace.canUseTextTools, let document = workspace.selected else { return false }
        return workspace.canRun(transform, on: document)
    }
}

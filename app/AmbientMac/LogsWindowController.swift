import AppKit

final class LogsWindowController: NSWindowController {
    private let textView = NSTextView(frame: .zero)

    init() {
        let scroll = NSScrollView(frame: .zero)
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        textView.textColor = .labelColor
        textView.string = ""
        scroll.documentView = textView
        scroll.hasVerticalScroller = true

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "AmbientMac Logs"
        window.contentView = scroll
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func append(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !textView.string.isEmpty {
            textView.string.append("\n")
        }
        textView.string.append(trimmed)
        textView.scrollToEndOfDocument(nil)
    }
}

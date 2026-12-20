import AppKit
import SlateCore
import SlateResources

/// Line-number gutter that reads TextKit 2 layout fragments, so it only draws what is visible.
/// Wrapped paragraphs get one number, on their first visual line.
final class LineNumberRulerView: NSRulerView {
    private unowned let textView: EditorTextView
    private let lineIndex: () -> LineIndex
    private let caretLine: () -> Int
    private var digits = 0

    init(textView: EditorTextView, scrollView: NSScrollView, lineIndex: @escaping () -> LineIndex, caretLine: @escaping () -> Int) {
        self.textView = textView
        self.lineIndex = lineIndex
        self.caretLine = caretLine
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        // Views don't clip by default since macOS 14; without this the background fill covers the text.
        clipsToBounds = true
        updateThickness()
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    private var numberFont: NSFont {
        .monospacedDigitSystemFont(ofSize: max(9, (textView.font?.pointSize ?? 13) - 1.5), weight: .regular)
    }

    /// Widens the gutter when the line count gains a digit.
    func updateThickness() {
        let newDigits = max(2, String(lineIndex().lineCount).count)
        guard newDigits != digits else { return }
        digits = newDigits
        let sample = String(repeating: "8", count: newDigits) as NSString
        let width = sample.size(withAttributes: [.font: numberFont]).width
        ruleThickness = ceil(width + 22)
    }

    override func draw(_ dirtyRect: NSRect) {
        textView.backgroundColor.setFill()
        bounds.intersection(dirtyRect).fill()
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let layoutManager = textView.textLayoutManager, let content = layoutManager.textContentManager else { return }
        let index = lineIndex()
        let caret = caretLine()
        let visible = textView.visibleRect
        let origin = textView.textContainerOrigin
        let font = numberFont
        let plain: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.lineNumberText]
        let current: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.lineNumberCurrentText]
        let documentStart = layoutManager.documentRange.location

        // Numbers share the text's baseline; line spacing sits above the glyphs, so centering would look high.
        func drawNumber(_ line: Int, baseline: CGFloat) {
            let label = String(line + 1) as NSString
            let attributes = line == caret ? current : plain
            let size = label.size(withAttributes: attributes)
            let y = convert(NSPoint(x: 0, y: baseline), from: textView).y - font.ascender
            label.draw(at: NSPoint(x: ruleThickness - size.width - 12, y: y), withAttributes: attributes)
        }
        func baseline(of line: NSTextLineFragment, in frame: CGRect) -> CGFloat {
            frame.minY + line.typographicBounds.minY + line.glyphOrigin.y + origin.y
        }

        let topPoint = CGPoint(x: 0, y: max(0, visible.minY - origin.y))
        let startLocation = layoutManager.textLayoutFragment(for: topPoint)?.rangeInElement.location ?? documentStart
        var drewAny = false
        var reachedEnd = true
        var lastLine = -1
        var lastBaseline: CGFloat = origin.y + (textView.font?.ascender ?? font.ascender)
        var lastLineHeight: CGFloat = 0

        layoutManager.enumerateTextLayoutFragments(from: startLocation, options: [.ensuresLayout, .ensuresExtraLineFragment]) { fragment in
            let frame = fragment.layoutFragmentFrame
            if frame.minY + origin.y > visible.maxY { reachedEnd = false; return false }
            let offset = content.offset(from: documentStart, to: fragment.rangeInElement.location)
            let line = index.line(at: offset)
            guard let first = fragment.textLineFragments.first else { return true }
            drawNumber(line, baseline: baseline(of: first, in: frame))
            drewAny = true
            lastLine = line
            // Skips the empty extra line after a trailing newline: TextKit sometimes lays it out with
            // default metrics, which would put the last number on top of the one above.
            if let last = fragment.textLineFragments.last(where: { $0.characterRange.length > 0 }) {
                lastBaseline = baseline(of: last, in: frame)
                lastLineHeight = last.typographicBounds.height
            }
            return true
        }

        // After a trailing newline the empty last line sits one row below the last line of text.
        if drewAny, reachedEnd, lastLine >= 0, index.lineCount - 1 > lastLine, (textView.string as NSString).hasSuffix("\n") {
            drawNumber(index.lineCount - 1, baseline: lastBaseline + lastLineHeight)
        } else if !drewAny {
            drawNumber(0, baseline: lastBaseline)
        }
    }
}

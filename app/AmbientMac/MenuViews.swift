import AppKit

final class ColorPreviewView: NSView {
    private let swatch = NSView(frame: .zero)
    private let label = NSTextField(labelWithString: "#000000")
    private let statusLabel = NSTextField(labelWithString: "Stopped")
    private let leftStack = NSStackView()
    private let rightStack = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        frame = NSRect(x: 0, y: 0, width: 300, height: 34)
        autoresizingMask = [.width]

        swatch.wantsLayer = true
        swatch.layer?.cornerRadius = 4
        swatch.layer?.backgroundColor = NSColor.black.cgColor

        label.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor

        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor

        leftStack.orientation = .horizontal
        leftStack.alignment = .centerY
        leftStack.spacing = 6
        leftStack.addArrangedSubview(statusLabel)

        rightStack.orientation = .horizontal
        rightStack.alignment = .centerY
        rightStack.spacing = 8
        rightStack.addArrangedSubview(label)
        rightStack.addArrangedSubview(swatch)

        let container = NSStackView(views: [leftStack, rightStack])
        container.orientation = .horizontal
        container.alignment = .centerY
        container.distribution = .fill

        addSubview(container)
        container.translatesAutoresizingMaskIntoConstraints = false
        swatch.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            swatch.widthAnchor.constraint(equalToConstant: 26),
            swatch.heightAnchor.constraint(equalToConstant: 26),
            container.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            container.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            container.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func updateColor(_ color: NSColor, hex: String) {
        swatch.layer?.backgroundColor = color.cgColor
        label.stringValue = hex
    }

    func updateStatus(_ text: String) {
        statusLabel.stringValue = text
    }
}

final class SliderMenuItemView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueLabel = NSTextField(labelWithString: "")
    let slider: NSSlider

    init(title: String, min: Double, max: Double, value: Double) {
        slider = NSSlider(value: value, minValue: min, maxValue: max, target: nil, action: nil)
        super.init(frame: .zero)
        frame = NSRect(x: 0, y: 0, width: 240, height: 52)
        autoresizingMask = [.width]

        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 11)
        valueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        valueLabel.textColor = .secondaryLabelColor

        let top = NSStackView(views: [titleLabel, valueLabel])
        top.orientation = .horizontal
        top.distribution = .equalSpacing

        let stack = NSStackView(views: [top, slider])
        stack.orientation = .vertical
        stack.spacing = 4

        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])

        updateValueLabel(value)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func updateValueLabel(_ value: Double) {
        valueLabel.stringValue = String(format: "%.2f", value)
    }
}

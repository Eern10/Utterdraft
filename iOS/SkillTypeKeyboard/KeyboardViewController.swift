import UIKit

final class KeyboardViewController: UIInputViewController {
    private enum Layout { case letters, numbers, symbols }
    private var layout: Layout = .letters
    private var shifted = false
    private var grid: UIStackView?
    private weak var globe: UIButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground
        view.heightAnchor.constraint(equalToConstant: 240).isActive = true
        render()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        globe?.isHidden = !needsInputModeSwitchKey
    }

    private func render() {
        grid?.removeFromSuperview()
        let rows: [[String]]
        switch layout {
        case .letters:
            let letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map { $0.map { String($0) } }
            rows = [letters[0], letters[1], ["⇧"] + letters[2] + ["⌫"], ["123", "🌐", "space", ".", "return"]]
        case .numbers:
            rows = [["1","2","3","4","5","6","7","8","9","0"], ["@","#","$","%","&","-","+","(",")","/"], ["#+=","*",String(UnicodeScalar(34)!),":",";","!","?","⌫"], ["ABC","🌐","space",".","return"]]
        case .symbols:
            rows = [["[","]","{","}","#","%","^","*","+","="], ["_",String(UnicodeScalar(92)!),"|","~","<",">","€","£","§","`"], ["123",".",",","?","!",String(UnicodeScalar(39)!),"⌫"], ["ABC","🌐","space",".","return"]]
        }
        let stack = UIStackView()
        stack.axis = .vertical
        stack.distribution = .fillEqually
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        for keys in rows {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = keys.contains("space") ? .fill : .fillEqually
            row.spacing = 4
            let buttons = keys.map { makeKey($0) }
            buttons.forEach { row.addArrangedSubview($0) }
            if keys.contains("space"), let base = buttons.first {
                for (key, button) in zip(keys, buttons) where button !== base && key != "🌐" {
                    button.widthAnchor.constraint(equalTo: base.widthAnchor, multiplier: key == "space" ? 3 : 1).isActive = true
                }
            }
            stack.addArrangedSubview(row)
        }
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6)
        ])
        grid = stack
        globe?.isHidden = !needsInputModeSwitchKey
    }

    private func makeKey(_ key: String) -> UIButton {
        let button = UIButton(type: .system)
        let special = ["⇧","⌫","123","ABC","#+=","🌐","space","return"].contains(key)
        var title = key
        if case .letters = layout, !special, shifted { title = key.uppercased() }
        button.setTitle(title, for: .normal)
        button.setTitleColor(.label, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: special ? 14 : 20, weight: .medium)
        button.backgroundColor = special ? .tertiarySystemFill : .systemBackground
        button.layer.cornerRadius = 6
        button.accessibilityLabel = ["⇧":"Shift", "⌫":"Delete", "🌐":"Next keyboard", "123":"Numbers", "ABC":"Letters", "#+=":"Symbols", "space":"Space", "return":"Return"][key] ?? title
        if key == "🌐" {
            globe = button
            button.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        } else {
            button.addAction(UIAction { [weak self] _ in self?.performKey(key) }, for: .touchUpInside)
        }
        return button
    }

    private func performKey(_ key: String) {
        switch key {
        case "⇧": shifted.toggle(); render()
        case "⌫": textDocumentProxy.deleteBackward()
        case "123": layout = .numbers; render()
        case "ABC": layout = .letters; render()
        case "#+=": layout = .symbols; render()
        case "space": textDocumentProxy.insertText(" ")
        case "return": textDocumentProxy.insertText(String(UnicodeScalar(10)!))
        default:
            if case .letters = layout, shifted {
                textDocumentProxy.insertText(key.uppercased())
                shifted = false
                render()
            } else {
                textDocumentProxy.insertText(key)
            }
        }
    }
}

import AppKit
import Foundation

// MARK: - Palette

private extension NSColor {
    static let bg       = NSColor(calibratedRed: 0.11, green: 0.11, blue: 0.13, alpha: 1)
    static let card     = NSColor(calibratedRed: 0.16, green: 0.16, blue: 0.19, alpha: 1)
    static let border   = NSColor(calibratedRed: 0.25, green: 0.25, blue: 0.28, alpha: 1)
    static let accent   = NSColor(calibratedRed: 0.95, green: 0.30, blue: 0.20, alpha: 1)
    static let accentHi = NSColor(calibratedRed: 1.00, green: 0.45, blue: 0.22, alpha: 1)
    static let green    = NSColor(calibratedRed: 0.20, green: 0.78, blue: 0.35, alpha: 1)
    static let textHi   = NSColor(calibratedWhite: 0.95, alpha: 1)
    static let textMd   = NSColor(calibratedWhite: 0.60, alpha: 1)
    static let textLo   = NSColor(calibratedWhite: 0.40, alpha: 1)
    static let logBg    = NSColor(calibratedRed: 0.08, green: 0.08, blue: 0.10, alpha: 1)
}

// MARK: - Controller

final class DashboardWindowController: NSWindowController {

    var onToggleListening:    (() -> Void)?
    var onTestSound:          (() -> Void)?
    var onRevealSounds:       (() -> Void)?
    var onPackChanged:        ((String) -> Void)?
    var onSensitivityChanged: ((ImpactMonitor.Sensitivity) -> Void)?
    var onClearLogs:          (() -> Void)?

    // Header
    private let titleLabel  = NSTextField(labelWithString: "Slappy")
    private let subtitleLabel = NSTextField(labelWithString: "Slap your MacBook. It screams back.")
    private let statusDot   = NSView()
    private let statusLabel = NSTextField(labelWithString: "Idle")

    // Impact
    private let pctLabel    = NSTextField(labelWithString: "--")
    private let pctUnit     = NSTextField(labelWithString: "%")
    private let impactBar   = NSView()  // custom bar
    private var barFill     = NSView()
    private var barFillWidth: NSLayoutConstraint?
    private let detailLabel = NSTextField(labelWithString: "Slap your laptop to begin")

    // Controls
    private let packPopup   = NSPopUpButton()
    private let sensPopup   = NSPopUpButton()
    private let toggleBtn   = NSButton(title: "Start Listening", target: nil, action: nil)
    private let testBtn     = NSButton(title: "Test Sound",      target: nil, action: nil)
    private let revealBtn   = NSButton(title: "Reveal Sounds",   target: nil, action: nil)

    // Log
    private let logView     = NSTextView()
    private let scrollView  = NSScrollView()
    private let clearBtn    = NSButton(title: "Clear", target: nil, action: nil)

    // MARK: Init

    init() {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        w.title = "Slappy"
        w.center()
        w.minSize = NSSize(width: 680, height: 440)
        w.backgroundColor = .bg
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        super.init(window: w)
        buildUI()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    // MARK: Public API

    func configure(packs: [SoundPack], selectedPackID: String?, sensitivity: ImpactMonitor.Sensitivity) {
        packPopup.removeAllItems()
        for p in packs {
            packPopup.addItem(withTitle: p.name)
            packPopup.lastItem?.representedObject = p.id
        }
        if let id = selectedPackID,
           let it = packPopup.itemArray.first(where: { ($0.representedObject as? String) == id }) {
            packPopup.select(it)
        }
        sensPopup.removeAllItems()
        for s in ImpactMonitor.Sensitivity.allCases {
            sensPopup.addItem(withTitle: s.rawValue)
            sensPopup.lastItem?.representedObject = s.rawValue
        }
        if let it = sensPopup.itemArray.first(where: { ($0.representedObject as? String) == sensitivity.rawValue }) {
            sensPopup.select(it)
        }
    }

    func setListening(_ on: Bool) {
        toggleBtn.title = on ? "Pause Listening" : "Start Listening"
        statusDot.layer?.backgroundColor = (on ? NSColor.green : NSColor.textLo).cgColor
        statusLabel.stringValue = on ? "Listening" : "Idle"
        statusLabel.textColor = on ? .green : .textMd
    }

    func setStatus(_ val: String) { statusLabel.stringValue = val }

    func updateMeter(level: Float, detail: String) {
        let clamped = CGFloat(min(max(level, 0), 1))
        barFillWidth?.constant = clamped * impactBar.bounds.width
        if clamped > 0.85 {
            barFill.layer?.backgroundColor = NSColor.accent.cgColor
        } else if clamped > 0.5 {
            barFill.layer?.backgroundColor = NSColor.accentHi.cgColor
        } else {
            barFill.layer?.backgroundColor = NSColor.green.cgColor
        }
        detailLabel.stringValue = detail
    }

    func setLogs(_ text: String) { logView.string = text; scrollBottom() }

    func appendLog(_ line: String) {
        guard let ts = logView.textStorage else {
            logView.string += (logView.string.isEmpty ? "" : "\n") + line
            scrollBottom(); return
        }
        if ts.length > 0 { ts.append(NSAttributedString(string: "\n")) }
        ts.append(NSAttributedString(string: line, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.textHi
        ]))
        if logView.string.count > 14_000 { logView.string = String(logView.string.suffix(10_000)) }
        scrollBottom()
    }

    func flashImpact(_ intensity: Float) {
        pctLabel.stringValue = "\(Int(intensity * 100))"
        let bright = NSColor.accentHi.cgColor
        let base = NSColor.card.cgColor
        pctLabel.superview?.layer?.backgroundColor = bright
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let container = self?.pctLabel.superview else { return }
            let a = CABasicAnimation(keyPath: "backgroundColor")
            a.fromValue = bright; a.toValue = base; a.duration = 0.5
            container.layer?.add(a, forKey: "flash"); container.layer?.backgroundColor = base
        }
    }

    // MARK: - Build UI

    private func buildUI() {
        guard let cv = window?.contentView else { return }
        cv.wantsLayer = true
        cv.layer?.backgroundColor = NSColor.bg.cgColor

        // ── LEFT PANEL ─────────────────────────────────────────
        let leftPanel = makeLeftPanel()
        leftPanel.translatesAutoresizingMaskIntoConstraints = false

        // ── RIGHT PANEL (LOG) ──────────────────────────────────
        let rightPanel = makeLogPanel()
        rightPanel.translatesAutoresizingMaskIntoConstraints = false

        // ── SPLIT ──────────────────────────────────────────────
        cv.addSubview(leftPanel)
        cv.addSubview(rightPanel)

        let pad: CGFloat = 16
        NSLayoutConstraint.activate([
            leftPanel.leadingAnchor.constraint(equalTo: cv.leadingAnchor, constant: pad),
            leftPanel.topAnchor.constraint(equalTo: cv.topAnchor, constant: pad),
            leftPanel.bottomAnchor.constraint(equalTo: cv.bottomAnchor, constant: -pad),
            leftPanel.widthAnchor.constraint(equalToConstant: 280),

            rightPanel.leadingAnchor.constraint(equalTo: leftPanel.trailingAnchor, constant: pad),
            rightPanel.trailingAnchor.constraint(equalTo: cv.trailingAnchor, constant: -pad),
            rightPanel.topAnchor.constraint(equalTo: cv.topAnchor, constant: pad),
            rightPanel.bottomAnchor.constraint(equalTo: cv.bottomAnchor, constant: -pad),
        ])
    }

    private func makeLeftPanel() -> NSView {
        let panel = NSView()

        // ── HEADER ──
        titleLabel.font = NSFont.systemFont(ofSize: 26, weight: .heavy)
        titleLabel.textColor = .textHi
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        subtitleLabel.textColor = .textLo
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 4
        statusDot.layer?.backgroundColor = NSColor.textLo.cgColor
        statusDot.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        statusLabel.textColor = .textMd
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        // ── IMPACT DISPLAY ──
        let impactCard = makeCard()

        pctLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 48, weight: .heavy)
        pctLabel.textColor = .textHi
        pctLabel.alignment = .center
        pctLabel.translatesAutoresizingMaskIntoConstraints = false

        pctUnit.font = NSFont.systemFont(ofSize: 20, weight: .bold)
        pctUnit.textColor = .textMd
        pctUnit.translatesAutoresizingMaskIntoConstraints = false

        // Bar background
        impactBar.wantsLayer = true
        impactBar.layer?.backgroundColor = NSColor(calibratedWhite: 0.2, alpha: 1).cgColor
        impactBar.layer?.cornerRadius = 4
        impactBar.translatesAutoresizingMaskIntoConstraints = false

        barFill.wantsLayer = true
        barFill.layer?.backgroundColor = NSColor.green.cgColor
        barFill.layer?.cornerRadius = 4
        barFill.translatesAutoresizingMaskIntoConstraints = false
        impactBar.addSubview(barFill)

        barFillWidth = barFill.widthAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            barFill.leadingAnchor.constraint(equalTo: impactBar.leadingAnchor),
            barFill.topAnchor.constraint(equalTo: impactBar.topAnchor),
            barFill.bottomAnchor.constraint(equalTo: impactBar.bottomAnchor),
            barFillWidth!,
        ])

        detailLabel.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        detailLabel.textColor = .textLo
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.translatesAutoresizingMaskIntoConstraints = false

        impactCard.addSubview(pctLabel)
        impactCard.addSubview(pctUnit)
        impactCard.addSubview(impactBar)
        impactCard.addSubview(detailLabel)

        NSLayoutConstraint.activate([
            pctLabel.centerXAnchor.constraint(equalTo: impactCard.centerXAnchor, constant: -10),
            pctLabel.topAnchor.constraint(equalTo: impactCard.topAnchor, constant: 16),

            pctUnit.leadingAnchor.constraint(equalTo: pctLabel.trailingAnchor, constant: 2),
            pctUnit.lastBaselineAnchor.constraint(equalTo: pctLabel.lastBaselineAnchor),

            impactBar.leadingAnchor.constraint(equalTo: impactCard.leadingAnchor, constant: 16),
            impactBar.trailingAnchor.constraint(equalTo: impactCard.trailingAnchor, constant: -16),
            impactBar.topAnchor.constraint(equalTo: pctLabel.bottomAnchor, constant: 10),
            impactBar.heightAnchor.constraint(equalToConstant: 8),

            detailLabel.leadingAnchor.constraint(equalTo: impactCard.leadingAnchor, constant: 16),
            detailLabel.trailingAnchor.constraint(equalTo: impactCard.trailingAnchor, constant: -16),
            detailLabel.topAnchor.constraint(equalTo: impactBar.bottomAnchor, constant: 8),
            detailLabel.bottomAnchor.constraint(equalTo: impactCard.bottomAnchor, constant: -14),
        ])

        // ── CONTROLS ──
        let ctrlCard = makeCard()

        let packLabel = makeFieldLabel("Sound Pack")
        let sensLabel = makeFieldLabel("Sensitivity")

        packPopup.target = self; packPopup.action = #selector(packChanged)
        sensPopup.target = self; sensPopup.action = #selector(sensChanged)
        packPopup.translatesAutoresizingMaskIntoConstraints = false
        sensPopup.translatesAutoresizingMaskIntoConstraints = false

        for b in [toggleBtn, testBtn, revealBtn] {
            b.bezelStyle = .rounded
            b.translatesAutoresizingMaskIntoConstraints = false
        }
        toggleBtn.target = self; toggleBtn.action = #selector(tapToggle)
        testBtn.target   = self; testBtn.action   = #selector(tapTest)
        revealBtn.target = self; revealBtn.action  = #selector(tapReveal)

        ctrlCard.addSubview(packLabel)
        ctrlCard.addSubview(packPopup)
        ctrlCard.addSubview(sensLabel)
        ctrlCard.addSubview(sensPopup)
        ctrlCard.addSubview(toggleBtn)
        ctrlCard.addSubview(testBtn)
        ctrlCard.addSubview(revealBtn)

        let ci: CGFloat = 14
        NSLayoutConstraint.activate([
            packLabel.leadingAnchor.constraint(equalTo: ctrlCard.leadingAnchor, constant: ci),
            packLabel.topAnchor.constraint(equalTo: ctrlCard.topAnchor, constant: ci),

            packPopup.leadingAnchor.constraint(equalTo: ctrlCard.leadingAnchor, constant: ci),
            packPopup.trailingAnchor.constraint(equalTo: ctrlCard.trailingAnchor, constant: -ci),
            packPopup.topAnchor.constraint(equalTo: packLabel.bottomAnchor, constant: 4),

            sensLabel.leadingAnchor.constraint(equalTo: ctrlCard.leadingAnchor, constant: ci),
            sensLabel.topAnchor.constraint(equalTo: packPopup.bottomAnchor, constant: 10),

            sensPopup.leadingAnchor.constraint(equalTo: ctrlCard.leadingAnchor, constant: ci),
            sensPopup.trailingAnchor.constraint(equalTo: ctrlCard.trailingAnchor, constant: -ci),
            sensPopup.topAnchor.constraint(equalTo: sensLabel.bottomAnchor, constant: 4),

            toggleBtn.leadingAnchor.constraint(equalTo: ctrlCard.leadingAnchor, constant: ci),
            toggleBtn.trailingAnchor.constraint(equalTo: ctrlCard.trailingAnchor, constant: -ci),
            toggleBtn.topAnchor.constraint(equalTo: sensPopup.bottomAnchor, constant: 14),

            testBtn.leadingAnchor.constraint(equalTo: ctrlCard.leadingAnchor, constant: ci),
            testBtn.trailingAnchor.constraint(equalTo: ctrlCard.centerXAnchor, constant: -4),
            testBtn.topAnchor.constraint(equalTo: toggleBtn.bottomAnchor, constant: 6),

            revealBtn.leadingAnchor.constraint(equalTo: ctrlCard.centerXAnchor, constant: 4),
            revealBtn.trailingAnchor.constraint(equalTo: ctrlCard.trailingAnchor, constant: -ci),
            revealBtn.topAnchor.constraint(equalTo: toggleBtn.bottomAnchor, constant: 6),

            revealBtn.bottomAnchor.constraint(lessThanOrEqualTo: ctrlCard.bottomAnchor, constant: -ci),
            testBtn.bottomAnchor.constraint(lessThanOrEqualTo: ctrlCard.bottomAnchor, constant: -ci),
        ])

        // ── ASSEMBLE LEFT ──
        panel.addSubview(titleLabel)
        panel.addSubview(subtitleLabel)
        panel.addSubview(statusDot)
        panel.addSubview(statusLabel)
        panel.addSubview(impactCard)
        panel.addSubview(ctrlCard)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            titleLabel.topAnchor.constraint(equalTo: panel.topAnchor),

            subtitleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),

            statusDot.widthAnchor.constraint(equalToConstant: 8),
            statusDot.heightAnchor.constraint(equalToConstant: 8),
            statusDot.trailingAnchor.constraint(equalTo: statusLabel.leadingAnchor, constant: -5),
            statusDot.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            statusLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            impactCard.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            impactCard.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            impactCard.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 16),

            ctrlCard.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            ctrlCard.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            ctrlCard.topAnchor.constraint(equalTo: impactCard.bottomAnchor, constant: 12),
        ])

        return panel
    }

    private func makeLogPanel() -> NSView {
        let panel = makeCard()

        let logTitle = NSTextField(labelWithString: "Live Log")
        logTitle.font = NSFont.systemFont(ofSize: 13, weight: .bold)
        logTitle.textColor = .textMd
        logTitle.translatesAutoresizingMaskIntoConstraints = false

        clearBtn.bezelStyle = .rounded
        clearBtn.controlSize = .small
        clearBtn.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        clearBtn.target = self; clearBtn.action = #selector(tapClear)
        clearBtn.translatesAutoresizingMaskIntoConstraints = false

        logView.isEditable = false
        logView.isSelectable = true
        logView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.backgroundColor = .logBg
        logView.textColor = .textHi
        logView.isVerticallyResizable = true
        logView.isHorizontallyResizable = false
        logView.autoresizingMask = [.width]
        logView.textContainer?.widthTracksTextView = true
        logView.textContainerInset = NSSize(width: 10, height: 10)
        logView.insertionPointColor = .textHi

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.documentView = logView
        scrollView.wantsLayer = true
        scrollView.layer?.cornerRadius = 8
        scrollView.drawsBackground = false

        panel.addSubview(logTitle)
        panel.addSubview(clearBtn)
        panel.addSubview(scrollView)

        NSLayoutConstraint.activate([
            logTitle.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 14),
            logTitle.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),

            clearBtn.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -14),
            clearBtn.centerYAnchor.constraint(equalTo: logTitle.centerYAnchor),

            scrollView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -10),
            scrollView.topAnchor.constraint(equalTo: logTitle.bottomAnchor, constant: 8),
            scrollView.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -10),
        ])

        return panel
    }

    // MARK: - Helpers

    private func makeCard() -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.card.cgColor
        v.layer?.cornerRadius = 12
        v.layer?.borderWidth = 1
        v.layer?.borderColor = NSColor.border.cgColor
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }

    private func makeFieldLabel(_ t: String) -> NSTextField {
        let l = NSTextField(labelWithString: t)
        l.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        l.textColor = .textLo
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }

    private func scrollBottom() { logView.scrollToEndOfDocument(nil) }

    // MARK: Actions
    @objc private func tapToggle() { onToggleListening?() }
    @objc private func tapTest()   { onTestSound?() }
    @objc private func tapReveal() { onRevealSounds?() }
    @objc private func tapClear()  { onClearLogs?() }
    @objc private func packChanged() {
        guard let id = packPopup.selectedItem?.representedObject as? String else { return }
        onPackChanged?(id)
    }
    @objc private func sensChanged() {
        guard let r = sensPopup.selectedItem?.representedObject as? String,
              let s = ImpactMonitor.Sensitivity(rawValue: r) else { return }
        onSensitivityChanged?(s)
    }
}

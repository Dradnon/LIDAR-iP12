import UIKit

final class SettingsViewController: UIViewController, UIColorPickerViewControllerDelegate {
    var settings: ScanSettings
    var onChange: ((ScanSettings) -> Void)?
    private let stack = UIStackView()
    private let lifetimeLabel = UILabel()
    private let rangeLabel = UILabel()
    private let colorButton = UIButton(type: .system)

    init(settings: ScanSettings) {
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Punktwolke einstellen"
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Fertig", style: .done,
                                                           target: self, action: #selector(done))
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        label("Farbmodus")
        segment(["Einfarbig", "Entfernung"], selected: settings.distanceColors ? 1 : 0) { [weak self] index in
            self?.settings.distanceColors = index == 1; self?.changed()
        }
        colorButton.setTitle("Einzelfarbe auswählen", for: .normal)
        colorButton.backgroundColor = settings.color.withAlphaComponent(0.2)
        colorButton.layer.cornerRadius = 10
        colorButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        colorButton.addTarget(self, action: #selector(pickColor), for: .touchUpInside)
        stack.addArrangedSubview(colorButton)
        label("Entfernung: Rot = nah · Grün = Mitte · Blau = fern. Die Farbe folgt dem aktuellen Abstand zum iPhone.", small: true)
        stack.addArrangedSubview(lifetimeLabel)
        slider(min: 0.3, max: 30, value: Float(settings.lifetime)) { [weak self] value in
            self?.settings.lifetime = Double(value); self?.changed()
        }
        toggle("Bis zum Punktlimit behalten", value: settings.keepUntilLimit) { [weak self] value in
            self?.settings.keepUntilLimit = value; self?.changed()
        }
        label("Punktgröße")
        segment(["Sehr klein", "Klein", "Normal"], selected: settings.sizeIndex) { [weak self] index in
            self?.settings.sizeIndex = index; self?.changed()
        }
        label("Maximal gespeicherte Punkte")
        let limits = [10_000, 25_000, 50_000, 100_000]
        segment(["10.000", "25.000", "50.000", "100.000"], selected: limits.firstIndex(of: settings.maxPoints) ?? 2) { [weak self] index in
            self?.settings.maxPoints = limits[index]; self?.changed()
        }
        label("Bei vollem Speicher werden die ältesten Punkte zuerst entfernt, auch vor Ablauf der Lebensdauer. Wiederholte Messungen zählen als neue Punkte.", small: true)
        stack.addArrangedSubview(rangeLabel)
        slider(min: 0.5, max: 5, value: settings.range) { [weak self] value in
            self?.settings.range = value; self?.changed()
        }
        label("Qualitätsfilter für neue Punkte")
        segment(["Alle", "Mittel+", "Hoch"], selected: settings.minimumConfidence) { [weak self] index in
            self?.settings.minimumConfidence = index; self?.changed()
        }
        toggle("Zeitliche Tiefenglättung", value: settings.smoothing) { [weak self] value in
            self?.settings.smoothing = value; self?.changed()
        }
        label("Ohne Glättung: ARKit sceneDepth. Auch diese Tiefenkarte ist bereits von Apple verarbeitet. Ungültige Tiefenwerte werden immer verworfen; für eine flüssige Darstellung wird räumlich und zeitlich ausgedünnt. Keine rohen Laserimpulse.", small: true)
        label("Foto speichert das Kamerabild mit Punkten, ohne Bedienelemente. Video zeichnet die App-Ansicht einschließlich sichtbarer Bedienelemente ohne Ton auf. Nach dem Stoppen in der iOS-Vorschau speichern oder teilen.", small: true)
        updateLabels()
    }

    private func label(_ text: String, small: Bool = false) {
        let label = UILabel()
        label.text = text; label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: small ? .footnote : .headline)
        label.textColor = small ? .secondaryLabel : .label
        stack.addArrangedSubview(label)
    }
    private func segment(_ items: [String], selected: Int, change: @escaping (Int) -> Void) {
        let control = UISegmentedControl(items: items)
        control.selectedSegmentIndex = selected
        control.addAction(UIAction { [weak control] _ in
            if let control = control { change(control.selectedSegmentIndex) }
        }, for: .valueChanged)
        stack.addArrangedSubview(control)
    }
    private func slider(min: Float, max: Float, value: Float, change: @escaping (Float) -> Void) {
        let control = UISlider()
        control.minimumValue = min; control.maximumValue = max; control.value = value
        control.addAction(UIAction { [weak control] _ in
            if let control = control { change(control.value) }
        }, for: .valueChanged)
        stack.addArrangedSubview(control)
    }
    private func toggle(_ text: String, value: Bool, change: @escaping (Bool) -> Void) {
        let title = UILabel(); title.text = text; title.numberOfLines = 0
        let control = UISwitch(); control.isOn = value
        control.addAction(UIAction { [weak control] _ in
            if let control = control { change(control.isOn) }
        }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [title, control]); row.spacing = 12
        stack.addArrangedSubview(row)
    }
    private func updateLabels() {
        lifetimeLabel.text = String(format: "Lebensdauer: %.1f Sekunden", settings.lifetime)
        rangeLabel.text = String(format: "Aufnahmebereich / Farbskala: 0–%.1f m", settings.range)
    }
    private func changed() { updateLabels(); settings.save(); onChange?(settings) }
    @objc private func done() { dismiss(animated: true) }
    @objc private func pickColor() {
        let picker = UIColorPickerViewController()
        picker.selectedColor = settings.color; picker.supportsAlpha = false; picker.delegate = self
        present(picker, animated: true)
    }
    func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard viewController.selectedColor.getRed(&r, green: &g, blue: &b, alpha: &a) else { return }
        settings.red = Float(r); settings.green = Float(g); settings.blue = Float(b)
        colorButton.backgroundColor = settings.color.withAlphaComponent(0.2)
        changed()
    }
}

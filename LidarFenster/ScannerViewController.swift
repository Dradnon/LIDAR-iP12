import UIKit
import ARKit
import SceneKit
import AVFoundation
import Photos
import ReplayKit

final class ScannerViewController: UIViewController, ARSessionDelegate,
                                   RPPreviewViewControllerDelegate, RPScreenRecorderDelegate {
    private let sceneView = ARSCNView()
    private let cloud = PointCloud()
    private var settings = ScanSettings.load()
    private let statusLabel = UILabel()
    private let recordButton = UIButton(type: .system)
    private let photoButton = UIButton(type: .system)
    private let settingsButton = UIButton(type: .system)
    private var lastUpdate: TimeInterval = 0
    private var recordingTransition = false
    private var recording = false
    private var active = false
    private var sessionFailed = false
    private var timer: Timer?

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        sceneView.frame = view.bounds
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.scene = SCNScene()
        sceneView.scene.rootNode.addChildNode(cloud.node)
        sceneView.preferredFramesPerSecond = 30
        sceneView.session.delegateQueue = .main
        sceneView.session.delegate = self
        view.addSubview(sceneView)
        buildControls()
        RPScreenRecorder.shared().delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(background),
            name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foreground),
            name: UIApplication.didBecomeActiveNotification, object: nil)
        // Expire old points even if camera frames stop arriving.
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            guard let self = self, self.active,
                  ProcessInfo.processInfo.systemUptime - self.lastUpdate > 0.3,
                  let frame = self.sceneView.session.currentFrame else { return }
            self.redraw(frame: frame)
        }
        requestCamera()
    }

    deinit { timer?.invalidate(); NotificationCenter.default.removeObserver(self) }

    private func buildControls() {
        let title = UILabel()
        title.text = "LiDAR Fenster  ·  Prototyp"
        title.font = .boldSystemFont(ofSize: 19); title.textColor = .white
        statusLabel.text = "Kamera und LiDAR starten …"
        statusLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        statusLabel.numberOfLines = 0; statusLabel.textColor = .white
        let header = UIStackView(arrangedSubviews: [title, statusLabel])
        header.axis = .vertical; header.spacing = 8
        let top = panel(header)
        configure(photoButton, title: "Foto", action: #selector(photo))
        configure(recordButton, title: "Video", action: #selector(toggleRecording))
        configure(settingsButton, title: "Optionen", action: #selector(options))
        let reset = UIButton(type: .system)
        configure(reset, title: "Leeren", action: #selector(clear))
        let row = UIStackView(arrangedSubviews: [photoButton, recordButton, settingsButton, reset])
        row.axis = .horizontal; row.distribution = .fillEqually; row.spacing = 4
        let bottom = panel(row)
        view.addSubview(top); view.addSubview(bottom)
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            top.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            top.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            bottom.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            bottom.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            bottom.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12)
        ])
    }

    private func panel(_ content: UIView) -> UIView {
        let panel = UIView()
        panel.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        panel.layer.cornerRadius = 16; panel.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            content.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),
            content.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -10)
        ])
        return panel
    }
    private func configure(_ button: UIButton, title: String, action: Selector) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(.systemCyan, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    private func requestCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.startSession() }
                    else { self?.statusLabel.text = "Kamera nicht freigegeben. In den iOS-Einstellungen erlauben." }
                }
            }
        default: statusLabel.text = "Kamerazugriff fehlt. Einstellungen → Apps → LiDAR Fenster → Kamera."
        }
    }

    private func startSession() {
        guard !active, UIApplication.shared.applicationState == .active else { return }
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            statusLabel.text = "Dieses Gerät stellt keine LiDAR-Szenentiefe bereit. Ein LiDAR-iPhone ist erforderlich."
            return
        }
        let configuration = ARWorldTrackingConfiguration()
        configuration.frameSemantics = [.sceneDepth]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics.insert(.smoothedSceneDepth)
        }
        cloud.clear(); lastUpdate = 0; sessionFailed = false
        sceneView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        active = true
        UIApplication.shared.isIdleTimerDisabled = true
    }

    @objc private func foreground() {
        if AVCaptureDevice.authorizationStatus(for: .video) == .authorized { startSession() }
        showPendingPreview()
    }
    @objc private func background() {
        active = false
        sceneView.session.pause(); cloud.clear()
        UIApplication.shared.isIdleTimerDisabled = false
        if recording && !recordingTransition { stopRecording(showPreview: false) }
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard active else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let interval: TimeInterval = ProcessInfo.processInfo.thermalState == .serious ||
            ProcessInfo.processInfo.thermalState == .critical ? 0.3 : 0.15
        guard now - lastUpdate >= interval else { return }
        lastUpdate = now
        switch frame.camera.trackingState {
        case .normal:
            let received = cloud.append(frame: frame, now: now, settings: settings)
            statusLabel.text = "\(cloud.samples.count.formatted()) / \(settings.maxPoints.formatted()) Punkte\n" +
                (received ? (settings.distanceColors ? "Rot nah · Grün Mitte · Blau fern" : "Einfarbige Punktwolke") : "Warte auf Tiefendaten …")
        case .notAvailable:
            statusLabel.text = "Tracking nicht verfügbar · keine neuen Punkte"
        case .limited(let reason):
            let hint: String
            switch reason {
            case .initializing: hint = "Initialisierung · langsam bewegen"
            case .excessiveMotion: hint = "Bitte langsamer bewegen"
            case .insufficientFeatures: hint = "Mehr Licht / strukturierte Umgebung nötig"
            case .relocalizing: hint = "Position wird wiedergefunden"
            @unknown default: hint = "Tracking eingeschränkt"
            }
            statusLabel.text = hint + "\nKeine neuen Punkte bis Tracking stabil ist."
        }
        if ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical {
            statusLabel.text = (statusLabel.text ?? "") + "\nGerät warm · Erfassung reduziert"
        }
        redraw(frame: frame)
    }
    private func redraw(frame: ARFrame) {
        let p = frame.camera.transform.columns.3
        cloud.render(camera: SIMD3(p.x, p.y, p.z), now: ProcessInfo.processInfo.systemUptime, settings: settings)
    }
    func sessionWasInterrupted(_ session: ARSession) {
        cloud.clear(); statusLabel.text = "Scan unterbrochen. Punktwolke wurde geleert."
    }
    func sessionInterruptionEnded(_ session: ARSession) { active = false; startSession() }
    func session(_ session: ARSession, didFailWithError error: Error) {
        active = false; sessionFailed = true; cloud.clear()
        statusLabel.text = "AR-Fehler: \(error.localizedDescription)\nMit Leeren neu starten."
    }

    @objc private func clear() {
        cloud.clear()
        if sessionFailed { startSession() }
    }
    @objc private func options() {
        let controller = SettingsViewController(settings: settings)
        controller.onChange = { [weak self] settings in
            guard let self = self else { return }
            // Changed acquisition policy invalidates the old accumulated samples.
            if self.settings.minimumConfidence != settings.minimumConfidence ||
                self.settings.smoothing != settings.smoothing || self.settings.range != settings.range {
                self.cloud.clear()
            }
            self.settings = settings
        }
        present(UINavigationController(rootViewController: controller), animated: true)
    }

    @objc private func photo() {
        guard active, sceneView.session.currentFrame != nil else { message("Noch kein Kamerabild verfügbar."); return }
        // Snapshot excludes sibling UI controls and includes AR camera background.
        let image = sceneView.snapshot()
        photoButton.isEnabled = false
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self?.photoButton.isEnabled = true; self?.message("Speichern nicht erlaubt. Bitte Fotozugriff in den iOS-Einstellungen freigeben.") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                DispatchQueue.main.async {
                    self?.photoButton.isEnabled = true
                    self?.message(success ? "Foto in Fotos gespeichert." : "Foto nicht gespeichert: \(error?.localizedDescription ?? "Unbekannter Fehler")")
                }
            }
        }
    }

    @objc private func toggleRecording() {
        guard !recordingTransition else { return }
        if recording { stopRecording(showPreview: true); return }
        let recorder = RPScreenRecorder.shared()
        guard active, recorder.isAvailable else { message("Bildschirmaufnahme ist gerade nicht verfügbar."); return }
        recordingTransition = true; recordButton.isEnabled = false
        recorder.isMicrophoneEnabled = false
        recorder.isCameraEnabled = false
        recorder.startRecording { [weak self] error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.recordingTransition = false; self.recordButton.isEnabled = true
                if let error = error { self.message("Aufnahme nicht gestartet: \(error.localizedDescription)"); return }
                self.recording = true; self.recordButton.setTitle("Stopp ●", for: .normal)
                self.settingsButton.isEnabled = false; self.photoButton.isEnabled = false
                if !self.active { self.stopRecording(showPreview: false) }
            }
        }
    }
    private func resetRecordingUI() {
        recording = false; recordingTransition = false
        recordButton.isEnabled = true; recordButton.setTitle("Video", for: .normal)
        settingsButton.isEnabled = true; photoButton.isEnabled = true
    }
    private func stopRecording(showPreview: Bool) {
        recordingTransition = true; recordButton.isEnabled = false
        RPScreenRecorder.shared().stopRecording { [weak self] preview, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.resetRecordingUI()
                if let error = error { self.message("Aufnahme beendet: \(error.localizedDescription)"); return }
                if let preview = preview {
                    self.pendingPreview = preview
                    if showPreview && self.active { self.showPendingPreview() }
                } else { self.message("Keine Videovorschau verfügbar.") }
            }
        }
    }
    private var pendingPreview: RPPreviewViewController?
    private func showPendingPreview() {
        guard presentedViewController == nil, let preview = pendingPreview,
              UIApplication.shared.applicationState == .active else { return }
        pendingPreview = nil; preview.previewControllerDelegate = self
        preview.modalPresentationStyle = .fullScreen
        present(preview, animated: true)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated); showPendingPreview()
    }
    func previewControllerDidFinish(_ previewController: RPPreviewViewController) {
        previewController.dismiss(animated: true)
    }
    func screenRecorder(_ screenRecorder: RPScreenRecorder, didStopRecordingWith previewViewController: RPPreviewViewController?, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            self?.resetRecordingUI()
            if let preview = previewViewController {
                self?.pendingPreview = preview; self?.showPendingPreview()
            } else if let error = error {
                self?.message("Video unterbrochen: \(error.localizedDescription)")
            }
        }
    }
    private func message(_ text: String) {
        guard UIApplication.shared.applicationState == .active, presentedViewController == nil else {
            statusLabel.text = text; return
        }
        let alert = UIAlertController(title: "LiDAR Fenster", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

import SwiftUI
import AVFoundation

struct PairView: View {
    @EnvironmentObject var deck: Deck
    @Environment(\.dismiss) private var dismiss
    @State private var name = UserDefaults.standard.string(forKey: "deviceName") ?? "iPhone"
    @State private var manual = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Sur ton PC : île LegendPixel, onglet « Téléphone », « Activer ». Puis vise le code avec l'iPhone.")
                        .foregroundStyle(.secondary)
                    QRScanner { code in use(code) }
                        .frame(height: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.accent.opacity(0.6), lineWidth: 2))
                    Text("Nom de ce téléphone").font(.subheadline.weight(.semibold))
                    TextField("iPhone", text: $name)
                        .padding(14).background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
                    Text("Ou colle le lien du code").font(.subheadline.weight(.semibold))
                    HStack {
                        TextField("http://192.168.1.20:47810/deck#…", text: $manual)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                            .padding(14).background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
                        Button("Associer") { _ = use(manual) }.buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
                    }
                    if let error { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                }
                .padding()
            }
            .navigationTitle("Associer un PC")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    @discardableResult
    private func use(_ text: String) -> Bool {
        if deck.pair(link: text, name: name) { haptic(.medium); dismiss(); return true }
        error = "Ce n'est pas un code LegendPixel."
        return false
    }
}

/// L'appareil photo qui lit le code QR affiché par le PC.
struct QRScanner: UIViewControllerRepresentable {
    var found: (String) -> Bool

    func makeUIViewController(context: Context) -> ScannerController {
        let c = ScannerController()
        c.found = found
        return c
    }

    func updateUIViewController(_ controller: ScannerController, context: Context) {}
}

final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var found: ((String) -> Bool)?
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var paused = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async { if ok { self.setup() } else { self.refused() } }
        }
    }

    private func setup() {
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { refused(); return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        preview = layer
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    private func refused() {
        let label = UILabel()
        label.text = "Autorise l'appareil photo dans Réglages > LegendPixel pour scanner le code."
        label.textColor = .lightGray
        label.numberOfLines = 0
        label.textAlignment = .center
        label.frame = view.bounds.insetBy(dx: 24, dy: 24)
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(label)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !paused, let text = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
        paused = true
        if found?(text) == true {
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.paused = false } // autre code : on réessaie
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { if s.isRunning { s.stopRunning() } }
    }
}

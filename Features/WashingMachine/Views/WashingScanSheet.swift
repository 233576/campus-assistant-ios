import AVFoundation
import SwiftUI
import UIKit

/// 扫码取机器码：官方二维码是 `https://h5.qiekj.com/skip?...&NQT=...`，也可能是 `NQT=...` 或纯码，都会交给 onCode。
struct WashingScanSheet: View {
    @Environment(\.dismiss) private var dismiss

    var onCode: (String) -> Void

    @StateObject private var scanner = WashingScannerEngine()
    @State private var permission: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var manual = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if permission == .authorized {
                    ScannerPreview(engine: scanner)
                        .ignoresSafeArea()
                    reticle
                } else {
                    permissionPrompt
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                manualInput
            }
            .navigationTitle("扫码 / 机器码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .onAppear {
            scanner.onCode = { code in
                onCode(code)
                dismiss()
            }
            requestPermission()
        }
        .onDisappear {
            scanner.stop()
        }
    }

    private var permissionPrompt: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.viewfinder")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(permission == .denied ? "相机权限被关掉了" : "需要相机权限才能扫码")
                .font(.headline)
            Text(permission == .denied
                 ? "到「设置 → 隐私与安全性 → 相机」里打开，或者直接在下方手动输入机器码。"
                 : "也可以直接在下方手动输入机器码。")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
            if permission == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("去设置") { UIApplication.shared.open(url) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
    }

    private var reticle: some View {
        VStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                .frame(width: 220, height: 220)
            Text("对准洗衣机上的二维码")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
        }
    }

    private var manualInput: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("机器码或二维码链接（NQT=…）", text: $manual)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button {
                    if let text = UIPasteboard.general.string {
                        manual = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Label("粘贴", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)
            }
            Button {
                let code = manual.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !code.isEmpty else { return }
                onCode(code)
                dismiss()
            } label: {
                Text("用这个机器码")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(manual.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(16)
        .background(.regularMaterial)
    }

    private func requestPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permission = .authorized
            scanner.start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    permission = granted ? .authorized : .denied
                    if granted { scanner.start() }
                }
            }
        default:
            permission = .denied
        }
    }
}

/// 相机预览层。
private struct ScannerPreview: UIViewRepresentable {
    let engine: WashingScannerEngine

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.attach(engine.session)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        private var previewLayer: AVCaptureVideoPreviewLayer?

        override func layoutSubviews() {
            super.layoutSubviews()
            previewLayer?.frame = bounds
        }

        func attach(_ session: AVCaptureSession) {
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = bounds
            self.layer.addSublayer(layer)
            previewLayer = layer
        }
    }
}

/// 管理 AVCaptureSession，识别到二维码就回调一次。
final class WashingScannerEngine: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    let session = AVCaptureSession()
    var onCode: ((String) -> Void)?

    private var configured = false
    private var handled = false
    private let queue = DispatchQueue(label: "com.lnedu.campusassistant.washing.scanner")

    func start() {
        guard configureIfNeeded() else { return }
        handled = false
        queue.async { [session] in
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configureIfNeeded() -> Bool {
        if configured { return true }
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return false
        }
        session.beginConfiguration()
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            return false
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        output.metadataObjectTypes = [.qr, .code128, .ean13]
        session.commitConfiguration()
        configured = true
        return true
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !handled else { return }
        for object in metadataObjects {
            guard let readable = object as? AVMetadataMachineReadableCodeObject,
                  let value = readable.stringValue, !value.isEmpty else { continue }
            handled = true
            stop()
            onCode?(value)
            return
        }
    }
}

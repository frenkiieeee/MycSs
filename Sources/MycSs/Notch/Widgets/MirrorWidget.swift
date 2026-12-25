import AVFoundation
import Observation
import SwiftUI

/// The camera as a mirror (spec 030). It is on only while it is being looked at: a press
/// starts it, and closing the notch or changing widget stops it. Nothing is recorded.
@MainActor
@Observable
final class MirrorModel {

    enum State: Equatable {
        case off, on
        case denied
        /// No camera, or a binary without the text macOS asks with (it would be closed).
        case unavailable
    }

    private(set) var state: State = .off
    @ObservationIgnored private(set) var session: AVCaptureSession?
    @ObservationIgnored private let isDemo: Bool
    /// Starting and stopping the camera blocks, so it is done away from the main thread.
    @ObservationIgnored private let queue = DispatchQueue(label: "mycss.mirror")

    init(demo: Bool = false) { isDemo = demo }

    /// Asked again on each press: it may have been allowed in System Settings meanwhile.
    var isAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    func start() {
        guard state != .on else { return }
        if isDemo { state = .on; return }
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            state = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            Task { [weak self] in
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                if !granted { self?.state = .denied }
                // Allowed: the next press turns it on, now that the notch has surely closed.
            }
        default: state = .denied
        }
    }

    private func run() {
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera) else {
            state = .unavailable
            return
        }
        let session = AVCaptureSession()
        session.sessionPreset = .medium
        guard session.canAddInput(input) else { state = .unavailable; return }
        session.addInput(input)
        self.session = session
        state = .on
        nonisolated(unsafe) let started = session
        queue.async { started.startRunning() }
        Log.line("mirror: on")
    }

    func stop() {
        if state == .on { state = .off }
        guard let session else { return }
        self.session = nil
        nonisolated(unsafe) let stopped = session
        queue.async { stopped.stopRunning() }
        Log.line("mirror: off")
    }
}

struct MirrorWidget: View {
    @Bindable var mirror: MirrorModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button {
            if mirror.state == .denied, !mirror.isAllowed {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
            } else if mirror.state == .on {
                mirror.stop()
            } else {
                mirror.start()
            }
            NotchHaptics.tick()
        } label: {
            ZStack {
                shape.fill(.white.opacity(0.08))
                if mirror.state == .on {
                    if let session = mirror.session {
                        CameraPicture(session: session)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: mirror.state == .denied ? "lock.fill" : "camera.fill")
                            .font(.system(size: 18, weight: .semibold))
                        Text(caption).font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(NotchPress(scale: 0.98))
        .padding(.top, 2)
        .probe("mirror")
        .onDisappear { mirror.stop() }
    }

    private var caption: String {
        switch mirror.state {
        case .denied: return tr("Activar en Ajustes")
        case .unavailable: return tr("No hay cámara")
        default: return tr("Pulsa para verte")
        }
    }
}

/// What the camera sees, the other way round like a mirror.
private struct CameraPicture: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

import SwiftUI
import AVFoundation
import CoreVideo

final class CaptureSessionModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Arkush.camera.session")
    private let meterQueue = DispatchQueue(label: "Arkush.camera.meter")
    private let photoOutput = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var configured = false
    private var lastMeter = 0.0
    private var cropNext = true
    var onImage: ((UIImage) -> Void)?
    @Published var running = false
    @Published var processing = false
    @Published var message: String?
    @Published var exposureRange: ClosedRange<Double> = -2...2
    @Published var clipped = 0.0
    @Published var hasTorch = false
    var isTest: Bool { ProcessInfo.processInfo.arguments.contains("--uitest") || ProcessInfo.processInfo.arguments.contains("--snapshot") }
    func start() {
        if isTest { running = true; return }
        queue.async { [self] in
            do {
                if !configured {
                    guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                        throw ScanFailure.message("Камера недоступна на цьому пристрої.")
                    }
                    let input = try AVCaptureDeviceInput(device: camera)
                    session.beginConfiguration(); session.sessionPreset = .photo
                    guard session.canAddInput(input), session.canAddOutput(photoOutput) else {
                        session.commitConfiguration(); throw ScanFailure.message("Не вдалося запустити камеру.")
                    }
                    session.addInput(input); session.addOutput(photoOutput)
                    let video = AVCaptureVideoDataOutput()
                    video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                    video.alwaysDiscardsLateVideoFrames = true
                    if session.canAddOutput(video) { session.addOutput(video); video.setSampleBufferDelegate(self, queue: meterQueue) }
                    session.commitConfiguration()
                    try camera.lockForConfiguration()
                    if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
                    if camera.isExposureModeSupported(.continuousAutoExposure) { camera.exposureMode = .continuousAutoExposure }
                    if camera.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { camera.whiteBalanceMode = .continuousAutoWhiteBalance }
                    camera.unlockForConfiguration()
                    photoOutput.maxPhotoQualityPrioritization = .quality
                    let sizes = camera.activeFormat.supportedMaxPhotoDimensions
                    let sensible = sizes.filter { Int64($0.width) * Int64($0.height) <= 16_000_000 }
                    if let dimensions = (sensible.isEmpty ? sizes : sensible).max(by: { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }) {
                        photoOutput.maxPhotoDimensions = dimensions
                    }
                    if let connection = photoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
                    device = camera; configured = true
                    DispatchQueue.main.async { [self] in
                        let lower = max(-3, Double(camera.minExposureTargetBias)), upper = min(3, Double(camera.maxExposureTargetBias))
                        exposureRange = lower < upper ? lower...upper : -1...1
                        hasTorch = camera.hasTorch
                    }
                }
                if !session.isRunning { session.startRunning() }
                DispatchQueue.main.async { self.running = true }
            } catch { DispatchQueue.main.async { self.message = error.localizedDescription; self.running = false } }
        }
    }
    func stop() {
        queue.async { [self] in
            if let device, device.hasTorch {
                do { try device.lockForConfiguration(); device.torchMode = .off; device.unlockForConfiguration() } catch { }
            }
            if session.isRunning { session.stopRunning() }
            DispatchQueue.main.async { self.running = false }
        }
    }
    func exposure(_ value: Double) {
        queue.async { [self] in
            guard let device else { return }
            do {
                try device.lockForConfiguration(); defer { device.unlockForConfiguration() }
                device.setExposureTargetBias(min(device.maxExposureTargetBias, max(device.minExposureTargetBias, Float(value))), completionHandler: nil)
            } catch { DispatchQueue.main.async { self.message = error.localizedDescription } }
        }
    }
    func torch(_ enabled: Bool) {
        queue.async { [self] in
            guard let device, device.hasTorch else { return }
            do {
                try device.lockForConfiguration(); defer { device.unlockForConfiguration() }
                if enabled { try device.setTorchModeOn(level: 0.2) } else { device.torchMode = .off }
            } catch { DispatchQueue.main.async { self.message = error.localizedDescription } }
        }
    }
    func focus(_ point: CGPoint) {
        queue.async { [self] in
            guard let device else { return }
            do {
                try device.lockForConfiguration(); defer { device.unlockForConfiguration() }
                if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
                if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
                else if device.isFocusModeSupported(.autoFocus) { device.focusMode = .autoFocus }
                if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = point }
                if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            } catch { DispatchQueue.main.async { self.message = error.localizedDescription } }
        }
    }
    func capture(autoCrop: Bool) {
        guard !processing else { return }; processing = true
        queue.async { [self] in
            cropNext = autoCrop
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .quality
            settings.flashMode = .off
            if photoOutput.maxPhotoDimensions.width > 0 { settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions }
            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(), let original = UIImage(data: data) else {
            DispatchQueue.main.async { self.processing = false; self.message = error?.localizedDescription ?? "Знімок не отримано." }; return
        }
        let shouldCrop = cropNext
        queue.async { [self] in
            var image = ImageProcessing.normalize(original)
            if shouldCrop, let corners = ImageProcessing.detect(image), CropGeometry.isValid(corners), let cropped = try? ImageProcessing.crop(image, corners: corners) { image = cropped }
            let result = image
            DispatchQueue.main.async { self.onImage?(result); self.processing = false }
        }
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastMeter > 0.5, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }; lastMeter = now
        CVPixelBufferLockBaseAddress(buffer, .readOnly); defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        var bright = 0, total = 0
        for row in 0..<20 { for column in 0..<20 {
            let x = min(width - 1, Int(Double(width) * (0.15 + Double(column) / 19 * 0.7)))
            let y = min(height - 1, Int(Double(height) * (0.15 + Double(row) / 19 * 0.7)))
            let offset = y * rowBytes + x * 4
            if pixels[offset] >= 248 && pixels[offset+1] >= 248 && pixels[offset+2] >= 248 { bright += 1 }
            total += 1
        } }
        let fraction = Double(bright) / Double(max(1,total))
        DispatchQueue.main.async { self.clipped = fraction }
    }
}

final class CameraPreviewSurface: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var onFocus: ((CGPoint) -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func tapped(_ gesture: UITapGestureRecognizer) { onFocus?(preview.captureDevicePointConverted(fromLayerPoint: gesture.location(in: self))) }
    override func layoutSubviews() {
        super.layoutSubviews()
        if let connection = preview.connection, connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
    }
}
struct LiveCameraPreview: UIViewRepresentable {
    let model: CaptureSessionModel
    var running: Bool
    func makeUIView(context: Context) -> CameraPreviewSurface {
        let view = CameraPreviewSurface(); view.preview.session = model.session; view.preview.videoGravity = .resizeAspectFill
        view.onFocus = { model.focus($0) }; return view
    }
    func updateUIView(_ uiView: CameraPreviewSurface, context: Context) {
        if running, let connection = uiView.preview.connection, connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
    }
}
struct CaptureCameraView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = CaptureSessionModel()
    @State private var exposure = 0.0
    @State private var autoCrop = true
    @State private var torch = false
    @State private var captured = 0
    @State private var error: String?
    @State private var limit: Int
    let singleReplacement: Bool
    let onCapture: (UIImage) throws -> Void
    init(maximum: Int, singleReplacement: Bool, onCapture: @escaping (UIImage) throws -> Void) {
        _limit = State(initialValue: maximum); self.singleReplacement = singleReplacement; self.onCapture = onCapture
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 15) {
                ZStack {
                    if model.isTest { Color(white: 0.15).overlay(Text("ТЕСТОВА КАМЕРА").font(.caption.monospaced()).foregroundStyle(.white)) }
                    else { LiveCameraPreview(model: model, running: model.running) }
                    RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [8,5])).padding(24).allowsHitTesting(false)
                    if !model.running && model.message == nil { ProgressView().tint(.white) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(RoundedRectangle(cornerRadius: 20))
                if let message = model.message { Text(message).font(.caption).foregroundStyle(.red) }
                if model.clipped > 0.15 { Label("Дуже яскраві ділянки: зменште EV або змініть кут", systemImage: "sun.max.trianglebadge.exclamationmark").font(.caption).foregroundStyle(.orange) }
                ToneSlider(title: "Світло перед знімком", value: $exposure, range: model.exposureRange, unit: .ev, identifier: "camera-exposure")
                HStack {
                    Toggle("Автообрізання", isOn: $autoCrop).font(.caption)
                    if model.hasTorch { Toggle("Ліхтарик", isOn: $torch).font(.caption) }
                }
                HStack(spacing: 22) {
                    Text("Додано: \(captured) / \(limit)").font(.caption.monospacedDigit()).foregroundStyle(ScanTheme.muted)
                    Spacer()
                    Button { capture() } label: { Image(systemName: "camera.shutter.button.fill").font(.system(size: 58)).foregroundStyle(ScanTheme.blue) }
                        .accessibilityLabel("Зробити знімок").accessibilityIdentifier("camera-shutter").disabled(!model.running || model.processing || captured >= limit)
                    Spacer()
                    Button("Готово") { dismiss() }.font(.subheadline.weight(.semibold)).accessibilityIdentifier("camera-done").disabled(model.processing)
                }.padding(.vertical, 6)
                Text("Торкніться зображення для фокуса. Оригінал зберігається; результат обробки буде видно в редакторі.").font(.caption2).foregroundStyle(ScanTheme.muted)
            }.padding(17).scanPage().navigationTitle("Камера").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрити") { dismiss() }.disabled(model.processing) } }
                .interactiveDismissDisabled(model.processing)
                .onAppear { model.onImage = { accept($0) }; model.start() }
                .onDisappear { model.stop() }
                .onChange(of: exposure) { _, value in model.exposure(value) }
                .onChange(of: torch) { _, value in model.torch(value) }
                .onChange(of: scenePhase) { _, phase in if phase == .active { model.start(); model.exposure(exposure); model.torch(torch) } else { model.stop() } }
                .alert("Скан не додано", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
        }
    }
    private func capture() {
        if model.isTest { accept(DemoScans.document(number: captured + 1)) }
        else { model.capture(autoCrop: autoCrop) }
    }
    private func accept(_ image: UIImage) {
        do { try onCapture(image); captured += 1; if singleReplacement { dismiss() } }
        catch { self.error = error.localizedDescription }
    }
}

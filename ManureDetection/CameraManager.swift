import AVFoundation
import Vision
import CoreML
import SwiftUI

class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var previewLayer: AVCaptureVideoPreviewLayer?
    @Published var isAuthorized = false
    @Published var currentDetections: [Detection] = []
    @Published var errorMessage: String?
    
    private let captureSession = AVCaptureSession()
    private var videoOutput: AVCaptureVideoDataOutput?
    private var coreMLModel: MLModel?
    private let processingQueue = DispatchQueue(label: "inference.processing")
    
    struct Detection {
        let boundingBox: CGRect  // normalized 0-1
        let confidence: Float
        let label: String
        let shouldPromptUser: Bool
    }
    
    override init() {
        super.init()
        requestCameraPermission()
        loadCoreMLModel()
    }
    
    // MARK: - Camera Setup
    
    func requestCameraPermission() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                self?.isAuthorized = granted
                if granted {
                    self?.setupCamera()
                }
            }
        }
    }
    
    func setupCamera() {
        captureSession.beginConfiguration()
        
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else {
            errorMessage = "Failed to access camera"
            captureSession.commitConfiguration()
            return
        }
        
        captureSession.addInput(input)
        
        // Configure video output
        videoOutput = AVCaptureVideoDataOutput()
        videoOutput?.setSampleBufferDelegate(self, queue: processingQueue)
        videoOutput?.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        
        if let output = videoOutput {
            captureSession.addOutput(output)
        }
        
        // Configure preview layer
        let preview = AVCaptureVideoPreviewLayer(session: captureSession)
        preview.videoGravity = .resizeAspectFill
        DispatchQueue.main.async {
            self.previewLayer = preview
        }
        
        captureSession.commitConfiguration()
        startSession()
    }
    
    func startSession() {
        DispatchQueue(label: "camera").async {
            self.captureSession.startRunning()
        }
    }
    
    func stopSession() {
        DispatchQueue(label: "camera").async {
            self.captureSession.stopRunning()
        }
    }
    
    // MARK: - CoreML Model
    
    private func loadCoreMLModel() {
        // TODO: Add converted YOLOv8 model (convert with ultralytics export format=coreml)
        // For now, using placeholder. Real model would be added to Xcode project
        /*
        if let modelURL = Bundle.main.url(forResource: "YOLOv8n", withExtension: "mlmodelc") {
            do {
                coreMLModel = try MLModel(contentsOf: modelURL)
            } catch {
                errorMessage = "Failed to load CoreML model: \(error)"
            }
        }
        */
    }
    
    // MARK: - Video Processing
    
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        // Skip inference if no model loaded yet
        guard let mlModel = coreMLModel,
              let visionModel = try? VNCoreMLModel(for: mlModel) else { return }
        
        // Run inference
        let request = VNCoreMLRequest(model: visionModel) { [weak self] request, error in
            DispatchQueue.main.async {
                self?.processInferenceResults(request, error: error, pixelBuffer: pixelBuffer)
            }
        }
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        do {
            try handler.perform([request])
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Inference failed: \(error)"
            }
        }
    }
    
    private func processInferenceResults(
        _ request: VNRequest,
        error: Error?,
        pixelBuffer: CVImageBuffer
    ) {
        var detections: [Detection] = []
        
        guard let results = request.results as? [VNCoreMLFeatureValueObservation] else { return }
        
        // TODO: Parse YOLO output
        // This is a placeholder - actual parsing depends on model architecture
        // YOLO typically outputs:
        // - Confidence scores per class
        // - Bounding box coordinates (x, y, w, h)
        
        self.currentDetections = detections
    }
}

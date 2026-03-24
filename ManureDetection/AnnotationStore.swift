import SwiftUI
import CoreGraphics

class AnnotationStore: ObservableObject {
    @Published var currentImage: UIImage?
    @Published var annotations: [Annotation] = []
    @Published var pendingUserConfirmation: ConfirmationPrompt?
    
    struct Annotation: Identifiable {
        let id = UUID()
        var boundingBox: CGRect
        var label: String  // "manure" or "not_manure"
        var confidence: Float  // from model
        var userConfirmed: Bool
    }
    
    struct ConfirmationPrompt {
        let detection: Detection
        let imageData: Data
        
        struct Detection {
            let boundingBox: CGRect
            let confidence: Float
            let label: String
        }
    }
    
    // MARK: - Annotation Management
    
    func addAnnotation(
        boundingBox: CGRect,
        label: String,
        confidence: Float,
        userConfirmed: Bool
    ) {
        let annotation = Annotation(
            boundingBox: boundingBox,
            label: label,
            confidence: confidence,
            userConfirmed: userConfirmed
        )
        annotations.append(annotation)
    }
    
    func removeAnnotation(_ annotation: Annotation) {
        annotations.removeAll { $0.id == annotation.id }
    }
    
    func updateAnnotation(_ annotation: Annotation, label: String) {
        if let index = annotations.firstIndex(where: { $0.id == annotation.id }) {
            annotations[index].label = label
            annotations[index].userConfirmed = true
        }
    }
    
    func clearAnnotations() {
        annotations.removeAll()
        currentImage = nil
    }
    
    // MARK: - Low-Confidence Handling
    
    func promptUserForConfirmation(
        detection: ConfirmationPrompt.Detection,
        imageData: Data
    ) {
        pendingUserConfirmation = ConfirmationPrompt(detection: detection, imageData: imageData)
    }
    
    func confirmDetection(isManure: Bool) {
        guard let prompt = pendingUserConfirmation else { return }
        
        let label = isManure ? "manure" : "not_manure"
        addAnnotation(
            boundingBox: prompt.detection.boundingBox,
            label: label,
            confidence: prompt.detection.confidence,
            userConfirmed: true
        )
        pendingUserConfirmation = nil
    }
    
    func rejectDetection() {
        pendingUserConfirmation = nil
    }
    
    // MARK: - Export for Upload
    
    func exportAnnotations(deviceID: String) -> NetworkManager.AnnotationData {
        let boxes = annotations.map { annotation in
            NetworkManager.AnnotationData.Box(
                class: annotation.label,
                bbox: [
                    Float(annotation.boundingBox.minX),
                    Float(annotation.boundingBox.minY),
                    Float(annotation.boundingBox.maxX),
                    Float(annotation.boundingBox.maxY),
                ],
                confidence: annotation.confidence,
                userConfirmed: annotation.userConfirmed
            )
        }
        
        return NetworkManager.AnnotationData(
            boxes: boxes,
            timestamp: ISO8601DateFormatter().string(from: Date()),
            deviceID: deviceID
        )
    }
}

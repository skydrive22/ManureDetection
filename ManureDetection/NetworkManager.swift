import Foundation
import Network
import SwiftUI

class NetworkManager: ObservableObject {
    @Published var serverIP: String = "172.16.70.2"
    @Published var serverPort: Int = 8000
    @Published var isConnected = false
    @Published var uploadQueue: [QueuedAnnotation] = []
    @Published var uploadProgress: Double = 0
    @Published var lastUploadTime: Date?
    
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue.global(qos: .background)
    private var urlSession: URLSession!
    
    struct QueuedAnnotation {
        let id: UUID
        let imageData: Data
        let annotations: AnnotationData
        let timestamp: Date
    }
    
    struct AnnotationData: Codable {
        let boxes: [Box]
        let timestamp: String
        let deviceID: String
        
        struct Box: Codable {
            let `class`: String  // "manure" or "not_manure"
            let bbox: [Float]     // [x1, y1, x2, y2] normalized 0-1
            let confidence: Float  // original model confidence
            let userConfirmed: Bool
        }
    }
    
    struct InferenceResponse: Decodable {
        struct Detection: Decodable {
            let `class`: String
            let confidence: Float
            let bbox: [Float]
            let prompt_user: Bool
        }
        let detections: [Detection]
        let inference_time_ms: Float
    }
    
    struct StatusResponse: Decodable {
        let training_active: Bool
        let dataset_images: Int
        let last_retrain: String?
        let active_model: String?
        let inference_model: String?
        let next_retrain_at: Int
        let training_elapsed_seconds: Float?
    }
    
    init() {
        setupURLSession()
        startNetworkMonitoring()
        loadSettings()
    }
    
    // MARK: - Network Monitoring
    
    private func setupURLSession() {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        urlSession = URLSession(configuration: config)
    }
    
    private func startNetworkMonitoring() {
        monitor = NWPathMonitor()
        monitor?.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isConnected = path.status == .satisfied && path.usesInterfaceType(.wifi)
            }
        }
        monitor?.start(queue: queue)
    }
    
    // MARK: - Settings Persistence
    
    private func loadSettings() {
        let defaults = UserDefaults.standard
        if let savedIP = defaults.string(forKey: "serverIP") {
            serverIP = savedIP
        }
        if let savedPort = defaults.integer(forKey: "serverPort") as Int? {
            serverPort = savedPort
        }
    }
    
    func saveSettings() {
        let defaults = UserDefaults.standard
        defaults.set(serverIP, forKey: "serverIP")
        defaults.set(serverPort, forKey: "serverPort")
    }
    
    // MARK: - API Calls
    
    private func baseURL() -> URL {
        return URL(string: "http://\(serverIP):\(serverPort)")!
    }
    
    // Health check
    func healthCheck(completion: @escaping (Bool) -> Void) {
        var request = URLRequest(url: baseURL().appendingPathComponent("/health"))
        request.timeoutInterval = 5
        
        urlSession.dataTask(with: request) { _, response, _ in
            DispatchQueue.main.async {
                completion((response as? HTTPURLResponse)?.statusCode == 200)
            }
        }.resume()
    }
    
    // Inference endpoint
    func runInference(imageData: Data, completion: @escaping (InferenceResponse?, Error?) -> Void) {
        let url = baseURL().appendingPathComponent("/api/infer")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let boundary = UUID().uuidString
        var body = Data()
        
        // Add image file
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"frame.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        
        urlSession.dataTask(with: request) { data, response, error in
            guard let data = data, error == nil else {
                DispatchQueue.main.async {
                    completion(nil, error)
                }
                return
            }
            
            do {
                let result = try JSONDecoder().decode(InferenceResponse.self, from: data)
                DispatchQueue.main.async {
                    completion(result, nil)
                }
            } catch {
                DispatchQueue.main.async {
                    completion(nil, error)
                }
            }
        }.resume()
    }
    
    // Upload annotated image
    func uploadAnnotation(
        imageData: Data,
        annotation: AnnotationData,
        completion: @escaping (Bool, Int) -> Void
    ) {
        let url = baseURL().appendingPathComponent("/api/upload")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        
        let boundary = UUID().uuidString
        var body = Data()
        
        // Add image
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"annotation.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n".data(using: .utf8)!)
        
        // Add annotations
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"annotations\"; filename=\"annotations.json\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json\r\n\r\n".data(using: .utf8)!)
        
        let encoder = JSONEncoder()
        if let annotationJSON = try? encoder.encode(annotation) {
            body.append(annotationJSON)
        }
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        
        urlSession.dataTask(with: request) { data, response, error in
            guard let data = data, error == nil else {
                DispatchQueue.main.async {
                    completion(false, 0)
                }
                return
            }
            
            do {
                if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let datasetCount = json["dataset_count"] as? Int {
                    DispatchQueue.main.async {
                        completion(true, datasetCount)
                        self.lastUploadTime = Date()
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    completion(false, 0)
                }
            }
        }.resume()
    }
    
    // Get training status
    func getStatus(completion: @escaping (StatusResponse?) -> Void) {
        let url = baseURL().appendingPathComponent("/api/status")
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        
        urlSession.dataTask(with: request) { data, _, _ in
            guard let data = data else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            
            do {
                let status = try JSONDecoder().decode(StatusResponse.self, from: data)
                DispatchQueue.main.async {
                    completion(status)
                }
            } catch {
                DispatchQueue.main.async { completion(nil) }
            }
        }.resume()
    }
    
    // MARK: - Batch Upload Queue
    
    func queueAnnotation(
        imageData: Data,
        annotation: AnnotationData
    ) {
        let queued = QueuedAnnotation(
            id: UUID(),
            imageData: imageData,
            annotations: annotation,
            timestamp: Date()
        )
        
        DispatchQueue.main.async {
            self.uploadQueue.append(queued)
        }
        
        // Try to flush if connected
        if isConnected {
            flushQueue()
        }
    }
    
    func flushQueue() {
        guard !uploadQueue.isEmpty && isConnected else { return }
        
        let toUpload = uploadQueue
        uploadQueue.removeAll()
        
        for (index, item) in toUpload.enumerated() {
            let progress = Float(index) / Float(toUpload.count)
            DispatchQueue.main.async {
                self.uploadProgress = Double(progress)
            }
            
            uploadAnnotation(
                imageData: item.imageData,
                annotation: item.annotations
            ) { success, _ in
                if !success {
                    // Re-queue if failed
                    DispatchQueue.main.async {
                        self.uploadQueue.append(item)
                    }
                }
            }
        }
        
        DispatchQueue.main.async {
            self.uploadProgress = 0
        }
    }
    
    deinit {
        monitor?.cancel()
    }
}

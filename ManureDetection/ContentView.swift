import SwiftUI
import AVFoundation

struct ContentView: View {
    @EnvironmentObject var cameraManager: CameraManager
    @EnvironmentObject var networkManager: NetworkManager
    @EnvironmentObject var annotationStore: AnnotationStore
    
    @State private var showSettings = false
    @State private var showAnnotationPanel = false
    @State private var showStatusPanel = false
    @State private var selectedTab = 0
    
    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                // Camera Tab
                CameraView()
                    .tabItem {
                        Label("Camera", systemImage: "camera.fill")
                    }
                    .tag(0)
                
                // Status Tab
                StatusView()
                    .tabItem {
                        Label("Status", systemImage: "info.circle")
                    }
                    .tag(1)
                
                // Settings Tab
                SettingsView(isShowing: $showSettings)
                    .tabItem {
                        Label("Settings", systemImage: "gear")
                    }
                    .tag(2)
            }
            
            // Floating confirmation dialog for low-confidence detections
            if let prompt = annotationStore.pendingUserConfirmation {
                ConfirmationDialog(prompt: prompt, store: annotationStore)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            if !cameraManager.isAuthorized {
                cameraManager.requestCameraPermission()
            }
        }
    }
}

// MARK: - Camera View

struct CameraView: View {
    @EnvironmentObject var cameraManager: CameraManager
    @EnvironmentObject var networkManager: NetworkManager
    @EnvironmentObject var annotationStore: AnnotationStore
    
    @State private var showBoundingBoxes = true
    @State private var autoUploadEnabled = true
    
    var body: some View {
        ZStack {
            // Camera Preview
            if let previewLayer = cameraManager.previewLayer {
                CameraPreviewView(layer: previewLayer)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Image(systemName: "camera.slash")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    
                    Text("Camera Access Required")
                        .font(.title2)
                    
                    Text("Enable camera permission in Settings")
                        .foregroundColor(.secondary)
                }
            }
            
            // Bounding Box Overlay
            if showBoundingBoxes {
                BoundingBoxOverlay(detections: cameraManager.currentDetections)
                    .ignoresSafeArea()
            }
            
            // Top Controls
            VStack {
                HStack {
                    Button(action: { showBoundingBoxes.toggle() }) {
                        Label("Boxes", systemImage: showBoundingBoxes ? "rectangle.2.stack.3d" : "rectangle.2.stack.3d.top.fill")
                            .padding(8)
                            .background(Color.black.opacity(0.6))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(networkManager.isConnected ? Color.green : Color.red)
                                .frame(width: 8, height: 8)
                            Text(networkManager.isConnected ? "Connected" : "Disconnected")
                                .font(.caption)
                        }
                        .padding(8)
                        .background(Color.black.opacity(0.6))
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    
                    Button(action: { annotationStore.clearAnnotations() }) {
                        Label("Clear", systemImage: "trash")
                            .padding(8)
                            .background(Color.red.opacity(0.7))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                }
                .padding()
                
                Spacer()
                
                // Bottom Controls
                VStack(spacing: 12) {
                    // Upload Queue Info
                    if !networkManager.uploadQueue.isEmpty {
                        HStack {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("Queue: \(networkManager.uploadQueue.count) pending")
                            Spacer()
                            if networkManager.uploadProgress > 0 {
                                ProgressView(value: networkManager.uploadProgress)
                                    .frame(maxWidth: 100)
                            }
                        }
                        .padding()
                        .background(Color.orange.opacity(0.2))
                        .cornerRadius(8)
                    }
                    
                    // Annotation Count
                    HStack {
                        Image(systemName: "rectangle.dashed")
                        Text("Annotations: \(annotationStore.annotations.count)")
                        Spacer()
                        
                        if annotationStore.annotations.count > 0 {
                            Button(action: uploadAnnotations) {
                                Text("Upload")
                                    .font(.caption)
                                    .padding(.vertical, 4)
                                    .padding(.horizontal, 12)
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                            }
                        }
                    }
                    .padding()
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(8)
                    
                    // Inference Controls
                    HStack(spacing: 12) {
                        Button(action: runInference) {
                            Label("Infer", systemImage: "sparkles")
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(Color.green)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                        .disabled(!networkManager.isConnected)
                        
                        Button(action: saveCurrentFrame) {
                            Label("Save", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(Color.purple)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                    }
                }
                .padding()
            }
            
            // Error overlay
            if let error = cameraManager.errorMessage {
                VStack {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(error)
                        Spacer()
                        Button(action: { cameraManager.errorMessage = nil }) {
                            Image(systemName: "xmark.circle.fill")
                        }
                    }
                    .padding()
                    .background(Color.red.opacity(0.8))
                    .foregroundColor(.white)
                    .cornerRadius(8)
                    
                    Spacer()
                }
                .padding()
            }
        }
    }
    
    private func runInference() {
        // Capture current frame and send to server
        // This would integrate with CameraManager to get current buffer
    }
    
    private func saveCurrentFrame() {
        // Save annotations locally
    }
    
    private func uploadAnnotations() {
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        let annotationData = annotationStore.exportAnnotations(deviceID: deviceID)
        
        // Queue annotations for upload
        if let imageData = annotationStore.currentImage?.jpegData(compressionQuality: 0.8) {
            networkManager.queueAnnotation(imageData: imageData, annotation: annotationData)
            
            // Clear local annotations
            annotationStore.clearAnnotations()
        }
    }
}

// MARK: - Status View

struct StatusView: View {
    @EnvironmentObject var networkManager: NetworkManager
    
    @State private var status: NetworkManager.StatusResponse?
    @State private var statusTimer: Timer?
    
    var body: some View {
        NavigationView {
            List {
                if let status = status {
                    Section(header: Text("Dataset")) {
                        HStack {
                            Text("Total Images")
                            Spacer()
                            Text("\(status.dataset_images)")
                                .fontWeight(.semibold)
                        }
                        
                        HStack {
                            Text("Next Retrain")
                            Spacer()
                            Text("\(status.next_retrain_at) images")
                                .fontWeight(.semibold)
                        }
                    }
                    
                    Section(header: Text("Training")) {
                        HStack {
                            Text("Status")
                            Spacer()
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(status.training_active ? Color.orange : Color.green)
                                    .frame(width: 8, height: 8)
                                Text(status.training_active ? "Training..." : "Idle")
                            }
                        }
                        
                        if status.training_active, let elapsed = status.training_elapsed_seconds {
                            HStack {
                                Text("Elapsed")
                                Spacer()
                                Text(String(format: "%.1f min", elapsed / 60))
                            }
                        }
                        
                        if let lastRetrain = status.last_retrain {
                            HStack {
                                Text("Last Retrain")
                                Spacer()
                                Text(lastRetrain)
                                    .font(.caption)
                            }
                        }
                    }
                    
                    Section(header: Text("Models")) {
                        HStack {
                            Text("Active")
                            Spacer()
                            Text(status.active_model ?? "None")
                                .font(.caption)
                                .lineLimit(1)
                        }
                        
                        HStack {
                            Text("Inference")
                            Spacer()
                            Text(status.inference_model ?? "None")
                                .font(.caption)
                                .lineLimit(1)
                        }
                    }
                } else {
                    HStack {
                        ProgressView()
                        Text("Loading status...")
                    }
                }
            }
            .navigationTitle("Training Status")
            .onAppear {
                refreshStatus()
                statusTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
                    refreshStatus()
                }
            }
            .onDisappear {
                statusTimer?.invalidate()
            }
        }
    }
    
    private func refreshStatus() {
        networkManager.getStatus { result in
            status = result
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @EnvironmentObject var networkManager: NetworkManager
    @Binding var isShowing: Bool
    
    @State private var testConnectionResult: String?
    @State private var isTestingConnection = false
    
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Jetson Server")) {
                    HStack {
                        Text("IP Address")
                        Spacer()
                        TextField("172.16.70.2", text: $networkManager.serverIP)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 150)
                    }
                    
                    HStack {
                        Text("Port")
                        Spacer()
                        TextField("8000", value: $networkManager.serverPort, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 80)
                    }
                }
                
                Section {
                    Button(action: testConnection) {
                        HStack {
                            Image(systemName: "network")
                            Text("Test Connection")
                            Spacer()
                            if isTestingConnection {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isTestingConnection)
                }
                
                if let result = testConnectionResult {
                    Section(header: Text("Connection Test")) {
                        HStack {
                            Image(systemName: result.contains("Success") ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(result.contains("Success") ? .green : .red)
                            Text(result)
                        }
                    }
                }
                
                Section(header: Text("About")) {
                    HStack {
                        Text("App Version")
                        Spacer()
                        Text("0.1.0")
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("Device ID")
                        Spacer()
                        Text(UIDevice.current.identifierForVendor?.uuidString.prefix(8) ?? "Unknown")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
        }
    }
    
    private func testConnection() {
        isTestingConnection = true
        networkManager.saveSettings()
        networkManager.healthCheck { success in
            isTestingConnection = false
            testConnectionResult = success ? "Success: Server is reachable" : "Failed: Cannot reach server"
        }
    }
}

// MARK: - Confirmation Dialog

struct ConfirmationDialog: View {
    let prompt: AnnotationStore.ConfirmationPrompt
    @ObservedObject var store: AnnotationStore
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
            
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image(systemName: "questionmark.circle.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.orange)
                    
                    Text("Is this manure?")
                        .font(.headline)
                    
                    Text("Confidence: \(String(format: "%.1f%%", prompt.detection.confidence * 100))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                
                HStack(spacing: 16) {
                    Button(action: { store.confirmDetection(isManure: true) }) {
                        Text("Yes")
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .background(Color.green)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                    
                    Button(action: { store.confirmDetection(isManure: false) }) {
                        Text("No")
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .background(Color.gray)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                    
                    Button(action: { store.rejectDetection() }) {
                        Text("Skip")
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .background(Color.gray.opacity(0.5))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                }
                .padding()
            }
            .frame(maxWidth: 300)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .shadow(radius: 8)
        }
    }
}

// MARK: - Camera Preview View

struct CameraPreviewView: UIViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.layer.addSublayer(layer)
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        layer.frame = uiView.bounds
    }
}

// MARK: - Bounding Box Overlay

struct BoundingBoxOverlay: View {
    let detections: [CameraManager.Detection]
    
    var body: some View {
        Canvas { context in
            for detection in detections {
                let rect = CGRect(
                    x: detection.boundingBox.minX * UIScreen.main.bounds.width,
                    y: detection.boundingBox.minY * UIScreen.main.bounds.height,
                    width: (detection.boundingBox.maxX - detection.boundingBox.minX) * UIScreen.main.bounds.width,
                    height: (detection.boundingBox.maxY - detection.boundingBox.minY) * UIScreen.main.bounds.height
                )
                
                // Draw rectangle
                var path = Path()
                path.addRect(rect)
                context.stroke(path, with: .color(detection.shouldPromptUser ? .orange : .green), lineWidth: 2)
                
                // Draw confidence label
                let label = String(format: "%.1f%%", detection.confidence * 100)
                context.draw(Text(label).font(.caption), at: CGPoint(x: rect.minX + 4, y: rect.minY - 12), anchor: .bottomLeading)
            }
        }
        .ignoresSafeArea()
    }
}

#Preview {
    ContentView()
        .environmentObject(CameraManager())
        .environmentObject(NetworkManager())
        .environmentObject(AnnotationStore())
}

import SwiftUI

@main
struct ManureDetectionApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(CameraManager())
                .environmentObject(NetworkManager())
                .environmentObject(AnnotationStore())
        }
    }
}

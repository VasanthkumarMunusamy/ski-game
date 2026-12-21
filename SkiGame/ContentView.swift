import SwiftUI
import SpriteKit
import PhotosUI
import UIKit

struct ContentView: View {
    @StateObject private var faceStore = FaceStore()
    @State private var scene: GameScene?
    @State private var isPlaying = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false

    var body: some View {
        ZStack {
            if isPlaying, let scene {
                SpriteView(scene: scene)
                    .ignoresSafeArea()
                VStack {
                    HStack {
                        Button("Menu") {
                            scene.stopRace()
                            isPlaying = false
                        }
                        .font(.headline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.35))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        Spacer()
                    }
                    .padding()
                    Spacer()
                }
            } else {
                menu
            }
        }
        .statusBarHidden(true)
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run { faceStore.setPhoto(image) }
                }
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { faceStore.setPhoto(image) }
            }
            .ignoresSafeArea()
        }
    }

    private var menu: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.35, green: 0.62, blue: 0.92),
                                    Color(red: 0.75, green: 0.88, blue: 1.0),
                                    .white],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()
                Text("SKI RACE")
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                Text("Dodge the trees. Hit the jumps.\nBeat your best time.")
                    .multilineTextAlignment(.center)
                    .font(.headline)
                    .foregroundColor(.white.opacity(0.95))
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)

                // Face preview / placeholder
                Group {
                    if let face = faceStore.faceImage {
                        Image(uiImage: face)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color(red: 1.0, green: 0.85, blue: 0.70)
                            Text("⛷️")
                                .font(.system(size: 64))
                        }
                    }
                }
                .frame(width: 130, height: 130)
                .clipShape(Circle())
                .overlay(Circle().stroke(.white, lineWidth: 5))
                .shadow(radius: 8)

                VStack(spacing: 12) {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label(faceStore.faceImage == nil ? "Use your face" : "Change photo",
                              systemImage: "photo.on.rectangle")
                            .font(.headline)
                            .frame(maxWidth: 280)
                            .padding(.vertical, 14)
                            .background(.white)
                            .foregroundColor(.blue)
                            .clipShape(Capsule())
                    }

                    Button {
                        showCamera = true
                    } label: {
                        Label("Take a selfie", systemImage: "camera")
                            .font(.headline)
                            .frame(maxWidth: 280)
                            .padding(.vertical, 14)
                            .background(.white.opacity(0.85))
                            .foregroundColor(.blue)
                            .clipShape(Capsule())
                    }

                    if faceStore.faceImage != nil {
                        Button("Remove photo") { faceStore.clearPhoto() }
                            .font(.subheadline)
                            .foregroundColor(.white)
                    }
                }

                Text("Your photo stays on this phone — it's cropped on-device and never uploaded.")
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)

                Button {
                    startGame()
                } label: {
                    Text("START RACE")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .frame(maxWidth: 300)
                        .padding(.vertical, 18)
                        .background(Color(red: 0.92, green: 0.25, blue: 0.20))
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .shadow(radius: 6)
                }

                Text("Drag your thumb to steer • 1500 m course")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                Spacer()
            }
            .padding()
        }
    }

    private func startGame() {
        let newScene = GameScene(size: CGSize(width: 390, height: 844))
        newScene.scaleMode = .resizeFill
        newScene.faceImage = faceStore.faceImage
        scene = newScene
        isPlaying = true
    }
}

/// Camera capture wrapper (front camera by default for selfies).
struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        if UIImagePickerController.isCameraDeviceAvailable(.front) {
            picker.cameraDevice = .front
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.onPick(info[.originalImage] as? UIImage)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPick(nil)
            parent.dismiss()
        }
    }
}

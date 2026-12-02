import SwiftUI
import PhotosUI

/// Profile card › Edit profile: first name, surname and a photo (from Photos,
/// taken with the camera, or removed). The photo stays on this iPhone
/// (`ProfilePhotoStore`); the avatar on Home and Profile shows it.
struct EditProfileView: View {
    @Bindable var vm: ProfileViewModel
    @State private var photos = ProfilePhotoStore.shared
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var pickedItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var saveTask: Task<Void, Never>?
    @State private var photoError: String?
    @State private var isReady = false
    @FocusState private var focused: Field?

    private enum Field { case first, last }

    var body: some View {
        List {
            Section {
                ProfileAvatar(size: 112, name: fullName)
                    .shadow(color: Elevation.high.color, radius: Elevation.high.radius, y: Elevation.high.y)
                    .frame(maxWidth: .infinity)
                    // Room for the shadow (blur 16, y 6): the row cut it off in a straight line.
                    .padding(.top, Spacing.sm)
                    .padding(.bottom, Spacing.xl)
                    .listRowBackground(Color.clear)
            }

            Section {
                Button { showLibrary = true } label: {
                    Label("Choose from Photos", systemImage: "photo.on.rectangle")
                }
                .accessibilityIdentifier("editProfile.choosePhoto")
                if CameraPhotoPicker.isAvailable {
                    Button { showCamera = true } label: { Label("Take photo", systemImage: "camera") }
                        .accessibilityIdentifier("editProfile.takePhoto")
                }
                if photos.hasPhoto {
                    Button(role: .destructive) {
                        photos.remove()
                        pickedItem = nil
                    } label: {
                        Label("Remove photo", systemImage: "trash").foregroundStyle(Color.brandDanger)
                    }
                    .accessibilityIdentifier("editProfile.removePhoto")
                }
                if let photoError {
                    Label(photoError, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote).foregroundStyle(Color.brandDanger)
                }
            } header: {
                Text("Photo")
            } footer: {
                Text("Your photo stays on this iPhone. It isn't synced to iCloud or sent anywhere.")
            }

            Section("Name") {
                TextField("First name", text: $firstName)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .first)
                    .submitLabel(.next)
                    .onSubmit { focused = .last }
                    // An AutoFill name arrives whole: go on to the surname.
                    .onChange(of: firstName) { old, new in
                        if focused == .first, new.count - old.count >= 2, lastName.isEmpty { focused = .last }
                    }
                    .accessibilityIdentifier("editProfile.firstName")
                TextField("Surname", text: $lastName)
                    .textContentType(.familyName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .last)
                    .submitLabel(.done)
                    .onSubmit { focused = nil; commitName(save: true) }
                    .accessibilityIdentifier("editProfile.surname")
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Edit profile")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !isReady else { return }
            let parts = vm.profile.name.split(separator: " ", maxSplits: 1)
            firstName = parts.first.map(String.init) ?? ""
            lastName = parts.count > 1 ? String(parts[1]) : ""
            isReady = true
        }
        .photosPicker(isPresented: $showLibrary, selection: $pickedItem, matching: .images, photoLibrary: .shared())
        .onChange(of: fullName) { _, _ in
            commitName()
            // Saved shortly after typing stops, so a closed app keeps the name.
            saveTask?.cancel()
            saveTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                commitName(save: true)
            }
        }
        .onDisappear { commitName(save: true) }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPhotoPicker { image in
                showCamera = false
                if let image { store(image) }
            }
            .ignoresSafeArea()
        }
    }

    private var fullName: String {
        [firstName, lastName].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }


    private func load(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            photoError = "That photo couldn't be opened. Try another one."
            return
        }
        store(image)
    }

    private func store(_ image: UIImage) {
        photoError = photos.save(image) ? nil : "The photo couldn't be saved. Check your iPhone's free space and try again."
    }

    /// The card updates as you type; the save (which tells the rest of the app) waits
    /// for Return or leaving the screen. `save()` skips when nothing changed.
    private func commitName(save: Bool = false) {
        guard isReady else { return }
        if vm.profile.name != fullName { vm.profile.name = fullName }
        if save { vm.save() }
    }
}

/// The system camera, for taking a profile photo.
struct CameraPhotoPicker: UIViewControllerRepresentable {
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .front
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void
        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish((info[.editedImage] ?? info[.originalImage]) as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}

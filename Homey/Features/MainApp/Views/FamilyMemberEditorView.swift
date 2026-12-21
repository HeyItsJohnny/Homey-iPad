import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

struct FamilyMemberEditorView: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var homes: HomeService
    @Environment(\.dismiss) private var dismiss
    let homeID: UUID
    let member: FamilyMemberRecord?
    let onSaved: () -> Void
    @State private var populated = false
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var displayName = ""
    @State private var avatarData: Data?
    @State private var selection: PhotosPickerItem?
    @State private var saving = false
    @State private var preparingPhoto = false
    @State private var error: String?
    @State private var attempt: SaveFamilyMemberParameters?
    @State private var activeTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                HomeyTheme.backgroundPrimary.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        TextField("First Name", text: $firstName).textContentType(.givenName).textFieldStyle(.roundedBorder)
                        TextField("Last Name", text: $lastName).textContentType(.familyName).textFieldStyle(.roundedBorder)
                        TextField("Display Name", text: $displayName).textFieldStyle(.roundedBorder)
                        if let avatarData, let image = FamilyMemberPhoto.preview(avatarData) {
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 72, height: 72).clipShape(Circle()).accessibilityLabel("Profile Photo")
                            Button("Remove Photo", role: .destructive) { self.avatarData = nil }
                        }
                        PhotosPicker(selection: $selection, matching: .images) { Label("Profile Photo", systemImage: "photo") }
                            .disabled(preparingPhoto)
                        if preparingPhoto { ProgressView("Preparing Photo") }
                        LabeledContent("Role", value: member?.role.displayName ?? "Member")
                        Text(member?.loginConnected == true ? "Login Connected" : "No Login Connected").foregroundStyle(HomeyTheme.textSecondary)
                        if let error { Text(error).foregroundStyle(HomeyTheme.danger) }
                        Button { activeTask = Task { await save() } } label: {
                            if saving { ProgressView().tint(.white) } else { Text("Save Family Member") }
                        }.buttonStyle(HomeyPrimaryButtonStyle())
                            .disabled(saving || preparingPhoto || firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }.padding(20).background(HomeyTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.card)).padding(18).disabled(saving)
                }
            }
            .navigationTitle(member == nil ? "Add Family Member" : "Edit Family Member")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) } }
            .interactiveDismissDisabled(saving)
            .onAppear {
                guard !populated else { return }
                populated = true
                firstName = member?.firstName ?? ""; lastName = member?.lastName ?? ""
                displayName = member?.displayName ?? ""; avatarData = member?.avatarData
            }
            .task(id: selection) { await loadPhoto() }
            .onChange(of: homes.selectedHomeID) { _, _ in activeTask?.cancel(); dismiss() }
            .onChange(of: authentication.currentUser?.id) { _, _ in activeTask?.cancel(); dismiss() }
            .onDisappear { activeTask?.cancel() }
        }
    }
    private func loadPhoto() async {
        guard let selected = selection else { return }
        preparingPhoto = true
        defer { preparingPhoto = false }
        do {
            guard let data = try await selected.loadTransferable(type: Data.self), data.count <= 20_000_000 else { throw FamilyMemberError.invalidResponse }
            let thumbnail = try await Task.detached(priority: .userInitiated) { try FamilyMemberPhoto.thumbnail(data) }.value
            try Task.checkCancellation()
            guard selection == selected else { return }
            avatarData = thumbnail
        } catch is CancellationError {} catch { self.error = "Choose a smaller photo and try again." }
    }
    private func save() async {
        guard !saving, homes.selectedHomeID == homeID, let actor = authentication.currentUser?.id,
              [HomeMemberRole.owner, .admin].contains(homes.selectedHomeRole(currentUserID: authentication.currentUser?.id) ?? .member) else { return }
        saving = true; error = nil
        defer { saving = false }
        let candidate = SaveFamilyMemberParameters(homeID: homeID, memberID: member?.id, requestID: attempt?.requestID ?? UUID(), revision: member?.revision,
            firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines), lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines), avatarBase64: avatarData?.base64EncodedString())
        if let attempt, candidate != attempt {
            // An uncertain write must be reconciled before editing its payload or issuing another creation.
            error = "Retry the original save, or close and refresh Family Members before making changes."; return
        }
        attempt = candidate
        do {
            _ = try await FamilyMemberService().save(candidate)
            guard authentication.currentUser?.id == actor, homes.selectedHomeID == homeID else { return }
            onSaved(); dismiss()
        } catch is CancellationError {} catch {
            self.error = error is FamilyMemberError ? error.localizedDescription : "Couldn't confirm the save. Retry without changing the fields, or refresh Family Members."
        }
    }
}

enum FamilyMemberPhoto {
    nonisolated static func preview(_ data: Data) -> UIImage? {
        guard data.count <= 16_384, data.starts(with: [0xff, 0xd8, 0xff]), let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              (1...4096).contains(width.intValue), (1...4096).contains(height.intValue),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
    nonisolated static func thumbnail(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { throw FamilyMemberError.invalidResponse }
        for quality in [0.7, 0.45, 0.25] {
            let result = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { throw FamilyMemberError.invalidResponse }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(destination), result.length <= 16_384 { return result as Data }
        }
        throw FamilyMemberError.invalidResponse
    }
}


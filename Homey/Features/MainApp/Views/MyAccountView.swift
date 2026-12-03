import PhotosUI
import SwiftUI
import UIKit

struct MyAccountView: View {
    @EnvironmentObject private var authenticationService: AuthenticationService
    @EnvironmentObject private var homeService: HomeService

    var onClose: () -> Void = {}
    var onShowInvitations: () -> Void = {}

    @State private var profileEditor: ProfileEditorSession?
    @StateObject private var photoUpdate = ProfilePhotoUpdate()
    @State private var photoPreparationID: UUID?
    @State private var photoLoadingTask: Task<Void, Never>?
    @State private var cameraImage: UIImage?
    @State private var isSavingProfile = false
    @State private var isShowingSaveTextFirst = false
    @State private var isShowingDiscardChanges = false

    private var isPhotoBusy: Bool {
        photoPreparationID != nil || photoUpdate.isUpdating || authenticationService.isUploadingAvatar
    }
    private var isProfileBusy: Bool { isPhotoBusy || isSavingProfile || authenticationService.isLoading }

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var displayName = ""
    @State private var originalValues: AccountProfileValues?
    @State private var isLoadingProfile = true
    @State private var successMessage: String?
    @State private var errorMessage: String?
    @State private var alertTitle = "Unable to Save Account"
    @State private var isShowingSaveError = false
    @State private var isShowingAvatarOptions = false
    @State private var isShowingPhotoPicker = false
    @State private var isShowingCamera = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var retryPhotoItem: PhotosPickerItem?

    private var pendingInvitationCount: Int {
        homeService.myPendingInvitations.count
    }

    private var currentValues: AccountProfileValues {
        AccountProfileValues(
            firstName: firstName,
            lastName: lastName,
            displayName: displayName
        )
    }

    private var hasUnsavedChanges: Bool {
        guard let originalValues else {
            return false
        }

        return currentValues != originalValues
    }

    private var canSave: Bool {
        hasUnsavedChanges
            && !currentValues.firstName.isEmpty
            && !currentValues.lastName.isEmpty
            && !currentValues.displayName.isEmpty
            && ProfileNameFormatter.displayNameError(displayName) == nil
            && !isProfileBusy
            && !isLoadingProfile
    }

    var body: some View {
        ZStack {
            HomeyTheme.backgroundPrimary
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header

                    if isLoadingProfile {
                        loadingCard
                    } else {
                        profileSummaryCard
                        SignInSecuritySettingsView()
                        invitationsCard
                    }
                }
                .padding(.horizontal, 34)
                .padding(.top, 34)
                .padding(.bottom, 38)
                .frame(maxWidth: 920, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .scrollIndicators(.hidden)
        }
        .task(id: authenticationService.currentUser?.id) {
            await loadAccountData()
        }
        .sheet(item: $profileEditor, onDismiss: clearEditorState) { _ in
            editorContent
                .presentationSizing(.form)
        }
        .onChange(of: authenticationService.currentUser?.id) { _, _ in closeEditor() }
        .onChange(of: authenticationService.authenticationState) { _, state in
            if state != .authenticated { closeEditor() }
        }
        .alert(alertTitle, isPresented: Binding(
            get: { isShowingSaveError && profileEditor == nil },
            set: { isShowingSaveError = $0 }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "We could not update your account. Please try again.")
        }
    }

    private var profileSummaryCard: some View {
        VStack(spacing: 18) {
            AvatarView(imageURL: authenticationService.currentUser?.avatarURL,
                initials: authenticationService.currentUser?.initials ?? "HM", size: 112,
                accessibilityLabel: "Profile photo")
            Text(authenticationService.currentUser?.preferredDisplayName ?? "My Account")
                .font(.title2.bold())
            if let user = authenticationService.currentUser {
                if user.generatedDisplayName != user.preferredDisplayName {
                    Text(user.generatedDisplayName).foregroundStyle(HomeyTheme.textSecondary)
                }
                Text(user.email).font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
            }
            Button("Edit Profile") {
                guard let accountID = authenticationService.currentUser?.id, !isProfileBusy else { return }
                populateProfileFields()
                photoUpdate.reset()
                profileEditor = ProfileEditorSession(accountID: accountID)
            }
            .buttonStyle(HomeySecondaryButtonStyle())
            .disabled(isProfileBusy || isLoadingProfile)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }

    private var editorContent: some View {
        NavigationStack {
            ScrollView {
                profileCard
                    .disabled(isProfileBusy)
                    .padding(20)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
            }
            .background(HomeyTheme.backgroundPrimary)
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(hasUnsavedChanges || photoUpdate.pendingAction != nil ? "Cancel" : "Done") {
                        if hasUnsavedChanges || photoUpdate.pendingAction != nil {
                            isShowingDiscardChanges = true
                        } else { closeEditor() }
                    }
                    .disabled(isProfileBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await saveAccount() }
                    } label: {
                        if isSavingProfile { ProgressView().accessibilityLabel("Saving profile") }
                        else { Text("Save") }
                    }
                    .disabled(!canSave)
                    .accessibilityLabel("Save Profile")
                }
            }
        }
        .tint(HomeyTheme.primary)
        .interactiveDismissDisabled(isProfileBusy || hasUnsavedChanges || photoUpdate.pendingAction != nil)
        .confirmationDialog("Profile Photo", isPresented: $isShowingAvatarOptions, titleVisibility: .visible) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take Photo") { isShowingCamera = true }
            }
            Button("Choose from Photo Library") {
                // A cancelled new picker must not silently retry the previous photo.
                selectedPhotoItem = nil
                isShowingPhotoPicker = true
            }
            if authenticationService.currentUser?.avatarURL != nil {
                Button("Remove Photo", role: .destructive) { Task { await removeAvatar() } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $isShowingPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .sheet(isPresented: $isShowingCamera, onDismiss: {
            guard let image = cameraImage else { return }
            cameraImage = nil
            Task { await uploadAvatar(image) }
        }) {
            CameraImagePicker { image in cameraImage = image }.ignoresSafeArea()
        }
        .onChange(of: selectedPhotoItem) { _, item in
            if item != nil { startLoadingSelectedPhoto() }
        }
        .onChange(of: isShowingPhotoPicker) { _, presented in
            if !presented { startLoadingSelectedPhoto() }
        }
        .confirmationDialog("Discard Changes?", isPresented: $isShowingDiscardChanges, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) { closeEditor() }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("Your unsaved profile edits and any photo waiting to retry will be discarded.")
        }
        .alert("Save Profile Changes First", isPresented: $isShowingSaveTextFirst) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Save your profile details using Save before changing your photo. Your edits are still here.")
        }
        .alert(alertTitle, isPresented: $isShowingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "We could not update your account. Please try again.")
        }
    }

    private func closeEditor() {
        guard profileEditor != nil else { return }
        profileEditor = nil
        clearEditorState()
    }

    private func clearEditorState() {
        photoLoadingTask?.cancel(); photoLoadingTask = nil
        photoPreparationID = nil
        photoUpdate.reset()
        selectedPhotoItem = nil; retryPhotoItem = nil; cameraImage = nil
        isShowingAvatarOptions = false; isShowingPhotoPicker = false; isShowingCamera = false
        isShowingSaveError = false; isShowingSaveTextFirst = false; isShowingDiscardChanges = false
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("My Account")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                Text("Manage your personal profile and account preferences.")
                    .font(.title3)
                    .foregroundStyle(HomeyTheme.textSecondary)
            }

            Spacer()

            Button {
                onClose()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.primary)
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
                .background(HomeyTheme.surfacePrimary, in: Capsule())
                .overlay {
                    Capsule()
                        .stroke(HomeyTheme.borderSubtle, lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(HomeyTheme.primary)
                .accessibilityLabel("Loading account information")

            Text("Loading account information...")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 24) {
            profileAvatarHeader

            sectionHeading(
                title: "Profile Information",
                subtitle: "These details are saved to your Homey profile."
            )

            VStack(spacing: 18) {
                MyAccountTextField(
                    label: "First Name",
                    supportingText: "Your given name.",
                    text: firstNameInput,
                    textContentType: .givenName,
                    accessibilityLabel: "First Name field"
                )

                MyAccountTextField(
                    label: "Last Name",
                    supportingText: "Your family name.",
                    text: lastNameInput,
                    textContentType: .familyName,
                    accessibilityLabel: "Last Name field"
                )

                MyAccountTextField(
                    label: "Display Name",
                    supportingText: "This is how your name appears in Homey.",
                    text: $displayName,
                    textContentType: .name,
                    accessibilityLabel: "Display Name field"
                )
            }

            accountInformation

            if let successMessage {
                MyAccountStatusBanner(message: successMessage)
                    .transition(.opacity)
            }

            if currentValues.firstName.isEmpty && hasUnsavedChanges {
                MyAccountErrorBanner(message: "Enter your first name.")
            } else if currentValues.lastName.isEmpty && hasUnsavedChanges {
                MyAccountErrorBanner(message: "Enter your last name.")
            }
            if let message = ProfileNameFormatter.displayNameError(displayName) {
                MyAccountErrorBanner(message: message)
            }

        }
        .padding(28)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }

    private var profileAvatarHeader: some View {
        VStack(spacing: 12) {
            Button {
                if canChangePhoto() { isShowingAvatarOptions = true }
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    AvatarView(
                        imageURL: authenticationService.currentUser?.avatarURL,
                        initials: authenticationService.currentUser?.initials ?? "HM",
                        size: 132,
                        accentColor: HomeyTheme.primary,
                        borderColor: HomeyTheme.surfacePrimary,
                        borderWidth: 4,
                        isLoading: isPhotoBusy,
                        accessibilityLabel: "Profile photo"
                    )

                    ZStack {
                        Circle()
                            .fill(HomeyTheme.primary)
                            .frame(width: 38, height: 38)
                            .shadow(color: HomeyTheme.textPrimary.opacity(0.16), radius: 8, x: 0, y: 4)

                        Image(systemName: "camera.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .accessibilityHidden(true)
                    }
                    .overlay {
                        Circle()
                            .stroke(HomeyTheme.surfacePrimary, lineWidth: 3)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(isProfileBusy)
            .accessibilityLabel("Change profile photo")

            if let action = photoUpdate.pendingAction, !isPhotoBusy {
                Button("Retry Photo Update") { Task { await savePhotoChange(action) } }
                    .frame(minHeight: 44)
            } else if let item = retryPhotoItem, !isPhotoBusy {
                Button("Retry Loading Photo") {
                    selectedPhotoItem = item
                    startLoadingSelectedPhoto()
                }.frame(minHeight: 44)
            }
            Text("Change Photo")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var accountInformation: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeading(
                title: "Account Information",
                subtitle: "Email changes are not available yet."
            )

            HStack(spacing: 12) {
                Image(systemName: "envelope")
                    .foregroundStyle(HomeyTheme.textSecondary)
                    .accessibilityHidden(true)

                Text(authenticationService.currentUser?.email ?? "Email unavailable")
                    .font(.body.weight(.medium))
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .lineLimit(1)

                Spacer()

                Text("Read Only")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(HomeyTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(HomeyTheme.backgroundPrimary.opacity(0.72), in: Capsule())
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .background(HomeyTheme.backgroundPrimary.opacity(0.62), in: RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous)
                    .stroke(HomeyTheme.borderSubtle, lineWidth: 1)
            }
            .accessibilityLabel("Email, \(authenticationService.currentUser?.email ?? "unavailable"), read only")
        }
    }

    private var invitationsCard: some View {
        Button(action: onShowInvitations) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous)
                        .fill(HomeyTheme.primarySoft)
                        .frame(width: 54, height: 54)

                    Image(systemName: "envelope.badge")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(HomeyTheme.primary)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 10) {
                        Text("Home Invitations")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(HomeyTheme.textPrimary)

                        if pendingInvitationCount > 0 {
                            Text("\(pendingInvitationCount) Pending")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(HomeyTheme.primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(HomeyTheme.primarySoft, in: Capsule())
                        }
                    }

                    Text("View invitations to join another home.")
                        .font(.subheadline)
                        .foregroundStyle(HomeyTheme.textSecondary)
                }

                Spacer()

                if homeService.isLoadingMyInvitations {
                    ProgressView()
                        .tint(HomeyTheme.primary)
                        .accessibilityLabel("Loading Home invitations")
                } else {
                    Image(systemName: "chevron.right")
                        .font(.body.weight(.bold))
                        .foregroundStyle(HomeyTheme.textSecondary.opacity(0.7))
                }
            }
            .padding(22)
            .contentShape(RoundedRectangle(cornerRadius: HomeyRadius.page, style: .continuous))
        }
        .buttonStyle(.plain)
        .dashboardCard(cornerRadius: HomeyRadius.page)
        .accessibilityLabel("Home Invitations, \(pendingInvitationCount) pending")
    }

    private func sectionHeading(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(HomeyTheme.textPrimary)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(HomeyTheme.textSecondary)
        }
    }

    private func loadAccountData() async {
        guard let userID = authenticationService.currentUser?.id else {
            isLoadingProfile = false
            presentError(title: "Unable to Load Account", message: "Your session has expired. Please sign in again.")
            return
        }

        isLoadingProfile = true
        await authenticationService.refreshCurrentUserProfile()
        guard !Task.isCancelled, authenticationService.currentUser?.id == userID else { return }
        populateProfileFields()
        await homeService.loadMyPendingInvitations(for: userID)
        isLoadingProfile = false
    }

    private func populateProfileFields() {
        guard let profile = authenticationService.currentUser else {
            return
        }

        let loadedValues = AccountProfileValues(
            firstName: profile.firstName ?? "",
            lastName: profile.lastName ?? "",
            displayName: profile.displayName ?? ""
        )

        firstName = loadedValues.firstName
        lastName = loadedValues.lastName
        displayName = loadedValues.displayName
        originalValues = loadedValues
        successMessage = nil
        errorMessage = nil
    }

    private func saveAccount() async {
        guard ProfileNameFormatter.displayNameError(displayName) == nil else { return }
        guard canSave, let userID = authenticationService.currentUser?.id else {
            return
        }

        guard let editor = profileEditor else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        successMessage = nil
        errorMessage = nil

        let didSave = await authenticationService.updateCurrentUserProfile(
            firstName: firstName,
            lastName: lastName,
            displayName: currentValues.displayName
        )

        guard !Task.isCancelled, isCurrentEditor(editor), authenticationService.currentUser?.id == userID else { return }
        if didSave {
            populateProfileFields()
            await refreshSelectedHomeMembers()
            guard !Task.isCancelled, isCurrentEditor(editor), authenticationService.currentUser?.id == userID else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                successMessage = "Account updated."
            }
        } else {
            presentError(
                title: "Unable to Save Account",
                message: authenticationService.errorMessage ?? "We could not update your account. Please try again."
            )
        }
    }

    private func isCurrentEditor(_ editor: ProfileEditorSession) -> Bool {
        profileEditor?.id == editor.id && authenticationService.currentUser?.id == editor.accountID
            && authenticationService.authenticationState == .authenticated
    }

    private func canChangePhoto() -> Bool {
        guard let editor = profileEditor, isCurrentEditor(editor), !photoUpdate.isUpdating,
              !authenticationService.isUploadingAvatar, !isSavingProfile, !authenticationService.isLoading else { return false }
        guard !hasUnsavedChanges else { isShowingSaveTextFirst = true; return false }
        return true
    }

    private func startLoadingSelectedPhoto() {
        guard !isShowingPhotoPicker, let item = selectedPhotoItem, !photoUpdate.isUpdating else { return }
        photoLoadingTask?.cancel()
        photoLoadingTask = Task { await loadSelectedPhoto(item) }
    }

    private func loadSelectedPhoto(_ item: PhotosPickerItem?) async {
        guard let item, let editor = profileEditor, canChangePhoto() else { return }
        let preparation = UUID()
        photoPreparationID = preparation
        retryPhotoItem = item
        photoUpdate.reset()
        defer { if photoPreparationID == preparation { photoPreparationID = nil } }
        do {
            let data = try await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, isCurrentEditor(editor), selectedPhotoItem == item else { return }
            guard let data, let image = UIImage(data: data) else {
                presentError(title: "Unable to Update Photo", message: "We could not read that image. Please choose another photo.")
                return
            }
            await uploadAvatar(image)
        } catch {
            guard !Task.isCancelled, isCurrentEditor(editor) else { return }
            presentError(title: "Unable to Update Photo", message: "We could not read that image. Please try again or choose another photo.")
        }
    }

    private func uploadAvatar(_ image: UIImage) async {
        guard canChangePhoto() else { return }
        guard let imageData = AvatarImageProcessor.jpegData(from: image) else {
            presentError(title: "Unable to Update Photo", message: "We could not prepare that image. Please choose another photo.")
            return
        }
        await savePhotoChange(.upload(imageData))
    }

    private func removeAvatar() async {
        guard canChangePhoto() else { return }
        await savePhotoChange(.remove)
    }

    private func savePhotoChange(_ action: ProfilePhotoAction) async {
        guard let editor = profileEditor, canChangePhoto() else { return }
        successMessage = nil
        errorMessage = nil
        let outcome = await photoUpdate.perform(action, isCurrent: { isCurrentEditor(editor) }, save: { action in
            switch action {
            case .upload(let data): return await authenticationService.uploadCurrentUserAvatar(imageData: data)
            case .remove: return await authenticationService.removeCurrentUserAvatar()
            }
        }, refresh: { await refreshSelectedHomeMembers() })
        guard isCurrentEditor(editor) else { return }
        switch outcome {
        case .succeeded:
            // This closes only the editor sheet, leaving the existing Profile destination selected.
            closeEditor()
        case .failed:
            presentError(title: "Unable to Update Photo",
                message: authenticationService.errorMessage ?? "We could not update your profile photo. Please try again.")
        case .ignored:
            break
        }
    }

    private func refreshSelectedHomeMembers() async {
        guard let selectedHome = homeService.selectedHome(),
              let currentUser = authenticationService.currentUser else {
            return
        }

        await homeService.refreshMembers(for: selectedHome.id, currentUser: currentUser)
    }

    private func presentError(title: String, message: String) {
        alertTitle = title
        errorMessage = message
        isShowingSaveError = true
    }

    // Field setters distinguish user edits from profile population. Assigning
    // loaded values directly never invokes autofill.
    private var firstNameInput: Binding<String> {
        Binding(get: { firstName }, set: { value in
            guard value != firstName else { return }
            firstName = value
            fillBlankDisplayNameAfterNameChange()
        })
    }

    private var lastNameInput: Binding<String> {
        Binding(get: { lastName }, set: { value in
            guard value != lastName else { return }
            lastName = value
            fillBlankDisplayNameAfterNameChange()
        })
    }

    private func fillBlankDisplayNameAfterNameChange() {
        displayName = ProfileNameFormatter.displayNameAfterNameChange(
            displayName: displayName, firstName: firstName, lastName: lastName
        )
    }

}

private struct ProfileEditorSession: Identifiable {
    let id = UUID()
    let accountID: UUID
}

private struct AccountProfileValues: Equatable {
    let firstName: String
    let lastName: String
    let displayName: String

    init(firstName: String, lastName: String, displayName: String) {
        self.firstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.lastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct MyAccountTextField: View {
    let label: String
    let supportingText: String
    @Binding var text: String
    let textContentType: UITextContentType
    let accessibilityLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(HomeyTheme.textPrimary)

                Text(supportingText)
                    .font(.caption)
                    .foregroundStyle(HomeyTheme.textSecondary)
            }

            TextField(label, text: $text)
                .textContentType(textContentType)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled(true)
                .font(.body.weight(.medium))
                .foregroundStyle(HomeyTheme.textPrimary)
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .background(HomeyTheme.backgroundPrimary.opacity(0.62), in: RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous)
                        .stroke(HomeyTheme.borderSubtle, lineWidth: 1)
                }
                .accessibilityLabel(accessibilityLabel)
        }
    }
}

private struct MyAccountStatusBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(HomeyTheme.success)
                .accessibilityHidden(true)

            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.textPrimary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HomeyTheme.success.opacity(0.14), in: RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))
        .accessibilityLabel(message)
    }
}

private struct MyAccountErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(HomeyTheme.danger)
                .accessibilityHidden(true)

            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HomeyTheme.danger.opacity(0.10), in: RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))
        .accessibilityLabel(message)
    }
}

private struct CameraImagePicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    let onImagePicked: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraImagePicker

        init(parent: CameraImagePicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let editedImage = info[.editedImage] as? UIImage
            let originalImage = info[.originalImage] as? UIImage

            if let image = editedImage ?? originalImage {
                parent.onImagePicked(image)
            }

            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

private enum AvatarImageProcessor {
    static func jpegData(from image: UIImage, targetPixelSize: CGFloat = 512, compressionQuality: CGFloat = 0.82) -> Data? {
        let normalizedImage = normalized(image)
        let squareImage = squareCrop(normalizedImage)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let targetSize = CGSize(width: targetPixelSize, height: targetPixelSize)
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let resizedImage = renderer.image { _ in
            UIColor.white.setFill()
            UIBezierPath(rect: CGRect(origin: .zero, size: targetSize)).fill()
            squareImage.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        return resizedImage.jpegData(compressionQuality: compressionQuality)
    }

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else {
            return image
        }

        let renderer = UIGraphicsImageRenderer(size: image.size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func squareCrop(_ image: UIImage) -> UIImage {
        let originalSize = image.size
        let sideLength = min(originalSize.width, originalSize.height)
        let cropRect = CGRect(
            x: (originalSize.width - sideLength) / 2,
            y: (originalSize.height - sideLength) / 2,
            width: sideLength,
            height: sideLength
        )

        guard let cgImage = image.cgImage?.cropping(to: cropRect.scaled(by: image.scale)) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
}

private extension CGRect {
    func scaled(by scale: CGFloat) -> CGRect {
        CGRect(
            x: origin.x * scale,
            y: origin.y * scale,
            width: size.width * scale,
            height: size.height * scale
        )
    }
}

#Preview("My Account") {
    MyAccountView()
        .environmentObject(AuthenticationService())
        .environmentObject(DeviceUnlockService())
        .environmentObject(HomeService())
}

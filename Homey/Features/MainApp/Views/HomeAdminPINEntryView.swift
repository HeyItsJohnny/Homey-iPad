import SwiftUI

/// The existing Homey keypad and verified controller, shared by personal and restricted presentations.
struct HomeAdminPINEntryView: View {
    let homeID: UUID?
    @ObservedObject var controller: HomeAdminAccessController
    var title = "Admin Access"
    var forceVertical = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 34
    @ScaledMetric(relativeTo: .title) private var digitSize = 30
    @State private var enteredPIN = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title)
                    .font(.system(size: titleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                Text("Enter an Owner or Admin PIN to continue.")
                    .font(.title3)
                    .foregroundStyle(HomeyTheme.textSecondary)
            }
            .padding(.trailing, forceVertical || horizontalSizeClass == .compact ? 0 : 78)

            Group {
                if forceVertical || horizontalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 24) { status; numericKeypad.frame(maxWidth: 360) }
                } else {
                    HStack(spacing: 48) { status; numericKeypad.frame(width: 360) }
                }
            }
            .padding(.horizontal, forceVertical || horizontalSizeClass == .compact ? 16 : 54)
            .padding(.vertical, 38)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .dashboardCard(cornerRadius: HomeyRadius.page)
        }
        .onChange(of: controller.state) { _, state in if state != .locked { enteredPIN = "" } }
        .onChange(of: homeID) { _, _ in enteredPIN = "" }
        .onDisappear { enteredPIN = "" }
    }
    private var status: some View {
                VStack(spacing: 22) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 48, weight: .semibold))
                        .foregroundStyle(HomeyTheme.primary)
                        .frame(width: 96, height: 96)
                        .background(HomeyTheme.primarySoft, in: RoundedRectangle(cornerRadius: HomeyRadius.page, style: .continuous))

                    HStack(spacing: 18) {
                        ForEach(0..<4, id: \.self) { index in
                            Circle()
                                .fill(index < enteredPIN.count ? HomeyTheme.primary : HomeyTheme.borderSubtle)
                                .frame(width: 18, height: 18)
                        }
                    }
                    .accessibilityLabel("\(enteredPIN.count) of 4 PIN digits entered")

                    if controller.isVerifying {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(HomeyTheme.primary)
                            Text("Verifying…")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(HomeyTheme.textSecondary)
                    } else if let retry = controller.retryAfter {
                        Text("Try again after \(retry.formatted(date: .omitted, time: .standard)).")
                            .font(.headline).foregroundStyle(HomeyTheme.danger)
                            .multilineTextAlignment(.center)
                    } else if let errorMessage = controller.errorMessage {
                        Text(errorMessage)
                            .font(.headline)
                            .foregroundStyle(HomeyTheme.danger)
                            .multilineTextAlignment(.center)
                    } else {
                        Text("Use the keypad to enter your 4-digit PIN.")
                            .font(.subheadline)
                            .foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity)
    }

    private var numericKeypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
            ForEach(1...9, id: \.self) { digit in
                keypadButton(title: String(digit)) {
                    enterDigit(String(digit))
                }
            }

            Color.clear
                .frame(height: 72)
                .accessibilityHidden(true)

            keypadButton(title: "0") {
                enterDigit("0")
            }

            Button {
                guard !controller.isVerifying, !enteredPIN.isEmpty else { return }
                controller.beginPINEntry()
                enteredPIN.removeLast()
            } label: {
                Image(systemName: "delete.left.fill")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(HomeyTheme.primary)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(HomeyTheme.primarySoft, in: RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(controller.isVerifying || controller.retryAfter != nil)
            .accessibilityLabel("Backspace")
        }
    }

    private func keypadButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: digitSize, weight: .bold, design: .rounded))
                .foregroundStyle(HomeyTheme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 72)
                .background(HomeyTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous)
                        .stroke(HomeyTheme.borderSubtle, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(controller.isVerifying || controller.retryAfter != nil)
        .accessibilityLabel(title)
    }

    private func enterDigit(_ digit: String) {
        guard !controller.isVerifying, controller.retryAfter == nil,
              enteredPIN.count < 4,
              let homeID else {
            return
        }

        controller.beginPINEntry()
        enteredPIN.append(digit)

        guard enteredPIN.count == 4 else { return }
        let submittedPIN = enteredPIN
        enteredPIN = ""
        Task {
            await controller.unlock(homeID: homeID, pin: submittedPIN)
        }
    }

}

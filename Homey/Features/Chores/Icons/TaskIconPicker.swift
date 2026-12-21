// UI by Made Good Designs (category-grid reference only): https://madegooddesigns.com/inspiration/ui/ecommerce-website-mobile-playful-0fd17bf30b56
// Native Homey Sky and Sand controls and tokens are authoritative.
import SwiftUI

struct TaskIconTile: View {
    let key: String?
    var size: CGFloat = 72
    private var icon: TaskIcon { TaskIconCatalog.display(key) }
    var body: some View {
        Image(icon.asset).renderingMode(.template).resizable().scaledToFit().padding(size * 0.2)
            .frame(width: size, height: size)
            .foregroundStyle(HomeyTheme.primary)
            .background(HomeyTheme.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            .accessibilityLabel(icon.label)
    }
}

struct TaskIconField: View {
    @Binding var selection: String?
    @State private var showingPicker = false
    var body: some View {
        Button { showingPicker = true } label: {
            HStack(spacing: 12) {
                TaskIconTile(key: selection, size: 48).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Icon").font(.subheadline.weight(.semibold))
                    Text(selection == nil ? "Default" : TaskIconCatalog.display(selection).label)
                        .font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }.frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(HomeyTheme.textPrimary)
            .disabled(!TaskIconActivation.hostedContractsVerified)
            .accessibilityLabel("Icon, \(selection == nil ? "Default" : TaskIconCatalog.display(selection).label)")
            .accessibilityHint(TaskIconActivation.hostedContractsVerified ? "Choose an icon" : "Icon selection will be available after setup")
            .sheet(isPresented: $showingPicker) { TaskIconPicker(selection: $selection) }
    }
}

struct TaskIconPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selection: String?
    @State private var query = ""
    @State private var category: String?
    private var options: [TaskIcon] { TaskIconCatalog.filtered(query: query, category: category) }

    private func select(_ key: String?) {
        guard TaskIconActivation.hostedContractsVerified else { return }
        // Update only the parent editor's draft; its Save action owns persistence.
        selection = key
        dismiss()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Category", selection: $category) {
                        Text("All Categories").tag(String?.none)
                        ForEach(TaskIconCatalog.categories, id: \.self) { Text($0).tag(Optional($0)) }
                    }.pickerStyle(.menu).tint(HomeyTheme.primary)
                    Button { select(nil) } label: {
                        HStack {
                            TaskIconTile(key: nil).accessibilityHidden(true)
                            Text("Default").foregroundStyle(HomeyTheme.textPrimary)
                            Spacer()
                            if selection == nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(HomeyTheme.primary) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selection == nil ? .isSelected : [])
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 96), alignment: .top)], spacing: 18) {
                        ForEach(options) { icon in
                            Button { select(icon.id) } label: {
                                VStack(spacing: 8) {
                                    TaskIconTile(key: icon.id, size: 72).accessibilityHidden(true)
                                        .overlay(alignment: .topTrailing) {
                                            if selection == icon.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(HomeyTheme.primary).background(.background, in: Circle()) }
                                        }
                                    Text(icon.label).font(.caption).foregroundStyle(HomeyTheme.textPrimary)
                                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                }.frame(maxWidth: .infinity, minHeight: 100).padding(4)
                                    .background(selection == icon.id ? HomeyTheme.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 18))
                                    .overlay { RoundedRectangle(cornerRadius: 18).stroke(selection == icon.id ? HomeyTheme.primary : .clear, lineWidth: 2) }
                            }.buttonStyle(.plain).accessibilityLabel(icon.label).accessibilityAddTraits(selection == icon.id ? .isSelected : [])
                        }
                    }
                    if options.isEmpty { ContentUnavailableView.search(text: query) }
                }.padding(18)
            }.background(HomeyTheme.backgroundPrimary)
                .searchable(text: $query, prompt: "Search icons")
                .navigationTitle("Choose Icon").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
        }
    }
}

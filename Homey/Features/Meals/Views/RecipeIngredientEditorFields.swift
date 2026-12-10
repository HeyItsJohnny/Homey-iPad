import SwiftUI

/// Draft fields only. Import parsing and private OCR evidence never enter this view.
struct RecipeIngredientEditorFields: View {
    @Binding var ingredient: MealEditorIngredient
    let sections: [String]
    var isCompactReview = false
    var reviewFocus: FocusState<Bool>.Binding? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    private func edit(_ key: WritableKeyPath<MealEditorIngredient, String>) -> Binding<String> {
        Binding(get: { ingredient[keyPath: key] }, set: { ingredient.edit(key, value: $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            field("Ingredient Name") {
                focusable(TextField("Ingredient name", text: edit(\.name), axis: .vertical)
                    .lineLimit(1...6).accessibilityLabel("Ingredient Name"))
            }
            if typeSize.isAccessibilitySize || sizeClass == .compact {
                quantityField
                unitField
            } else {
                HStack(alignment: .top, spacing: 16) {
                    quantityField
                    unitField
                }
            }
            if !isCompactReview && !ingredient.reviewReasons.isEmpty {
                Label("Check this ingredient", systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
            }
            if !isCompactReview {
                DisclosureGroup("Details") {
                    VStack(alignment: .leading, spacing: 16) {
                        field("Preparation") {
                            TextField("Optional preparation", text: edit(\.preparation), axis: .vertical)
                                .lineLimit(1...4).accessibilityLabel("Preparation")
                        }
                        field("Section") {
                            TextField("Ingredient section", text: $ingredient.sectionName)
                                .accessibilityLabel("Section")
                            if !sections.isEmpty {
                                Menu("Choose section") {
                                    ForEach(sections, id: \.self) { section in
                                        Button(section) { ingredient.sectionName = section }
                                    }
                                }.frame(minHeight: 44)
                            }
                        }
                        field("Private Notes") {
                            TextField("Optional notes", text: $ingredient.notes, axis: .vertical)
                                .lineLimit(2...6).accessibilityLabel("Private Notes")
                        }
                        Toggle("Optional ingredient", isOn: $ingredient.isOptional)
                            .frame(minHeight: 44)
                    }.padding(.top, 12)
                }
            }
        }
        .font(.body.weight(.regular))
        .textFieldStyle(.roundedBorder)
        .foregroundStyle(HomeyTheme.textPrimary)
        .tint(HomeyTheme.primary)
    }

    private var quantityField: some View {
        field("Quantity") {
            focusable(TextField("e.g. 1/4 or to taste", text: edit(\.quantityText))
                .keyboardType(.default).autocorrectionDisabled()
                .textInputAutocapitalization(.never).accessibilityLabel("Quantity"))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unitField: some View {
        field("Unit") {
            focusable(TextField("Optional unit", text: edit(\.unit), axis: .vertical)
                .lineLimit(1...3).autocorrectionDisabled()
                .textInputAutocapitalization(.never).accessibilityLabel("Unit"))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func focusable<Content: View>(_ content: Content) -> some View {
        if let reviewFocus { content.focused(reviewFocus) }
        else { content }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(HomeyTheme.textSecondary)
            content().frame(minHeight: 44)
        }
    }
}

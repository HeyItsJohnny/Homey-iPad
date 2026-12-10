import SwiftUI

/// The scanner's existing destination picker, with its entire Sky & Sand row as the menu label.
struct RecipeDestinationSelector: View {
    @Binding var destination: RecipeSaveDestination

    private var selectedDestinationTitle: String {
        switch destination {
        case .home: "Home Recipes"
        case .community: "Community Recipes"
        case .homeAndCommunity: "Home & Community"
        }
    }

    var body: some View {
        Menu {
            Picker("Save to", selection: $destination) {
                Text("Home Recipes").tag(RecipeSaveDestination.home)
                Text("Community Recipes").tag(RecipeSaveDestination.community)
                Text("Home & Community").tag(RecipeSaveDestination.homeAndCommunity)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "person.2").font(.system(size: 21, weight: .medium))
                    .foregroundStyle(HomeyTheme.peach).frame(width: 44, height: 44)
                    .background(HomeyTheme.peach.opacity(0.11), in: Circle()).accessibilityHidden(true)
                Text(selectedDestinationTitle)
                    .font(.body).foregroundStyle(HomeyTheme.primary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    .foregroundStyle(HomeyTheme.primary).accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeyTheme.peach.opacity(0.055), in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).stroke(HomeyTheme.peach.opacity(0.18)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Save to")
        .accessibilityValue(selectedDestinationTitle)
        .accessibilityIdentifier("recipeDestination")
    }
}

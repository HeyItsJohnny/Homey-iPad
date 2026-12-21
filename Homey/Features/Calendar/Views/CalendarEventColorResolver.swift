import SwiftUI

enum CalendarEventColorResolver {
    static func color(
        for event: CalendarEvent,
        categories: [CalendarCategory],
        fallback: Color = HomeyTheme.primary
    ) -> Color {
        if event.isExternalEvent { return HomeyTheme.success }
        guard let category = category(for: event, categories: categories),
              let color = Color(hex: category.colorHex) else {
            #if DEBUG
            print("Calendar event color fallback used")
            #endif
            return fallback
        }

        #if DEBUG
        print("[Homey] CalendarEventColorResolver: diagnostic context omitted.")
        #endif
        return color
    }

    static func category(for event: CalendarEvent, categories: [CalendarCategory]) -> CalendarCategory? {
        guard let categoryId = event.categoryId else {
            return nil
        }

        return categories.first { $0.id == categoryId }
    }
}

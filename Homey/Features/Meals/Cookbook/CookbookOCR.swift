import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

nonisolated struct CookbookImage: Sendable {
    let data: Data
}
nonisolated struct CookbookRecognizedText: Sendable {
    let text: String
    let confidence: Double
}
nonisolated enum CookbookImageProcessing {
    static let maximumInputBytes = 20 * 1024 * 1024
    static func prepare(file: URL) throws -> CookbookImage {
        let count = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
        guard count <= maximumInputBytes, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { throw CookbookError.imageTooLarge }
        return try prepare(source: source)
    }
    static func prepare(data: Data) throws -> CookbookImage {
        guard data.count <= maximumInputBytes, let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw CookbookError.imageTooLarge }
        return try prepare(source: source)
    }
    private static func prepare(source: CGImageSource) throws -> CookbookImage {
        func image(_ size: Int) throws -> CGImage {
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: size,
                kCGImageSourceShouldCacheImmediately: true]
            guard let result = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw CookbookError.imageTooLarge }
            return result
        }
        func jpeg(_ image: CGImage, quality: Double) throws -> Data {
            let result = NSMutableData()
            guard let target = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { throw CookbookError.imageTooLarge }
            CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(target) else { throw CookbookError.imageTooLarge }
            return result as Data
        }
        // Orientation is baked into the JPEG; Vision can safely use .up afterwards.
        let data = try jpeg(image(2400), quality: 0.82)
        guard data.count <= 2400_000 else { throw CookbookError.imageTooLarge }
        return .init(data: data)
    }
    static func recognize(_ data: Data) async throws -> CookbookRecognizedText {
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            var best: CookbookRecognizedText?
            for orientation: CGImagePropertyOrientation in [.up, .right, .down, .left] {
                try Task.checkCancellation()
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                request.automaticallyDetectsLanguage = true
                try VNImageRequestHandler(data: data, orientation: orientation).perform([request])
                try Task.checkCancellation()
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
                let text = lines.map(\.string).joined(separator: "\n")
                guard text.count <= 20_000, text.utf8.count <= 64_000 else { throw CookbookError.imageTooLarge }
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let confidence = lines.reduce(0.0) { $0 + Double($1.confidence) } / Double(max(1, lines.count))
                if confidence > (best?.confidence ?? -1) { best = .init(text: text, confidence: confidence) }
                if confidence >= 0.75 { break }
            }
            guard let best else { throw CookbookError.emptyOCR }
            return best
        }
        return try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
    }
}

/// Conservative local evidence. Never guesses a quantity from the middle of a line.
@MainActor enum CookbookOCREvidence {
    static func draft(text: String, book: CookbookBook) -> MealEditorDraft {
        var draft = MealEditorDraft(); draft.description = ""
        draft.source = .init(type: .cookbook, title: book.title, author: book.author, pageNumber: book.pageNumber, url: nil)
        draft.sourceName = book.title; draft.sourceURL = ""; draft.ingredients = []; draft.steps = []
        var section = 0
        var ingredientSection = "Ingredients"
        var instructionSection: String?
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let heading = line.lowercased().trimmingCharacters(in: .punctuationCharacters)
            if ["ingredients", "you will need"].contains(heading) { section = 1; continue }
            if ["method", "directions", "instructions", "preparation"].contains(heading) { section = 2; continue }
            if draft.name.isEmpty { draft.name = String(line.prefix(256)); continue }
            if section == 1 && draft.ingredients.count < 200 {
                if line.hasSuffix(":"), let label = CookbookStepNormalizer.heading(line) {
                    ingredientSection = label; continue
                }
                let item = CookbookIngredientNormalizer.line(line, section: ingredientSection)
                draft.ingredients.append(item)
            } else if section == 2 && draft.steps.count < 200 {
                if let label = CookbookStepNormalizer.heading(line) { instructionSection = label; continue }
                var step = MealEditorStep(); step.sectionName = instructionSection; step.instruction = line.replacingOccurrences(of: #"^\d+[.)]\s+"#, with: "", options: .regularExpression)
                draft.steps.append(step)
            }
        }
        return draft
    }
    static func descriptor(id: UUID, draft: MealEditorDraft, book: CookbookBook) -> CommunityLookupPage {
        .init(pageID: id, title: draft.name, sourceTitle: book.title, sourceAuthor: book.author,
              sourcePageNumber: book.pageNumber, ingredients: draft.ingredients.map { RecipeV2Ingredient($0, community: true) },
              steps: draft.steps.map { .init(instruction: $0.instruction, timerMinutes: Int($0.timerMinutesText), sectionName: $0.sectionName) })
    }
}

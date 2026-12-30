import Foundation
import Vision
import ImageIO

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift ocr_image.swift <image-path>\n", stderr)
    exit(2)
}

let imageURL = URL(fileURLWithPath: CommandLine.arguments[1])
guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
      let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fputs("Failed to load image: \(imageURL.path)\n", stderr)
    exit(1)
}

let semaphore = DispatchSemaphore(value: 0)
var extracted: [String] = []
var ocrError: Error?

let request = VNRecognizeTextRequest { req, err in
    defer { semaphore.signal() }
    if let err = err {
        ocrError = err
        return
    }
    guard let observations = req.results as? [VNRecognizedTextObservation] else {
        return
    }
    for obs in observations {
        if let candidate = obs.topCandidates(1).first {
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                extracted.append(trimmed)
            }
        }
    }
}
request.recognitionLevel = .accurate
request.usesLanguageCorrection = true

let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
do {
    try handler.perform([request])
} catch {
    fputs("Vision OCR failed: \(error.localizedDescription)\n", stderr)
    exit(1)
}
semaphore.wait()

if let err = ocrError {
    fputs("Vision OCR error: \(err.localizedDescription)\n", stderr)
    exit(1)
}

print(extracted.joined(separator: "\n"))

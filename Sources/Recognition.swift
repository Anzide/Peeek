import Cocoa
import Vision
import NaturalLanguage
import ScreenCaptureKit

struct Region {
    let frame: CGRect
    let capture: CGRect
    let cursor: CGPoint

    init(point: CGPoint, screen: CGRect, primaryHeight: CGFloat) {
        let width = min(screen.width, 540)
        let height = min(screen.height, 150)
        frame = CGRect(x: max(screen.minX, min(round(point.x - width/2), screen.maxX - width)),
                       y: max(screen.minY, min(round(point.y - height/2), screen.maxY - height)),
                       width: width, height: height)
        // AppKit and Vision both have a bottom-left origin. Only capture uses top-left.
        capture = CGRect(x: frame.minX, y: primaryHeight - frame.maxY, width: width, height: height)
        cursor = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
    }
}

struct Hit {
    let word: String
    let box: CGRect

    func distance(to p: CGPoint) -> CGFloat {
        let dx = max(0, box.minX - p.x, p.x - box.maxX)
        let dy = max(0, box.minY - p.y, p.y - box.maxY)
        return hypot(dx, dy * 1.3)
    }
    static func closest(_ hits: [Hit], to point: CGPoint) -> Hit? {
        guard let best = hits.min(by: { $0.distance(to: point) < $1.distance(to: point) }),
              best.distance(to: point) <= min(9, max(4, best.box.height * 0.33)) else { return nil }
        return best
    }
}

enum Recognition {
    static func words(in text: String) -> [Range<String.Index>] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).filter {
            text[$0].contains { $0.isLetter || $0.isNumber }
        }
    }

    static func find(in image: CGImage, size: CGSize, at p: CGPoint) throws -> Hit? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        request.minimumTextHeight = 0.022
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let scale = CGAffineTransform(scaleX: size.width, y: size.height)
        var hits = [Hit]()
        for line in request.results ?? [] {
            let lineRect = line.boundingBox.applying(scale)
            guard lineRect.insetBy(dx: -12, dy: -12).contains(p),
                  let candidate = line.topCandidates(1).first else { continue }
            let text = candidate.string
            for token in words(in: text) {
                guard let observation = try? candidate.boundingBox(for: token) else { continue }
                let box = observation.boundingBox.applying(scale)
                hits.append(Hit(word: String(text[token]), box: box))
            }
        }
        return Hit.closest(hits, to: p)
    }

    static func scan(_ region: Region) async throws -> Hit? {
        let config = SCScreenshotConfiguration()
        config.showsCursor = false
        config.dynamicRange = .sdr
        let result = try await SCScreenshotManager.captureScreenshot(rect: region.capture, configuration: config)
        guard let image = result.sdrImage else { throw CocoaError(.fileReadUnknown) }
        try Task.checkCancellation()
        return try find(in: image, size: region.frame.size, at: region.cursor)
    }
}

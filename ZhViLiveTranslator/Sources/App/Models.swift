import Foundation
import SwiftData

@Model
final class TranslationRecord {
    var id: UUID
    var timestamp: Date
    var chineseText: String
    var vietnameseText: String

    init(chineseText: String, vietnameseText: String, timestamp: Date = .now) {
        self.id = UUID()
        self.timestamp = timestamp
        self.chineseText = chineseText
        self.vietnameseText = vietnameseText
    }
}

struct ChineseSegment: Identifiable, Hashable {
    let id = UUID()
    let text: String
    let isWordLike: Bool
}

struct SelectedWordInfo: Identifiable {
    let id = UUID()
    let hanzi: String
    let pinyin: String
    var meaning: String
}

enum AudioInputSource: String, CaseIterable, Identifiable {
    case microphone = "Micro ngoài"
    case systemAudio = "Âm thanh Bilibili / Hệ thống"
    var id: String { rawValue }
}
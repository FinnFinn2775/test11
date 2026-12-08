import Foundation
import NaturalLanguage

final class ChineseNLPHelper {
    static let shared = ChineseNLPHelper()
    private var cache: [String: String] = [
        "你好": "Xin chào",
        "谢谢": "Cảm ơn",
        "没关系": "Không sao đâu",
        "性价比": "Tỷ lệ hiệu năng trên giá thành (đáng đồng tiền)",
        "人工智能": "Trí tuệ nhân tạo (AI)",
        "没问题": "Không thành vấn đề",
        "等一下": "Đợi một chút"
    ]

    func segment(_ text: String) -> [ChineseSegment] {
        guard !text.isEmpty else { return [] }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        tokenizer.setLanguage(.simplifiedChinese)

        var result: [ChineseSegment] = []
        var currentIndex = text.startIndex

        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            if currentIndex < range.lowerBound {
                let gap = String(text[currentIndex..<range.lowerBound])
                result.append(ChineseSegment(text: gap, isWordLike: false))
            }
            let word = String(text[range])
            let hasHanzi = word.range(of: "\\p{Han}", options: .regularExpression) != nil
            result.append(ChineseSegment(text: word, isWordLike: hasHanzi))
            currentIndex = range.upperBound
            return true
        }

        if currentIndex < text.endIndex {
            let tail = String(text[currentIndex..<text.endIndex])
            result.append(ChineseSegment(text: tail, isWordLike: false))
        }
        return result
    }

    func toPinyin(_ text: String) -> String {
        let mutable = NSMutableString(string: text) as CFMutableString
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        return (mutable as String).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func translateZhToVi(_ text: String) async -> String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }
        if let cached = cache[cleaned] { return cached }

        guard var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else {
            return ""
        }
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "zh-CN"),
            URLQueryItem(name: "tl", value: "vi"),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: cleaned)
        ]

        guard let url = components.url else { return "" }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try JSONSerialization.jsonObject(with: data) as? [Any],
               let sentences = json.first as? [Any] {
                let translated = sentences.compactMap { item -> String? in
                    (item as? [Any])?.first as? String
                }.joined()
                if !translated.isEmpty {
                    cache[cleaned] = translated
                    return translated
                }
            }
        } catch {
            return "[Lỗi mạng]"
        }
        return ""
    }
}
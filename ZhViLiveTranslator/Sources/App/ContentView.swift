import SwiftUI
import SwiftData
import AVFoundation

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TranslationRecord.timestamp, order: .reverse) private var historyRecords: [TranslationRecord]

    @State private var manager = LiveTranslatorManager()
    @State private var selectedWord: SelectedWordInfo?
    @State private var showHistory = false
    @State private var testInput = ""
    private let synthesizer = AVSpeechSynthesizer()

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(red: 0.06, green: 0.09, blue: 0.16).ignoresSafeArea()

            // Lớp neo PiP ẩn trong cây giao diện để iOS cho phép bật cửa sổ nổi
            PiPHostView(displayLayer: manager.pipManager.displayLayer)
                .frame(width: 1, height: 1)
                .opacity(0.01)

            VStack(spacing: 0) {
                topHeaderBar
                sourcePickerBar

                // Màn hình chia đôi 50 / 50
                GeometryReader { geo in
                    VStack(spacing: 0) {
                        chineseTopPane
                            .frame(height: geo.size.height * 0.5)

                        Rectangle()
                            .fill(Color.cyan)
                            .frame(height: 2)

                        vietnameseBottomPane
                            .frame(height: geo.size.height * 0.5)
                    }
                }

                bottomControlSection
            }

            if let wordInfo = selectedWord {
                wordDetailCard(wordInfo)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 126)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { manager.attachContext(modelContext) }
        .sheet(isPresented: $showHistory) {
            HistorySheetView(records: historyRecords)
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(manager.isListening ? Color.red : Color.gray)
                .frame(width: 10, height: 10)
            Text(manager.statusMessage)
                .font(.caption.bold())
                .lineLimit(1)
            Spacer()

            Button("Cửa sổ nổi PiP") {
                manager.pipManager.togglePiP()
            }
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.yellow.opacity(0.22))
            .foregroundStyle(.yellow)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Button("Lịch sử (\(historyRecords.count))") {
                showHistory = true
            }
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Button("Xóa") {
                manager.clearCurrentScreen()
                selectedWord = nil
            }
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.35))
    }

    private var sourcePickerBar: some View {
        Picker("Nguồn âm thanh", selection: $manager.inputSource) {
            ForEach(AudioInputSource.allCases) { source in
                Text(source.rawValue).tag(source)
            }
        }
        .pickerStyle(.segmented)
        .disabled(manager.isListening)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.2))
    }

    private var chineseTopPane: some View {
        VStack(spacing: 0) {
            HStack {
                Text("简体中文 • CHẠM VÀO TỪ ĐỂ XEM PINYIN & NGHĨA")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if manager.latencyMs > 0 {
                    Text("\(manager.latencyMs)ms")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.cyan)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.2))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(manager.liveChineseSentences.enumerated()), id: \.offset) { idx, sentence in
                            InteractiveChineseSentenceView(
                                sentence: sentence,
                                activeWord: selectedWord?.hanzi,
                                onTapWord: { word in handleWordTap(word) }
                            )
                            .id("zh_\(idx)")
                        }

                        if !manager.interimChinese.isEmpty {
                            InteractiveChineseSentenceView(
                                sentence: manager.interimChinese,
                                activeWord: selectedWord?.hanzi,
                                isInterim: true,
                                onTapWord: { word in handleWordTap(word) }
                            )
                            .id("zh_interim")
                        }
                    }
                    .padding(14)
                }
                .onChange(of: manager.liveChineseSentences.count) { _, _ in
                    withAnimation { proxy.scrollTo("zh_\(manager.liveChineseSentences.count - 1)", anchor: .bottom) }
                }
                .onChange(of: manager.interimChinese) { _, _ in
                    proxy.scrollTo("zh_interim", anchor: .bottom)
                }
            }
        }
        .background(Color(red: 0.06, green: 0.09, blue: 0.16))
    }

    private var vietnameseBottomPane: some View {
        VStack(spacing: 0) {
            HStack {
                Text("TIẾNG VIỆT • DỊCH TỨC THÌ")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.2))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(manager.liveVietnameseSentences.enumerated()), id: \.offset) { idx, sentence in
                            Text(sentence)
                                .font(.system(size: 19))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id("vi_\(idx)")
                        }

                        if !manager.interimVietnamese.isEmpty {
                            Text(manager.interimVietnamese)
                                .font(.system(size: 19).italic())
                                .foregroundStyle(.gray)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id("vi_interim")
                        }
                    }
                    .padding(14)
                }
                .onChange(of: manager.liveVietnameseSentences.count) { _, _ in
                    withAnimation { proxy.scrollTo("vi_\(manager.liveVietnameseSentences.count - 1)", anchor: .bottom) }
                }
                .onChange(of: manager.interimVietnamese) { _, _ in
                    proxy.scrollTo("vi_interim", anchor: .bottom)
                }
            }
        }
        .background(Color(red: 0.11, green: 0.16, blue: 0.25))
    }

    private func wordDetailCard(_ info: SelectedWordInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(info.hanzi)
                    .font(.title2.bold())
                    .foregroundStyle(.yellow)
                Text(info.pinyin)
                    .font(.headline)
                    .foregroundStyle(.cyan)
                Button {
                    let utterance = AVSpeechUtterance(string: info.hanzi)
                    utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
                    utterance.rate = 0.45
                    synthesizer.speak(utterance)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .padding(6)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                Spacer()
                Button {
                    withAnimation { selectedWord = nil }
                } label: {
                    Image(systemName: "xmark")
                        .padding(6)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
            }
            Text(info.meaning)
                .font(.body)
                .foregroundStyle(.white)
        }
        .padding(14)
        .background(Color(red: 0.12, green: 0.17, blue: 0.28))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.yellow, lineWidth: 1.2))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(radius: 12)
    }

    private var bottomControlSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                TextField("Nhập thử câu tiếng Trung...", text: $testInput)
                    .textFieldStyle(.roundedBorder)
                Button("Gửi") {
                    let text = testInput
                    testInput = ""
                    Task { await manager.commitSentence(text) }
                }
                .buttonStyle(.bordered)
            }

            Button {
                manager.toggleListening()
            } label: {
                HStack {
                    Image(systemName: manager.isListening ? "stop.circle.fill" : "waveform")
                    Text(manager.isListening ? "Dừng dịch" : "Bắt đầu nghe & dịch")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(manager.isListening ? Color.red : Color.cyan)
                .foregroundStyle(manager.isListening ? .white : .black)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.5))
    }

    private func handleWordTap(_ word: String) {
        let pinyin = ChineseNLPHelper.shared.toPinyin(word)
        withAnimation {
            selectedWord = SelectedWordInfo(hanzi: word, pinyin: pinyin, meaning: "Đang dịch...")
        }
        Task {
            let meaning = await ChineseNLPHelper.shared.translateZhToVi(word)
            if selectedWord?.hanzi == word {
                selectedWord?.meaning = meaning
            }
        }
    }
}

struct InteractiveChineseSentenceView: View {
    let sentence: String
    let activeWord: String?
    var isInterim: Bool = false
    let onTapWord: (String) -> Void

    var body: some View {
        let segments = ChineseNLPHelper.shared.segment(sentence)
        WordWrapLayout(spacing: 3, lineSpacing: 6) {
            ForEach(segments) { seg in
                if seg.isWordLike {
                    Text(seg.text)
                        .font(.system(size: 22, weight: activeWord == seg.text ? .bold : .regular))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(activeWord == seg.text ? Color.yellow : Color.cyan.opacity(0.14))
                        .foregroundStyle(activeWord == seg.text ? .black : (isInterim ? .cyan : .white))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .onTapGesture { onTapWord(seg.text) }
                } else {
                    Text(seg.text)
                        .font(.system(size: 22))
                        .foregroundStyle(isInterim ? .cyan : .white)
                }
            }
        }
    }
}

struct WordWrapLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

struct HistorySheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let records: [TranslationRecord]

    var body: some View {
        NavigationStack {
            List {
                ForEach(records) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.timestamp.formatted(date: .numeric, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(item.chineseText)
                            .font(.headline)
                        Text(item.vietnameseText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { offsets in
                    for idx in offsets { modelContext.delete(records[idx]) }
                }
            }
            .navigationTitle("Lịch sử Trung - Việt")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Xóa hết", role: .destructive) {
                        for item in records { modelContext.delete(item) }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
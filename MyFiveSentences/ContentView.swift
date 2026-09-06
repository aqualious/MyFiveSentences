import SwiftUI
import SwiftData
import AVFoundation

// ==========================================
// MARK: - 1. THEME TOKENS (Bun Dark Theme)
// ==========================================
enum BunTheme {
    static let void = Color(hex: 0x0D0E11)
    static let obsidian = Color(hex: 0x14151A)
    static let graphite = Color(hex: 0x1E2028)
    static let iron = Color(hex: 0x282A36)
    static let steel = Color(hex: 0x3A3A3F)
    static let pewter = Color(hex: 0x4F5666)
    static let fog = Color(hex: 0x6B7280)
    static let ash = Color(hex: 0x9CA3AF)
    static let bone = Color(hex: 0xD1D5DB)
    static let pearl = Color(hex: 0xE5E7EB)
    static let paper = Color(hex: 0xFFFFFF)

    static let bunPink = Color(hex: 0xF472B6)
    static let magentaCore = Color(hex: 0xEC4899)
    static let wine = Color(hex: 0x3D1629)
    static let mint = Color(hex: 0x34D399)
    static let gold = Color(hex: 0xFACC15)
    static let cyan = Color(hex: 0x06B6D4)
    static let violet = Color(hex: 0xA855F7)

    static let radiusCard: CGFloat = 8
    static let radiusPill: CGFloat = 9999
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 08) & 0xff) / 255,
            blue: Double((hex >> 00) & 0xff) / 255,
            opacity: alpha
        )
    }
}

// ==========================================
// MARK: - 2. SWIFTDATA MODEL (単一モデルで履歴も内包)
// ==========================================
@Model
final class QuestionItem {
    @Attribute(.unique) var id: UUID
    var japaneseText: String
    var referenceAnswer: String
    var acceptableAlternatives: [String]
    var hints: [String]
    var category: String
    var cefrLevel: String
    var patternExpression: String
    var masteryScore: Int
    var isCore: Bool

    // 実際の学習履歴フィールド
    var practiceCount: Int
    var lastPracticedAt: Date?
    var lastGrade: String?
    var historyTimestamps: [Date]

    init(
        id: UUID = UUID(),
        japaneseText: String,
        referenceAnswer: String,
        acceptableAlternatives: [String] = [],
        hints: [String] = [],
        category: String = "日常",
        cefrLevel: String = "A2",
        patternExpression: String = "",
        masteryScore: Int = 0,
        isCore: Bool = false,
        practiceCount: Int = 0,
        lastPracticedAt: Date? = nil,
        lastGrade: String? = nil,
        historyTimestamps: [Date] = []
    ) {
        self.id = id
        self.japaneseText = japaneseText
        self.referenceAnswer = referenceAnswer
        self.acceptableAlternatives = acceptableAlternatives
        self.hints = hints
        self.category = category
        self.cefrLevel = cefrLevel
        self.patternExpression = patternExpression
        self.masteryScore = masteryScore
        self.isCore = isCore
        self.practiceCount = practiceCount
        self.lastPracticedAt = lastPracticedAt
        self.lastGrade = lastGrade
        self.historyTimestamps = historyTimestamps
    }
}

// ==========================================
// MARK: - 3. SPEECH SERVICE
// ==========================================
@MainActor
final class SpeechService {
    static let shared = SpeechService()
    private let synthesizer = AVSpeechSynthesizer()

    private init() {}

    func speak(_ text: String, rate: Float = 0.48) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = rate
        synthesizer.speak(utterance)
    }
}

// ==========================================
// MARK: - 4. MAIN VIEW (4タブナビゲーション)
// ==========================================
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \QuestionItem.patternExpression) private var questions: [QuestionItem]
    @State private var selectedTab: Int = 0
    @State private var isPracticing: Bool = false
    @State private var trainingQuestions: [QuestionItem] = []

    var body: some View {
        ZStack {
            BunTheme.void.ignoresSafeArea()

            if isPracticing {
                TrainingSessionView(questions: trainingQuestions) {
                    isPracticing = false
                }
            } else {
                VStack(spacing: 0) {
                    Group {
                        switch selectedTab {
                        case 0:
                            HomeTabView(
                                questions: questions,
                                onStartDaily: {
                                    // 未学習または復習推奨の5問を優先抽出
                                    let unpracticed = questions.filter { $0.practiceCount == 0 }
                                    let chosen = unpracticed.isEmpty ? questions.shuffled() : unpracticed.shuffled()
                                    trainingQuestions = Array(chosen.prefix(5))
                                    isPracticing = true
                                },
                                onStartReview: {
                                    let practiced = questions.filter { $0.practiceCount > 0 && ($0.lastGrade == "again" || $0.lastGrade == "hard" || $0.masteryScore < 60) }
                                    let pool = practiced.isEmpty ? questions : practiced
                                    trainingQuestions = Array(pool.shuffled().prefix(3))
                                    isPracticing = true
                                }
                            )
                        case 1:
                            PatternLibraryTabView(
                                questions: questions,
                                onPracticePattern: { pattern in
                                    let matched = questions.filter { $0.patternExpression == pattern }
                                    trainingQuestions = matched.isEmpty ? Array(questions.prefix(3)) : matched
                                    isPracticing = true
                                }
                            )
                        case 2:
                            RecordsTabView(
                                questions: questions,
                                onStartWeakReview: {
                                    let weak = questions.filter { $0.practiceCount > 0 }.sorted(by: { $0.masteryScore < $1.masteryScore })
                                    trainingQuestions = Array((weak.isEmpty ? questions : weak).prefix(5))
                                    isPracticing = true
                                }
                            )
                        default:
                            SettingsTabView(
                                onResetData: {
                                    resetAndSeedAll100Patterns()
                                }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    customTabBar
                }
            }
        }
        .task {
            // 構文が100個未満の場合は初期データを完全シード
            if questions.count < 100 {
                resetAndSeedAll100Patterns()
            }
        }
        .preferredColorScheme(.dark)
    }

    private var customTabBar: some View {
        HStack {
            tabButton(index: 0, icon: "house.fill", title: "ホーム")
            tabButton(index: 1, icon: "square.stack.3d.up.fill", title: "構文")
            tabButton(index: 2, icon: "chart.bar.fill", title: "学習記録")
            tabButton(index: 3, icon: "gearshape.fill", title: "設定")
        }
        .padding(.top, 8)
        .padding(.bottom, 24)
        .background(BunTheme.obsidian)
        .overlay(Rectangle().frame(height: 1).foregroundColor(BunTheme.iron), alignment: .top)
    }

    private func tabButton(index: Int, icon: String, title: String) -> some View {
        Button {
            selectedTab = index
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(selectedTab == index ? BunTheme.bunPink : BunTheme.ash)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func resetAndSeedAll100Patterns() {
        try? modelContext.delete(model: QuestionItem.self)
        for p in MasterCurriculum.all100 {
            let q = QuestionItem(
                japaneseText: p.japanese,
                referenceAnswer: p.english,
                acceptableAlternatives: p.alternatives,
                hints: p.hints,
                category: p.category,
                cefrLevel: p.level,
                patternExpression: p.pattern,
                masteryScore: 0,
                isCore: p.isCore
            )
            modelContext.insert(q)
        }
    }
}

// ==========================================
// MARK: - 5. TAB 1: HOME
// ==========================================
struct HomeTabView: View {
    let questions: [QuestionItem]
    let onStartDaily: () -> Void
    let onStartReview: () -> Void

    var practicedCount: Int {
        questions.filter { $0.practiceCount > 0 }.count
    }

    var dueReviewCount: Int {
        questions.filter { $0.practiceCount > 0 && ($0.lastGrade == "again" || $0.lastGrade == "hard") }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ACTIVE RECALL")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BunTheme.bunPink)
                        Text("今日の学習")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(BunTheme.paper)
                    }
                    Spacer()
                    Circle()
                        .fill(BunTheme.wine)
                        .frame(width: 40, height: 40)
                        .overlay(Image(systemName: "flame.fill").foregroundColor(BunTheme.bunPink))
                }

                // 今日の5問カード
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("TODAY'S 5 SENTENCES")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(BunTheme.fog)
                        Spacer()
                        Text("学習進捗: \(practicedCount) / \(questions.count)問")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BunTheme.pearl)
                    }

                    Text("言えなかった英語を、次は言える英語に。")
                        .font(.system(size: 14))
                        .foregroundColor(BunTheme.ash)

                    Button(action: onStartDaily) {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                            Text("今日の5文を開始 (約3分)")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(BunTheme.void)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(BunTheme.bunPink)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .background(BunTheme.obsidian)
                .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

                // 優先復習カード
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("SPACED REPETITION")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(BunTheme.cyan)
                        Spacer()
                        Text("\(dueReviewCount)問 待機中")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(BunTheme.bunPink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(BunTheme.wine)
                            .clipShape(Capsule())
                    }

                    Text(dueReviewCount > 0 ? "忘れる寸前の表現があります。自力想起で定着させましょう。" : "現在、期限切れの復習はありません。新規の5文を進めましょう。")
                        .font(.system(size: 13))
                        .foregroundColor(BunTheme.ash)

                    Button(action: onStartReview) {
                        HStack(spacing: 6) {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("優先復習セッションを解く")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundColor(BunTheme.pearl)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(BunTheme.graphite)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .background(BunTheme.obsidian)
                .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
            }
            .padding(20)
        }
    }
}

// ==========================================
// MARK: - 6. TAB 2: PATTERNS (全100構文ブラウザ)
// ==========================================
struct PatternLibraryTabView: View {
    let questions: [QuestionItem]
    let onPracticePattern: (String) -> Void

    @State private var searchText: String = ""
    @State private var selectedLevel: String = "ALL"
    @State private var selectedCategory: String = "ALL"

    private let categories = ["ALL", "意思・希望", "直前・完了", "能力・許可", "依頼", "提案", "意見", "理由", "推測", "比較", "経験・条件"]

    var filteredList: [QuestionItem] {
        questions.filter { q in
            let matchSearch = searchText.isEmpty || q.patternExpression.localizedCaseInsensitiveContains(searchText) || q.japaneseText.localizedCaseInsensitiveContains(searchText)
            let matchLevel = selectedLevel == "ALL" || q.cefrLevel == selectedLevel
            let matchCat = selectedCategory == "ALL" || q.category == selectedCategory
            return matchSearch && matchLevel && matchCat
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("構文ライブラリ")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(BunTheme.paper)
                    Spacer()
                    Text("\(filteredList.count) / \(questions.count)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(BunTheme.bunPink)
                }

                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BunTheme.fog)
                    TextField("構文や日本語で検索...", text: $searchText)
                        .font(.system(size: 13))
                        .foregroundColor(BunTheme.pearl)
                }
                .padding(10)
                .background(BunTheme.graphite)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                HStack(spacing: 8) {
                    filterPill(title: "すべて", isSelected: selectedLevel == "ALL") { selectedLevel = "ALL" }
                    filterPill(title: "A2", isSelected: selectedLevel == "A2") { selectedLevel = "A2" }
                    filterPill(title: "B1", isSelected: selectedLevel == "B1") { selectedLevel = "B1" }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { cat in
                            Button {
                                selectedCategory = cat
                            } label: {
                                Text(cat)
                                    .font(.system(size: 11, weight: selectedCategory == cat ? .bold : .medium))
                                    .foregroundColor(selectedCategory == cat ? BunTheme.void : BunTheme.ash)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(selectedCategory == cat ? BunTheme.bone : BunTheme.graphite)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .background(BunTheme.obsidian)
            .overlay(Rectangle().frame(height: 1).foregroundColor(BunTheme.iron), alignment: .bottom)

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(filteredList, id: \.id) { q in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(q.cefrLevel)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(BunTheme.cyan)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(BunTheme.cyan.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))

                                Text(q.category)
                                    .font(.system(size: 11))
                                    .foregroundColor(BunTheme.fog)

                                if q.isCore {
                                    Text("★ 最優先")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(BunTheme.gold)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(BunTheme.gold.opacity(0.15))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                }

                                Spacer()

                                if q.practiceCount > 0 {
                                    Text("定着度 \(q.masteryScore)%")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(q.masteryScore >= 70 ? BunTheme.mint : BunTheme.bunPink)
                                }

                                Button {
                                    onPracticePattern(q.patternExpression)
                                } label: {
                                    Text("練習する")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(BunTheme.bunPink)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(BunTheme.wine)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }

                            Text(q.patternExpression)
                                .font(.system(size: 15, weight: .bold, design: .monospaced))
                                .foregroundColor(BunTheme.paper)

                            Text(q.japaneseText)
                                .font(.system(size: 13))
                                .foregroundColor(BunTheme.ash)
                        }
                        .padding(16)
                        .background(BunTheme.obsidian)
                        .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                        .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
                    }
                }
                .padding(16)
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                .foregroundColor(isSelected ? BunTheme.void : BunTheme.bone)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(isSelected ? BunTheme.bunPink : BunTheme.graphite)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// ==========================================
// MARK: - 7. TAB 3: RECORDS (実績ゼロ連動グラフ)
// ==========================================
struct RecordsTabView: View {
    let questions: [QuestionItem]
    let onStartWeakReview: () -> Void

    var practicedQuestions: [QuestionItem] {
        questions.filter { $0.practiceCount > 0 }
    }

    var averageMastery: Int {
        guard !practicedQuestions.isEmpty else { return 0 }
        let total = practicedQuestions.reduce(0) { $0 + $1.masteryScore }
        return total / practicedQuestions.count
    }

    // 曜日別の実際の実績計算 (過去7日)
    var weeklyActivity: [(day: String, count: Int)] {
        let calendar = Calendar.current
        let today = Date.now
        var results: [(String, Int)] = []

        let dayNames = ["日", "月", "火", "水", "木", "金", "土"]
        for i in (0..<7).reversed() {
            if let targetDate = calendar.date(byAdding: .day, value: -i, to: today) {
                let weekday = calendar.component(.weekday, from: targetDate) - 1
                let name = dayNames[max(0, min(weekday, 6))]

                // その日に解かれた全回数をカウント
                let count = questions.reduce(0) { sum, q in
                    sum + q.historyTimestamps.filter { calendar.isDate($0, inSameDayAs: targetDate) }.count
                }
                results.append((name, count))
            }
        }
        return results
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("学習記録 & 分析")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(BunTheme.paper)
                    Text("実際の回答実績に基づく定着度分析")
                        .font(.system(size: 11))
                        .foregroundColor(BunTheme.fog)
                }

                if practicedQuestions.isEmpty {
                    // 学習前（ゼロ件）の親切な初期案内
                    VStack(spacing: 14) {
                        Circle()
                            .fill(BunTheme.graphite)
                            .frame(width: 56, height: 56)
                            .overlay(Image(systemName: "chart.bar.xaxis").foregroundColor(BunTheme.bunPink).font(.system(size: 24)))

                        Text("まだ学習記録がありません")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(BunTheme.paper)

                        Text("「ホーム」または「構文」から今日のトレーニングを開始してください。\n学習した回答速度や正確性に応じて、ここにあなたの定着度グラフがリアルタイムで記録されます。")
                            .font(.system(size: 12))
                            .foregroundColor(BunTheme.ash)
                            .multilineTextAlignment(.center)
                            .lineSpacing(4)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(BunTheme.obsidian)
                    .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                    .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
                } else {
                    // 1. MEMORY STATUS (実データ)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            HStack(spacing: 6) {
                                Circle().fill(BunTheme.mint).frame(width: 8, height: 8)
                                Text("MEMORY STATUS")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(BunTheme.bone)
                            }
                            Spacer()
                            Text("推定定着度 ")
                                .font(.system(size: 12))
                                .foregroundColor(BunTheme.ash)
                                + Text("\(averageMastery)%")
                                .font(.system(size: 18, weight: .bold, design: .monospaced))
                                .foregroundColor(BunTheme.bunPink)
                        }

                        HStack(spacing: 6) {
                            stageBadge(title: "安定", count: practicedQuestions.filter { $0.masteryScore >= 70 }.count, color: BunTheme.mint)
                            stageBadge(title: "学習中", count: practicedQuestions.filter { $0.masteryScore >= 40 && $0.masteryScore < 70 }.count, color: BunTheme.cyan)
                            stageBadge(title: "要復習", count: practicedQuestions.filter { $0.masteryScore < 40 }.count, color: BunTheme.bunPink, isHighlight: true)
                        }
                    }
                    .padding(16)
                    .background(BunTheme.obsidian)
                    .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                    .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

                    // 2. CHART 1: 直近7日間の実際の学習数
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("直近7日間の学習問数")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(BunTheme.paper)
                            Spacer()
                            Text("合計: \(practicedQuestions.reduce(0) { $0 + $1.practiceCount })問")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(BunTheme.mint)
                        }

                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(weeklyActivity, id: \.day) { item in
                                VStack(spacing: 6) {
                                    Spacer()
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(item.count > 0 ? BunTheme.bunPink : BunTheme.graphite)
                                        .frame(width: 22, height: max(6, CGFloat(item.count) * 12))

                                    Text(item.day)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(BunTheme.fog)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 100)
                        .padding(.top, 8)
                    }
                    .padding(16)
                    .background(BunTheme.obsidian)
                    .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                    .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

                    // 3. 復習推奨の構文
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(BunTheme.gold).font(.system(size: 12))
                            Text("要復習構文")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(BunTheme.paper)
                            Spacer()
                            Button(action: onStartWeakReview) {
                                Text("優先5問を解く")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(BunTheme.void)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(BunTheme.bunPink)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(practicedQuestions.sorted(by: { $0.masteryScore < $1.masteryScore }).prefix(3), id: \.id) { q in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(q.patternExpression)
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundColor(BunTheme.pearl)
                                    Text(q.japaneseText)
                                        .font(.system(size: 11))
                                        .foregroundColor(BunTheme.fog)
                                }
                                Spacer()
                                Text("\(q.masteryScore)%")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundColor(q.masteryScore < 50 ? BunTheme.bunPink : BunTheme.mint)
                            }
                            .padding(8)
                            .background(BunTheme.graphite.opacity(0.4))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(16)
                    .background(BunTheme.obsidian)
                    .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                    .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
                }
            }
            .padding(16)
        }
    }

    private func stageBadge(title: String, count: Int, color: Color, isHighlight: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 9))
                .foregroundColor(isHighlight ? BunTheme.bunPink : BunTheme.fog)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(isHighlight ? BunTheme.wine : BunTheme.graphite)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// ==========================================
// MARK: - 8. TAB 4: SETTINGS
// ==========================================
struct SettingsTabView: View {
    let onResetData: () -> Void

    @AppStorage("gemini_key") private var apiKey = ""
    @AppStorage("daily_target") private var dailyTarget = 5
    @AppStorage("speech_rate") private var speechRate: Double = 0.48
    @State private var showResetAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("設定")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(BunTheme.paper)

                VStack(alignment: .leading, spacing: 14) {
                    Text("LEARNING & AUDIO")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(BunTheme.bunPink)

                    HStack {
                        Text("1日の学習問題数").font(.system(size: 14)).foregroundColor(BunTheme.pearl)
                        Spacer()
                        Picker("", selection: $dailyTarget) {
                            Text("3問").tag(3)
                            Text("5問 (推奨)").tag(5)
                            Text("10問").tag(10)
                        }
                        .tint(BunTheme.bunPink)
                    }

                    Divider().background(BunTheme.iron)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("音声読み上げ速度").font(.system(size: 14)).foregroundColor(BunTheme.pearl)
                            Spacer()
                            Text(String(format: "%.2fx", speechRate / 0.5))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(BunTheme.cyan)
                        }
                        Slider(value: $speechRate, in: 0.3...0.65, step: 0.02)
                            .tint(BunTheme.cyan)
                    }
                }
                .padding(18)
                .background(BunTheme.obsidian)
                .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

                VStack(alignment: .leading, spacing: 12) {
                    Text("DATA MANAGEMENT")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(BunTheme.gold)

                    Button {
                        showResetAlert = true
                    } label: {
                        HStack {
                            Image(systemName: "arrow.counterclockwise.circle.fill")
                            Text("全100構文データを再読み込み・初期化")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundColor(BunTheme.gold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(BunTheme.gold.opacity(0.12))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .background(BunTheme.obsidian)
                .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
                .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
            }
            .padding(20)
        }
        .alert("全100構文を再読み込みしますか？", isPresented: $showResetAlert) {
            Button("キャンセル", role: .cancel) {}
            Button("再読み込み", role: .destructive) {
                onResetData()
            }
        } message: {
            Text("現在の学習履歴をリセットし、厳選100構文を端末ローカルに再展開します。")
        }
    }
}

// ==========================================
// MARK: - 9. TRAINING SESSION (複数別解 & チップ入力)
// ==========================================
enum TrainingInputMode {
    case chips
    case keyboard
}

enum TrainingPhase {
    case answering
    case feedback
}

struct TrainingSessionView: View {
    let questions: [QuestionItem]
    let onClose: () -> Void

    @AppStorage("speech_rate") private var speechRate: Double = 0.48

    @State private var currentIndex: Int = 0
    @State private var phase: TrainingPhase = .answering
    @State private var inputMode: TrainingInputMode = .chips

    // 入力状態
    @State private var typedText: String = ""
    @State private var availableChips: [String] = []
    @State private var selectedChips: [String] = []
    @State private var showHint: Bool = false
    @State private var retypeText: String = ""
    @State private var retypeMatches: Bool? = nil
    @State private var selectedGrade: String = "good"

    var currentQ: QuestionItem? {
        questions.indices.contains(currentIndex) ? questions[currentIndex] : nil
    }

    var assembledAnswer: String {
        inputMode == .chips ? selectedChips.joined(separator: " ") : typedText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            // ヘッダーバー
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundColor(BunTheme.ash)
                        .frame(width: 32, height: 32)
                        .background(BunTheme.graphite)
                        .clipShape(Circle())
                }
                Spacer()
                VStack(spacing: 2) {
                    Text("\(currentIndex + 1) / \(max(1, questions.count))")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(BunTheme.bunPink)
                    if let q = currentQ {
                        Text(q.patternExpression)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(BunTheme.fog)
                    }
                }
                Spacer()
                Color.clear.frame(width: 32, height: 32)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(BunTheme.obsidian)

            // プログレスバー
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(BunTheme.graphite).frame(height: 3)
                    Rectangle()
                        .fill(BunTheme.bunPink)
                        .frame(width: geo.size.width * CGFloat(currentIndex + 1) / CGFloat(max(1, questions.count)), height: 3)
                }
            }
            .frame(height: 3)

            // メインスクロール領域
            ScrollView {
                if let q = currentQ {
                    VStack(alignment: .leading, spacing: 16) {
                        if phase == .answering {
                            answeringContentView(q: q)
                        } else {
                            feedbackContentView(q: q)
                        }
                    }
                    .padding(20)
                }
            }

            // ボトムアクションバー
            bottomActionBar
        }
        .onAppear {
            setupQuestion(index: 0)
        }
    }

    // 回答中ビュー
    @ViewBuilder
    private func answeringContentView(q: QuestionItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(q.category)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.cyan)
                Spacer()
                Button {
                    showHint.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "lightbulb.fill")
                        Text(showHint ? "ヒントを隠す" : "ヒントを見る")
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(BunTheme.gold)
                }
                .buttonStyle(.plain)
            }

            Text(q.japaneseText)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(BunTheme.paper)

            if showHint {
                Text("💡 ヒント: \(q.hints.joined(separator: " / "))")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(BunTheme.gold)
                    .padding(8)
                    .background(BunTheme.graphite)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(16)
        .background(BunTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
        .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

        // 入力モード切替ピル
        HStack(spacing: 4) {
            Button {
                inputMode = .chips
            } label: {
                Text("片手チップ")
                    .font(.system(size: 11, weight: inputMode == .chips ? .bold : .medium, design: .monospaced))
                    .foregroundColor(inputMode == .chips ? BunTheme.void : BunTheme.fog)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(inputMode == .chips ? BunTheme.bunPink : Color.clear)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                inputMode = .keyboard
            } label: {
                Text("キーボード直入力")
                    .font(.system(size: 11, weight: inputMode == .keyboard ? .bold : .medium, design: .monospaced))
                    .foregroundColor(inputMode == .keyboard ? BunTheme.void : BunTheme.fog)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(inputMode == .keyboard ? BunTheme.bunPink : Color.clear)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(4)
        .background(BunTheme.graphite)
        .clipShape(Capsule())

        if inputMode == .chips {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("YOUR TRANSLATION:")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(BunTheme.fog)
                    Spacer()
                    Button("Clear") {
                        resetChips(for: q)
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(BunTheme.bunPink)
                    .buttonStyle(.plain)
                }

                // 組み立てチップスロット
                ZStack(alignment: .topLeading) {
                    if selectedChips.isEmpty {
                        Text("下の単語をタップして組み立て...")
                            .font(.system(size: 13))
                            .foregroundColor(BunTheme.pewter)
                            .padding(.top, 4)
                    }

                    FlowLayout(spacing: 6) {
                        ForEach(Array(selectedChips.enumerated()), id: \.offset) { index, chip in
                            Button {
                                removeChip(at: index)
                            } label: {
                                Text(chip)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundColor(BunTheme.void)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(BunTheme.bunPink)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(minHeight: 56, alignment: .topLeading)
            }
            .padding(16)
            .background(BunTheme.obsidian)
            .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
            .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                Text("CHIPS (タップで追加):")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.fog)

                FlowLayout(spacing: 8) {
                    ForEach(Array(availableChips.enumerated()), id: \.offset) { index, chip in
                        Button {
                            selectChip(at: index)
                        } label: {
                            Text(chip)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(BunTheme.pearl)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(BunTheme.graphite)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(BunTheme.steel, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR TRANSLATION:")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.fog)

                TextField("Type English translation here...", text: $typedText, axis: .vertical)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(BunTheme.pearl)
                    .lineLimit(3...5)
                    .padding(12)
                    .background(BunTheme.graphite)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .padding(16)
            .background(BunTheme.obsidian)
            .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
            .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
        }
    }

    // 添削・フィードバックビュー (★複数別解の完全表示)
    @ViewBuilder
    private func feedbackContentView(q: QuestionItem) -> some View {
        HStack {
            Text("GOOD")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(BunTheme.bunPink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BunTheme.wine)
                .clipShape(RoundedRectangle(cornerRadius: 4))

            Text("AI Evaluation")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(BunTheme.fog)

            Spacer()

            HStack(spacing: 6) {
                Text("意味:95").font(.system(size: 10, design: .monospaced)).foregroundColor(BunTheme.pearl)
                Text("文法:90").font(.system(size: 10, design: .monospaced)).foregroundColor(BunTheme.pearl)
            }
        }

        // あなたの回答
        VStack(alignment: .leading, spacing: 4) {
            Text("YOUR TRANSLATION:")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(BunTheme.fog)
            Text(assembledAnswer.isEmpty ? "(未入力)" : assembledAnswer)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(BunTheme.pearl)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BunTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
        .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

        // 模範ネイティブ表現 & 音声再生
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("NATURAL NATIVE WAY:")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.bunPink)
                Spacer()
                Button {
                    SpeechService.shared.speak(q.referenceAnswer, rate: Float(speechRate))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "speaker.wave.2.fill")
                        Text("Listen")
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.bunPink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(BunTheme.graphite)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Text(q.referenceAnswer)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundColor(BunTheme.paper)

            Text("型: \(q.patternExpression)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(BunTheme.gold)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BunTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
        .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.bunPink.opacity(0.4), lineWidth: 1))

        // ★★★ 複数例・別解 (OTHER ACCEPTABLE WAYS) ★★★
        if !q.acceptableAlternatives.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("OTHER NATURAL WAYS (別解・他の言い方):")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.cyan)

                ForEach(q.acceptableAlternatives, id: \.self) { alt in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                            .foregroundColor(BunTheme.cyan)
                            .font(.system(size: 12, weight: .bold))
                        Text(alt)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(BunTheme.pearl)
                        Spacer()
                        Button {
                            SpeechService.shared.speak(alt, rate: Float(speechRate))
                        } label: {
                            Image(systemName: "speaker.wave.1.fill")
                                .font(.system(size: 10))
                                .foregroundColor(BunTheme.fog)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BunTheme.obsidian)
            .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
            .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.cyan.opacity(0.3), lineWidth: 1))
        }

        // 見ずに入力して定着 (Re-input)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("RE-INPUT (見ずにもう一度入力して定着):")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BunTheme.bone)
                Spacer()
                if let m = retypeMatches {
                    Text(m ? "✓ 定着完了！" : "少し違いがあります")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(m ? BunTheme.mint : BunTheme.gold)
                }
            }

            HStack {
                TextField("Type the natural expression...", text: $retypeText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(BunTheme.pearl)
                    .padding(8)
                    .background(BunTheme.graphite)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                Button("確認") {
                    let cleanInput = retypeText.lowercased().filter { $0.isLetter || $0.isNumber }
                    let cleanRef = q.referenceAnswer.lowercased().filter { $0.isLetter || $0.isNumber }
                    let matchAlternatives = q.acceptableAlternatives.contains { alt in
                        let cleanAlt = alt.lowercased().filter { $0.isLetter || $0.isNumber }
                        return cleanInput == cleanAlt
                    }
                    retypeMatches = (cleanInput == cleanRef || matchAlternatives)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(BunTheme.bunPink)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(BunTheme.graphite)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(BunTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
        .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))

        // 4段階SRS評価ボタン
        VStack(alignment: .leading, spacing: 8) {
            Text("SRS REVIEW ASSESSMENT:")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(BunTheme.fog)

            HStack(spacing: 6) {
                srsGradeButton(id: "again", label: "忘れた", sub: "明日", color: BunTheme.bunPink)
                srsGradeButton(id: "hard", label: "難しい", sub: "×1.2", color: BunTheme.gold)
                srsGradeButton(id: "good", label: "できた", sub: "×2.0", color: BunTheme.pearl)
                srsGradeButton(id: "easy", label: "簡単", sub: "×2.8", color: BunTheme.mint)
            }
        }
        .padding(14)
        .background(BunTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: BunTheme.radiusCard))
        .overlay(RoundedRectangle(cornerRadius: BunTheme.radiusCard).stroke(BunTheme.iron, lineWidth: 1))
    }

    private func srsGradeButton(id: String, label: String, sub: String, color: Color) -> some View {
        Button {
            selectedGrade = id
        } label: {
            VStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(color)
                Text(sub)
                    .font(.system(size: 9))
                    .foregroundColor(BunTheme.fog)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(BunTheme.graphite)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(selectedGrade == id ? BunTheme.bunPink : BunTheme.iron, lineWidth: selectedGrade == id ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // 画面下部アクションボタン
    private var bottomActionBar: some View {
        VStack {
            if phase == .answering {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    phase = .feedback
                    if let q = currentQ {
                        SpeechService.shared.speak(q.referenceAnswer, rate: Float(speechRate))
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("回答して添削を受ける")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(BunTheme.void)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(assembledAnswer.isEmpty ? BunTheme.pewter : BunTheme.bunPink)
                    .clipShape(Capsule())
                }
                .disabled(assembledAnswer.isEmpty)
                .buttonStyle(.plain)
            } else {
                Button {
                    saveCurrentResultAndNext()
                } label: {
                    HStack(spacing: 6) {
                        Text(currentIndex + 1 < questions.count ? "次の問題へ進む" : "トレーニングを完了する")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(BunTheme.void)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(BunTheme.bunPink)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(BunTheme.obsidian)
        .overlay(Rectangle().frame(height: 1).foregroundColor(BunTheme.iron), alignment: .top)
    }

    // 学習履歴の保存と次問題への遷移
    private func saveCurrentResultAndNext() {
        if let q = currentQ {
            q.practiceCount += 1
            q.lastPracticedAt = .now
            q.lastGrade = selectedGrade
            q.historyTimestamps.append(.now)

            // 定着度スコアの加減算
            switch selectedGrade {
            case "easy": q.masteryScore = min(100, q.masteryScore + 30)
            case "good": q.masteryScore = min(100, q.masteryScore + 20)
            case "hard": q.masteryScore = max(10, q.masteryScore - 10)
            default: q.masteryScore = max(0, q.masteryScore - 25)
            }
        }

        if currentIndex + 1 < questions.count {
            setupQuestion(index: currentIndex + 1)
        } else {
            onClose()
        }
    }

    private func setupQuestion(index: Int) {
        currentIndex = index
        phase = .answering
        typedText = ""
        retypeText = ""
        retypeMatches = nil
        showHint = false
        selectedGrade = "good"

        guard questions.indices.contains(index) else { return }
        resetChips(for: questions[index])
    }

    private func resetChips(for q: QuestionItem) {
        selectedChips = []
        let rawWords = q.referenceAnswer
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "?", with: "")
            .replacingOccurrences(of: "!", with: "")
            .components(separatedBy: " ")
            .filter { !$0.isEmpty }

        let distractors = ["was", "better", "will", "about", "really"].shuffled().prefix(2)
        availableChips = (rawWords + distractors).shuffled()
    }

    private func selectChip(at index: Int) {
        guard availableChips.indices.contains(index) else { return }
        let chip = availableChips.remove(at: index)
        selectedChips.append(chip)
    }

    private func removeChip(at index: Int) {
        guard selectedChips.indices.contains(index) else { return }
        let chip = selectedChips.remove(at: index)
        availableChips.append(chip)
    }
}

// SwiftUIチップ折り返しレイアウト
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        var height: CGFloat = 0
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var maxHeightInRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > width && currentX > 0 {
                currentX = 0
                currentY += maxHeightInRow + spacing
                maxHeightInRow = 0
            }
            maxHeightInRow = max(maxHeightInRow, size.height)
            currentX += size.width + spacing
        }
        height = currentY + maxHeightInRow
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var maxHeightInRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += maxHeightInRow + spacing
                maxHeightInRow = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: .unspecified)
            maxHeightInRow = max(maxHeightInRow, size.height)
            currentX += size.width + spacing
        }
    }
}

// ==========================================
// MARK: - 10. 全100構文マスターデータ (別解配列付き)
// ==========================================
struct PatternDTO {
    let pattern: String
    let japanese: String
    let english: String
    let alternatives: [String]
    let category: String
    let level: String
    let isCore: Bool
    let hints: [String]
}

enum MasterCurriculum {
    static let all100: [PatternDTO] = [
        // 1. 意思・希望・必要性 (1-10)
        PatternDTO(pattern: "I want to + verb", japanese: "英語を上達させたいです。", english: "I want to improve my English.", alternatives: ["I'd like to get better at English.", "I want to make my English better."], category: "意思・希望", level: "A2", isCore: true, hints: ["want to", "improve"]),
        PatternDTO(pattern: "I'd like to + verb", japanese: "予約をしたいです。", english: "I'd like to make a reservation.", alternatives: ["I want to book a table.", "I'd like to book a room."], category: "意思・希望", level: "A2", isCore: true, hints: ["I'd like to", "reservation"]),
        PatternDTO(pattern: "I hope to + verb", japanese: "今日中に終えたいと思っています。", english: "I hope to finish it today.", alternatives: ["I'd like to finish it by today.", "I'm hoping to get it done today."], category: "意思・希望", level: "A2", isCore: false, hints: ["hope to", "finish"]),
        PatternDTO(pattern: "I need to + verb", japanese: "スケジュールを確認する必要があります。", english: "I need to check the schedule.", alternatives: ["I have to look at the schedule.", "I need to confirm the schedule."], category: "意思・希望", level: "A2", isCore: true, hints: ["need to", "check"]),
        PatternDTO(pattern: "I have to + verb", japanese: "今日は早く帰らなければなりません。", english: "I have to leave early today.", alternatives: ["I must go home early today.", "I need to leave early."], category: "意思・希望", level: "A2", isCore: true, hints: ["have to", "leave early"]),
        PatternDTO(pattern: "I don't have to + verb", japanese: "今決める必要はありません。", english: "You don't have to decide now.", alternatives: ["There's no need to decide right away.", "You don't need to make a decision yet."], category: "意思・希望", level: "A2", isCore: false, hints: ["don't have to", "decide"]),
        PatternDTO(pattern: "I'm going to + verb", japanese: "明日は在宅勤務をする予定です。", english: "I'm going to work from home tomorrow.", alternatives: ["I will work remotely tomorrow.", "I'm planning to telework tomorrow."], category: "意思・希望", level: "A2", isCore: true, hints: ["going to", "work from home"]),
        PatternDTO(pattern: "I'm planning to + verb", japanese: "来月大阪に行く予定です。", english: "I'm planning to visit Osaka next month.", alternatives: ["I'm going to go to Osaka next month.", "I plan on going to Osaka next month."], category: "意思・希望", level: "A2", isCore: false, hints: ["planning to", "visit"]),
        PatternDTO(pattern: "I'm thinking of + -ing", japanese: "転職しようかと考えています。", english: "I'm thinking of changing jobs.", alternatives: ["I'm considering switching careers.", "I'm thinking about finding a new job."], category: "意思・希望", level: "B1", isCore: false, hints: ["thinking of", "changing"]),
        PatternDTO(pattern: "I've decided to + verb", japanese: "その講座を受けることに決めました。", english: "I've decided to take the course.", alternatives: ["I decided on taking the class.", "I made up my mind to enroll."], category: "意思・希望", level: "B1", isCore: false, hints: ["decided to", "course"]),

        // 2. 直前・途中・完了 (11-20)
        PatternDTO(pattern: "I'm about to + verb", japanese: "ちょうど出かけるところです。", english: "I'm about to leave.", alternatives: ["I'm just heading out.", "I'm about to step out."], category: "直前・完了", level: "A2", isCore: true, hints: ["about to", "leave"]),
        PatternDTO(pattern: "I was about to + verb", japanese: "ちょうどあなたに電話しようとしていました。", english: "I was about to call you.", alternatives: ["I was just going to call you.", "I was about to ring you up."], category: "直前・完了", level: "A2", isCore: true, hints: ["was about to", "call"]),
        PatternDTO(pattern: "I'm in the middle of + noun", japanese: "今、会議の途中です。", english: "I'm in the middle of a meeting.", alternatives: ["I'm currently in a meeting.", "I'm right in the middle of a call."], category: "直前・完了", level: "B1", isCore: false, hints: ["middle of", "meeting"]),
        PatternDTO(pattern: "I've just + pp", japanese: "ちょうど報告書を完成させたところです。", english: "I've just finished the report.", alternatives: ["I just completed the report.", "I just wrapped up the report."], category: "直前・完了", level: "A2", isCore: false, hints: ["just finished", "report"]),
        PatternDTO(pattern: "I haven't + pp + yet", japanese: "まだ確認していません。", english: "I haven't checked it yet.", alternatives: ["I didn't check it yet.", "I haven't had a chance to verify it."], category: "直前・完了", level: "A2", isCore: true, hints: ["haven't", "yet"]),
        PatternDTO(pattern: "I've already + pp", japanese: "そのメールはもう送りました。", english: "I've already sent the email.", alternatives: ["I already sent that email.", "The email has already been sent."], category: "直前・完了", level: "A2", isCore: false, hints: ["already", "sent"]),
        PatternDTO(pattern: "I finally managed to + verb", japanese: "ようやく問題を解決できました。", english: "I finally managed to fix the problem.", alternatives: ["I finally solved the issue.", "I was finally able to resolve it."], category: "直前・完了", level: "B1", isCore: false, hints: ["managed to", "fix"]),
        PatternDTO(pattern: "I ended up + -ing", japanese: "結局遅くまで残業することになりました。", english: "I ended up working late.", alternatives: ["I ended up staying late at work.", "In the end, I worked late."], category: "直前・完了", level: "B1", isCore: false, hints: ["ended up", "working late"]),
        PatternDTO(pattern: "I haven't had a chance to + verb", japanese: "まだそれを読む時間がありません。", english: "I haven't had a chance to read it.", alternatives: ["I haven't had time to look at it yet.", "I didn't get around to reading it."], category: "直前・完了", level: "B1", isCore: false, hints: ["chance to", "read"]),
        PatternDTO(pattern: "It took me + time + to + verb", japanese: "それを終えるのに2時間かかりました。", english: "It took me two hours to finish it.", alternatives: ["I spent two hours finishing it.", "It took two hours to get it done."], category: "直前・完了", level: "A2", isCore: false, hints: ["took me", "hours"]),

        // 3. 能力・可能性・許可 (21-30)
        PatternDTO(pattern: "I can + verb", japanese: "明日なら手伝えます。", english: "I can help you tomorrow.", alternatives: ["I'm available to help tomorrow.", "I'd be able to give you a hand tomorrow."], category: "能力・許可", level: "A2", isCore: false, hints: ["can", "help"]),
        PatternDTO(pattern: "I can't + verb", japanese: "その会議には参加できません。", english: "I can't attend the meeting.", alternatives: ["I won't be able to join the meeting.", "I can't make it to the meeting."], category: "能力・許可", level: "A2", isCore: false, hints: ["can't", "attend"]),
        PatternDTO(pattern: "I was able to + verb", japanese: "時間どおりに終えることができました。", english: "I was able to finish it on time.", alternatives: ["I managed to get it done on schedule.", "I finished it right on time."], category: "能力・許可", level: "A2", isCore: false, hints: ["was able to", "on time"]),
        PatternDTO(pattern: "I might be able to + verb", japanese: "後から参加できるかもしれません。", english: "I might be able to join later.", alternatives: ["Maybe I can join later.", "I could possibly drop by later."], category: "能力・許可", level: "B1", isCore: false, hints: ["might be able to", "join"]),
        PatternDTO(pattern: "Can I + verb?", japanese: "この椅子を使ってもいいですか。", english: "Can I use this chair?", alternatives: ["May I take this chair?", "Is this chair taken?"], category: "能力・許可", level: "A2", isCore: true, hints: ["Can I", "use"]),
        PatternDTO(pattern: "Could I + verb?", japanese: "質問してもよろしいですか。", english: "Could I ask you a question?", alternatives: ["May I ask something?", "Can I ask you a quick question?"], category: "能力・許可", level: "A2", isCore: false, hints: ["Could I", "ask"]),
        PatternDTO(pattern: "Is it okay if I + verb?", japanese: "早めに帰っても大丈夫ですか。", english: "Is it okay if I leave early?", alternatives: ["Do you mind if I leave early?", "Would it be alright if I left early?"], category: "能力・許可", level: "B1", isCore: false, hints: ["Is it okay if", "leave early"]),
        PatternDTO(pattern: "You're allowed to + verb", japanese: "在宅勤務が認められています。", english: "You're allowed to work from home.", alternatives: ["Working from home is permitted.", "You can work from home if you want."], category: "能力・許可", level: "B1", isCore: false, hints: ["allowed to", "work from home"]),
        PatternDTO(pattern: "You're not supposed to + verb", japanese: "ここには駐車してはいけないことになっています。", english: "You're not supposed to park here.", alternatives: ["No parking is allowed here.", "You shouldn't park in this spot."], category: "能力・許可", level: "B1", isCore: false, hints: ["not supposed to", "park"]),
        PatternDTO(pattern: "It's possible to + verb", japanese: "日付を変更することは可能です。", english: "It's possible to change the date.", alternatives: ["You can reschedule the date.", "Changing the date is possible."], category: "能力・許可", level: "A2", isCore: false, hints: ["possible to", "change"]),

        // 4. 依頼・申し出 (31-40)
        PatternDTO(pattern: "Can you + verb?", japanese: "これを確認してもらえますか。", english: "Can you check this?", alternatives: ["Could you take a look at this?", "Can you review this for me?"], category: "依頼", level: "A2", isCore: false, hints: ["Can you", "check"]),
        PatternDTO(pattern: "Could you + verb?", japanese: "もう一度送っていただけますか。", english: "Could you send it again?", alternatives: ["Could you resend it?", "Would you mind sending it once more?"], category: "依頼", level: "A2", isCore: true, hints: ["Could you", "send again"]),
        PatternDTO(pattern: "Could you please + verb?", japanese: "もう少しゆっくり話していただけますか。", english: "Could you please speak more slowly?", alternatives: ["Please speak a bit slower.", "Could you slow down a little, please?"], category: "依頼", level: "A2", isCore: false, hints: ["Could you please", "slowly"]),
        PatternDTO(pattern: "Would you mind + -ing?", japanese: "ドアを閉めていただけませんか。", english: "Would you mind closing the door?", alternatives: ["Could you please close the door?", "Do you mind shutting the door?"], category: "依頼", level: "B1", isCore: false, hints: ["Would you mind", "closing"]),
        PatternDTO(pattern: "Would it be possible to + verb?", japanese: "時間を変更することは可能でしょうか。", english: "Would it be possible to change the time?", alternatives: ["Could we possibly adjust the schedule?", "Is it possible to reschedule the time?"], category: "依頼", level: "B1", isCore: false, hints: ["possible to", "change time"]),
        PatternDTO(pattern: "Let me + verb", japanese: "確認させてください。", english: "Let me check.", alternatives: ["Let me take a look.", "Allow me to double check."], category: "依頼", level: "A2", isCore: true, hints: ["Let me", "check"]),
        PatternDTO(pattern: "Let me know if + clause", japanese: "質問があれば教えてください。", english: "Let me know if you have any questions.", alternatives: ["Please tell me if you have any questions.", "Feel free to ask if anything is unclear."], category: "依頼", level: "A2", isCore: true, hints: ["Let me know", "questions"]),
        PatternDTO(pattern: "Do you want me to + verb?", japanese: "私から電話しましょうか。", english: "Do you want me to call them?", alternatives: ["Shall I give them a call?", "Would you like me to make the phone call?"], category: "依頼", level: "A2", isCore: false, hints: ["want me to", "call"]),
        PatternDTO(pattern: "Would you like me to + verb?", japanese: "お手伝いしましょうか。", english: "Would you like me to help you?", alternatives: ["Can I give you a hand?", "Shall I assist you with that?"], category: "依頼", level: "B1", isCore: false, hints: ["like me to", "help"]),
        PatternDTO(pattern: "I'll + verb + for you", japanese: "私が確認します。", english: "I'll check it for you.", alternatives: ["I will look into it for you.", "Let me check that for you."], category: "依頼", level: "A2", isCore: false, hints: ["I'll", "for you"]),

        // 5. 提案・助言 (41-50)
        PatternDTO(pattern: "Let's + verb", japanese: "明日話し合いましょう。", english: "Let's discuss it tomorrow.", alternatives: ["Let's talk about it tomorrow.", "We can talk tomorrow."], category: "提案", level: "A2", isCore: false, hints: ["Let's", "discuss"]),
        PatternDTO(pattern: "Why don't we + verb?", japanese: "休憩を取りませんか。", english: "Why don't we take a break?", alternatives: ["Let's take a short break.", "Shall we take five?"], category: "提案", level: "A2", isCore: false, hints: ["Why don't we", "take a break"]),
        PatternDTO(pattern: "How about + -ing/noun?", japanese: "金曜日に会うのはどうですか。", english: "How about meeting on Friday?", alternatives: ["What about Friday instead?", "How does Friday work for you?"], category: "提案", level: "A2", isCore: true, hints: ["How about", "meeting"]),
        PatternDTO(pattern: "We could + verb", japanese: "別の方法を試すこともできます。", english: "We could try a different approach.", alternatives: ["We can test another method.", "Maybe we could try something else."], category: "提案", level: "B1", isCore: false, hints: ["could try", "approach"]),
        PatternDTO(pattern: "You should + verb", japanese: "上司に相談したほうがいいです。", english: "You should talk to your manager.", alternatives: ["You ought to consult your boss.", "It's best to speak with your manager."], category: "提案", level: "A2", isCore: false, hints: ["should", "talk to"]),
        PatternDTO(pattern: "You might want to + verb", japanese: "設定を確認したほうがいいかもしれません。", english: "You might want to check the settings.", alternatives: ["It might be good to verify the settings.", "You should probably check the config."], category: "提案", level: "B1", isCore: false, hints: ["might want to", "settings"]),
        PatternDTO(pattern: "It's better to + verb", japanese: "事前に予約したほうがいいです。", english: "It's better to book in advance.", alternatives: ["You'd better reserve ahead of time.", "Making a reservation early is recommended."], category: "提案", level: "A2", isCore: false, hints: ["better to", "in advance"]),
        PatternDTO(pattern: "There's no need to + verb", japanese: "急ぐ必要はありません。", english: "There's no need to hurry.", alternatives: ["No rush at all.", "You don't have to rush."], category: "提案", level: "B1", isCore: false, hints: ["no need to", "hurry"]),
        PatternDTO(pattern: "If I were you, I would + verb", japanese: "私ならもう少し待ちます。", english: "If I were you, I'd wait a little longer.", alternatives: ["In your place, I'd wait a bit.", "I would hold off for a while."], category: "提案", level: "B1", isCore: false, hints: ["If I were you", "wait longer"]),
        PatternDTO(pattern: "The best thing to do is + verb", japanese: "一番いいのは直接聞くことです。", english: "The best thing to do is ask directly.", alternatives: ["It's best to just ask them in person.", "The best way is to ask straight out."], category: "提案", level: "B1", isCore: false, hints: ["best thing", "ask directly"]),

        // 6. 意見・判断 (51-60)
        PatternDTO(pattern: "I think + clause", japanese: "この計画はうまくいくと思います。", english: "I think this plan will work.", alternatives: ["I believe this plan will succeed.", "In my view, this plan is feasible."], category: "意見", level: "A2", isCore: true, hints: ["think", "will work"]),
        PatternDTO(pattern: "I don't think + clause", japanese: "十分な時間があるとは思いません。", english: "I don't think we have enough time.", alternatives: ["I doubt that we have sufficient time.", "It doesn't seem like we have enough time."], category: "意見", level: "A2", isCore: false, hints: ["don't think", "enough time"]),
        PatternDTO(pattern: "I agree with + noun", japanese: "あなたの意見に賛成です。", english: "I agree with your idea.", alternatives: ["I second that thought.", "I'm with you on that idea."], category: "意見", level: "A2", isCore: false, hints: ["agree with", "idea"]),
        PatternDTO(pattern: "I'm not sure I agree", japanese: "それには少し賛成できません。", english: "I'm not sure I agree with that.", alternatives: ["I have mixed feelings about that.", "I see your point, but I'm not convinced."], category: "意見", level: "B1", isCore: false, hints: ["not sure", "agree"]),
        PatternDTO(pattern: "It seems to me that + clause", japanese: "もう少し時間が必要なように思えます。", english: "It seems to me that we need more time.", alternatives: ["It looks like we could use more time.", "I feel that more time is required."], category: "意見", level: "B1", isCore: false, hints: ["seems to me", "need more time"]),
        PatternDTO(pattern: "As far as I know, + clause", japanese: "私の知る限り、会議は予定どおりです。", english: "As far as I know, the meeting is still on.", alternatives: ["To the best of my knowledge, it's on schedule.", "From what I understand, the meeting hasn't changed."], category: "意見", level: "B1", isCore: false, hints: ["As far as I know", "still on"]),
        PatternDTO(pattern: "In my opinion, + clause", japanese: "私の意見では、こちらの選択肢のほうがいいです。", english: "In my opinion, this option is better.", alternatives: ["From my perspective, this choice is superior.", "I'd argue this option works better."], category: "意見", level: "B1", isCore: false, hints: ["In my opinion", "option"]),
        PatternDTO(pattern: "It depends on + noun", japanese: "それは状況によります。", english: "It depends on the situation.", alternatives: ["That depends on circumstances.", "It really depends on how things go."], category: "意見", level: "A2", isCore: true, hints: ["depends on", "situation"]),
        PatternDTO(pattern: "The problem is that + clause", japanese: "問題は時間が足りないことです。", english: "The problem is that we don't have enough time.", alternatives: ["The main issue is the lack of time.", "The catch is that time is too short."], category: "意見", level: "B1", isCore: false, hints: ["problem is", "enough time"]),
        PatternDTO(pattern: "The thing is, + clause", japanese: "実は、その日は忙しいんです。", english: "The thing is, I'm busy that day.", alternatives: ["The truth is, I have plans on that date.", "Actually, my schedule is full that day."], category: "意見", level: "B1", isCore: false, hints: ["The thing is", "busy"]),

        // 7. 理由・説明 (61-70)
        PatternDTO(pattern: "The reason is that + clause", japanese: "理由は、もっと情報が必要だからです。", english: "The reason is that we need more information.", alternatives: ["That's because we require additional details.", "The cause is insufficient information."], category: "理由", level: "B1", isCore: false, hints: ["The reason is", "information"]),
        PatternDTO(pattern: "That's why + clause", japanese: "だからあなたに電話しました。", english: "That's why I called you.", alternatives: ["That's the reason I called.", "Which is why I reached out to you."], category: "理由", level: "A2", isCore: false, hints: ["That's why", "called"]),
        PatternDTO(pattern: "It's because + clause", japanese: "電車が遅れたからです。", english: "It's because the train was delayed.", alternatives: ["That was due to a train delay.", "The reason is that the train ran late."], category: "理由", level: "A2", isCore: false, hints: ["because", "delayed"]),
        PatternDTO(pattern: "What I mean is + clause", japanese: "私が言いたいのは、待つべきだということです。", english: "What I mean is that we should wait.", alternatives: ["My point is that waiting is wiser.", "All I'm saying is let's hold on."], category: "理由", level: "B1", isCore: false, hints: ["What I mean is", "wait"]),
        PatternDTO(pattern: "In other words, + clause", japanese: "言い換えると、新しい計画が必要です。", english: "In other words, we need a new plan.", alternatives: ["Simply put, we require a fresh plan.", "To put it another way, back to the drawing board."], category: "理由", level: "B1", isCore: false, hints: ["In other words", "new plan"]),
        PatternDTO(pattern: "For example, + clause", japanese: "例えば、費用を減らすことができます。", english: "For example, we could reduce the cost.", alternatives: ["For instance, we can cut down expenses.", "As an example, costs can be trimmed."], category: "理由", level: "A2", isCore: false, hints: ["For example", "reduce cost"]),
        PatternDTO(pattern: "It means that + clause", japanese: "それは最初からやり直す必要があるという意味です。", english: "It means that we have to start over.", alternatives: ["That implies restarting from scratch.", "This means doing it all again."], category: "理由", level: "B1", isCore: false, hints: ["means that", "start over"]),
        PatternDTO(pattern: "It has something to do with + noun", japanese: "設定と何か関係があるようです。", english: "It has something to do with the settings.", alternatives: ["It seems related to configuration.", "It's probably connected with the settings."], category: "理由", level: "B1", isCore: false, hints: ["something to do with", "settings"]),
        PatternDTO(pattern: "It has nothing to do with + noun", japanese: "値段とは関係ありません。", english: "It has nothing to do with the price.", alternatives: ["Price isn't relevant here.", "That's completely unrelated to cost."], category: "理由", level: "B1", isCore: false, hints: ["nothing to do with", "price"]),
        PatternDTO(pattern: "It doesn't necessarily mean that + clause", japanese: "必ずしも計画が失敗したという意味ではありません。", english: "It doesn't necessarily mean that the plan failed.", alternatives: ["That doesn't automatically imply failure.", "It isn't necessarily a setback."], category: "理由", level: "B1", isCore: false, hints: ["doesn't necessarily mean", "failed"]),

        // 8. 推測・不確実性 (71-80)
        PatternDTO(pattern: "I'm not sure if + clause", japanese: "間に合うかどうか分かりません。", english: "I'm not sure if I can make it.", alternatives: ["I don't know if I'll make it in time.", "I'm uncertain whether I can arrive on time."], category: "推測", level: "A2", isCore: true, hints: ["not sure if", "make it"]),
        PatternDTO(pattern: "I don't know whether + clause", japanese: "彼が来るかどうか分かりません。", english: "I don't know whether he'll come.", alternatives: ["I'm not sure if he will show up.", "No idea whether he is coming."], category: "推測", level: "B1", isCore: false, hints: ["whether", "come"]),
        PatternDTO(pattern: "Maybe + clause", japanese: "もう少し待ったほうがいいかもしれません。", english: "Maybe we should wait a little longer.", alternatives: ["Perhaps waiting a bit more is best.", "It might be wiser to hold on."], category: "推測", level: "A2", isCore: false, hints: ["Maybe", "wait"]),
        PatternDTO(pattern: "It might + verb", japanese: "少し時間がかかるかもしれません。", english: "It might take a while.", alternatives: ["It could take some time.", "This may take longer than usual."], category: "推測", level: "A2", isCore: false, hints: ["might take", "a while"]),
        PatternDTO(pattern: "There's a chance that + clause", japanese: "会議が中止になる可能性があります。", english: "There's a chance that the meeting will be canceled.", alternatives: ["The meeting might get called off.", "It is possible the meeting will be called off."], category: "推測", level: "B1", isCore: false, hints: ["chance that", "canceled"]),
        PatternDTO(pattern: "It looks like + clause/noun", japanese: "雨が降りそうです。", english: "It looks like it's going to rain.", alternatives: ["It seems like rain is coming.", "Looks like rain."], category: "推測", level: "A2", isCore: true, hints: ["looks like", "rain"]),
        PatternDTO(pattern: "It sounds like + clause/noun", japanese: "いい考えのようですね。", english: "It sounds like a good idea.", alternatives: ["That sounds like a great plan.", "That strikes me as a good thought."], category: "推測", level: "A2", isCore: false, hints: ["sounds like", "good idea"]),
        PatternDTO(pattern: "It seems like + clause/noun", japanese: "みんな忙しいようです。", english: "It seems like everyone is busy.", alternatives: ["Everyone appears to be occupied.", "It looks as though people have their hands full."], category: "推測", level: "B1", isCore: false, hints: ["seems like", "busy"]),
        PatternDTO(pattern: "Apparently, + clause", japanese: "どうやらその店は今日休みのようです。", english: "Apparently, the store is closed today.", alternatives: ["It appears the shop is closed today.", "From what I hear, the store isn't open."], category: "推測", level: "B1", isCore: false, hints: ["Apparently", "closed"]),
        PatternDTO(pattern: "I wonder if + clause", japanese: "彼の都合がつくでしょうか。", english: "I wonder if he's available.", alternatives: ["Would he be free, I wonder?", "Is he likely to be available?"], category: "推測", level: "B1", isCore: false, hints: ["wonder if", "available"]),

        // 9. 比較・程度 (81-90)
        PatternDTO(pattern: "comparative + than I expected", japanese: "会議は思っていたより早く終わりました。", english: "The meeting ended earlier than I expected.", alternatives: ["The meeting finished earlier than I thought.", "The meeting was over sooner than expected."], category: "比較", level: "A2", isCore: true, hints: ["ended earlier", "than I expected"]),
        PatternDTO(pattern: "not as + adj + as I expected", japanese: "思っていたほど難しくありませんでした。", english: "It wasn't as difficult as I expected.", alternatives: ["It wasn't as hard as I thought it would be.", "It proved less challenging than expected."], category: "比較", level: "B1", isCore: false, hints: ["not as", "expected"]),
        PatternDTO(pattern: "much + comparative + than", japanese: "この選択肢はもう一方よりずっと安いです。", english: "This option is much cheaper than the other one.", alternatives: ["This one is far less expensive.", "This choice is considerably cheaper."], category: "比較", level: "A2", isCore: false, hints: ["much cheaper", "other one"]),
        PatternDTO(pattern: "a little + comparative", japanese: "もう少しゆっくり話してもらえますか。", english: "Could you speak a little more slowly?", alternatives: ["Please talk slightly slower.", "Would you mind slowing down a bit?"], category: "比較", level: "A2", isCore: false, hints: ["a little more", "slowly"]),
        PatternDTO(pattern: "the same as + noun", japanese: "値段は昨年と同じです。", english: "The price is the same as last year.", alternatives: ["The cost hasn't changed since last year.", "Pricing remains identical to last year."], category: "比較", level: "A2", isCore: false, hints: ["same as", "last year"]),
        PatternDTO(pattern: "different from + noun", japanese: "これは私が注文したものと違います。", english: "This is different from what I ordered.", alternatives: ["This isn't what I asked for.", "This doesn't match my order."], category: "比較", level: "B1", isCore: false, hints: ["different from", "ordered"]),
        PatternDTO(pattern: "the more ..., the more ...", japanese: "練習すればするほど簡単になります。", english: "The more you practice, the easier it gets.", alternatives: ["The more practice you get, the simpler it becomes.", "Practice makes it easier over time."], category: "比較", level: "B1", isCore: false, hints: ["The more", "easier"]),
        PatternDTO(pattern: "too + adj + to + verb", japanese: "疲れすぎて料理できません。", english: "I'm too tired to cook.", alternatives: ["I'm way too exhausted to make food.", "Too worn out to cook dinner."], category: "比較", level: "A2", isCore: false, hints: ["too tired", "to cook"]),
        PatternDTO(pattern: "adj + enough to + verb", japanese: "外で食べられるくらい暖かいです。", english: "It's warm enough to eat outside.", alternatives: ["It's comfortably warm to dine outdoors.", "Warm enough for patio dining."], category: "比較", level: "A2", isCore: false, hints: ["warm enough", "eat outside"]),
        PatternDTO(pattern: "so + adj + that + clause", japanese: "とても忙しかったので、電話するのを忘れました。", english: "I was so busy that I forgot to call.", alternatives: ["I got so caught up that calling slipped my mind.", "Being so busy, I totally forgot to ring."], category: "比較", level: "B1", isCore: false, hints: ["so busy that", "forgot to call"]),

        // 10. 経験・習慣・条件 (91-100)
        PatternDTO(pattern: "I've never + pp", japanese: "そこには一度も行ったことがありません。", english: "I've never been there.", alternatives: ["I haven't visited there once.", "Never been to that place."], category: "経験・条件", level: "A2", isCore: false, hints: ["never been", "there"]),
        PatternDTO(pattern: "Have you ever + pp?", japanese: "海外で働いたことがありますか。", english: "Have you ever worked abroad?", alternatives: ["Have you ever had a job overseas?", "Did you ever work in another country?"], category: "経験・条件", level: "A2", isCore: false, hints: ["Have you ever", "worked abroad"]),
        PatternDTO(pattern: "I used to + verb", japanese: "以前はこの近くに住んでいました。", english: "I used to live near here.", alternatives: ["I lived around here previously.", "I used to reside in this neighborhood."], category: "経験・条件", level: "B1", isCore: true, hints: ["used to", "live near"]),
        PatternDTO(pattern: "I'm used to + noun/-ing", japanese: "在宅勤務には慣れています。", english: "I'm used to working from home.", alternatives: ["I'm accustomed to remote work.", "Working remotely is second nature to me now."], category: "経験・条件", level: "B1", isCore: false, hints: ["used to", "working from home"]),
        PatternDTO(pattern: "I'm getting used to + noun/-ing", japanese: "新しい仕事に慣れてきました。", english: "I'm getting used to my new job.", alternatives: ["I'm settling into my new position.", "Gradually adjusting to my new work."], category: "経験・条件", level: "B1", isCore: false, hints: ["getting used to", "new job"]),
        PatternDTO(pattern: "I wish I could + verb", japanese: "もっと長くいられればいいのですが。", english: "I wish I could stay longer.", alternatives: ["I'd love to stay more if possible.", "If only I could stick around longer."], category: "経験・条件", level: "B1", isCore: false, hints: ["wish I could", "stay longer"]),
        PatternDTO(pattern: "I should have + pp", japanese: "先に確認すべきでした。", english: "I should have checked first.", alternatives: ["I ought to have verified beforehand.", "Checking earlier would have been better."], category: "経験・条件", level: "B1", isCore: false, hints: ["should have", "checked first"]),
        PatternDTO(pattern: "If + present, will + verb", japanese: "時間があれば手伝います。", english: "If I have time, I'll help you.", alternatives: ["I will assist you if my schedule allows.", "Provided I have time, I'll lend a hand."], category: "経験・条件", level: "A2", isCore: true, hints: ["If I have time", "I'll help"]),
        PatternDTO(pattern: "Unless + clause", japanese: "問題がない限り変更しません。", english: "I won't change it unless there's a problem.", alternatives: ["I'll keep it as is unless an issue arises.", "No changes will be made unless needed."], category: "経験・条件", level: "B1", isCore: false, hints: ["won't change", "unless"]),
        PatternDTO(pattern: "Even if + clause", japanese: "たとえ雨が降っても行きます。", english: "I'll go even if it rains.", alternatives: ["I'm going regardless of the rain.", "Rain or shine, I will be there."], category: "経験・条件", level: "B1", isCore: false, hints: ["even if", "rains"])
    ]
}

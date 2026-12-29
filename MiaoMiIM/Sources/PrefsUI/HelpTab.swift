import SwiftUI

struct HelpTab: View {
    /// 顯示用版本字串：CFBundleShortVersionString（build 號不同時附上）
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        guard var build = info?["CFBundleVersion"] as? String, build != short else { return short }
        if build.hasPrefix(short + ".") { build.removeFirst(short.count + 1) }
        return "\(short)（build \(build)）"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                // ── 使用方法 ──

                Label("使用方法", systemImage: "book").font(Typo.h1)

                guide("匯入字表", icon: "doc.badge.arrow.up", steps: [
                    "首次使用時，系統會引導匯入 liu.cin 字表",
                    "也可從設定視窗 →「輸入」→「匯入字表⋯」手動匯入",
                    "字表在裝置上編譯為 .bin，不上傳、不外流",
                    "支援 .cin（主表）和 .txt（擴充表）",
                ])

                guide("基本打字", icon: "character.cursor.ibeam", steps: [
                    "輸入嘸蝦米碼，按空白鍵送字",
                    "候選字多於一個時，按 1–9 數字鍵選字",
                    "按 v / r / s / f 快速選第 2–5 候選字",
                    "按 * (Shift+8) 當萬用碼，不確定的碼用 * 代替",
                    "按 Enter 直接送出原始碼文字",
                    "按 / 空閒時直接送出（適合 slash command）",
                    "Tab / 方向鍵翻頁選字",
                ])

                guide("拆碼教練", icon: "graduationcap", steps: [
                    "送字後，若同一個字有更短的字碼，貓娘會用對話泡泡教你",
                    "之後改用短碼打出來，她會誇獎一次；貓娘關閉時改用小框提示，不誇獎",
                    "同一個字十分鐘內只提示一次；不改變候選字與排序",
                    "只統計提示與改用短碼的總次數，不記錄是哪些字",
                    "可在「輸入」分頁關閉",
                ])

                guide("貓娘", icon: "cat", steps: [
                    "打字時出現在選字窗旁，會待機、打字、連打，停久了會睡著",
                    "純裝飾，不影響候選字；開啟「減少動態效果」時不換圖",
                    "可在「外觀」分頁關閉",
                ])

                guide("AI 改寫", icon: "wand.and.stars", steps: [
                    "選取文字後打 ,,AI + Space，預覽後按「替換」才會改",
                    "需要開啟「喵米小幫手」（在家目錄的「應用程式」），並允許「\(AppConstants.accessibilityPermissionName)」",
                    "可用 Claude、Codex 或自架模型；前兩者會把選取的文字送到雲端",
                    "輸入法本身不連網，也不會讀取選取的文字",
                ])

                guide("寫 commit 說明", icon: "arrow.triangle.branch", steps: [
                    "在終端機打 ,,CM + Space，用中文說改了什麼，按 Enter",
                    "AI 寫成一行英文，Enter 貼上說明，⌘Enter 貼上整行 git commit -am",
                    "只會貼上，不會執行；和 AI 改寫共用小幫手與 AI 來源",
                ])

                guide("用中文問指令", icon: "terminal", steps: [
                    "在終端機打 ,,SH + Space，用中文說想做什麼，按 Enter",
                    "AI 給一行指令與說明，Enter 貼上；會改動或刪除東西的以紅字標示，要按 ⌘Enter",
                    "只會貼上，不會執行；紅字只是提醒，執行前請自己看過",
                    "預設是 Mac 的寫法，要 Linux 的就說「在 Linux」",
                ])

                guide("幫我回", icon: "arrowshape.turn.up.left", steps: [
                    "複製對方的訊息，點到要回覆的輸入框，打 ,,RE + Space",
                    "用中文說重點（可留空），按 Enter 寫出回覆，再按 Enter 貼上；只貼上，不會送出",
                    "可選一般、正式、輕鬆；回覆的語言跟著對方",
                    "按 Enter 前不會送出任何內容；密碼管理工具標記為機密的內容不讀取",
                ])

                guide("跟貓娘聊天", icon: "bubble.left", steps: [
                    "打 ,,MI + Space，輸入一句話按 Enter，Esc 關閉",
                    "用 Claude 或 Codex 時，店家、天氣這類會變動的事會上網查，要等久一點；GB10 不能查",
                    "問的內容會成為搜尋關鍵字，不要打機密資料；她不記得上一句，也看不到檔案和螢幕",
                ])

                guide("同音字查詢", icon: "character.phonetic", steps: [
                    "打 ,,TO + Space 進入同音字模式",
                    "進入後每次送字都會列出該字的同音字",
                    "再打 ,,TO + Space 退出同音字模式",
                ])

                guide("注音反查", icon: "textformat.abc", steps: [
                    "打 ,,ZH + Space → 切換注音反查（打注音看嘸蝦米碼）",
                    "再打 ,,ZH + Space 切回嘸蝦米",
                ])

                guide("中英文切換", icon: "globe", steps: [
                    "單擊 Shift → 切換中／英文（可在「輸入」分頁關閉或另設快速鍵）",
                    "按住 Shift → 暫時英文，放開回中文",
                    "Shift + Space → 全形空白",
                    ",, + Space → 全形空白（另一種方式）",
                ])

                guide("擴充表", icon: "doc.text", steps: [
                    "擴充表放在 ~/Library/Application Support/MiaoMi/tables/",
                    "格式：編碼<Tab>內容，一行一筆（# 開頭為註解）",
                    "修改後打 ,,RL + Space 即時重載",
                ])

                guide("固定同碼字排序", icon: "pin.fill", steps: [
                    "打 ,,PIN + Space 進入固定排序模式",
                    "輸入碼（如 hj），候選字列表出現",
                    "按數字鍵依序選擇要固定的字（如先選「手」再選「乎」）",
                    "按 Space 確認，該碼的候選順序即固定",
                    "打 ,,UNPINx + Space 解除（x 為碼，如 ,,UNPINhj）",
                    "也可在設定視窗 →「輸入」→「固定同碼字排序」中操作",
                ])

                Divider()

                // ── 快捷鍵速查 ──

                Label("快捷鍵速查", systemImage: "command").font(Typo.h1)

                section("基本操作", icon: "keyboard", items: [
                    ("空白鍵", "送字"),
                    ("1–9, 0", "選字"),
                    ("* (星號)", "萬用碼"),
                    ("v / r / s / f", "補碼（第 2–5 候選字）"),
                    ("' ; /", "直送（不攔截，方便寫程式）"),
                    ("Tab / ← →", "翻頁選字"),
                ])

                section("切換", icon: "arrow.left.arrow.right", items: [
                    ("Shift 單擊", "中／英文切換"),
                    ("Shift 按住", "暫時英文模式"),
                    ("Shift + Space", "全形空白"),
                ])

                section("命令模式（,, 開頭）", icon: "command", items: [
                    (",,T", "繁體中文（預設）"),
                    (",,S", "簡體中文"),
                    (",,TS", "繁→簡轉換"),
                    (",,ST", "簡→繁轉換"),
                    (",,ZH", "注音查碼"),
                    (",,TO", "同音字查詢模式"),
                    (",,RL", "重載字表＋擴充表"),
                    (",,AI", "改寫選取的文字"),
                    (",,CM", "用中文寫 commit 說明，轉成英文"),
                    (",,SH", "用中文問一行終端機指令"),
                    (",,RE", "幫忙回覆剛複製的訊息"),
                    (",,MI", "跟貓娘聊天"),
                    (",,PIN", "固定同碼字排序"),
                    (",,UNPINx", "解除碼 x 的固定排序"),
                    (",,C", "顯示當前模式"),
                    (",,H", "命令說明"),
                ])

                section("擴充表", icon: "doc.text", items: [
                    ("路徑", "~/Library/Application Support/MiaoMi/tables/*.txt"),
                    ("格式", "編碼<Tab>內容，一行一筆"),
                    ("重載", "修改後打 ,,RL 即時生效"),
                ])

                section("資料路徑", icon: "folder", items: [
                    ("liu.cin", "嘸蝦米字表"),
                    ("pinned.db", "固定排序資料（,,PIN）"),
                    ("tables/", "擴充表資料夾"),
                    ("debug.log", "Debug 日誌（開啟時）"),
                ])

                HStack {
                    Spacer()
                    Text("所有資料存放於 ~/Library/Application Support/MiaoMi/")
                        .font(Typo.caption).foregroundStyle(.tertiary)
                    Spacer()
                }

                Divider()

                // ── 語料來源與授權 ──

                Label("語料來源與授權", systemImage: "doc.text").font(Typo.h1)

                creditSection("核心資料", items: [
                    ("注音對照表", "威注音 VanguardLexicon", "MIT"),
                    ("繁簡對照表", "OpenCC", "Apache 2.0"),
                    ("萌典字頻", "萌典（教育部辭典）", "CC0"),
                ])

                Text("本程式碼以 MIT 授權釋出。各語料依其原始授權條款使用。")
                    .font(Typo.caption).foregroundStyle(.secondary)

                HStack(spacing: 4) {
                    Text("版本：").font(Typo.caption).foregroundStyle(.secondary)
                    Text(Self.versionText).font(Typo.bodyMono).foregroundStyle(.secondary)
                }

                HStack(spacing: 4) {
                    Text("衍生自 OhMyBias（MIT）：").font(Typo.caption).foregroundStyle(.secondary)
                    Link("github.com/plateaukao/ohmybias",
                         destination: URL(string: "https://github.com/plateaukao/ohmybias")!)
                        .font(Typo.caption)
                }
            }
            .padding(20)
        }
    }

    // MARK: - Guide (numbered steps)

    @ViewBuilder
    private func guide(_ title: String, icon: String, steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(Typo.h2)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(i + 1).")
                        .font(Typo.bodyMono)
                        .foregroundStyle(.secondary)
                        .frame(width: 20, alignment: .trailing)
                    Text(step).font(Typo.body)
                }
            }
        }
    }

    // MARK: - Section (key-value table)

    @ViewBuilder
    private func section(_ title: String, icon: String, items: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(Typo.h2)
            ForEach(items, id: \.0) { key, desc in
                HStack(alignment: .top, spacing: 0) {
                    Text(key)
                        .font(Typo.bodyMono)
                        .frame(width: 160, alignment: .leading)
                    Text(desc)
                        .font(Typo.body)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Credit section (name / source / license)

    @ViewBuilder
    private func creditSection(_ title: String, items: [(String, String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Typo.h3).foregroundStyle(.secondary)
            ForEach(items, id: \.0) { name, source, license in
                HStack(alignment: .top, spacing: 0) {
                    Text(name).font(Typo.bodyMono).frame(width: 140, alignment: .leading)
                    Text(source).font(Typo.body).frame(width: 220, alignment: .leading)
                    Text(license).font(Typo.cardDesc).foregroundStyle(.secondary)
                }
            }
        }
    }
}

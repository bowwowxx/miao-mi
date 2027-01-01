# 喵米（MiaoMi）

<p align="center"><img src="docs/images/mascot.png" width="640" alt="貓娘的四種狀態：待機、打字、連打、睡著"></p>

macOS 嘸蝦米（Boshiamy）輸入法 — 純 Swift、零第三方依賴。衍生自 [OhMyBias](https://github.com/plateaukao/ohmybias) v0.8.2（MIT）。

**Windows 版**：[miao-mi-windows](https://github.com/bowwowxx/miao-mi-windows)（[下載](https://github.com/bowwowxx/miao-mi-windows/releases)）

| 重點 | 內容 |
|---|---|
| 精簡核心 | 先減再加：拿掉速成、日文等，程式從 6,630 行減到 6,313 行，才開始加新功能 |
| 修好 bug | 大字表對錯字、多字詞被拆開、重新匯入無效、`,,` 命令被當成快速選字 |
| 拆碼教練 | 有更短的碼，貓娘就用對話泡泡教你；改用短碼會誇獎 |
| 選字窗貓 | 待機、打字、連打、睡著四種狀態 |
| AI 修飾文句 | `,,AI` 開啟編輯視窗，來回修改到滿意再複製，支援 Claude、Codex、GB10（地端 AI） |
| AI commit | `,,CM` 用中文說改了什麼，變成一行英文，只貼上、不執行 |
| AI 問指令 | `,,SH` 用中文說想做什麼，得到一行終端機指令，只貼上、不執行 |
| 跟貓娘聊天 | `,,SAY` 一問一答，天氣、股價、店家會上網查，不用另外開網頁；不記得上一句，也不留紀錄 |

候選字只照字表順序。輸入法本身不連網，也不記錄打了什麼。

| 選字窗與貓娘 | 拆碼教練 |
|---|---|
| <img src="docs/images/candidates.png" width="400" alt="選字窗旁的貓娘"> | <img src="docs/images/coach.png" width="400" alt="貓娘用對話泡泡教較短的字碼，學會了會誇獎"> |

| `,,SH` 問指令 | `,,SH` 會改動的以紅字標示 |
|---|---|
| <img src="docs/images/shell.png" width="400" alt="用中文問，得到一行終端機指令"> | <img src="docs/images/shell-risk.png" width="400" alt="會刪除檔案的指令以紅字標示，要按 Command Enter 才貼上"> |

| `,,CM` commit 說明 | `,,SAY` 跟貓娘聊天 |
|---|---|
| <img src="docs/images/commit.png" width="400" alt="用中文寫 commit 說明"> | <img src="docs/images/chat.png" width="400" alt="貓娘用對話泡泡回答"> |

圖中文字與字碼僅為示意。

## 安裝

需要 Apple Silicon、macOS 14 以上，以及自備合法取得的嘸蝦米字表 `liu.cin`（UTF-8，本專案不附）。

**方法一：安裝檔**

到 [Releases](https://github.com/bowwowxx/miao-mi/releases) 下載 `MiaoMi-版本.pkg`，雙擊安裝。安裝檔沒有經過 Apple 公證，第一次會被擋下：
到「系統設定 → 隱私權與安全性」按「仍要打開」。更新時下載新版再裝一次。

**方法二：自己編譯**

```bash
xcode-select --install     # 沒裝過開發工具才需要
git clone https://github.com/bowwowxx/miao-mi.git
cd miao-mi
./miaomi.sh                # 編譯並安裝，會要求輸入 Mac 密碼
```

裝好之後：

1. 登出再登入
2. 系統設定 → 鍵盤 → 輸入方式 → ＋ → 繁體中文 → 喵米
3. 切換到喵米，依畫面匯入 `liu.cin`（之後可從選單的「喵米設定⋯」匯入）

<p align="center"><img src="docs/images/install.png" width="760" alt="左：安裝完成的畫面；右：喵米小幫手的權限顯示已開啟"></p>

| 要開的 | 位置 | 用途 |
|---|---|---|
| 喵米 | 系統設定 → 鍵盤 → 輸入方式 | 打字（必要） |
| MiaoMiHelper（喵米小幫手） | 系統設定 → 隱私權與安全性 → 輔助使用（macOS 27 叫「裝置控制和資料取用」） | `,,CM`、`,,SH`（選用） |

自己編譯的更新方式：`git pull && ./miaomi.sh`　移除：`./miaomi.sh uninstall`

### 使用 AI 功能（選用）

| 支援的 AI | 需要準備 | 文字送到哪裡 |
|---|---|---|
| Claude（預設） | 安裝 `claude` 指令並登入 | 雲端 |
| Codex | 安裝 `codex` 指令並登入 | 雲端 |
| GB10（地端 AI） | OpenAI 相容 API 的位址，例如 `http://主機:8888/v1` | 自己的機器 |

**模型**：Claude 和 Codex 會自動讀取 Claude Code、Codex 目前設定的模型，所以要先在那邊登入並選好模型，之後換模型也會跟著換。
沒設定過就用它們的預設；想讓喵米固定用某個模型，在小幫手的「模型」欄填名稱。

GB10 也可以換成其他有 OpenAI 相容 API 的地端模型。連不到時只會提示，不會自動改送雲端。

1. 準備好上表任一種 AI，用 Claude 或 Codex 的話先登入並選好模型
2. 執行 `open ~/Applications/MiaoMiHelper.app`，選擇 AI 來源
3. 在小幫手視窗按「前往開啟⋯」，打開 MiaoMiHelper，看到「已開啟」就完成。用安裝檔更新後要重新打開一次

## 常用指令

中文模式下輸入，按空白或 Enter 執行。

| 指令 | 作用 |
|---|---|
| `,,AI` | 修飾文句：`⌘↩` 送出，可反覆修改，改好按右上角圖示複製 |
| `,,CM` | 用中文寫 commit 說明，轉成英文：`⌘↩` 貼上整行指令，`↩` 只貼說明 |
| `,,SH` | 用中文問終端機指令：`↩` 貼上；會改動或刪除東西的顯示紅字，要按 `⌘↩` |
| `,,SAY` | 跟貓娘聊天，Esc 關閉 |
| `,,ZH`／`,,TO` | 注音查碼／同音字 |
| `,,H` | 顯示所有指令 |

### `,,SH` 可以這樣問

在終端機打 `,,SH` 加空白，用平常說話的方式寫想做的事，按 Enter。以下是實際問過的例子，每次得到的指令可能略有不同：

| 這樣問 | 得到的指令 |
|---|---|
| 我想搬移下載資料夾的 pdf 到文件的 報表 資料夾 | `mkdir -p ~/Documents/報表 && mv -n ~/Downloads/*.pdf ~/Documents/報表/` |
| 在這個資料夾找出有寫到 timeout 的檔案 | `grep -rli 'timeout' .` |
| 看 8080 port 被誰佔用 | `lsof -nP -iTCP:8080 -sTCP:LISTEN` |
| 看 kafka 這個 namespace 裡沒在跑的 pod | `oc get pods -n kafka --no-headers \| grep -vE 'Running\|Completed'` |
| 看某個 pod 前一次當掉的 log | `oc logs <pod> --previous` |
| 列出 IBM Cloud 上的 openshift 叢集 | `ibmcloud oc cluster ls` |
| 重啟 api 這個 deployment | 🔴 `oc rollout restart deployment/api` |
| 刪掉 7 天前的 log 檔 | 🔴 `find . -type f -name '*.log' -mtime +7 -delete` |

- 🔴 會改動或刪除東西，畫面以紅字標示，要按 `⌘↩` 才貼上。紅字只是提醒，可能漏標，執行前請自己看過
- `<pod>` 這種角括號要換成實際的名稱；問的時候直接說出名稱，就會幫你填好
- 預設是 Mac 的寫法，要 Linux 的就在句子裡說「在 Linux」
- 只看得到你打的那句話，不知道你有哪些檔案或叢集，名稱和位置說清楚會比較準

### `,,AI` 修飾文句

<p align="center"><img src="docs/images/rewrite.png" width="560" alt="修飾文句的編輯視窗，上面是舊的，下面是 AI 修好的"></p>

1. 先選取文字按 `⌘C`，再打 `,,AI` 加空白，文字會自動帶進視窗；沒有複製就開空白視窗，自己輸入或貼上
2. 按 `⌘↩` 送出，下面出現 AI 修好的文字，可以再改、再按 `⌘↩` 送出，次數不限；上面的舊文字留著，可以選字複製
3. 滿意後按下面文字框右上角的複製圖示，或用滑鼠選取要的部分複製，再貼到要用的地方

- 語氣可選一般、正式、輕鬆；保留原本的語言、分段與 Markdown，程式碼、路徑與網址不改
- 要換一段文字時按「清空」，會清掉上下兩框
- Enter 是換行，Esc 不會關閉視窗，要按視窗右上角的 ✕。關閉後內容就清掉，不留紀錄
- 同一份複製的內容只自動帶入一次；密碼管理工具標記為機密的內容不讀取
- 按送出前不會送出任何內容。AI 仍可能改錯意思，使用前請看一眼
- 不需要開權限，只要設定好 AI 來源

### `,,SAY` 跟貓娘聊天

| 問午餐 | 問天氣 |
|---|---|
| <img src="docs/images/chat-ask.png" width="400" alt="問貓娘午餐吃什麼，她上網查了之後回答，並提醒出發前先看官網"> | <img src="docs/images/chat-weather.png" width="400" alt="問貓娘桃園天氣，她上網查了預報，提醒帶傘和厚外套，還催主人早點睡"> |

打 `,,SAY` 加空白，問一句按 Enter，Esc 關閉。不需要開權限，只要設定好 AI 來源。

- 用 Claude 或 Codex 時，店家、天氣、新聞這類會變動的事會上網查，通常要等 10～30 秒；一般聊天約 3～5 秒。查到的不一定是最新的，出門前再確認一下
- 自架模型（GB10）不能上網查，要查就在右上角換來源
- 問的內容會成為搜尋關鍵字，不要打機密資料。只有 `,,SAY` 會上網查，其他指令不會
- 適合問一句就有答案的事，回答在 80 字左右。她不記得上一句，也看不到你的檔案和螢幕，要連續追問或長篇回答還是用 Claude、ChatGPT

可以這樣問：

| 問題 | 她會怎麼做 |
|---|---|
| 午餐華泰名品城有什麼可以吃的，吃完還想買飲料 | 上網查店家，並說明資料是哪一年的 |
| 桃園今天天氣如何 | 上網查今天的預報 |
| 台積電最新的收盤價是多少？ | 上網查，並說明是哪一天的 |
| 嘸蝦米要怎麼練比較快？ | 直接回答 |
| 今天看了一整天的 pod 好累 | 陪你聊聊 |

## 來源與授權

本專案以 [OhMyBias](https://github.com/plateaukao/ohmybias) v0.8.2 的原始碼為基礎改作，依 MIT License 使用。
原著作權聲明「Copyright (c) 2026 FakeRocket543」與授權全文保留在 [`LICENSE`](LICENSE)，本專案同樣以 MIT 授權。

| 內容 | 來源 | 授權 |
|---|---|---|
| 輸入法原始碼基礎 | [OhMyBias](https://github.com/plateaukao/ohmybias) | MIT |
| 注音對照表 | 威注音 VanguardLexicon | MIT |
| 繁簡對照表 | OpenCC | Apache 2.0 |
| 字頻（只用於排列反查與同音字結果） | 萌典 | CC0 |

嘸蝦米字表有其著作權，本專案不附，也不可加入 repo。

# 喵米（MiaoMi）

macOS 嘸蝦米（Boshiamy）輸入法 — 純 Swift、零依賴、單一 app。

衍生自 [OhMyBias](https://github.com/plateaukao/ohmybias) v0.8.2（MIT）。只有打字、查碼（注音反查、同音字）、
繁簡轉換、固定排序（`,,PIN`）、`,,` 指令與擴充表。沒有聯想、詞庫、語料或字頻學習，不連網。

## 需求

- Apple Silicon，macOS 14 以上
- Xcode 或 Command Line Tools
- 自備合法取得的嘸蝦米字表 `liu.cin`（UTF-8）。本專案不附字表。

## 安裝

```bash
./miaomi.sh            # 編譯 + 安裝（需要管理員密碼）
```

登出再登入，到「系統設定 → 鍵盤 → 輸入方式 → ＋ → 繁體中文 → 喵米」加入。首次切換時會引導匯入字表，
之後也可從輸入法選單的「偏好設定⋯」匯入。

## 開發

```bash
./miaomi.sh build            # 只編譯（沒有 Xcode 專案，直接呼叫 swiftc）
./miaomi.sh install          # 只安裝
./miaomi.sh uninstall        # 移除（可選擇保留使用者資料）
MiaoMiIM/Tests/run_tests.sh  # 測試（只用暫存資料夾）
```

版本號取自 `CHANGELOG.md` 第一個 `## [x.y.z]` 標題。

使用者資料在 `~/Library/Application Support/MiaoMi/`：`liu.cin`、`liu.bin`、`pinned.db`（固定排序）、
`tables/`（擴充表）、`commands.json`（自訂指令），由 app 首次啟動時建立。

## 授權

MIT（見 `LICENSE`）。注音對照表來自威注音 VanguardLexicon（MIT）、繁簡對照表來自 OpenCC（Apache 2.0）、
字頻來自萌典（CC0，只用於排列反查與同音字結果）。

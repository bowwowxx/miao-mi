# Changelog

格式基於 [Keep a Changelog](https://keepachangelog.com/)。

喵米 fork 自 [OhMyBias](https://github.com/plateaukao/ohmybias) v0.8.2（MIT）；更早的變更見上游。

## [0.1.0]

### 變更
- 改名為喵米（MiaoMi），使用獨立的 bundle id 與使用者資料夾，可與 OhMyBias 並存。
- 只支援 Apple Silicon（arm64），以 `./miaomi.sh` 編譯安裝。
- 選單與 app 圖示換成橘色貓耳「喵」（由 `tools/gen_icons.swift` 產生）。

### 移除
- 速成、慢打、日文模式與拼音反查。
- pkg 打包、簽章與公證流程。
- 舊版 `freq.db` 的搬移程式。
- `,,H` 說明裡只屬於 iOS 版的內容。

### 修正
- 超過 65,535 個值的字表會對到錯字；多字詞與組合 emoji 會被拆成多個候選（`liu.bin` 改用格式 v2）。
- 重新匯入字表後仍使用舊字表；設定頁的匯入按鈕無效。匯入失敗時保留原字表。
- 自動送字後的空白鍵會多輸出空白，並吃掉下一個字的空白。
- 解除 `hj` 預設固定排序後，重開又復原。
- 固定排序只接受單字，選到多字詞時會提示。
- 首次開啟設定時的「匯入字表」導覽頁沒有匯入按鈕。
- 安裝後選得到喵米卻無法使用：app 簽章識別碼與 bundle id 不符，被系統拒絕註冊。

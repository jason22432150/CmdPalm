# CmdPalm 完整繁體中文 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 完整雙端繁體中文語系，持久語言選擇與無遺漏驗收。
**Architecture:** SwiftUI/AppKit 使用 `L10n` 及 `Localizable.strings`、`InfoPlist.strings`；Web Vue 使用 `web/src/lib/i18n.ts` 的 reactive preference 與 `t(key, params)`，分區字典不互寫；後端既有 wire message/code 在顯示邊界本地化，無協定/安全改動。
**Tech Stack:** Swift 6 / SwiftUI / AppKit、Vue 3 / TypeScript / Bun / Vitest、Rust。
**Spec:** `docs/superpowers/specs/2027-01-02-complete-zh-hant-design.md`。

## Global Constraints
- 最新 main 32eef40、`feat/complete-zh-hant`、實際專案路徑，保留本機 guo-main；不推送/打包；不讀真實配對資料或私鑰；不改安全/協定及自訂資料。
- macOS 15+、原有 dependency/lockfile；語系 system/en/zh-Hant-TW；English 完整保留；zh-Hant/TW/HK/MO 選繁中；manual override 永續。不強制重連、重新配對。native 可明確要求重啟語言即可生效，只重啟介面而不自行終止現役程式；優先即時切換。

## Review Focus
- Mac 英文系統手動繁中、繁中系統手動英文：選語系實際持久與所有 entry point 測試。
- Web 連線中、離線、首登入選語言：重載設定及 `document.lang`，配對和控制不重置。
- 跨端混合語言：Mac 送出固定訊息，手機選自己的語系；保留動態參數/user data/指令。
- 未知系統訊息、數字、權限/安全拒絕：本地化友善、原始技術資訊另存，無安全邏輯改動。
- 使用者重新命名預設快捷鍵與鍵盤：不翻譯自訂名稱、不要持久化譯名；靜態檢查與實際 mount 驗證。

## P01-T01-R01 subtasks
- [x] Native：`apple/CmdPalm/**`, `apple/CmdPalmTests/**`, 必要 `apple/project.yml`。先新增 locale resolution/persistence、catalog parity、UI label/error 測試，確認 RED。原生全介面與 AppKit、設定/首次頁語言選擇；所有 lproj/InfoPlist resources 正確打包，不涉及伺服器 wire。Xcode 級驗證。
- [x] Web core/views：`web/src/lib/i18n.ts`, `web/src/lib/i18nMain.ts`, `web/src/components/LanguagePicker.vue`, `App.vue`, `views/*`, 非編輯器共用基礎控制元件、`web/index.html`, `web/public/offline.html`。API: `t(key: string, params?: Record<string,string|number>): string`, `languagePreference`, `language`, `resolveLanguage(pref,languages)`；匯入 `editorMessages` from i18nEditors, `runtimeMessages` from i18nRuntime（由別組建立）。先 RED，語言持久、reactivity、首登入/設定/離線、實際元件/頁面 bilingual；不改控制流程。
- [x] Web 編輯/設定：`web/src/components/{ActionEditor,AppPicker,BackupSheet,BoardEditor,CopySettingsSheet,CustomKeyEditor,CustomKeyboard,DisplayPreferences,GroupTabs,PageEditor,QuickActionSettings,SettingsSheet,ShortcutField,TileEditor,TileFace}.vue`（依實際需要加 `QuickActions`），`web/src/lib/i18nEditors.ts` 匯出 `editorMessages: Record<string,string>`，`web/test/` 相關實際元件測試。使用 `t`、LanguagePicker；先 RED；全部文字、輸入框、aria、工具提示、插值，保留自訂資料。
- [x] Web runtime / wire：`web/src/lib/i18nRuntime.ts` 匯出 `runtimeMessages` 及 `translateServerMessage(message: string): string` 由 `i18n.ts` 提供或透過協定不變的翻譯邊界（相依 API 由 root 協調）。所有 `web/src/lib` 使用者可見內建 prompt/error/control/action/keys/symbols/default names、Swift/Rust server 訊息 inventory。保留原始參數，不變更 wire/安全；未知訊息友善本地化，必要診斷保留。先 RED，動態/預設/例外測試。
- [ ] 完整 coverage 與驗收：全頁面和公共元件 lexical inventory/實際 mount、語系資源 parity、所有 key 與占位符/自訂名稱，無無關修改。Rust fmt/clippy/test；Bun lint/test/build；scripts tests；XcodeGen + `xcodebuild test`（隔離使用者狀態，無真實配對控制）。獨立審查；更新指南/證據；本機 `[P01-T01-R01] 完整加入繁體中文介面與語言選擇` commit，遠端不推送。

## 實際本機驗證（2027-01-02）
- 全部核准雙語功能及獨立複審 GO。Native 367 語系鍵 + 9 權限用途 + copyright；Web 1,156 個唯一翻譯鍵（253 主頁、452 編輯設定、451 runtime）。字典 parity、參數插值、原生與 Vue AST 直接可見文字清查、實際中英文切換、來源標示、備份、預設/複製及歷史自訂值保留；初始 Vue 未翻譯 RED 有 490 處候選提示，最終完整覆蓋測試通過。注意候選含技術例外，非翻譯字串唯一數量。
- Web 最終 43 檔/471 tests（原始基線 38 檔/445），0 失敗；lint、vue-tsc、Vite build exit0；scripts64/64、oxlint/tsc 通過。Native Xcode **76 tests / 25 suites, TEST SUCCEEDED**，ARM64 開發測試版已連結重新建置原生 core，使用最終 web/dist；本次沒有安裝到 /Applications、啟動正式配對服務或打包。
- Manifest RED→GREEN：zh-Hant-TW 變體使用既有 Mac 主畫面名稱個人化及獨立 ETag，ID/start_url 相同；SW offline cache 測試12/12。新增預設與複製名稱 display-only 翻譯，編輯時保留 raw canonical wire；舊版隨機 ID 無法可靠辨認是否手動命名，保留原值而非誤改。OS 控制的 UI 字句、真實裝置／App 名稱、輸入文字及未知底層診斷保留原始內容；已驗證自有 UI 與已知訊息，不能宣稱所有 OS 第三方或所有未預見的實機訊息已驗收。
- Rust fmt/Clippy -D warnings exit0。最新 main 基線與本次 final 都是 243 passed / 3 failed：`negotiated_hd_patches_follow_their_base_picture_over_the_data_channel`、`original_pictures_cross_encrypted_data_channels_with_bounded_chunks_and_stop_cleanly`、`screen_video_negotiates_over_plain_websocket_and_stops_before_accepting_late_frames` 在 fixture 本機 loopback UDP send_to 取得 EADDRNOTAVAIL (os 49)，錯誤相同、未修改相關 WebRTC 邏輯/測試，未標為通過，需獨立在 CI/合適網路環境驗證。Manifest targeted test passed。日誌 `local-builds/p01-t01-r01/` 下 baseline-rust.log、rust-final.log、clippy-final.log、web-combined-final.log、xcode-combined-final.log、scripts-final.log、manifest-{core,sw}-{red,green}.log。
- 未推送、未打包，Github CI 未觸發，未連接真實控制設備，真實手機與 Mac 系統權限對話由使用者驗收。舊 guo-main 依另外授權已整理本地分支，57 個獨有提交有本地復原標籤保留，不進 Commit。

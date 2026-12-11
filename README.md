# 2026 友人日誌

八個朋友資料夾的粉彩年末日誌。首頁在登入前顯示通用佔位；真實名單、出席標籤、照片路徑與日誌內容只在伺服器驗證後傳回。

## 功能

- 名字＋四位數通行碼登入，保留前導零。通行碼只以 bcrypt 雜湊儲存；不在此儲存庫。
- 登入後可看所有朋友的回憶，只能修改自己的日期和文字。留言作者由登入身分決定。
- Supabase 私有資料表共用保存；15 秒更新、版本衝突檢查、儲存失敗時保留輸入。
- 私人 Storage 照片以五分鐘有效的連結呈現，完整顯示直式照片。原圖不在 GitHub。
- 未到場的朋友保留完整資料夾，可標記「遠端同在」。

## 結構與部署

網站檔案：`index.html`、`diary.css`、`friends-data.js`、`sync-config.js`、`diary-sync.js`，不需建置。前端設定僅包含公開 publishable key。

`supabase/functions/diary-api` 代理限定動作；`diary-photos` 驗證 session 後簽署照片連結或允許上傳自己的照片。兩者自行驗證 PIN 或 session，平台 JWT 驗證關閉；服務端金鑰只來自 Edge Function 環境變數，不會傳回瀏覽器。

`database/` 為依序部署的 SQL。私有資料表啟用 RLS，沒有公開讀寫權；資料庫 RPC 只授權 service_role。會員資料、照片與 PIN 必須由管理者另外匯入，不可放入 migration、測試或 Git。

## 登入限制

Session 有效八小時，僅保存於 sessionStorage；登出撤銷服務端 session。同帳號連續輸錯五次鎖定十五分鐘，第三次及以後鎖定一天；成功登入清除失敗計數。四位數通行碼不適合高保密內容，請勿公開分享。

照片簽署連結在登出後最多仍有效五分鐘；已下載照片無法遠端收回。

## 驗證

`python -m http.server 3000` 啟動靜態網站；`python scripts/build-preview.py` 產生需要連網的單一 HTML。

`tests/live-diary.cjs` 透過環境變數取得測試身分，不含真實通行碼。可檢查跨瀏覽器儲存、私人照片、本人編輯限制和登出。正式測試請使用空白測試資料；測試文字會還原。雲端 Chromium 無法識別代理 CA 時，可使用 `DIARY_TLS_BRIDGE=1` 透過 Python 標準 TLS 驗證的請求橋接；不關閉憑證驗證。

GitHub Pages 需要合併這批修改後才更新。

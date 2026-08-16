# 食事メニュー提案アプリ — Claude Code 開発ガイド

## プロジェクト概要

毎日の献立選びを支援するiOSアプリ。WKWebViewでHTMLアプリをラップするネイティブアプリとして実装する。

- **形式**: iOSネイティブアプリ（Swift / WKWebView）+ シングルHTMLファイル（`index.html`）
- **HTMLの配置**: アプリバンドル内に同梱。WKWebViewがローカルファイルとして読み込む
- **メニューDB**: 手動で作成・更新したJSONをGitHubに置き、jsDelivr CDN経由で取得
- **履歴保存**: WKWebView内のlocalStorage（端末ローカル）

---

## ディレクトリ構成

```
/
├── MealPlanner/                    # Xcodeプロジェクト
│   ├── MealPlanner.xcodeproj
│   ├── MealPlanner/
│   │   ├── AppDelegate.swift
│   │   ├── SceneDelegate.swift
│   │   ├── ViewController.swift    # WKWebViewを配置するメイン画面
│   │   ├── Assets.xcassets/
│   │   ├── Info.plist
│   │   └── Web/                    # バンドルするWebコンテンツ
│   │       └── index.html          # アプリ本体（HTML/CSS/JS）
├── scripts/
│   └── update_db.py                # DB更新スクリプト（手動実行）
├── db/
│   └── menu_db.json                # メニューDB（手動で作成・更新）
├── CLAUDE.md                       # このファイル
└── requirements.md                 # 要件定義書
```

---

## 技術スタック

| 対象 | 技術 |
|---|---|
| iOSアプリ | Swift 5.9 / WKWebView / iOS 16以上 |
| フロントエンド | HTML / CSS / Vanilla JavaScript（フレームワークなし） |
| メニューDB | JSON（GitHub + jsDelivr CDN配信） |
| 外部API | Googleカレンダー（URLスキーム） |
| 履歴保存 | localStorage（WKWebView内） |

---

## 開発タスク一覧

以下の順で実装する。

---

### Task 1: iOSアプリの実装（`MealPlanner/`）

#### 1-1. Xcodeプロジェクトの作成

- テンプレート: App（SwiftUI ではなく Storyboard）
- バンドルID: 任意（例: `com.yourname.mealplanner`）
- 最小iOS: 16.0

#### 1-2. ViewController.swift の実装

WKWebViewをフルスクリーンで配置し、バンドル内の`index.html`を読み込む。

```swift
import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    var webView: WKWebView!

    override func loadView() {
        let config = WKWebViewConfiguration()

        // localStorage を有効化
        config.preferences.javaScriptEnabled = true
        config.websiteDataStore = WKWebsiteDataStore.default()

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // バンドル内の index.html を読み込む
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    // 外部リンク（楽天レシピ・Googleカレンダー）はSafariで開く
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url,
           navigationAction.navigationType == .linkActivated,
           !url.isFileURL {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
```

#### 1-3. Info.plist の設定

外部ネットワーク（jsDelivr CDN）へのアクセスを許可する。

```xml
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsArbitraryLoads</key>
    <false/>
    <key>NSExceptionDomains</key>
    <dict>
        <key>cdn.jsdelivr.net</key>
        <dict>
            <key>NSExceptionAllowsInsecureHTTPLoads</key>
            <false/>
            <key>NSIncludesSubdomains</key>
            <true/>
        </dict>
    </dict>
</dict>
```

#### 1-4. Webフォルダのバンドル設定

Xcodeで `MealPlanner/Web/` フォルダを「Create folder references」でプロジェクトに追加する（青いフォルダアイコン）。これにより `index.html` がバンドルに含まれる。

---

### Task 2: アプリ本体の実装（`Web/index.html`）

シングルHTMLファイル。HTML / CSS / JavaScript をすべて1ファイルにまとめる。
WKWebViewで動作させるための注意点を踏まえて実装する。

#### 2-1. WKWebView対応の注意点

```javascript
// NG: WKWebViewでfile://スキームの場合、XHRに制限あり
// → fetch()を使えば問題なし（iOS 16以上）

// DB取得はfetch()で行う
async function loadDB() {
  const res = await fetch(DB_URL);
  if (!res.ok) throw new Error("DBの取得に失敗しました");
  return res.json();
}

// localStorage はWKWebView内で通常通り動作する
// ただしWKWebsiteDataStore.default()を使うこと（ViewController.swiftで設定済み）
```

#### 2-2. DB読み込み

```javascript
// jsDelivr CDN URL（GitHubリポジトリ公開後に実際のURLに差し替え）
const DB_URL = "https://cdn.jsdelivr.net/gh/{GITHUB_USER}/{REPO_NAME}@main/db/menu_db.json";
```

#### 2-3. メニュー提案ロジック

`menu_db.json` の `season` フィールドは英語文字列（`"all"` / `"spring"` / `"summer"` / `"autumn"` / `"winter"`）。

```javascript
function getSeason() {
  const m = new Date().getMonth() + 1;
  if ([3,4,5].includes(m)) return "spring";
  if ([6,7,8].includes(m)) return "summer";
  if ([9,10,11].includes(m)) return "autumn";
  return "winter";
}

function getSeasonLabel(season) {
  const labels = { spring: "春", summer: "夏", autumn: "秋", winter: "冬" };
  return labels[season] || "";
}

function getRecentMenuIds(days = 14) {
  const history = JSON.parse(localStorage.getItem("mealHistory") || "[]");
  const cutoff = Date.now() - days * 86400000;
  return new Set(history.filter(h => h.timestamp > cutoff).map(h => h.menuId));
}

function suggestMenus(allMenus, shownIds) {
  const season = getSeason();
  const recentIds = getRecentMenuIds();

  let pool = allMenus.filter(m =>
    (m.season === "all" || m.season === season) &&
    !recentIds.has(m.id) &&
    !shownIds.has(m.id)
  );

  if (pool.length < 5) pool = allMenus.filter(m =>
    (m.season === "all" || m.season === season) && !shownIds.has(m.id)
  );
  if (pool.length < 5) pool = allMenus.filter(m => !shownIds.has(m.id));
  if (pool.length < 5) pool = [...allMenus];

  return pool.sort(() => Math.random() - 0.5).slice(0, 5);
}
```

#### 2-4. 画面構成

| 画面ID | タブ | 内容 |
|---|---|---|
| `#suggestView` | 提案 | 季節バッジ + メニューカード5件 + 「他の5種類を見る」ボタン |
| `#recipeView` | （タブなし・提案から遷移） | 材料・楽天リンク・献立決定・カレンダー追加ボタン |
| `#historyView` | 履歴 | 記録済み献立の一覧（新しい順） |

#### 2-5. Googleカレンダー連携

外部リンクはViewController.swiftでSafari開きに制御されるため、通常のaタグで実装する。

```javascript
function buildGcalUrl(menu) {
  const today = new Date().toISOString().slice(0, 10).replace(/-/g, "");
  const title = encodeURIComponent("夕食：" + menu.name);
  const detail = encodeURIComponent(menu.ingredients.join("、"));
  return `https://calendar.google.com/calendar/render?action=TEMPLATE&text=${title}&dates=${today}/${today}&details=${detail}`;
}
```

#### 2-6. localStorageの操作

```javascript
const STORAGE_KEY = "mealHistory";

function saveHistory(menu) {
  const history = JSON.parse(localStorage.getItem(STORAGE_KEY) || "[]");
  history.unshift({
    menuId: menu.id,
    menuName: menu.name,
    date: new Date().toLocaleDateString("ja-JP", { year: "numeric", month: "long", day: "numeric" }),
    timestamp: Date.now()
  });
  localStorage.setItem(STORAGE_KEY, JSON.stringify(history.slice(0, 100)));
}

function getHistory() {
  return JSON.parse(localStorage.getItem(STORAGE_KEY) || "[]");
}
```

---

### Task 3: デザイン仕様

モバイルファーストのレスポンシブデザイン。iOSのSafe Area（ノッチ・Dynamic Island・ホームバー）を考慮する。

**Safe Area対応**

```css
body {
  padding-top: env(safe-area-inset-top);
  padding-bottom: env(safe-area-inset-bottom);
  padding-left: env(safe-area-inset-left);
  padding-right: env(safe-area-inset-right);
}
```

**カラーパレット**

| 用途 | カラーコード |
|---|---|
| メインカラー | `#e07b54`（オレンジ） |
| アクセント | `#c0392b`（赤） |
| 背景 | `#faf8f5`（オフホワイト） |
| テキスト | `#333333` |
| サブテキスト | `#888888` |

**季節バッジカラー**

| 季節 | カラーコード |
|---|---|
| 春 | `#e91e8c` |
| 夏 | `#2196f3` |
| 秋 | `#ff9800` |
| 冬 | `#607d8b` |

**フォント**: `'Hiragino Sans', 'Meiryo', sans-serif`

**最大コンテンツ幅**: `600px`（中央寄せ）

**タップ操作の最適化**

```css
/* タップハイライトを無効化（iOSデフォルト挙動を抑制） */
* { -webkit-tap-highlight-color: transparent; }

/* スクロールを滑らかに */
body { -webkit-overflow-scrolling: touch; }

/* テキスト選択を無効化（アプリらしい挙動に） */
body { -webkit-user-select: none; user-select: none; }
```

---

### Task 4: GitHubリポジトリの設定

1. GitHubにPublicリポジトリを作成
2. `db/menu_db.json` をコミット・プッシュ
3. `Web/index.html` の `DB_URL` を実際のjsDelivr URLに差し替える
   - URL形式: `https://cdn.jsdelivr.net/gh/{USER}/{REPO}@main/db/menu_db.json`

---

## menu_db.json スキーマ

現在のDBファイル（`db/menu_db.json`）のフィールド定義。

```json
{
  "version": "1.1",
  "updated_at": "2026-08-16T00:00:00Z",
  "menus": [
    {
      "id": "string",              // メニューID（連番文字列）
      "name": "string",            // メニュー名
      "category": "string",        // カテゴリ（例: "定番の煮物", "魚料理"）
      "season": "string",          // 季節: "all" / "spring" / "summer" / "autumn" / "winter"
      "image_url": "string",       // 料理画像URL（現在は空文字）
      "recipe_url": "string",      // 楽天レシピページURL
      "description": "string",     // 一言説明
      "ingredients": ["string"],   // 材料リスト
      "cost": "string",            // 目安コスト（例: "300円以下"）
      "time": "string"             // 目安調理時間（例: "30分"）
    }
  ]
}
```

**seasonの値と表示ラベルの対応**

| season値 | 表示 |
|---|---|
| `"all"` | 全季節対応 |
| `"spring"` | 春 |
| `"summer"` | 夏 |
| `"autumn"` | 秋 |
| `"winter"` | 冬 |

---

## 注意事項

- **APIキーはコードに含めない**。`index.html` に外部APIキーを書かない
- WKWebViewでlocalStorageを永続化するには`WKWebsiteDataStore.default()`を使うこと（非永続の`nonPersistent()`にしない）
- jsDelivrのキャッシュはデフォルト24時間。DB更新後に即時反映させたい場合はコミットハッシュ指定URLを使う
  - 例: `https://cdn.jsdelivr.net/gh/{USER}/{REPO}@{COMMIT_HASH}/db/menu_db.json`
- DBの公開（GitHubへのJSON配置）が楽天レシピAPIの利用規約に沿っているか確認すること

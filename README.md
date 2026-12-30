# Osca Browser

Dark graphite and orange cross-platform browser for Windows, Android and iOS.

## Features in this first preview
- Native platform web engine: WebView2 on Windows, Android WebView and WKWebView on iOS
- Multiple tabs
- Address bar and DuckDuckGo search
- Back, forward and reload
- Local bookmarks and browsing history
- Responsive desktop/mobile interface

## Build
Open **Actions → Build Osca Browser → Run workflow**.

Artifacts:
- Android release APK
- Windows release app folder
- Unsigned iOS IPA archive

## Notes
- Windows requires Microsoft Edge WebView2 Runtime.
- Android requires API 24 or newer.
- The iOS app must be signed with a valid Apple certificate before installation.
- The iOS workflow artifact is unsigned.
- Browser data is stored locally on the device.
- Downloads, private sessions and sync are planned for later versions.

## Technology
Flutter, webview_all, shared_preferences.

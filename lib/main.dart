import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_all/webview_all.dart';

const orange = Color(0xFFFF914D), bg = Color(0xFF101114), panel = Color(0xFF1A1C21), muted = Color(0xFF9699A3);

void main() => runApp(const OscaApp());

class OscaApp extends StatelessWidget {
  const OscaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Osca Browser', debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: orange, secondary: orange, surface: panel), useMaterial3: true),
    home: const BrowserPage(),
  );
}

class TabData {
  TabData(this.id, this.web, this.url);
  final int id;
  final WebViewController web;
  String url, title = 'Новая вкладка';
  int progress = 0;
  bool loading = false;
}

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key});
  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  final tabs = <TabData>[], history = <String>[], bookmarks = <String>[];
  final address = TextEditingController();
  int current = 0, nextId = 0;
  bool library = false;
  String libraryType = 'bookmarks';
  final Map<String, bool> plugins = {'adBlock': false, 'darkSites': false, 'cookieBanners': false};
  String searchEngine = 'DuckDuckGo';

  static const searchEngines = <String, String>{
    'Google': 'https://www.google.com/search?q=',
    'Bing': 'https://www.bing.com/search?q=',
    'DuckDuckGo': 'https://duckduckgo.com/?q=',
    'Yahoo': 'https://search.yahoo.com/search?p=',
    'Ecosia': 'https://www.ecosia.org/search?q=',
    'Яндекс': 'https://yandex.com/search/?text=',
  };

  String get searchHome => searchEngines[searchEngine]!;
  TabData? get tab => tabs.isEmpty ? null : tabs[current];

  TabData? findTab(int id) {
    for (final item in tabs) { if (item.id == id) return item; }
    return null;
  }

  @override
  void initState() {
    super.initState();
    loadSaved();
    addTab();
  }

  Future<void> loadSaved() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      history.addAll(p.getStringList('history') ?? []);
      bookmarks.addAll(p.getStringList('bookmarks') ?? []);
      searchEngine = p.getString('searchEngine') ?? 'DuckDuckGo';
      plugins['adBlock'] = p.getBool('plugin_adBlock') ?? false;
      plugins['darkSites'] = p.getBool('plugin_darkSites') ?? false;
      plugins['cookieBanners'] = p.getBool('plugin_cookieBanners') ?? false;
      if (!searchEngines.containsKey(searchEngine)) searchEngine = 'DuckDuckGo';
    });
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList('history', history.take(300).toList());
    await p.setStringList('bookmarks', bookmarks);
    await p.setString('searchEngine', searchEngine);
    for (final entry in plugins.entries) { await p.setBool('plugin_${entry.key}', entry.value); }
  }

  WebViewController makeWeb(int id) {
    late final WebViewController web;
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (v) {
          final t = findTab(id);
          if (t == null || !mounted) return;
          setState(() { t.progress = v; t.loading = v < 100; });
        },
        onPageStarted: (url) {
          final t = findTab(id);
          if (t == null || !mounted) return;
          setState(() { t.url = url; t.loading = true; t.progress = 0; });
        },
        onPageFinished: (url) async {
          final t = findTab(id);
          if (t == null || !mounted) return;
          final title = await web.getTitle();
          if (!mounted) return;
          setState(() {
            t.url = url; t.title = (title == null || title.isEmpty) ? url : title;
            t.loading = false; t.progress = 100;
            if (tabs[current].id == id) address.text = url;
            if (url.startsWith('http')) { history.remove(url); history.insert(0, url); }
          });
          save();
        },
        onWebResourceError: (e) {
          if (!mounted || e.isForMainFrame == false) return;
          final t = findTab(id);
          if (t != null) setState(() => t.loading = false);
        },
      ));
    return web;
  }

  void addTab() {
    final id = nextId++;
    final web = makeWeb(id);
    final t = TabData(id, web, searchHome);
    setState(() { tabs.add(t); current = tabs.length - 1; library = false; address.text = t.url; });
    web.loadRequest(Uri.parse(t.url));
  }

  void selectTab(int i) {
    if (i < 0 || i >= tabs.length) return;
    setState(() { current = i; address.text = tabs[i].url; library = false; });
  }

  void closeTab(int i) {
    if (tabs.length == 1) {
      setState(() { tabs.clear(); current = 0; });
      addTab(); return;
    }
    setState(() {
      tabs.removeAt(i);
      if (current >= tabs.length) current = tabs.length - 1;
      else if (i < current) current--;
      address.text = tabs[current].url;
    });
  }

  String resolve(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return searchHome;
    final u = Uri.tryParse(s);
    if (u != null && u.hasScheme && (u.scheme == 'https' || u.scheme == 'http')) return s;
    if (s.contains('.') && !s.contains(' ')) return 'https://$s';
    return '${searchHome == 'https://duckduckgo.com' ? searchEngines[searchEngine] : searchEngines[searchEngine]}${Uri.encodeQueryComponent(s)}';
  }

  Future<void> go([String? value]) async {
    final t = tab;
    if (t == null) return;
    final url = resolve(value ?? address.text);
    FocusScope.of(context).unfocus();
    setState(() { t.url = url; t.loading = true; t.progress = 0; library = false; });
    address.text = url;
    await t.web.loadRequest(Uri.parse(url));
  }

  Future<void> back() async { final t = tab; if (t != null && await t.web.canGoBack()) await t.web.goBack(); }
  Future<void> forward() async { final t = tab; if (t != null && await t.web.canGoForward()) await t.web.goForward(); }
  Future<void> toggleBookmark() async {
    final t = tab;
    if (t == null || !t.url.startsWith('http')) return;
    setState(() { bookmarks.contains(t.url) ? bookmarks.remove(t.url) : bookmarks.insert(0, t.url); });
    await save();
  }

  @override
  void dispose() { address.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width > 700;
    return Scaffold(body: SafeArea(child: Column(children: [
      topBar(desktop),
      if (tab?.loading == true)
        LinearProgressIndicator(minHeight: 2, value: tab!.progress == 0 ? null : tab!.progress / 100, backgroundColor: panel, color: orange)
      else const SizedBox(height: 2),
      Expanded(child: Stack(children: [
        if (tabs.isNotEmpty) IndexedStack(index: current, children: tabs.map((t) => WebViewWidget(controller: t.web)).toList()),
        if (library) libraryPanel(),
      ])),
      bottomBar(desktop),
    ])));
  }

  Widget topBar(bool desktop) => Container(
    color: bg, padding: EdgeInsets.fromLTRB(desktop ? 16 : 9, 8, desktop ? 16 : 9, 9),
    child: Column(children: [
      Row(children: [
        Container(width: 34, height: 34, decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(11)),
          child: const Icon(Icons.public, color: Color(0xFF17120E), size: 22)),
        if (desktop) ...[const SizedBox(width: 10), const Text('Osca', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const Text(' Browser', style: TextStyle(color: muted, fontSize: 17)), const SizedBox(width: 22)]
        else const SizedBox(width: 9),
        Expanded(child: Container(height: 43,
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: .07))),
          child: Row(children: [
            const SizedBox(width: 12), const Icon(Icons.search, color: muted, size: 19), const SizedBox(width: 8),
            Expanded(child: TextField(controller: address, keyboardType: TextInputType.url, textInputAction: TextInputAction.go,
              autocorrect: false, style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(hintText: 'Поиск или адрес сайта', hintStyle: TextStyle(color: muted), border: InputBorder.none, isDense: true),
              onSubmitted: (_) => go())),
            IconButton(onPressed: () => go(), icon: const Icon(Icons.arrow_forward, color: orange, size: 19)),
          ]))),
        const SizedBox(width: 4), IconButton(tooltip: 'Настройки', onPressed: showSettings, icon: const Icon(Icons.settings_outlined, color: orange)),
        IconButton(tooltip: 'Новая вкладка', onPressed: addTab, icon: const Icon(Icons.add)),
      ]),
      const SizedBox(height: 8),
      SizedBox(height: 34, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final t = tabs[i]; final active = i == current;
          return GestureDetector(onTap: () => selectTab(i), child: Container(
            constraints: const BoxConstraints(maxWidth: 190, minWidth: 105), padding: const EdgeInsets.only(left: 10, right: 5),
            decoration: BoxDecoration(color: active ? const Color(0xFF292B31) : panel, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: active ? orange.withValues(alpha: .55) : Colors.white.withValues(alpha: .05))),
            child: Row(children: [
              Icon(Icons.language, size: 14, color: active ? orange : muted), const SizedBox(width: 6),
              Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: active ? Colors.white : muted))),
              InkWell(onTap: () => closeTab(i), child: const Padding(padding: EdgeInsets.all(5), child: Icon(Icons.close, size: 13, color: muted))),
            ])));
        })),
    ]),
  );

  Widget bottomBar(bool desktop) {
    final saved = tab != null && bookmarks.contains(tab!.url);
    return Container(height: 58, padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(color: bg, border: Border(top: BorderSide(color: Color(0x1FFFFFFF)))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        nav(Icons.arrow_back, 'Назад', back), nav(Icons.arrow_forward, 'Вперёд', forward),
        nav(Icons.refresh, 'Обновить', () => tab?.web.reload()),
        nav(saved ? Icons.bookmark : Icons.bookmark_border, 'Закладка', toggleBookmark, active: saved),
        nav(Icons.history, 'История', () => openLibrary('history')),
        nav(Icons.bookmarks_outlined, 'Закладки', () => openLibrary('bookmarks')),
        if (desktop) nav(Icons.home_outlined, 'Домой', () => go(searchHome)),
        nav(Icons.more_horiz, 'Меню', showMenu),
      ]));
  }

  Widget nav(IconData icon, String label, VoidCallback action, {bool active = false}) =>
    Tooltip(message: label, child: IconButton(onPressed: action, visualDensity: VisualDensity.compact,
      icon: Icon(icon, color: active ? orange : muted, size: 21)));

  void openLibrary(String type) => setState(() { libraryType = type; library = true; });

  void showMenu() {
    showModalBottomSheet(context: context, backgroundColor: panel, showDragHandle: true,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.settings), title: const Text('Настройки'), subtitle: const Text('Параметры браузера'), onTap: () { Navigator.pop(context); showSettings(); }),
        ListTile(leading: const Icon(Icons.home), title: const Text('Домой'), onTap: () { Navigator.pop(context); go(searchHome); }),
        ListTile(leading: const Icon(Icons.history), title: const Text('История'), onTap: () { Navigator.pop(context); openLibrary('history'); }),
        ListTile(leading: const Icon(Icons.bookmarks), title: const Text('Закладки'), onTap: () { Navigator.pop(context); openLibrary('bookmarks'); }),
        ListTile(leading: const Icon(Icons.add), title: const Text('Новая вкладка'), onTap: () { Navigator.pop(context); addTab(); }),
        ListTile(leading: const Icon(Icons.extension_outlined), title: const Text('Плагины'), subtitle: const Text('Встроенные дополнения'), onTap: () { Navigator.pop(context); showPlugins(); }),
        ListTile(leading: const Icon(Icons.search), title: const Text('Поисковая система'), subtitle: Text(searchEngine), onTap: () { Navigator.pop(context); showSearchSettings(); }),
        ListTile(leading: const Icon(Icons.delete_sweep), title: const Text('Очистить историю'), onTap: () async { Navigator.pop(context); setState(history.clear); await save(); }),
      ])));
  }

  void showSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            const Text('Настройки Osca Browser', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            const Text('Управляй внешним видом и поведением браузера.', style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 18),
            const Text('ОСНОВНЫЕ', style: TextStyle(color: orange, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.search, color: orange),
              title: const Text('Поисковая система'),
              subtitle: Text(searchEngine),
              trailing: const Icon(Icons.chevron_right),
              onTap: () { Navigator.pop(sheetContext); showSearchSettings(); },
            ),
            const Divider(color: Color(0x1FFFFFFF)),
            const SizedBox(height: 8),
            const Text('ДОПОЛНЕНИЯ', style: TextStyle(color: orange, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.extension_outlined, color: orange),
              title: const Text('Плагины'),
              subtitle: Text('${plugins.values.where((v) => v).length} включено'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () { Navigator.pop(sheetContext); showPlugins(); },
            ),
            const Divider(color: Color(0x1FFFFFFF)),
            const SizedBox(height: 8),
            const Text('ДАННЫЕ', style: TextStyle(color: orange, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_sweep_outlined, color: muted),
              title: const Text('Очистить историю'),
              subtitle: Text('${history.length} записей'),
              onTap: () async {
                setState(history.clear);
                await save();
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              },
            ),
            const Divider(color: Color(0x1FFFFFFF)),
            const SizedBox(height: 8),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline, color: muted),
              title: Text('О браузере'),
              subtitle: Text('Osca Browser · Beta'),
            ),
          ],
        ),
      ),
    );
  }

  void showSearchSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const Text('Поисковая система', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text('Поисковик для запросов из адресной строки.', style: TextStyle(color: muted, fontSize: 13)),
                const SizedBox(height: 8),
                ...searchEngines.keys.map((name) => RadioListTile<String>(
                  value: name,
                  groupValue: searchEngine,
                  activeColor: orange,
                  title: Text(name),
                  onChanged: (value) async {
                    if (value == null) return;
                    setState(() => searchEngine = value);
                    setSheetState(() {});
                    await save();
                  },
                )),
              ],
            ),
          );
        },
      ),
    );
  }

  void showPlugins() {
    showModalBottomSheet(
      context: context,
      backgroundColor: panel,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Widget pluginTile(String key, String title, String subtitle, IconData icon) {
            return SwitchListTile(
              secondary: Icon(icon, color: orange),
              title: Text(title),
              subtitle: Text(subtitle, style: const TextStyle(color: muted, fontSize: 12)),
              value: plugins[key] ?? false,
              activeThumbColor: orange,
              onChanged: (enabled) async {
                setState(() => plugins[key] = enabled);
                setSheetState(() {});
                await save();
                final activeTab = tab;
                if (activeTab != null) {
                  await activeTab.web.runJavaScript(pluginScript);
                }
              },
            );
          }
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const Text('Плагины Osca', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('Встроенные дополнения браузера. Настройки сохраняются.', style: TextStyle(color: muted, fontSize: 13)),
                const SizedBox(height: 8),
                pluginTile('adBlock', 'Блокировщик рекламы', 'Скрывает известные рекламные элементы на страницах.', Icons.block),
                pluginTile('darkSites', 'Тёмный режим сайтов', 'Добавляет тёмное оформление страниц.', Icons.dark_mode),
                pluginTile('cookieBanners', 'Скрытие cookie-баннеров', 'Пытается скрывать типовые уведомления о cookie.', Icons.cookie_outlined),
              ],
            ),
          );
        },
      ),
    );
  }

  String get pluginScript => '''
    (() => {
      const id = 'osca-browser-addons';
      document.getElementById(id)?.remove();
      const css = [];
      if (${plugins['adBlock'] == true}) css.push(
        '[class*="ad-banner"], [id*="ad-banner"], [class*="advertisement"], [aria-label*="advertisement" i], ins.adsbygoogle { display:none !important; }'
      );
      if (${plugins['darkSites'] == true}) css.push(
        'html { filter: invert(0.9) hue-rotate(180deg) !important; background:#111 !important; } img, video, picture, canvas, svg { filter: invert(1) hue-rotate(180deg) !important; }'
      );
      if (${plugins['cookieBanners'] == true}) css.push(
        '[id*="cookie" i], [class*="cookie" i], [id*="consent" i], [class*="consent" i] { display:none !important; }'
      );
      if (css.length) {
        const style = document.createElement('style');
        style.id = id;
        style.textContent = css.join('\\n');
        document.documentElement.appendChild(style);
      }
    })();
  ''';

  Widget libraryPanel() {
    final items = libraryType == 'history' ? history : bookmarks;
    return Container(color: bg, padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(libraryType == 'history' ? 'История' : 'Закладки', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
        const Spacer(), IconButton(onPressed: () => setState(() => library = false), icon: const Icon(Icons.close, color: muted)),
      ]),
      const SizedBox(height: 12),
      Expanded(child: items.isEmpty ? const Center(child: Text('Пока здесь пусто', style: TextStyle(color: muted)))
        : ListView.separated(itemCount: items.length, separatorBuilder: (_, __) => const Divider(color: Color(0x1FFFFFFF)),
          itemBuilder: (_, i) {
            final url = items[i];
            return ListTile(contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(backgroundColor: panel, child: Icon(Icons.language, color: orange)),
              title: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () { setState(() => library = false); go(url); },
              trailing: IconButton(icon: const Icon(Icons.close, color: muted, size: 18), onPressed: () async { setState(() => items.removeAt(i)); await save(); }));
          })),
    ]));
  }
}

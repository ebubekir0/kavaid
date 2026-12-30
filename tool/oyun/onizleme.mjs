// Kelime oyununun tarayıcı önizlemesi: oyunu telefona kurmadan denemek için.
//
//   node tool/oyun/onizleme.mjs build   -> build/oyun_web içinde küçük bir web uygulaması derler
//   node tool/oyun/onizleme.mjs serve   -> http://127.0.0.1:4599 adresinde sunar
//
// Oyunun kendi dosyaları (lib/screens/game, lib/widgets/game, lib/services/word_game_service.dart,
// çeviriler, bölümler, arka planlar, fontlar) geçici bir Flutter web projesine kopyalanır; asıl
// uygulama Firebase ve sqflite yüzünden web'de derlenmediği için böyle. Oyunda değişiklik
// yaptıktan sonra yeniden "build" çalıştırın. `flutter` komutu PATH'te olmalı.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const app = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const out = path.join(app, 'build', 'oyun_web');
const web = path.join(out, 'build', 'web');
const port = 4599;

const pubspec = `name: kavaid
description: "Kelime oyununun tarayıcı önizlemesi (tool/oyun/onizleme.mjs üretir)"
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: ^3.8.1

dependencies:
  flutter:
    sdk: flutter
  flutter_localizations:
    sdk: flutter
  intl: ^0.20.2
  shared_preferences: ^2.2.3

flutter:
  uses-material-design: true
  assets:
    - assets/data/oyun/
    - assets/share_backgrounds/
  fonts:
    - family: Inter
      fonts:
        - asset: assets/fonts/Inter-Regular.ttf
        - asset: assets/fonts/Inter-VariableFont_opsz,wght.ttf
          weight: 600
    - family: ScheherazadeNew
      fonts:
        - asset: assets/fonts/ScheherazadeNew-Regular.ttf
        - asset: assets/fonts/ScheherazadeNew-Medium.ttf
          weight: 500
        - asset: assets/fonts/ScheherazadeNew-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/ScheherazadeNew-Bold.ttf
          weight: 700
    - family: ArefRuqaa
      fonts:
        - asset: assets/fonts/ArefRuqaa-Bold.ttf
          weight: 700
`;

// Oyun ekranını telefon boyutunda bir çerçevede gösterir; üstteki düğmeler ipucu dilini değiştirir.
const mainDart = String.raw`import 'package:flutter/material.dart';

import 'screens/game/game_screen.dart';

void main() => runApp(const PreviewApp());

class PreviewApp extends StatefulWidget {
  const PreviewApp({super.key});

  @override
  State<PreviewApp> createState() => _PreviewAppState();
}

class _PreviewAppState extends State<PreviewApp> {
  static const _langs = {
    'tr': 'Türkçe',
    'en': 'English',
    'id': 'Indonesia',
    'ms': 'Melayu',
    'ur': 'اردو',
    'ar': 'العربية',
  };
  String _lang = 'tr';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Kavaid kelime oyunu',
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'Inter',
        fontFamilyFallback: const ['ScheherazadeNew'],
        useMaterial3: true,
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFF15161A),
        body: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Row(
                children: [
                  for (final e in _langs.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _lang == e.key,
                        onSelected: (_) => setState(() => _lang = e.key),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400, maxHeight: 800),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: GameScreen(isDarkMode: false, lang: _lang),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
`;

function flutter(args, cwd) {
  // Windows'ta flutter bir .bat dosyası olduğu için kabuk üzerinden çalıştırılır (argümanlar sabit).
  const result = spawnSync(`flutter ${args.join(' ')}`, { cwd, stdio: 'inherit', shell: true });
  if (result.status !== 0) {
    console.error(`flutter ${args.join(' ')} başarısız oldu (flutter PATH'te mi?)`);
    process.exit(1);
  }
}

function copyDir(rel, keep = () => true) {
  const from = path.join(app, rel);
  const to = path.join(out, rel);
  fs.rmSync(to, { recursive: true, force: true });
  fs.mkdirSync(to, { recursive: true });
  for (const name of fs.readdirSync(from)) {
    if (fs.statSync(path.join(from, name)).isFile() && keep(name)) {
      fs.copyFileSync(path.join(from, name), path.join(to, name));
    }
  }
}

function build() {
  if (!fs.existsSync(path.join(out, 'web', 'index.html'))) {
    fs.mkdirSync(path.dirname(out), { recursive: true });
    flutter(['create', '--platforms', 'web', '--project-name', 'kavaid', '--no-pub', 'oyun_web'], path.dirname(out));
    fs.rmSync(path.join(out, 'test'), { recursive: true, force: true });
  }
  copyDir('lib/l10n', (f) => f.endsWith('.dart'));
  copyDir('lib/services', (f) => f === 'language_service.dart' || f === 'word_game_service.dart');
  copyDir('lib/widgets/game');
  copyDir('lib/screens/game');
  copyDir('assets/data/oyun');
  copyDir('assets/share_backgrounds', (f) => f.endsWith('.jpg'));
  copyDir('assets/fonts', (f) => /^(Inter|ScheherazadeNew|ArefRuqaa).*\.ttf$/.test(f));
  fs.writeFileSync(path.join(out, 'pubspec.yaml'), pubspec);
  fs.writeFileSync(path.join(out, 'lib', 'main.dart'), mainDart);
  flutter(['build', 'web', '--release', '--no-web-resources-cdn', '--no-wasm-dry-run'], out);
  console.log(`hazır: ${web}`);
}

const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
};

function serve() {
  if (!fs.existsSync(path.join(web, 'index.html'))) {
    console.error('Önce derleyin: node tool/oyun/onizleme.mjs build');
    process.exit(1);
  }
  http
    .createServer((req, res) => {
      let rel = decodeURIComponent(new URL(req.url, 'http://x').pathname);
      if (rel.endsWith('/')) rel += 'index.html';
      const file = path.normalize(path.join(web, rel));
      if (!file.startsWith(web) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
        res.writeHead(404).end('yok');
        return;
      }
      res.writeHead(200, {
        'content-type': types[path.extname(file)] ?? 'application/octet-stream',
        'cache-control': 'no-store',
      });
      fs.createReadStream(file).pipe(res);
    })
    .listen(port, '127.0.0.1', () => console.log(`hazır http://127.0.0.1:${port}`));
}

const command = process.argv[2];
if (command === 'build') build();
else if (command === 'serve') serve();
else console.log('Kullanım: node tool/oyun/onizleme.mjs build | serve');

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'sticker_art.dart';

/// Kullanıcının çıkartma paketi. Dosyalar uygulamanın kendi alanında (`files/cikartma`) durur;
/// WhatsApp onları StickerContentProvider.kt üzerinden okur, bu yüzden pack.json'daki alan
/// adları iki yerde aynı olmalı.
///
/// WhatsApp kuralları: pakette 3–30 çıkartma; paket değişince sürümü artmalı.
class StickerPack {
  StickerPack._(this._folder, this._json);

  static const String id = 'kavaid_sozluk';
  static const int minStickers = 3;
  static const int maxStickers = 30;

  /// WhatsApp her çıkartma için aramada kullandığı bir emoji ister; çıkartmada görünmez.
  static const String _searchEmoji = '💬';

  final Directory _folder;
  final Map<String, dynamic> _json;

  static Future<StickerPack> open() async =>
      openIn(Directory('${(await getApplicationSupportDirectory()).path}/cikartma'));

  @visibleForTesting
  static Future<StickerPack> openIn(Directory folder) async {
    await folder.create(recursive: true);
    final file = File('${folder.path}/pack.json');
    return StickerPack._(
      folder,
      await file.exists()
          ? jsonDecode(await file.readAsString()) as Map<String, dynamic>
          : {'id': id, 'version': 0, 'stickers': <dynamic>[]},
    );
  }

  List<dynamic> get _stickers => _json['stickers'] as List<dynamic>;

  int get length => _stickers.length;
  int get version => _json['version'] as int;
  List<String> get files => [for (final s in _stickers) (s as Map)['file'] as String];

  /// Çıkartmayı paketin başına koyar ve paketi kaydeder. [key] aynıysa eskisinin yerine geçer;
  /// paket doluysa en eski çıkartma düşer.
  Future<void> add({
    required String name,
    required String key,
    required Uint8List webp,
    required String altText,
    required Future<Uint8List> Function() trayIcon,
  }) async {
    final tray = File('${_folder.path}/tray.png');
    if (!await tray.exists()) await tray.writeAsBytes(await trayIcon(), flush: true);

    // Ad her seferinde yeni: WhatsApp eski dosyayı hatırlamasın.
    final file = 's${DateTime.now().microsecondsSinceEpoch}.webp';
    await File('${_folder.path}/$file').writeAsBytes(webp, flush: true);

    _stickers
      ..removeWhere((s) => (s as Map)['key'] == key)
      ..insert(0, <String, dynamic>{'key': key, 'file': file, 'emoji': _searchEmoji, 'text': altText});
    if (length > maxStickers) _stickers.removeRange(maxStickers, length);
    _json['name'] = name;
    _json['version'] = version + 1;

    final temp = File('${_folder.path}/pack.json.new');
    await temp.writeAsString(jsonEncode(_json), flush: true);
    await temp.rename('${_folder.path}/pack.json');
    await _deleteUnused();
  }

  Future<void> _deleteUnused() async {
    final used = files.toSet();
    await for (final f in _folder.list()) {
      final name = f.uri.pathSegments.last;
      if (name.endsWith('.webp') && !used.contains(name)) await f.delete();
    }
  }
}

/// WhatsApp ile konuşma (Android: StickerBridge.kt).
class WhatsAppStickers {
  WhatsAppStickers._();

  static const _channel = MethodChannel('kavaid/stickers');

  /// Telefonda WhatsApp (ya da WhatsApp Business) var mı, paket orada eklenmiş mi?
  static Future<({bool installed, bool added})> state() async {
    final map = await _channel.invokeMapMethod<String, bool>('state', {'pack': StickerPack.id});
    return (installed: map?['installed'] ?? false, added: map?['added'] ?? false);
  }

  /// Çıkartmanın WhatsApp'ın istediği dosyası: 512 x 512 WebP, en çok 100 KB.
  static Future<Uint8List> webp(StickerArt art) async {
    final image = await art.image();
    try {
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return (await _channel.invokeMethod<Uint8List>('webp', pixels!.buffer.asUint8List()))!;
    } finally {
      image.dispose();
    }
  }

  /// WhatsApp'ın "paketi ekle" penceresini açar; paket zaten ekliyse WhatsApp orada yeni
  /// sürümünü okur ve true döner. Kullanıcı vazgeçerse false; WhatsApp paketi
  /// kabul etmezse nedenini taşıyan [PlatformException].
  static Future<bool> addPack(String name) async =>
      await _channel.invokeMethod<bool>('add', {'pack': StickerPack.id, 'name': name}) ?? false;

  static Future<void> open() => _channel.invokeMethod<void>('open', {'pack': StickerPack.id});
}

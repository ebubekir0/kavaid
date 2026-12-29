import 'package:flutter_test/flutter_test.dart';
import 'package:kavaid/services/dictionary_language.dart';
import 'package:kavaid/services/learn_language.dart';

/// Öğren bölümünün çok dilli açılışı (docs/OGREN_COK_DIL_PLANI.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LearnLanguage.loadMeta();
  });

  tearDown(() => DictionaryLanguage.current.value = 'tr');

  test('books_meta.json raftaki 30 kitabı ve 4 rafı içerir', () {
    final meta = LearnLanguage.meta!;
    expect((meta['books'] as Map).length, 30);
    expect((meta['shelves'] as List).map((s) => s['id']),
        ['free', 'beginner', 'intermediate', 'advanced']);
  });

  test('sekme: Türkçede açık; diğer dillerde hazır kitap varsa açık; anlamı olmayan dilde kapalı', () {
    DictionaryLanguage.current.value = 'tr';
    expect(LearnLanguage.isEnabled, isTrue);
    final available = LearnLanguage.meta!['available'] as Map;
    for (final l in ['en', 'id', 'ms', 'ur']) {
      DictionaryLanguage.current.value = l;
      expect(LearnLanguage.isEnabled, (available[l] as List).isNotEmpty, reason: l);
    }
    DictionaryLanguage.current.value = 'de';
    expect(LearnLanguage.isEnabled, isFalse);
  });

  test('anlamları daha üretilmemiş sözlük dilinde sekme İngilizce anlamlarla açık kalır', () async {
    final english = LearnLanguage.meta!['available']['en'] as List;
    for (final l in ['fr', 'bn']) {
      DictionaryLanguage.current.value = l;
      expect(LearnLanguage.isEnabled, isTrue, reason: l);
      expect(LearnLanguage.isBookAvailable(english.first as String), isTrue, reason: l);
      expect(LearnLanguage.isBookAvailable('olmayan_kitap'), isFalse, reason: l);
    }
  });

  test('Türkçede her kitap açık ve metinler aynen', () {
    DictionaryLanguage.current.value = 'tr';
    expect(LearnLanguage.isBookAvailable('hz_yusuf'), isTrue);
    expect(LearnLanguage.bookText('hz_yusuf', 'title', 'X'), 'X');
    expect(LearnLanguage.shelfTitle('free', 'Ücretsiz İçerikler'), 'Ücretsiz İçerikler');
  });

  test('diğer dillerde yalnız available listesindeki kitaplar; çeviri yoksa Türkçeye düşer', () {
    DictionaryLanguage.current.value = 'en';
    final available = ((LearnLanguage.meta!['available'] as Map)['en'] as List);
    expect(LearnLanguage.isBookAvailable('hz_yusuf'), available.contains('hz_yusuf'));
    final title = LearnLanguage.bookText('hz_yusuf', 'title', 'Hz. Yusuf ve Kardeşleri');
    expect(title, isNotEmpty);
  });

  test('Türkçede anlam dosyası yüklenmez (full_book.json kullanılır)', () async {
    DictionaryLanguage.current.value = 'tr';
    expect(await LearnLanguage.loadGlosses('hz_yusuf', 10), isNull);
  });
}

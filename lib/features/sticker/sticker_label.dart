import '../../data/embedded_words.dart';
import '../../models/word_model.dart';

/// Çıkartmada kelimenin altına yazılacak anlam, kullanıcının sözlük dilinde.
///
/// Sözlük kaydı "kahve, kahve çekirdeği, kafe" gibi virgülle ayrılmış kısa karşılıklardır; ilki
/// yazılır, kullanıcı ötekilerden birini de seçebilir. Arapça sözlükte yazı yoktur: Arap kullanıcı
/// kelimeyi zaten bilir ve maddesi uzun bir tanımdır; isterse kaydın İngilizce karşılığını ekler.
class StickerLabels {
  const StickerLabels(this.choices, this.initial);

  /// Seçilebilecek yazılar (en çok 6).
  final List<String> choices;

  /// Yazılı bir yazı tipi seçilince ([StickerFont.withLabel]) gelen anlam; boşsa yazısız.
  final String initial;

  static final _separator = RegExp(r'[,;،؛/\n]');
  static final _dots = RegExp(r'\.{2,}|…');

  /// Bundan uzun karşılıklar çıkartmada okunmaz.
  static const int _longest = 30;

  static StickerLabels of(WordModel word, {String? lang}) {
    final language = lang ?? EmbeddedWords.currentLang;
    final all = <String>[];
    for (final part in (word.sadeAnlam ?? '').split(_separator)) {
      final text = part.replaceAll(_dots, '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      final label = _capitalize(text, language);
      if (!all.contains(label)) all.add(label);
    }
    final short = [for (final t in all) if (t.length <= _longest) t];
    final choices = (short.isEmpty ? all : short).take(6).toList();
    return StickerLabels(choices, language == 'ar' || choices.isEmpty ? '' : choices.first);
  }

  static final _notArabic = RegExp('[^\u0621-\u063A\u0641-\u0652\u0670\u0671-\u06D3 ]');

  /// Kelimenin çıkartmada yazılışı: kartta görünen harekeli hâli, noktalama işaretleri olmadan.
  /// `kelime` alanı yalnız harekelisi yoksa kullanılır, o arama için sadeleştirilmiş olabiliyor
  /// (رايك; doğrusu رأيك).
  static String arabicOf(WordModel word) {
    final voweled = word.harekeliKelime?.trim() ?? '';
    return (voweled.isEmpty ? word.kelime : voweled)
        .replaceAll('\u0671', '\u0627')
        .replaceAll(_notArabic, '')
        .replaceAll(RegExp(' +'), ' ')
        .trim();
  }

  static String _capitalize(String text, String language) {
    final first = text[0];
    final upper = language == 'tr' ? const {'i': 'İ', 'ı': 'I'}[first] ?? first.toUpperCase() : first.toUpperCase();
    return upper + text.substring(1);
  }
}

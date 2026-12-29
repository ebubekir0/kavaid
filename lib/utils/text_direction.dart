import 'package:flutter/widgets.dart';

import '../services/search_ranking.dart' show containsArabic;

final RegExp _latinLetter = RegExp('[A-Za-z]');

/// Metin Arap harfleriyle mi yazılmış (Urduca anlam gibi)? İçinde Latin harf geçen metin değildir.
bool isArabicScript(String text) =>
    containsArabic(text) && !_latinLetter.hasMatch(text);

/// Metnin kendi yazı yönü, arayüzün yönünden bağımsız. Sağdan sola arayüzde (Arapça, Urduca)
/// Latin harfli anlam ve çeviriler bununla çizilir; yoksa cümle sonundaki nokta, soru işareti
/// ve parantez cümlenin başına geçiyor.
TextDirection textDirectionOf(String text) =>
    isArabicScript(text) ? TextDirection.rtl : TextDirection.ltr;

/// Sohbet satırı gibi iki dili karıştırabilen metnin yönü: içinde Arapça geçiyorsa arayüzün yönü
/// (null), hiç geçmiyorsa soldan sağa.
TextDirection? lineDirectionOf(String text) =>
    containsArabic(text) ? null : TextDirection.ltr;

/// Yazılan metnin yönü: Arapça yazılınca sağdan sola, Latin harfle yazılınca soldan sağa;
/// kutu boşken (ya da yalnız rakam varken) arayüzün yönü.
TextDirection inputDirectionOf(String text, {required bool rtlUi}) {
  if (containsArabic(text)) return TextDirection.rtl;
  if (_latinLetter.hasMatch(text)) return TextDirection.ltr;
  return rtlUi ? TextDirection.rtl : TextDirection.ltr;
}

/// Metnin yönü ne olursa olsun arayüzün başladığı kenar (sağdan sola arayüzde sağ).
TextAlign uiStartAlign(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl
        ? TextAlign.right
        : TextAlign.left;

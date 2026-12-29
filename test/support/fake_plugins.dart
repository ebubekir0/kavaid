import 'package:firebase_core/firebase_core.dart';
// Firebase'in kendi test yardımcısı; uygulamanın doğrudan bağımlılığı değil.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kelime kartı gibi büyük parçalar testte kurulabilsin diye telefonun yerini tutan boş
/// eklentiler: oturum açılmamış Firebase, ses çalmayan oynatıcı, bağlantı bilgisi yok.
/// Hiçbir sunucuya bağlanmaz.
Future<void> setUpFakePlugins() async {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  setupFirebaseCoreMocks();

  const authEvents = 'test/firebase_auth_events';
  const authApi = 'dev.flutter.pigeon.firebase_auth_platform_interface.FirebaseAuthHostApi.';
  const silent = [
    authEvents,
    'dev.fluttercommunity.plus/connectivity_status',
    'xyz.luan/audioplayers',
    'flutter_tts',
    'plugin.csdcorp.com/speech_to_text',
  ];
  messenger.allMessagesHandler = (channel, handler, message) async {
    if (handler != null) return handler(message);
    if (channel.startsWith('${authApi}register')) {
      return const StandardMessageCodec().encodeMessage(<Object?>[authEvents]);
    }
    if (silent.any(channel.startsWith)) {
      return const StandardMethodCodec().encodeSuccessEnvelope(null);
    }
    return messenger.delegate.send(channel, message);
  };
  await Firebase.initializeApp();
}

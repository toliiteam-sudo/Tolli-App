import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/theme/tolii_theme.dart';
import 'services/deep_link_service.dart';
import 'services/push_notification_service.dart';
import 'views/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep decoded image cache bounded for smooth tab switching and low memory pressure.
  PaintingBinding.instance.imageCache.maximumSize = 150;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 * 1024 * 1024;
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  await PushNotificationService.instance.init();
  await DeepLinkService.instance.init();

  SystemChrome.setSystemUIOverlayStyle(ToliiTheme.overlayStyle());

  runApp(const ToliiApp());
}

class ToliiApp extends StatelessWidget {
  const ToliiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tolii',
      navigatorKey: DeepLinkService.instance.navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ToliiTheme.light(),
      themeMode: ThemeMode.light,
      home: const SplashScreen(),
    );
  }
}

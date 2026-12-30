import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import 'screens/home_screen.dart';
import 'services/intercom_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiveKitClient.initialize();
  IntercomService.initForegroundService();
  runApp(const RiderIntercomApp());
}

class RiderIntercomApp extends StatelessWidget {
  const RiderIntercomApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rider Intercom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B0F14),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00E676),
          brightness: Brightness.dark,
        ),
      ),
      home: const IntercomHomeScreen(),
    );
  }
}

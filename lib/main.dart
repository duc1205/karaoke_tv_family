import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'services/app_updater.dart';
import 'services/catalog_service.dart';
import 'services/karaoke_controller.dart';
import 'services/remote_server.dart';
import 'services/settings.dart';
import 'services/youtube_search.dart';
import 'ui/app_scope.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // TV layout; on a phone this keeps it usable (landscape only).
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  // Android TV screensavers would otherwise stop the video mid-song.
  WakelockPlus.enable();

  final settings = await Settings.load();
  final catalog = CatalogService(settings);
  await catalog.load();
  final search = YoutubeSearch(settings);
  final karaoke = KaraokeController(await SharedPreferences.getInstance(), search);
  final remote = RemoteServer(
    karaoke: karaoke,
    catalog: catalog,
    search: search,
    settings: settings,
    port: settings.remotePort,
  );
  await remote.start();
  final updater = AppUpdater();
  await updater.init();

  runApp(AppScope(
    settings: settings,
    catalog: catalog,
    search: search,
    karaoke: karaoke,
    remote: remote,
    updater: updater,
    child: const KaraokeApp(),
  ));
}

class KaraokeApp extends StatelessWidget {
  const KaraokeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Karaoke Gia Đình',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF4D8D),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF120D1F),
      ),
      // Android TV remotes send "select" for the centre button.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
      },
      home: const KaraokeShell(),
    );
  }
}

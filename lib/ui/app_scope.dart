import 'package:flutter/widgets.dart';

import '../services/app_updater.dart';
import '../services/catalog_service.dart';
import '../services/karaoke_controller.dart';
import '../services/remote_server.dart';
import '../services/settings.dart';
import '../services/youtube_search.dart';

/// Gives every screen access to the app services.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.catalog,
    required this.search,
    required this.karaoke,
    required this.remote,
    required this.updater,
    required super.child,
  });

  final Settings settings;
  final CatalogService catalog;
  final YoutubeSearch search;
  final KaraokeController karaoke;
  final RemoteServer remote;
  final AppUpdater updater;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}

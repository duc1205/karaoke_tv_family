import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// YouTube IFrame player states (https://developers.google.com/youtube/iframe_api_reference).
enum YtState { unstarted, ended, playing, paused, buffering, cued, unknown }

YtState _state(Object? code) => switch (code) {
      -1 => YtState.unstarted,
      0 => YtState.ended,
      1 => YtState.playing,
      2 => YtState.paused,
      3 => YtState.buffering,
      5 => YtState.cued,
      _ => YtState.unknown,
    };

sealed class YtEvent {}

class YtStateEvent extends YtEvent {
  YtStateEvent(this.state);
  final YtState state;
}

/// 2 bad id, 5 HTML5 error, 100 removed/private, 101/150 embedding disabled,
/// 152/153 player configuration (missing referrer).
class YtErrorEvent extends YtEvent {
  YtErrorEvent(this.code);
  final int code;
}

/// Official YouTube IFrame player in a WebView. The page is served by the
/// app's local HTTP server ([pageUrl]) so YouTube sees a real origin.
class YoutubeView {
  YoutubeView(this.pageUrl) {
    final params = const PlatformWebViewControllerCreationParams();
    controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('Karaoke', onMessageReceived: _onMessage)
      ..setNavigationDelegate(NavigationDelegate(
        // Keep the WebView on the player page (no clicks through to youtube.com).
        onNavigationRequest: (r) =>
            r.url.startsWith(pageUrl) ? NavigationDecision.navigate : NavigationDecision.prevent,
      ));
    final p = controller.platform;
    if (p is AndroidWebViewController) {
      p.setMediaPlaybackRequiresUserGesture(false);
    }
    _loadPage();
  }

  bool _ready = false;
  String? _videoId;
  Timer? _readyWatchdog;
  int _reloads = 0;

  /// The page sometimes never becomes ready (slow first WebView start, the
  /// YouTube script failing to download): reload it until it does.
  void _loadPage() {
    _ready = false;
    controller.loadRequest(Uri.parse(pageUrl));
    _readyWatchdog?.cancel();
    _readyWatchdog = Timer(Duration(seconds: _reloads < 3 ? 15 : 60), () {
      if (_ready) return;
      _reloads++;
      debugPrint('[yt] player page not ready, reloading ($_reloads)');
      _loadPage();
    });
  }

  final String pageUrl;
  late final WebViewController controller;
  final _events = StreamController<YtEvent>.broadcast();
  Stream<YtEvent> get events => _events.stream;

  void _onMessage(JavaScriptMessage m) {
    try {
      final j = jsonDecode(m.message) as Map<String, dynamic>;
      switch (j['type']) {
        case 'ready':
          _ready = true;
          _reloads = 0;
          _readyWatchdog?.cancel();
          debugPrint('[yt] ready');
          // Re-issue the current video after a (re)load of the page.
          if (_videoId != null) load(_videoId!);
        case 'state':
          _events.add(YtStateEvent(_state(j['data'])));
        case 'error':
          _events.add(YtErrorEvent((j['data'] as num?)?.toInt() ?? -1));
        default:
          debugPrint('[yt] ${m.message}');
      }
    } catch (e) {
      debugPrint('[yt] bad message ${m.message}');
    }
  }

  Future<void> _js(String code) => controller.runJavaScript(code).catchError((Object e) {
        debugPrint('[yt] js failed: $e');
      });

  Future<void> load(String videoId) {
    _videoId = videoId;
    return _js('load(${jsonEncode(videoId)})');
  }

  Future<void> stop() {
    _videoId = null;
    return _js('stop()');
  }

  Future<void> play() => _js('play()');
  Future<void> pause() => _js('pause()');
  Future<void> replay() => _js('replay()');

  void dispose() {
    _readyWatchdog?.cancel();
    _events.close();
  }
}

class YoutubeViewWidget extends StatelessWidget {
  const YoutubeViewWidget({super.key, required this.view});
  final YoutubeView view;

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: view.controller);
}

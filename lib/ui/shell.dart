import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/karaoke_controller.dart';
import '../services/remote_server.dart';
import 'app_scope.dart';
import 'dialogs.dart';
import 'pages.dart';
import 'widgets/tv_tile.dart';
import 'widgets/youtube_view.dart';

/// The whole app: the YouTube player fills the screen, and the song picker
/// is an overlay on top of it — music keeps playing while people choose the
/// next songs, like the touch screen in a karaoke room.
class KaraokeShell extends StatefulWidget {
  const KaraokeShell({super.key});

  @override
  State<KaraokeShell> createState() => _KaraokeShellState();
}

class _NavEntry {
  const _NavEntry(this.icon, this.label, this.page);
  final IconData icon;
  final String label;
  final Widget page;
}

const _nav = [
  _NavEntry(Icons.queue_music, 'Danh sách bài', CatalogPage()),
  _NavEntry(Icons.smart_display, 'Tìm YouTube', YoutubePage()),
  _NavEntry(Icons.fiber_new, 'Bài mới', NewSongsPage()),
  _NavEntry(Icons.playlist_play, 'Hàng chờ', QueuePage()),
  _NavEntry(Icons.favorite, 'Yêu thích', FavoritesPage()),
  _NavEntry(Icons.phone_android, 'Điện thoại & Cài đặt', SettingsPage()),
];

class _KaraokeShellState extends State<KaraokeShell> {
  late final YoutubeView _yt;
  late KaraokeController _k;
  late RemoteServer _remote;
  bool _init = false;

  bool _overlay = true;
  int _page = 0;
  final _playerFocus = FocusNode(debugLabel: 'player');
  final _navFocus = List.generate(_nav.length, (i) => FocusNode(debugLabel: 'nav$i'));

  int _loadedToken = -1;
  String? _loadedId;
  int _handledToken = -1;
  int _revealedToken = -1;

  /// Touch controls under the video; they hide after a few seconds so they
  /// don't cover the lyrics. Tapping the video shows / hides them.
  bool _controls = false;
  Timer? _controlsTimer;
  Timer? _idleTimer;
  Timer? _startWatchdog;
  ValueNotifier<String>? _codeEntry;
  Timer? _toastTimer;
  Timer? _updateTimer;
  String? _toast;
  StreamSubscription<YtEvent>? _ytSub;
  StreamSubscription<PlayerCommand>? _cmdSub;
  String? _promptedVersion;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final scope = AppScope.of(context);
    _k = scope.karaoke;
    _k.addListener(_onKaraoke);
    _remote = scope.remote..addListener(_onRemote);
    _yt = YoutubeView(_remote.playerUrl);
    _ytSub = _yt.events.listen(_onPlayerEvent);
    _k.toast.addListener(_onToast);
    _cmdSub = _k.commands.listen(_onCommand);
    // Look for new songs and a new app version at start and every 6 hours.
    scope.catalog.checkForUpdate().then((n) {
      if (n > 0) _k.toast.value = 'Danh sách có thêm $n bài mới!';
    });
    _checkAppUpdate();
    _updateTimer = Timer.periodic(const Duration(hours: 6), (_) {
      scope.catalog.checkForUpdate();
      _checkAppUpdate();
    });
    if (_k.queue.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _k.toast.value = 'Còn ${_k.queue.length} bài trong hàng chờ từ lần trước',
      );
    }
  }

  /// Asks once per new version, and only when nobody is singing; otherwise
  /// a toast points to the Settings page.
  Future<void> _checkAppUpdate() async {
    final updater = AppScope.of(context).updater;
    if (!await updater.check() || !mounted) return;
    final v = updater.latestVersion;
    if (v == _promptedVersion) return;
    _promptedVersion = v;
    if (_k.current == null) {
      _showOverlay();
      await showAppUpdateDialog(context);
    } else {
      _k.toast.value = 'Có bản app mới $v · vào "Điện thoại & Cài đặt" để cập nhật';
    }
  }

  // --------------------------------------------------------------- player

  void _onKaraoke() {
    if (_k.playToken != _loadedToken) {
      _loadedToken = _k.playToken;
      final id = _k.current?.videoId;
      _startWatchdog?.cancel();
      if (id != null) {
        _loadedId = id;
        _yt.load(id);
        // A video that never starts (blocked region, broken upload, player
        // stuck) counts as an error so the queue keeps moving.
        final token = _loadedToken;
        _startWatchdog = Timer(const Duration(seconds: 15), () {
          if (_loadedToken == token && _handledToken != token) {
            debugPrint('[player] $id did not start in 15 s');
            _handledToken = token;
            _k.onPlaybackError(id);
          }
        });
      } else {
        _loadedId = null;
        _yt.stop();
      }
    }
    if (_k.current == null && !_overlay) _showOverlay();
    setState(() {});
  }

  void _onRemote() => setState(() {});

  void _onPlayerEvent(YtEvent e) {
    final id = _loadedId;
    if (id == null) return;
    switch (e) {
      case YtErrorEvent(:final code):
        debugPrint('[player] $id error $code');
        if (_handledToken != _loadedToken) {
          _handledToken = _loadedToken;
          _k.onPlaybackError(id);
        }
      case YtStateEvent(:final state):
        switch (state) {
          case YtState.ended:
            if (_handledToken != _loadedToken) {
              _handledToken = _loadedToken;
              _k.onEnded(id);
            }
          case YtState.playing:
            _startWatchdog?.cancel();
            _k.reportPaused(false);
            // Like a karaoke room: when a song starts, the picker gets out
            // of the way so everyone sees the lyrics.
            if (_revealedToken != _loadedToken) {
              _revealedToken = _loadedToken;
              _revealVideo();
            }
          case YtState.paused:
            _k.reportPaused(true);
          default:
            break;
        }
    }
  }

  void _onCommand(PlayerCommand c) {
    switch (c) {
      case PlayerCommand.play:
        _yt.play();
      case PlayerCommand.pause:
        _yt.pause();
      case PlayerCommand.replay:
        _yt.replay();
      case PlayerCommand.toggle:
        break; // resolved to play/pause by the controller
    }
  }

  void _onToast() {
    final msg = _k.toast.value;
    if (msg == null) return;
    _toastTimer?.cancel();
    setState(() => _toast = msg);
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _toast = null);
    });
    _k.toast.value = null;
  }

  // -------------------------------------------------------------- overlay

  void _showOverlay() {
    setState(() => _overlay = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _navFocus[_page].requestFocus());
    _bumpIdle();
  }

  void _hideOverlay() {
    if (_k.current == null) return; // nothing to watch: keep the picker
    setState(() => _overlay = false);
    _playerFocus.requestFocus();
  }

  /// Picker auto-hides after 10 s without key presses while a song plays.
  /// Hides the picker for a song that just started, unless someone is
  /// typing in a dialog (code entry, search); the idle timer handles that.
  void _revealVideo() {
    if (!mounted || !_overlay || _k.current == null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _idleTimer?.cancel();
    _hideOverlay();
    _flashControls();
  }

  void _flashControls() {
    _controlsTimer?.cancel();
    if (!mounted) return;
    setState(() => _controls = true);
    _controlsTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _controls = false);
    });
  }

  void _toggleControls() {
    if (_controls) {
      _controlsTimer?.cancel();
      setState(() => _controls = false);
    } else {
      _flashControls();
    }
  }

  void _bumpIdle() {
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(seconds: 10), () {
      // Only once there is a video to watch (not while still searching).
      if (mounted &&
          _overlay &&
          _k.current?.videoId != null &&
          ModalRoute.of(context)?.isCurrent == true) {
        _hideOverlay();
      }
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    _bumpIdle();
    final k = e.logicalKey;

    final digit = digitOf(k);
    if (digit != null) {
      final open = _codeEntry;
      if (open != null) {
        if (open.value.length < 6) open.value += digit;
      } else {
        final code = _codeEntry = ValueNotifier(digit);
        showCodeEntry(context, code: code).whenComplete(() => _codeEntry = null);
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _k.command(PlayerCommand.toggle);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaTrackNext ||
        k == LogicalKeyboardKey.mediaFastForward ||
        k == LogicalKeyboardKey.channelUp) {
      _k.next();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaTrackPrevious || k == LogicalKeyboardKey.mediaRewind) {
      _k.command(PlayerCommand.replay);
      return KeyEventResult.handled;
    }

    if (!_overlay) {
      if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
        _k.command(PlayerCommand.toggle);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowRight) {
        _k.toast.value = 'Qua bài';
        _k.next();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowUp ||
          k == LogicalKeyboardKey.arrowDown ||
          k == LogicalKeyboardKey.arrowLeft ||
          k == LogicalKeyboardKey.contextMenu ||
          k == LogicalKeyboardKey.info) {
        _showOverlay();
        return KeyEventResult.handled;
      }
    } else if (k == LogicalKeyboardKey.contextMenu && _k.current != null) {
      _hideOverlay();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _onBack() async {
    if (_overlay && _k.current != null) return _hideOverlay();
    if (!_overlay) return _showOverlay();
    final exit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFF1F1733),
        title: const Text('Thoát Karaoke?'),
        actions: [
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, false), child: const Text('Ở lại')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Thoát')),
        ],
      ),
    );
    if (exit == true) SystemNavigator.pop();
  }

  @override
  void dispose() {
    _k.removeListener(_onKaraoke);
    _remote.removeListener(_onRemote);
    _k.toast.removeListener(_onToast);
    _ytSub?.cancel();
    _cmdSub?.cancel();
    _idleTimer?.cancel();
    _controlsTimer?.cancel();
    _startWatchdog?.cancel();
    _toastTimer?.cancel();
    _updateTimer?.cancel();
    _yt.dispose();
    _playerFocus.dispose();
    for (final f in _navFocus) {
      f.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final cur = _k.current;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Focus(
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // The WebView must never take D-pad focus or touches.
              ExcludeFocus(
                child: IgnorePointer(child: YoutubeViewWidget(view: _yt)),
              ),
              if (cur == null) const _IdleBackground(),
              if (cur != null && cur.videoId == null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _Badge(text: 'Đang tìm video karaoke...', icon: Icons.search),
                      const SizedBox(height: 16),
                      // Searching can take a while; never leave people stuck.
                      ExcludeFocus(
                        child: TextButton.icon(
                          onPressed: _k.next,
                          icon: const Icon(Icons.skip_next),
                          label: const Text('Bỏ qua bài', style: TextStyle(fontSize: 16)),
                        ),
                      ),
                    ],
                  ),
                ),
              // Invisible focus target while the picker is hidden.
              Focus(focusNode: _playerFocus, child: const SizedBox.shrink()),
              if (!_overlay && cur != null) ...[
                // Touch screens: tap the video to show / hide the controls.
                GestureDetector(behavior: HitTestBehavior.opaque, onTap: _toggleControls),
                _NowPlayingBar(
                  k: _k,
                  visible: _controls,
                  onPick: _showOverlay,
                  // Any button keeps the controls up a little longer.
                  onUsed: _flashControls,
                ),
              ],
              if (_overlay)
                Listener(
                  // Touches count as activity, like key presses.
                  onPointerDown: (_) => _bumpIdle(),
                  child: _buildOverlay(context),
                ),
              if (_toast != null)
                Positioned(
                  top: 24,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _Badge(text: _toast!, icon: Icons.music_note),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final scope = AppScope.of(context);
    return Container(
      color: const Color(0xFF120D1F).withValues(alpha: _k.current == null ? 0.0 : 0.88),
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
      child: Column(
        children: [
          _TopBar(k: _k, url: scope.remote.shareUrl, public: scope.remote.isPublic, onWatch: _hideOverlay),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 250,
                  child: FocusTraversalGroup(
                    // Scrolls on short screens (phones); fits on a 1080p TV.
                    child: ListView(
                      children: [
                        for (var i = 0; i < _nav.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: SizedBox(
                              width: double.infinity,
                              child: TvChip(
                                focusNode: _navFocus[i],
                                autofocus: i == _page,
                                icon: _nav[i].icon,
                                expand: true,
                                label: i == 3 && _k.queue.isNotEmpty
                                    ? '${_nav[i].label} (${_k.queue.length})'
                                    : _nav[i].label,
                                selected: i == _page,
                                onPressed: () {
                                  setState(() => _page = i);
                                  // Taps don't move focus; without this the old
                                  // item stayed highlighted (pink) on touch screens.
                                  _navFocus[i].requestFocus();
                                },
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        if (_k.current != null)
                          SizedBox(
                            width: double.infinity,
                            child: TvChip(
                              icon: Icons.fullscreen,
                              label: 'Xem toàn màn hình',
                              expand: true,
                              onPressed: _hideOverlay,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: FocusTraversalGroup(
                    child: KeyedSubtree(key: ValueKey(_page), child: _nav[_page].page),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.k, required this.url, required this.public, required this.onWatch});
  final KaraokeController k;
  final String? url;

  /// [url] works from any network (relay), not only the home Wi-Fi.
  final bool public;

  /// Back to the video. Phones can't see the nav column's last button
  /// without scrolling, so it is also here, next to the song title.
  final VoidCallback onWatch;

  @override
  Widget build(BuildContext context) {
    final cur = k.current;
    final next = k.queue.isEmpty ? null : k.queue.first;
    return Row(
      children: [
        const Text('🎤 Karaoke Gia Đình', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(width: 32),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cur == null ? 'Chọn bài để bắt đầu hát' : '${k.paused ? '⏸' : '▶'} ${cur.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              if (next != null)
                Text(
                  'Tiếp theo: ${next.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.6)),
                ),
            ],
          ),
        ),
        if (cur != null) ...[
          TvChip(icon: Icons.ondemand_video, label: 'Xem video', selected: true, onPressed: onWatch),
          const SizedBox(width: 16),
        ],
        if (url != null) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                public ? 'Quét để chọn bài\n(4G hay Wi-Fi nào cũng được)' : 'Quét để chọn bài\nbằng điện thoại',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 14),
              ),
              if (!public)
                Text(url!, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.6))),
            ],
          ),
          const SizedBox(width: 12),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(4),
            child: QrImageView(data: url!, size: 76, padding: EdgeInsets.zero),
          ),
        ],
      ],
    );
  }
}

/// Touch controls while singing full screen (phones and tablets; a TV
/// remote uses its keys instead). Top-right, because karaoke videos show
/// the lyrics at the bottom. Shown for a few seconds when a song starts or
/// the video is tapped. "Tạm dừng" stays visible while paused.
class _NowPlayingBar extends StatelessWidget {
  const _NowPlayingBar({required this.k, required this.visible, required this.onPick, required this.onUsed});
  final KaraokeController k;
  final bool visible;
  final VoidCallback onPick;
  final VoidCallback onUsed;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String tip, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: IconButton.filledTonal(
        tooltip: tip,
        iconSize: 24,
        onPressed: () {
          onUsed();
          onTap();
        },
        icon: Icon(icon),
      ),
    );
    // Only the children take touches; taps elsewhere reach the video.
    return Positioned.fill(
      child: ExcludeFocus(
        child: Stack(
          children: [
            if (k.paused)
              Positioned(
                top: 16,
                left: 0,
                right: 0,
                child: Center(
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('⏸ Tạm dừng', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 12,
              right: 16,
              child: IgnorePointer(
                ignoring: !visible,
                child: AnimatedOpacity(
                  opacity: visible ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      button(Icons.queue_music, 'Chọn bài', onPick),
                      button(Icons.replay, 'Hát lại', () => k.command(PlayerCommand.replay)),
                      button(
                        k.paused ? Icons.play_arrow : Icons.pause,
                        k.paused ? 'Phát tiếp' : 'Tạm dừng',
                        () => k.command(PlayerCommand.toggle),
                      ),
                      button(Icons.skip_next, k.queue.isEmpty ? 'Dừng hát' : 'Qua bài', k.next),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    decoration: BoxDecoration(color: kAccent2, borderRadius: BorderRadius.circular(28)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon),
        const SizedBox(width: 10),
        Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _IdleBackground extends StatelessWidget {
  const _IdleBackground();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2A1452), Color(0xFF120D1F), Color(0xFF4A0F2E)],
      ),
    ),
  );
}

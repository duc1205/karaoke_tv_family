import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/song.dart';
import '../services/app_updater.dart';
import '../services/distribution.dart';
import '../services/karaoke_controller.dart';
import '../services/youtube_search.dart';
import 'app_scope.dart';
import 'dialogs.dart';
import 'widgets/tv_tile.dart';

// ------------------------------------------------------------------ helpers

class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const Spacer(),
            ?trailing,
          ],
        ),
      );
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, color: Colors.white.withValues(alpha: 0.6))),
        ),
      );
}

/// Standard row for a catalog song: OK = add, → Ưu tiên, → ♥.
Widget songTile(BuildContext context, Song s, {bool autofocus = false}) {
  final scope = AppScope.of(context);
  final k = scope.karaoke;
  final item = QueueItem.fromSong(s);
  // Store build without an API key can only play songs that have a video.
  final unplayable = s.videoId == null && !scope.search.available;
  return TvTile(
    autofocus: autofocus,
    leading: SongLeading(code: s.code),
    title: s.title,
    subtitle: [s.artist, s.genre, if (unplayable) 'cần API key'].where((e) => e.isNotEmpty).join(' · '),
    onSelect: () => k.add(QueueItem.fromSong(s)),
    actions: [
      TvAction(Icons.vertical_align_top, 'Ưu tiên', () => k.add(QueueItem.fromSong(s), priority: true)),
      TvAction(k.isFavorite(item) ? Icons.favorite : Icons.favorite_border, 'Yêu thích',
          () => k.toggleFavorite(item),
          active: k.isFavorite(item)),
    ],
  );
}

Widget hitTile(BuildContext context, VideoHit h, {bool autofocus = false}) {
  final k = AppScope.of(context).karaoke;
  final item = QueueItem.fromHit(h);
  final d = h.duration;
  return TvTile(
    autofocus: autofocus,
    leading: SongLeading(thumbnail: h.thumbnail),
    title: h.title,
    subtitle: [
      h.channel,
      if (d != null) '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}',
    ].join(' · '),
    onSelect: () => k.add(QueueItem.fromHit(h)),
    actions: [
      TvAction(Icons.vertical_align_top, 'Ưu tiên', () => k.add(QueueItem.fromHit(h), priority: true)),
      TvAction(k.isFavorite(item) ? Icons.favorite : Icons.favorite_border, 'Yêu thích',
          () => k.toggleFavorite(item),
          active: k.isFavorite(item)),
    ],
  );
}

// ------------------------------------------------------------- catalog page

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  String _query = '';
  String _genre = '';
  String _artist = '';

  /// Showing the list of singers instead of songs.
  bool _artistMode = false;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.catalog, scope.karaoke]),
      builder: (context, _) {
        final songs = _artistMode
            ? const <Song>[]
            : scope.catalog.search(_query, genre: _genre, artist: _artist, limit: 300);
        final artists = _artistMode ? scope.catalog.searchArtists(_query) : const <(String, int)>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(_artistMode ? 'Chọn ca sĩ' : (_artist.isEmpty ? 'Danh sách bài hát' : _artist),
                trailing: Text(
                    _artistMode
                        ? '${artists.length} ca sĩ'
                        : _artist.isEmpty
                            ? '${scope.catalog.songs.length} bài'
                            : '${songs.length} bài',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 16))),
            Row(
              children: [
                Expanded(
                  child: TvChip(
                    icon: Icons.search,
                    expand: true,
                    label: _query.isNotEmpty
                        ? 'Tìm: $_query'
                        : _artistMode
                            ? 'Tìm tên ca sĩ (không dấu)'
                            : 'Tìm tên bài, ca sĩ, chữ cái đầu (vd: nnca)',
                    onPressed: () async {
                      final q = await showSearchInput(context,
                          title: _artistMode ? 'Tìm ca sĩ' : 'Tìm trong danh sách', initial: _query);
                      if (q != null) setState(() => _query = q);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                if (!_artistMode) ...[
                  TvChip(icon: Icons.dialpad, label: 'Nhập mã', onPressed: () => showCodeEntry(context)),
                  const SizedBox(width: 8),
                ],
                TvChip(
                  icon: _artistMode ? Icons.arrow_back : Icons.person_search,
                  label: _artistMode ? 'Quay lại' : 'Ca sĩ',
                  selected: _artistMode,
                  onPressed: () => setState(() {
                    _artistMode = !_artistMode;
                    _query = '';
                  }),
                ),
                if (_query.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  TvChip(icon: Icons.clear, label: 'Xoá', onPressed: () => setState(() => _query = '')),
                ],
              ],
            ),
            const SizedBox(height: 10),
            if (!_artistMode)
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    if (_artist.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: TvChip(
                          icon: Icons.close,
                          label: 'Ca sĩ: $_artist',
                          selected: true,
                          onPressed: () => setState(() => _artist = ''),
                        ),
                      ),
                    for (final g in ['', ...scope.catalog.allGenres])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: TvChip(
                          label: g.isEmpty ? 'Tất cả' : g,
                          selected: g == _genre,
                          onPressed: () => setState(() => _genre = g),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: _artistMode
                  ? artists.isEmpty
                      ? const EmptyHint('Không tìm thấy ca sĩ')
                      : ListView.builder(
                          key: ValueKey('artists|$_query'),
                          itemCount: artists.length,
                          itemBuilder: (c, i) {
                            final (name, count) = artists[i];
                            return TvTile(
                              leading: const SizedBox(width: 72, child: Icon(Icons.person, size: 36)),
                              title: name,
                              subtitle: '$count bài',
                              onSelect: () => setState(() {
                                _artist = name;
                                _genre = '';
                                _query = '';
                                _artistMode = false;
                              }),
                            );
                          },
                        )
                  : songs.isEmpty
                      ? const EmptyHint('Không tìm thấy bài. Thử tìm trên YouTube nhé!')
                      : ListView.builder(
                          // New genre / singer / search -> start at the top.
                          key: ValueKey('songs|$_genre|$_artist|$_query'),
                          itemCount: songs.length,
                          itemBuilder: (c, i) => songTile(c, songs[i]),
                        ),
            ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------- youtube page

class YoutubePage extends StatefulWidget {
  const YoutubePage({super.key});

  @override
  State<YoutubePage> createState() => _YoutubePageState();
}

class _YoutubePageState extends State<YoutubePage> {
  String _query = '';
  bool _loading = false;
  String? _error;
  List<VideoHit> _hits = const [];

  static const _quick = [
    'Bolero', 'Nhạc trẻ', 'Song ca', 'Nhạc xuân', 'Thiếu nhi', 'Tone nữ', 'Tone nam', 'Nhạc vàng', 'Remix', 'Rap',
  ];

  Future<void> _run(String q) async {
    if (q.trim().isEmpty) return;
    setState(() {
      _query = q;
      _loading = true;
      _error = null;
    });
    try {
      final hits = await AppScope.of(context).search.search(q);
      if (mounted) setState(() => _hits = hits);
    } catch (e) {
      final blocked = '$e'.contains('google_abuse') || '$e'.contains('Redirect limit') || '$e'.contains('429');
      final quota = '$e'.contains('quotaExceeded') || '$e'.contains('HTTP 403');
      if (mounted) {
        setState(() => _error = e is SearchUnavailable
            ? 'Tìm trên YouTube cần YouTube API key.\n'
                'Nhập key ở mục "Điện thoại & Cài đặt". Bài trong danh sách vẫn hát được bình thường.'
            : quota
                ? 'Hôm nay đã hết lượt tìm YouTube. Ngày mai thử lại, hoặc chọn bài trong danh sách.'
            : blocked
            ? 'YouTube đang tạm chặn tìm kiếm không cần key từ mạng này.\n'
                'Thử lại sau ít phút, hoặc thêm YouTube API key ở mục "Điện thoại & Cài đặt".'
            : 'Không tìm được, hãy kiểm tra kết nối mạng.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: scope.karaoke,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader('Tìm trên YouTube'),
          TvChip(
            icon: Icons.search,
            expand: true,
            label: _query.isEmpty ? 'Bấm OK để nhập tên bài hát...' : 'Tìm: ${scope.search.withSuffix(_query)}',
            onPressed: () async {
              final q = await showSearchInput(context,
                  title: 'Tìm bài trên YouTube', initial: _query, youtubeSuggestions: true);
              if (q != null) _run(q);
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final q in _quick)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TvChip(label: q, onPressed: () => _run('karaoke $q')),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyHint(_error!)
                    : _hits.isEmpty
                        ? const EmptyHint('Gõ tên bài, app tự thêm chữ "karaoke".\n'
                            'Mẹo: dùng điện thoại quét mã QR để tìm nhanh hơn.')
                        : ListView.builder(
                            key: ValueKey('yt|$_query'),
                            itemCount: _hits.length,
                            itemBuilder: (c, i) => hitTile(c, _hits[i]),
                          ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- new page

class NewSongsPage extends StatefulWidget {
  const NewSongsPage({super.key});

  @override
  State<NewSongsPage> createState() => _NewSongsPageState();
}

class _NewSongsPageState extends State<NewSongsPage> {
  bool _showYoutube = false;
  Future<List<VideoHit>>? _yt;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.catalog, scope.karaoke]),
      builder: (context, _) {
        final songs = scope.catalog.newest(limit: 100);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader('Bài mới',
                trailing: Text(
                  scope.catalog.updatedAt.isEmpty ? '' : 'Cập nhật: ${scope.catalog.updatedAt}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 16),
                )),
            Row(
              children: [
                TvChip(
                  label: 'Trong danh sách',
                  selected: !_showYoutube,
                  onPressed: () => setState(() => _showYoutube = false),
                ),
                const SizedBox(width: 8),
                TvChip(
                  label: 'Mới trên YouTube',
                  selected: _showYoutube,
                  onPressed: () => setState(() {
                    _showYoutube = true;
                    _yt ??= scope.search.search('karaoke beat mới nhất ${DateTime.now().year}');
                  }),
                ),
                const SizedBox(width: 8),
                TvChip(
                  icon: Icons.sync,
                  label: scope.catalog.checking ? 'Đang kiểm tra...' : 'Cập nhật danh sách',
                  onPressed: () async {
                    final n = await scope.catalog.checkForUpdate();
                    scope.karaoke.toast.value = scope.catalog.lastError != null
                        ? 'Không cập nhật được: ${scope.catalog.lastError}'
                        : n > 0
                            ? 'Đã thêm $n bài mới'
                            : 'Danh sách đã mới nhất';
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: !_showYoutube
                  ? ListView.builder(
                      key: const ValueKey('new|catalog'),
                      itemCount: songs.length,
                      itemBuilder: (c, i) => songTile(c, songs[i]),
                    )
                  : FutureBuilder<List<VideoHit>>(
                      future: _yt,
                      builder: (c, snap) {
                        if (snap.hasError) return EmptyHint('Lỗi: ${snap.error}');
                        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                        final hits = snap.data!;
                        return ListView.builder(
                          key: const ValueKey('new|youtube'),
                          itemCount: hits.length,
                          itemBuilder: (c, i) => hitTile(c, hits[i]),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------------- queue page

class QueuePage extends StatelessWidget {
  const QueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final k = AppScope.of(context).karaoke;
    return ListenableBuilder(
      listenable: k,
      builder: (context, _) {
        final cur = k.current;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader('Hàng chờ (${k.queue.length})',
                trailing: k.queue.isEmpty
                    ? null
                    : TvChip(icon: Icons.delete_sweep, label: 'Xoá hết', onPressed: k.clearQueue)),
            if (cur != null)
              TvTile(
                leading: SongLeading(thumbnail: cur.thumbnail, code: cur.code),
                title: '▶ ${cur.title}',
                subtitle: 'Đang hát · ${cur.addedBy}${k.paused ? ' · tạm dừng' : ''}',
                onSelect: () => k.command(PlayerCommand.toggle),
                actions: [
                  TvAction(Icons.replay, 'Hát lại', () => k.command(PlayerCommand.replay)),
                  TvAction(Icons.skip_next, 'Qua bài', k.next),
                ],
              ),
            const SizedBox(height: 6),
            Expanded(
              child: k.queue.isEmpty
                  ? const EmptyHint('Chưa có bài nào trong hàng chờ')
                  : ListView.builder(
                      itemCount: k.queue.length,
                      itemBuilder: (c, i) {
                        final q = k.queue[i];
                        return TvTile(
                          leading: SongLeading(code: '${i + 1}'),
                          title: q.title,
                          subtitle: '${q.artist} · ${q.addedBy}',
                          onSelect: () => k.moveToTop(q.id),
                          actions: [
                            TvAction(Icons.play_arrow, 'Hát ngay', () {
                              k.remove(q.id);
                              k.playNow(q);
                            }),
                            TvAction(Icons.vertical_align_top, 'Lên đầu', () => k.moveToTop(q.id)),
                            TvAction(Icons.delete_outline, 'Xoá', () => k.remove(q.id)),
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ----------------------------------------------------------- favorites page

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  bool _history = false;

  @override
  Widget build(BuildContext context) {
    final k = AppScope.of(context).karaoke;
    return ListenableBuilder(
      listenable: k,
      builder: (context, _) {
        final items = _history ? k.history : k.favorites.values.toList().reversed.toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeader('Của gia đình'),
            Row(children: [
              TvChip(label: 'Yêu thích (${k.favorites.length})', selected: !_history,
                  onPressed: () => setState(() => _history = false)),
              const SizedBox(width: 8),
              TvChip(label: 'Đã hát (${k.history.length})', selected: _history,
                  onPressed: () => setState(() => _history = true)),
            ]),
            const SizedBox(height: 10),
            Expanded(
              child: items.isEmpty
                  ? EmptyHint(_history ? 'Chưa hát bài nào' : 'Bấm ♥ ở một bài để lưu vào đây')
                  : ListView.builder(
                      key: ValueKey('family|$_history'),
                      itemCount: items.length,
                      itemBuilder: (c, i) {
                        final q = items[i];
                        QueueItem copy() => QueueItem(
                            title: q.title, artist: q.artist, videoId: q.videoId, code: q.code);
                        return TvTile(
                          leading: SongLeading(thumbnail: q.code == null ? q.thumbnail : null, code: q.code),
                          title: q.title,
                          subtitle: q.artist,
                          onSelect: () => k.add(copy()),
                          actions: [
                            TvAction(Icons.vertical_align_top, 'Ưu tiên', () => k.add(copy(), priority: true)),
                            TvAction(k.isFavorite(q) ? Icons.favorite : Icons.favorite_border, 'Yêu thích',
                                () => k.toggleFavorite(q),
                                active: k.isFavorite(q)),
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------ settings page

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.settings;
    final updater = scope.updater;
    return ListenableBuilder(
      listenable: Listenable.merge([s, scope.remote, scope.catalog, updater]),
      builder: (context, _) => ListView(
        children: [
          const PageHeader('Điện thoại & Cài đặt'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (scope.remote.url != null)
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(10),
                  child: QrImageView(data: scope.remote.pairUrl!, size: 200),
                ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Chọn bài bằng điện thoại', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(
                      scope.remote.url == null
                          ? 'Server chưa chạy: ${scope.remote.error ?? ''}'
                          : '1. Điện thoại bắt cùng Wi-Fi với TV\n'
                              '2. Quét mã QR bằng camera, hoặc mở trình duyệt vào:\n'
                              '    ${scope.remote.url}\n'
                              '${scope.remote.pin == null ? '' : '    Mã PIN: ${scope.remote.pin} (quét QR thì không cần nhập)\n'}'
                              '3. Tìm bài, bấm "Chọn" là bài vào hàng chờ trên TV',
                      style: const TextStyle(fontSize: 18, height: 1.5),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      TvChip(icon: Icons.refresh, label: 'Dò lại địa chỉ IP', onPressed: scope.remote.refreshUrl),
                      if (s.requirePin)
                        TvChip(icon: Icons.password, label: 'Đổi mã PIN', onPressed: s.newRemotePin),
                      TvChip(
                        icon: s.requirePin ? Icons.lock : Icons.lock_open,
                        label: s.requirePin ? 'Tắt mã PIN' : 'Bật mã PIN',
                        onPressed: () => s.requirePin = !s.requirePin,
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 40),
          TvTile(
            leading: const Icon(Icons.library_music, size: 32),
            title: 'Danh sách bài: ${scope.catalog.songs.length} bài · phiên bản ${scope.catalog.version}',
            subtitle: scope.catalog.checking
                ? 'Đang kiểm tra...'
                : scope.catalog.lastError != null
                    ? 'Lỗi lần trước: ${scope.catalog.lastError}'
                    : 'OK để kiểm tra bài mới ngay (app tự kiểm tra mỗi lần mở và mỗi 6 giờ)',
            onSelect: () async {
              final n = await scope.catalog.checkForUpdate();
              scope.karaoke.toast.value = scope.catalog.lastError != null
                  ? 'Không cập nhật được'
                  : n > 0
                      ? 'Đã thêm $n bài mới'
                      : 'Danh sách đã mới nhất';
            },
          ),
          if (updater.enabled)
            TvTile(
              leading: const Icon(Icons.system_update, size: 32),
              title: updater.hasUpdate
                  ? 'Có bản app mới ${updater.latestVersion} (đang dùng ${updater.currentVersion})'
                  : 'Phiên bản app ${updater.currentVersion}',
              subtitle: switch (updater.stage) {
                UpdateStage.checking => 'Đang kiểm tra...',
                UpdateStage.downloading => 'Đang tải ${(updater.progress * 100).round()}%...',
                UpdateStage.error => 'Lỗi: ${updater.error}',
                _ => updater.hasUpdate
                    ? 'OK để tải và cài bản mới'
                    : 'OK để kiểm tra bản mới (app tự kiểm tra mỗi lần mở và mỗi 6 giờ)',
              },
              onSelect: () async {
                if (updater.hasUpdate || await updater.check()) {
                  if (context.mounted) await showAppUpdateDialog(context);
                } else {
                  scope.karaoke.toast.value =
                      updater.error != null ? 'Không kiểm tra được bản mới' : 'App đã là bản mới nhất';
                }
              },
            ),
          TvTile(
            leading: const Icon(Icons.key, size: 32),
            title: 'YouTube API key (không bắt buộc)',
            subtitle: s.apiKey.isEmpty
                ? 'Đang dùng tìm kiếm không cần key. Thêm key để chỉ hiện video cho phép phát trong app.'
                : 'Đã đặt key (…${s.apiKey.substring(s.apiKey.length > 4 ? s.apiKey.length - 4 : 0)})',
            onSelect: () async {
              final v = await showSearchInput(context, title: 'YouTube Data API v3 key', initial: s.apiKey);
              if (v != null) s.apiKey = v;
            },
          ),
          TvTile(
            leading: const Icon(Icons.text_fields, size: 32),
            title: 'Chữ thêm vào khi tìm YouTube: "${s.searchSuffix}"',
            subtitle: 'Mặc định "karaoke". Có thể đổi thành "karaoke beat", "karaoke tone nữ"...',
            onSelect: () async {
              final v = await showSearchInput(context, title: 'Chữ thêm vào khi tìm', initial: s.searchSuffix);
              if (v != null) s.searchSuffix = v;
            },
          ),
          TvTile(
            leading: const Icon(Icons.cloud_download, size: 32),
            title: 'Nguồn cập nhật danh sách',
            subtitle: s.catalogUrl,
            onSelect: () async {
              final v = await showSearchInput(context, title: 'Link manifest.json', initial: s.catalogUrl);
              if (v != null) s.catalogUrl = v;
            },
          ),
          const SizedBox(height: 16),
          Text(
            'Phím tắt remote: phím số = nhập mã bài · OK khi đang hát = dừng/phát · ▶ (phải) = qua bài · '
            '▲/▼/Menu = mở danh sách · Back = ẩn danh sách',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 15),
          ),
          const SizedBox(height: 12),
          Text(
            'Ứng dụng dùng YouTube API Services. Khi dùng ứng dụng, bạn đồng ý với Điều khoản dịch vụ của YouTube '
            '(youtube.com/t/terms); dữ liệu YouTube do Google xử lý theo policies.google.com/privacy.\n'
            'Chính sách quyền riêng tư: $kPrivacyPolicyUrl',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }
}

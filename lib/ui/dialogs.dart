import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../services/app_updater.dart';
import 'app_scope.dart';
import 'widgets/tv_tile.dart';

/// Text entry for TV: a dialog so the on-screen keyboard only appears when
/// the user asks for it (a TextField in the page would pop the keyboard on
/// every D-pad pass). Shows YouTube suggestions when [youtubeSuggestions].
Future<String?> showSearchInput(
  BuildContext context, {
  required String title,
  String initial = '',
  bool youtubeSuggestions = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _SearchDialog(title: title, initial: initial, suggest: youtubeSuggestions),
  );
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.title, required this.initial, required this.suggest});
  final String title;
  final String initial;
  final bool suggest;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);
  List<String> _suggestions = const [];
  Timer? _debounce;

  void _onChanged(String v) {
    if (!widget.suggest) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final s = await AppScope.of(context).search.suggestions(v);
      if (mounted) setState(() => _suggestions = s.take(8).toList());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1F1733),
      title: Text(widget.title),
      content: SizedBox(
        width: 640,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              style: const TextStyle(fontSize: 22),
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Tên bài hát, ca sĩ... (gõ không dấu cũng được)',
                border: OutlineInputBorder(),
              ),
              onChanged: _onChanged,
              onSubmitted: (v) => Navigator.pop(context, v.trim()),
            ),
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in _suggestions)
                      TvTile(title: s, onSelect: () => Navigator.pop(context, s)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(context, _text.text.trim()), child: const Text('Tìm')),
      ],
    );
  }
}

/// Classic karaoke-shop flow: type the song code with the remote's number
/// keys, see the matched song, OK to queue it.
///
/// [code] is shared with the caller: on a slow TV box digits pressed while
/// the dialog is still opening land on the home screen, which appends them
/// here instead of opening another dialog.
Future<void> showCodeEntry(BuildContext context, {ValueNotifier<String>? code}) {
  final c = code ?? ValueNotifier('');
  return showDialog<void>(context: context, builder: (_) => _CodeDialog(code: c));
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.code});
  final ValueNotifier<String> code;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _self = FocusNode(debugLabel: 'codeDialog');

  String get _code => widget.code.value;
  set _code(String v) => widget.code.value = v;

  @override
  void initState() {
    super.initState();
    widget.code.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    widget.code.removeListener(_rebuild);
    _self.dispose();
    super.dispose();
  }

  void _queue(Song s, {bool priority = false}) {
    AppScope.of(context).karaoke.add(QueueItem.fromSong(s), priority: priority);
    Navigator.pop(context);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final digit = _digitOf(k);
    if (digit != null) {
      _type(digit);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace || k == LogicalKeyboardKey.delete) {
      _backspace();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _type(String d) {
    if (_code.length < 6) _code += d;
  }

  void _backspace() {
    if (_code.isNotEmpty) _code = _code.substring(0, _code.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final song = AppScope.of(context).catalog.byCode(_code);
    // Hardware digit keys bubble up to this Focus from any focused key;
    // the on-screen pad is for touch screens and remotes without numbers.
    return Focus(
      focusNode: _self,
      onKeyEvent: _onKey,
      child: AlertDialog(
        backgroundColor: const Color(0xFF1F1733),
        title: const Text('Nhập mã bài hát'),
        content: SizedBox(
          width: 640,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      child: Text(
                        _code.isEmpty ? '_ _ _ _ _' : _code,
                        style: const TextStyle(
                            fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: 8, color: kAccent),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      song == null
                          ? (_code.length >= 5 ? 'Không có bài mã $_code' : 'Bấm số trên remote\nhoặc trên bàn phím bên cạnh')
                          : '${song.title}\n${song.artist}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              _Keypad(
                onDigit: _type,
                onBackspace: _backspace,
                onOk: () {
                  if (song != null) _queue(song);
                },
                okEnabled: song != null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
          if (song != null)
            OutlinedButton(onPressed: () => _queue(song, priority: true), child: const Text('Ưu tiên (hát tiếp)')),
        ],
      ),
    );
  }
}

/// 3x4 number pad: 1-9, ⌫, 0, ✓. Starts focused on ✓ so a remote with
/// number keys can type digits and press OK straight away.
class _Keypad extends StatelessWidget {
  const _Keypad({required this.onDigit, required this.onBackspace, required this.onOk, required this.okEnabled});
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onOk;
  final bool okEnabled;

  @override
  Widget build(BuildContext context) {
    Widget key(String label, VoidCallback onTap, {bool autofocus = false, Color? color}) => Padding(
          padding: const EdgeInsets.all(3),
          child: SizedBox(
            width: 64,
            height: 48,
            child: FilledButton.tonal(
              autofocus: autofocus,
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: color,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ).copyWith(
                side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused)
                    ? const BorderSide(color: Colors.white, width: 3)
                    : BorderSide.none),
              ),
              onPressed: onTap,
              child: Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            ),
          ),
        );
    return FocusTraversalGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
            Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) key(d, () => onDigit(d))]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            key('⌫', onBackspace),
            key('0', () => onDigit('0')),
            key('✓', onOk, autofocus: true, color: okEnabled ? kAccent : null),
          ]),
        ],
      ),
    );
  }
}

/// "Có bản mới" dialog: downloads the APK with a progress bar, then the
/// system installer takes over.
Future<void> showAppUpdateDialog(BuildContext context) {
  final u = AppScope.of(context).updater;
  return showDialog<void>(
    context: context,
    builder: (c) => ListenableBuilder(
      listenable: u,
      builder: (c, _) {
        final status = switch (u.stage) {
          UpdateStage.downloading => 'Đang tải ${(u.progress * 100).round()}%...',
          UpdateStage.installing => 'Đã tải xong. Chọn "Cài đặt" trên màn hình của Android.',
          UpdateStage.needsPermission => u.error ??
              'Bật "Cho phép từ nguồn này" cho Karaoke Gia Đình, rồi bấm Back và chọn Cập nhật lần nữa.',
          UpdateStage.error => 'Lỗi: ${u.error}',
          _ => null,
        };
        return AlertDialog(
          title: Text('Có phiên bản mới ${u.latestVersion ?? ''}'),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Đang dùng bản ${u.currentVersion}. Hàng chờ, yêu thích và cài đặt được giữ nguyên.',
                    style: const TextStyle(fontSize: 17)),
                if (u.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: SingleChildScrollView(
                      child: Text(u.releaseNotes,
                          style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.75))),
                    ),
                  ),
                ],
                if (u.stage == UpdateStage.downloading) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: u.progress > 0 ? u.progress : null),
                ],
                if (status != null) ...[
                  const SizedBox(height: 12),
                  Text(status, style: const TextStyle(fontSize: 16)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Để sau')),
            FilledButton(
              autofocus: true,
              onPressed: u.busy ? null : u.downloadAndInstall,
              child: Text(u.stage == UpdateStage.error ? 'Thử lại' : 'Cập nhật'),
            ),
          ],
        );
      },
    ),
  );
}

/// Maps remote/keyboard digit keys to "0".."9".
String? _digitOf(LogicalKeyboardKey k) {
  const keys = [
    LogicalKeyboardKey.digit0, LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6, LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  const numpad = [
    LogicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3, LogicalKeyboardKey.numpad4, LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6, LogicalKeyboardKey.numpad7, LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];
  var i = keys.indexOf(k);
  if (i < 0) i = numpad.indexOf(k);
  return i < 0 ? null : '$i';
}

String? digitOf(LogicalKeyboardKey k) => _digitOf(k);

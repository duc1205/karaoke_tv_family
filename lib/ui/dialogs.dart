import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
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
      if (_code.length < 6) _code += digit;
      return KeyEventResult.handled;
    }
    final song = AppScope.of(context).catalog.byCode(_code);
    if (song != null &&
        _self.hasPrimaryFocus && // a focused button handles OK itself
        (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter)) {
      _queue(song);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace || k == LogicalKeyboardKey.delete) {
      if (_code.isNotEmpty) _code = _code.substring(0, _code.length - 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final song = AppScope.of(context).catalog.byCode(_code);
    // autofocus: digit keys must reach _onKey even before any button has
    // focus; they still bubble up here when a button is focused.
    return Focus(
      focusNode: _self,
      autofocus: true,
      onKeyEvent: _onKey,
      child: AlertDialog(
        backgroundColor: const Color(0xFF1F1733),
        title: const Text('Nhập mã bài hát'),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _code.isEmpty ? '_ _ _ _ _' : _code,
                style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: 8, color: kAccent),
              ),
              const SizedBox(height: 12),
              Text(
                song == null
                    ? (_code.length >= 5 ? 'Không có bài mã $_code' : 'Bấm phím số trên remote')
                    : '${song.title} — ${song.artist}\nOK để chọn bài',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
          if (_code.isNotEmpty)
            TextButton(
              onPressed: () => _code = _code.substring(0, _code.length - 1),
              child: const Text('Xoá số'),
            ),
          if (song != null) ...[
            OutlinedButton(onPressed: () => _queue(song, priority: true), child: const Text('Ưu tiên')),
            FilledButton(onPressed: () => _queue(song), child: const Text('Chọn bài')),
          ],
        ],
      ),
    );
  }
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

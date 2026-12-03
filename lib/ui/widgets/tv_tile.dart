import 'package:flutter/material.dart';

const kAccent = Color(0xFFFF4D8D);
const kAccent2 = Color(0xFF7C5CFF);

/// A D-pad friendly row: highlighted border when focused, OK = [onSelect].
/// [actions] are extra focusable buttons reachable with the right arrow.
class TvTile extends StatefulWidget {
  const TvTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.onSelect,
    this.actions = const [],
    this.autofocus = false,
    this.focusNode,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final VoidCallback? onSelect;
  final List<TvAction> actions;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<TvTile> createState() => _TvTileState();
}

class _TvTileState extends State<TvTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              decoration: BoxDecoration(
                color: _focused ? Colors.white.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _focused ? kAccent : Colors.transparent, width: 2),
              ),
              child: InkWell(
                autofocus: widget.autofocus,
                focusNode: widget.focusNode,
                borderRadius: BorderRadius.circular(10),
                focusColor: Colors.transparent,
                onFocusChange: (f) => setState(() => _focused = f),
                onTap: widget.onSelect,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 14)],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                            ),
                            if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                              Text(
                                widget.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.6)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          for (final a in widget.actions) ...[const SizedBox(width: 6), _ActionButton(action: a)],
        ],
      ),
    );
  }
}

class TvAction {
  const TvAction(this.icon, this.tooltip, this.onPressed, {this.active = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({required this.action});
  final TvAction action;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.action;
    return Tooltip(
      message: a.tooltip,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: _focused ? kAccent : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          focusColor: Colors.transparent,
          onFocusChange: (f) => setState(() => _focused = f),
          onTap: a.onPressed,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(a.icon, color: a.active && !_focused ? kAccent : Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}

/// Focusable pill button used for genres, quick searches and nav.
class TvChip extends StatefulWidget {
  const TvChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.icon,
    this.autofocus = false,
    this.focusNode,
    this.expand = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool selected;
  final IconData? icon;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool expand;

  @override
  State<TvChip> createState() => _TvChipState();
}

class _TvChipState extends State<TvChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final bg = _focused
        ? kAccent
        : widget.selected
            ? kAccent2
            : Colors.white.withValues(alpha: 0.07);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
      child: InkWell(
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        borderRadius: BorderRadius.circular(22),
        focusColor: Colors.transparent,
        onFocusChange: (f) => setState(() => _focused = f),
        onTap: widget.onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
              if (widget.expand)
                Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 16), overflow: TextOverflow.ellipsis))
              else
                Text(widget.label, style: const TextStyle(fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Code (catalog) or thumbnail (YouTube) shown at the start of a row.
class SongLeading extends StatelessWidget {
  const SongLeading({super.key, this.code, this.thumbnail});
  final String? code;
  final String? thumbnail;

  @override
  Widget build(BuildContext context) {
    if (thumbnail != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          thumbnail!,
          width: 96,
          height: 54,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(width: 96, height: 54, color: Colors.black26),
        ),
      );
    }
    return SizedBox(
      width: 72,
      child: Text(
        code ?? '',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: kAccent,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

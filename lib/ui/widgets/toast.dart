import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// How long a toast stays up before it goes away by itself.
const toastDuration = Duration(seconds: 5);

/// How long the slide in (and the slide out) takes.
const toastSlideDuration = Duration(milliseconds: 280);

/// Shows a floating toast above the bottom dock. It slides up into view,
/// then slides back down and is gone after [toastDuration], even when it
/// has an action such as Undo. A new toast replaces the current one.
void showToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  double bottom = 92,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    duration: toastDuration,
    // Snack bars with an action stay up until tapped unless told otherwise.
    persist: false,
    // The SnackBar is only an invisible frame; the visible card inside it
    // slides, so nothing clips it while it moves.
    backgroundColor: Colors.transparent,
    elevation: 0,
    padding: EdgeInsets.zero,
    clipBehavior: Clip.none,
    shape: const RoundedRectangleBorder(),
    margin: EdgeInsets.fromLTRB(16, 0, 16, bottom),
    content: _SlidingToast(
      message: message,
      actionLabel: actionLabel,
      onAction: onAction == null
          ? null
          : () {
              messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.action);
              onAction();
            },
    ),
  ));
}

class _SlidingToast extends StatefulWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SlidingToast({required this.message, this.actionLabel, this.onAction});

  @override
  State<_SlidingToast> createState() => _SlidingToastState();
}

class _SlidingToastState extends State<_SlidingToast> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: toastSlideDuration)..forward();
  late final Animation<Offset> _offset = Tween(begin: const Offset(0, 1.6), end: Offset.zero)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic));
  Timer? _leave;

  @override
  void initState() {
    super.initState();
    // Start sliding out just before the SnackBar's 5 seconds are up.
    _leave = Timer(toastDuration - toastSlideDuration, () {
      if (mounted) _controller.reverse();
    });
  }

  @override
  void dispose() {
    _leave?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = theme.snackBarTheme;
    return SlideTransition(
      position: _offset,
      child: FadeTransition(
        opacity: _controller,
        child: Material(
          color: t.backgroundColor,
          elevation: t.elevation ?? 4,
          shape: t.shape ?? RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, widget.actionLabel == null ? 14 : 4, 6, widget.actionLabel == null ? 14 : 4),
            child: Row(children: [
              Expanded(child: Text(widget.message, style: t.contentTextStyle)),
              if (widget.actionLabel != null)
                TextButton(
                  onPressed: widget.onAction,
                  style: TextButton.styleFrom(foregroundColor: t.actionTextColor ?? theme.colorScheme.primary),
                  child: Text(widget.actionLabel!, style: const TextStyle(fontWeight: FontWeight.w700)),
                )
              else
                const SizedBox(width: 12),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A restrained send affordance shared by DM, comments and Live Studio chat.
class QuietSendButton extends StatefulWidget {
  const QuietSendButton({
    required this.onPressed,
    this.busy = false,
    this.tooltip = 'Send',
    this.icon = Icons.send_outlined,
    super.key,
  });

  final VoidCallback onPressed;
  final bool busy;
  final String tooltip;
  final IconData icon;

  @override
  State<QuietSendButton> createState() => _QuietSendButtonState();
}

class _QuietSendButtonState extends State<QuietSendButton> {
  bool _highlighted = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = _highlighted ? .085 : .035;

    return Semantics(
      button: true,
      enabled: !widget.busy,
      label: widget.tooltip,
      child: SizedBox(
        width: 46,
        height: 46,
        child: Material(
          color: colors.onSurface.withValues(alpha: tint),
          shape: CircleBorder(
            side: BorderSide(
              color: colors.onSurface.withValues(alpha: .82),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onHighlightChanged: (value) {
              if (mounted) setState(() => _highlighted = value);
            },
            onTap: widget.busy
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    widget.onPressed();
                  },
            child: Center(
              child: widget.busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onSurface,
                      ),
                    )
                  : Icon(
                      widget.icon,
                      size: 21,
                      weight: 650,
                      color: colors.onSurface,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

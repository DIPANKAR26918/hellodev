import 'package:flutter/material.dart';

import 'app_responsive.dart';

/// Uses a centered, width-constrained dialog on desktop web and a native
/// bottom sheet on mobile. The same feature widget is reused in both modes.
abstract final class AppAdaptiveModal {
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool isScrollControlled = false,
    bool useSafeArea = false,
    bool showDragHandle = false,
    bool isDismissible = true,
    bool enableDrag = true,
    bool useRootNavigator = false,
    Color? backgroundColor,
    Color? barrierColor,
    double desktopMaxWidth = 680,
    BoxConstraints? constraints,
  }) {
    if (AppResponsive.isDesktopWeb(context)) {
      final viewport = MediaQuery.sizeOf(context);
      final maxHeight = (viewport.height - 72).clamp(420.0, 900.0).toDouble();

      return showDialog<T>(
        context: context,
        useRootNavigator: useRootNavigator,
        barrierDismissible: isDismissible,
        barrierColor: barrierColor,
        builder: (dialogContext) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 32,
            vertical: 28,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: desktopMaxWidth,
              maxHeight: maxHeight,
            ),
            child: SizedBox(
              width: desktopMaxWidth,
              child: Material(
                color: backgroundColor ??
                    Theme.of(dialogContext).colorScheme.surface,
                child: builder(dialogContext),
              ),
            ),
          ),
        ),
      );
    }

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      useRootNavigator: useRootNavigator,
      backgroundColor: backgroundColor,
      barrierColor: barrierColor,
      constraints: constraints,
      builder: builder,
    );
  }
}

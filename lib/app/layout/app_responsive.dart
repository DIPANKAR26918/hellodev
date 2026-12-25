import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Shared viewport rules for layouts that need to behave like a browser app,
/// while keeping phone and native tablet layouts independent.
abstract final class AppResponsive {
  static const desktopWebBreakpoint = 1160.0;
  static const wideWebBreakpoint = 900.0;
  static const tabletBreakpoint = 840.0;

  static double width(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static double height(BuildContext context) =>
      MediaQuery.sizeOf(context).height;

  static bool isDesktopWeb(BuildContext context) =>
      kIsWeb && width(context) >= desktopWebBreakpoint;

  static bool isWideWeb(BuildContext context) =>
      kIsWeb && width(context) >= wideWebBreakpoint;

  static bool isTabletWeb(BuildContext context) =>
      kIsWeb &&
      width(context) >= 700 &&
      width(context) < desktopWebBreakpoint;

  static double contentWidth(
    BuildContext context, {
    double mobile = 720,
    double desktop = 1120,
  }) => isDesktopWeb(context) ? desktop : mobile;

  static EdgeInsets pagePadding(
    BuildContext context, {
    double mobile = 16,
    double desktop = 28,
  }) {
    final horizontal = isDesktopWeb(context) ? desktop : mobile;
    return EdgeInsets.symmetric(horizontal: horizontal);
  }

  static int gridColumns(
    BuildContext context, {
    int mobile = 1,
    int tablet = 2,
    int desktop = 3,
  }) {
    if (!kIsWeb) return mobile;
    final viewportWidth = width(context);
    if (viewportWidth >= 1440) return desktop;
    if (viewportWidth >= 820) return tablet;
    return mobile;
  }
}

/// A predictable content frame for pages whose data should not stretch across
/// an entire desktop monitor.
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent({
    required this.child,
    this.mobileMaxWidth = 760,
    this.desktopMaxWidth = 1120,
    this.alignment = Alignment.topCenter,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final double mobileMaxWidth;
  final double desktopMaxWidth;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppResponsive.isDesktopWeb(context)
                ? desktopMaxWidth
                : mobileMaxWidth,
          ),
          child: child,
        ),
      ),
    );
  }
}

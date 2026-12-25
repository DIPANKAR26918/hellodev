import 'package:flutter/material.dart';

import '../../app/layout/app_responsive.dart';

class CenteredFormPage extends StatelessWidget {
  const CenteredFormPage({
    required this.title,
    required this.description,
    required this.child,
    this.footer,
    super.key,
  });

  final String title;
  final String description;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final desktopWeb = AppResponsive.isDesktopWeb(context);

    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Image.asset(
                'assets/icons/hellodev-mark.webp',
                width: 36,
                height: 36,
                filterQuality: FilterQuality.medium,
              ),
              const SizedBox(width: 10),
              Text(
                'HelloDev',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                ),
              ),
              const Spacer(),
              if (!desktopWeb)
                Text(
                  'BUILD · SHARE · GROW',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.75,
                    fontSize: 9,
                  ),
                ),
            ],
          ),
          SizedBox(height: desktopWeb ? 44 : 58),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 34,
              height: 3,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'A COMMUNITY FOR BUILDERS',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 13),
          Text(
            title,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -1.0,
              height: 1.06,
            ),
          ),
          const SizedBox(height: 11),
          Text(
            description,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 30),
          child,
          if (footer != null) ...[
            const SizedBox(height: 26),
            Center(child: footer!),
          ],
          const SizedBox(height: 34),
          Center(
            child: Text(
              'Good things are built together.',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant.withValues(alpha: 0.78),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: desktopWeb
            ? Row(
                children: [
                  const Expanded(
                    flex: 6,
                    child: _AuthBrandPanel(
                      title: 'Build something\nworth sharing.',
                    ),
                  ),
                  Expanded(
                    flex: 5,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 48,
                        vertical: 36,
                      ),
                      child: Center(child: form),
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: width < 380 ? 22 : 28,
                  vertical: 28,
                ),
                child: Center(child: form),
              ),
      ),
    );
  }
}

class _AuthBrandPanel extends StatelessWidget {
  const _AuthBrandPanel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Image.asset(
                    'assets/icons/hellodev-mark.webp',
                    width: 44,
                    height: 44,
                    filterQuality: FilterQuality.medium,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'HelloDev',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 72),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  height: 1.04,
                  letterSpacing: -1.8,
                ),
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 470),
                child: Text(
                  'A home for your projects, ideas and the people '
                  'who help you bring them to life.',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 42),
              const Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _AuthValue(icon: Icons.code_rounded, label: 'Build in public'),
                  _AuthValue(icon: Icons.groups_2_outlined, label: 'Find collaborators'),
                  _AuthValue(icon: Icons.rocket_launch_outlined, label: 'Ship together'),
                ],
              ),
              const SizedBox(height: 76),
              Text(
                'BUILD · SHARE · GROW',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthValue extends StatelessWidget {
  const _AuthValue({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: colors.primary),
            const SizedBox(width: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FormSubmitButton extends StatelessWidget {
  const FormSubmitButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }
}

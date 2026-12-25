import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../application/build_providers.dart';
import '../domain/build_models.dart';
import 'project_detail_screen.dart';

/// A quiet home-screen entry point that keeps the developer's current build
/// visible without adding another dashboard or a second feed.
class BuildPulseStrip extends ConsumerWidget {
  const BuildPulseStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(myBuilderProjectsProvider);

    return projects.when(
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) => const SizedBox.shrink(),
      data: (items) {
        BuilderProject? currentProject;
        for (final project in items) {
          if (project.status != 'completed') {
            currentProject = project;
            break;
          }
        }

        final colors = Theme.of(context).colorScheme;
        final hasProject = currentProject != null;
        final title = hasProject ? currentProject.title : 'Start your first build';
        final subtitle = hasProject
            ? 'Continue your build journal'
            : 'Turn an idea into work others can follow';

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Material(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                final project = currentProject;
                if (project == null) {
                  context.go(AppRoutes.explore);
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProjectDetailScreen(projectId: project.id),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 14, 12),
                child: Row(
                  children: [
                    Container(
                      width: 39,
                      height: 39,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        hasProject
                            ? Icons.terminal_rounded
                            : Icons.add_rounded,
                        size: 21,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasProject ? 'YOUR CURRENT BUILD' : 'BUILD IN PUBLIC',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.75,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 19,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

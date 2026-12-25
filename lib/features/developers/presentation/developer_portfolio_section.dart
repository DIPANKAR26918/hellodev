import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/layout/app_adaptive_modal.dart';
import '../application/developer_tools_providers.dart';
import '../domain/developer_tools_models.dart';

class DeveloperPortfolioSection extends ConsumerWidget {
  const DeveloperPortfolioSection({
    required this.userId,
    required this.isOwner,
    super.key,
  });

  final String userId;
  final bool isOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(developerPortfolioProvider(userId));
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 17, 18, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Selected work',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (isOwner)
                TextButton.icon(
                  onPressed: () => AppAdaptiveModal.show<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => const _PortfolioItemSheet(),
                  ).then((_) => ref.invalidate(developerPortfolioProvider(userId))),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Add work'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Selected projects, open-source contributions and shipped work.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 9),
          items.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (error, stackTrace) => Row(
              children: [
                Expanded(
                  child: Text(
                    'Portfolio could not load.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(developerPortfolioProvider(userId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
            data: (entries) {
              if (entries.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    isOwner
                        ? 'Add your best work here so collaborators can understand what you build.'
                        : 'No portfolio items have been added yet.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                );
              }
              return AppResponsive.isDesktopWeb(context)
                  ? Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final item in entries)
                          SizedBox(
                            width: 500,
                            child: _PortfolioItemTile(
                              item: item,
                              canDelete: isOwner,
                              onDelete: () async {
                                final repository = ref.read(
                                  developerToolsRepositoryProvider,
                                );
                                if (repository == null) return;
                                try {
                                  await repository.removePortfolioItem(item.id);
                                  ref.invalidate(
                                    developerPortfolioProvider(userId),
                                  );
                                } catch (_) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not remove this portfolio item.',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                      ],
                    )
                  : Column(
                      children: [
                        for (final item in entries)
                          _PortfolioItemTile(
                            item: item,
                            canDelete: isOwner,
                            onDelete: () async {
                              final repository = ref.read(
                                developerToolsRepositoryProvider,
                              );
                              if (repository == null) return;
                              try {
                                await repository.removePortfolioItem(item.id);
                                ref.invalidate(
                                  developerPortfolioProvider(userId),
                                );
                              } catch (_) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not remove this portfolio item.',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }
}

class _PortfolioItemTile extends StatelessWidget {
  const _PortfolioItemTile({
    required this.item,
    required this.canDelete,
    required this.onDelete,
  });

  final DeveloperPortfolioItem item;
  final bool canDelete;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(13, 11, 8, 11),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (item.isFeatured)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.star_rounded, color: colors.primary, size: 17),
                ),
              if (canDelete)
                IconButton(
                  tooltip: 'Remove portfolio item',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline_rounded, color: colors.onSurfaceVariant, size: 18),
                ),
            ],
          ),
          if (item.summary.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              item.summary,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
          if (item.techStack.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                for (final tag in item.techStack.take(6))
                  Chip(
                    label: Text(tag),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    labelStyle: Theme.of(context).textTheme.labelSmall,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            children: [
              if (item.repositoryUrl != null)
                _PortfolioLink(
                  label: 'Repository',
                  icon: Icons.code_rounded,
                  url: item.repositoryUrl!,
                ),
              if (item.demoUrl != null)
                _PortfolioLink(
                  label: 'Live demo',
                  icon: Icons.open_in_new_rounded,
                  url: item.demoUrl!,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PortfolioLink extends StatelessWidget {
  const _PortfolioLink({
    required this.label,
    required this.icon,
    required this.url,
  });

  final String label;
  final IconData icon;
  final String url;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () async {
        final uri = Uri.tryParse(url);
        if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      icon: Icon(icon, size: 15),
      label: Text(label),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 5),
      ),
    );
  }
}

class _PortfolioItemSheet extends ConsumerStatefulWidget {
  const _PortfolioItemSheet();

  @override
  ConsumerState<_PortfolioItemSheet> createState() => _PortfolioItemSheetState();
}

class _PortfolioItemSheetState extends ConsumerState<_PortfolioItemSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _repository = TextEditingController();
  final _demo = TextEditingController();
  final _stack = TextEditingController();
  String _category = 'project';
  bool _featured = false;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _repository.dispose();
    _demo.dispose();
    _stack.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repository = ref.read(developerToolsRepositoryProvider);
    if (repository == null) return;
    setState(() => _saving = true);
    try {
      await repository.addPortfolioItem(
        title: _title.text,
        summary: _summary.text,
        category: _category,
        repositoryUrl: _repository.text,
        demoUrl: _demo.text,
        techStack: _stack.text.split(',').map((value) => value.trim())
            .where((value) => value.isNotEmpty).toSet().take(12).toList(),
        isFeatured: _featured,
      );
      ref.invalidate(developerPortfolioProvider(repository.currentUserId ?? ''));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error is ArgumentError ? error.message.toString() : 'Could not save this work item.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _httpsValidator(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return 'Enter a valid HTTPS URL.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset + 22),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add portfolio work', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Project or contribution title'),
                validator: (value) => (value?.trim().length ?? 0) < 3 ? 'Add at least 3 characters.' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _summary,
                maxLength: 1200,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'What did you build?', alignLabelWithHint: true),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Work type'),
                items: const [
                  DropdownMenuItem(value: 'project', child: Text('Project')),
                  DropdownMenuItem(value: 'open_source', child: Text('Open source')),
                  DropdownMenuItem(value: 'case_study', child: Text('Case study')),
                  DropdownMenuItem(value: 'learning', child: Text('Learning')),
                ],
                onChanged: _saving ? null : (value) => setState(() => _category = value ?? 'project'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _repository,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Repository URL', hintText: 'https://github.com/...'),
                validator: _httpsValidator,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _demo,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Live demo URL', hintText: 'https://...'),
                validator: _httpsValidator,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _stack,
                decoration: const InputDecoration(labelText: 'Technologies', hintText: 'Flutter, Dart, Supabase'),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _featured,
                onChanged: _saving ? null : (value) => setState(() => _featured = value),
                title: const Text('Feature this work'),
                subtitle: const Text('Featured items appear first in your portfolio.'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Save portfolio item'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

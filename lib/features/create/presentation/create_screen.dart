import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../posts/application/posts_providers.dart';
import '../../posts/domain/developer_post.dart';
import '../../posts/domain/post_validators.dart';

class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key});

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends ConsumerState<CreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _repositoryController = TextEditingController();
  final _projectController = TextEditingController();
  final _techStackController = TextEditingController();

  DeveloperPostType _type = DeveloperPostType.buildLog;
  bool _isPublishing = false;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _repositoryController.dispose();
    _projectController.dispose();
    _techStackController.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final repository = ref.read(postsRepositoryProvider);
    if (repository == null) {
      _showMessage('An active HelloDev session is required to publish.');
      return;
    }

    setState(() => _isPublishing = true);
    try {
      await repository.createPost(
        type: _type,
        title: _titleController.text,
        body: _bodyController.text,
        repositoryUrl: _repositoryController.text,
        projectUrl: _projectController.text,
        techStack: normalizeTechStack(_techStackController.text),
      );

      ref.invalidate(postsFeedProvider);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your post is live in the community.')),
      );
      context.go(AppRoutes.feed);
    } catch (error) {
      if (mounted) _showMessage('Could not publish the post: $error');
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final repositoryAvailable = ref.watch(postsRepositoryProvider) != null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 25, 20, 38),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.edit_note_rounded,
                        color: colors.onPrimaryContainer,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CREATE SOMETHING',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.05,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Start a conversation',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _isPublishing
                          ? null
                          : () => context.go(AppRoutes.feed),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Padding(
                  padding: const EdgeInsets.only(left: 56, right: 12),
                  child: Text(
                    'Share what you are making, learning or figuring out. A little context helps the right people join in.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                ),
                const SizedBox(height: 27),
                _SectionHeading(
                  title: 'Choose your format',
                  subtitle: 'What kind of update are you sharing?',
                ),
                const SizedBox(height: 13),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    for (final type in DeveloperPostType.values)
                      _PostFormatTile(
                        type: type,
                        selected: _type == type,
                        onTap: _isPublishing
                            ? null
                            : () => setState(() => _type = type),
                      ),
                  ],
                ),
                const SizedBox(height: 23),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 19, 18, 18),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border.all(color: colors.outlineVariant),
                    borderRadius: BorderRadius.circular(19),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeading(
                        title: 'Your update',
                        subtitle: 'Make it clear, specific and yours.',
                      ),
                      const SizedBox(height: 17),
                      TextFormField(
                        controller: _titleController,
                        textCapitalization: TextCapitalization.sentences,
                        maxLength: 120,
                        decoration: InputDecoration(
                          labelText:
                              _type == DeveloperPostType.projectShowcase
                              ? 'Project name or headline'
                              : 'Headline (optional)',
                          hintText:
                              _type == DeveloperPostType.projectShowcase
                              ? 'What did you build?'
                              : 'Give your update a useful headline',
                        ),
                        validator: (value) => validatePostTitle(
                          value,
                          required:
                              _type == DeveloperPostType.projectShowcase,
                        ),
                      ),
                      const SizedBox(height: 13),
                      TextFormField(
                        controller: _bodyController,
                        minLines: 7,
                        maxLines: 12,
                        maxLength: 3000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          alignLabelWithHint: true,
                          labelText: 'Your story',
                          hintText:
                              'What are you working on? What did you try? What worked, what did not, and what would you like feedback on?',
                        ),
                        validator: validatePostBody,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest.withValues(
                            alpha: 0.4,
                          ),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.8),
                          ),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Theme(
                          data: theme.copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 13,
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              13,
                              0,
                              13,
                              15,
                            ),
                            leading: Icon(
                              Icons.link_rounded,
                              color: colors.primary,
                            ),
                            title: Text(
                              'Add project details',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            subtitle: Text(
                              'Repository, demo and technologies',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            children: [
                              TextFormField(
                                controller: _repositoryController,
                                keyboardType: TextInputType.url,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Repository URL',
                                  hintText: 'https://github.com/you/project',
                                  prefixIcon: Icon(Icons.code_rounded),
                                ),
                                validator: validatePostUrl,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _projectController,
                                keyboardType: TextInputType.url,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Live project URL',
                                  hintText: 'https://your-project.com',
                                  prefixIcon: Icon(Icons.open_in_new_rounded),
                                ),
                                validator: validatePostUrl,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _techStackController,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Tech stack',
                                  hintText: 'Flutter, Dart, Supabase',
                                  prefixIcon: Icon(Icons.layers_outlined),
                                  helperText:
                                      'Separate technologies with commas. Up to 8.',
                                ),
                                validator: validateTechStack,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!repositoryAvailable) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: colors.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Connect an authenticated HelloDev account before publishing.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Icon(
                            Icons.public_rounded,
                            size: 17,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'This update will be shared on the public community feed.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isPublishing || !repositoryAvailable
                              ? null
                              : _publish,
                          icon: _isPublishing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, size: 18),
                          label: Text(
                            _isPublishing
                                ? 'Publishing…'
                                : 'Publish to community',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 17),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.tips_and_updates_outlined,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'Useful posts create better conversations.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PostFormatTile extends StatelessWidget {
  const _PostFormatTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final DeveloperPostType type;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SizedBox(
      width: 170,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            constraints: const BoxConstraints(minHeight: 87),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _postTypeIcon(type),
                  size: 19,
                  color: selected
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(height: 9),
                Text(
                  type.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

IconData _postTypeIcon(DeveloperPostType type) {
  return switch (type) {
    DeveloperPostType.buildLog => Icons.terminal_rounded,
    DeveloperPostType.projectShowcase => Icons.rocket_launch_outlined,
    DeveloperPostType.technicalDiscussion => Icons.forum_outlined,
    DeveloperPostType.collaborationRequest => Icons.handshake_outlined,
  };
}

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
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back to community',
                      onPressed: () => context.go(AppRoutes.feed),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CREATE',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Start a conversation',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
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
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 54, right: 12),
                  child: Text(
                    'Share what you are making, learning or figuring out. Good posts give other developers enough context to join in.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  'Choose a post format',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 11),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in DeveloperPostType.values)
                      ChoiceChip(
                        avatar: Icon(_postTypeIcon(type), size: 17),
                        label: Text(type.label),
                        selected: _type == type,
                        onSelected: _isPublishing
                            ? null
                            : (_) => setState(() => _type = type),
                        showCheckmark: false,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 7,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                const _SectionLabel(
                  title: 'Your update',
                  subtitle: 'Be clear. Be specific. Be yourself.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 120,
                  decoration: InputDecoration(
                    labelText: _type == DeveloperPostType.projectShowcase
                        ? 'Project name or headline'
                        : 'Headline (optional)',
                    hintText: _type == DeveloperPostType.projectShowcase
                        ? 'What did you build?'
                        : 'Give your update a useful headline',
                    helperText: _type == DeveloperPostType.projectShowcase
                        ? 'A project showcase needs a headline.'
                        : null,
                  ),
                  validator: (value) => validatePostTitle(
                    value,
                    required: _type == DeveloperPostType.projectShowcase,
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
                    labelText: 'What would you like to share?',
                    hintText:
                        'Give the background, explain what you tried, share what worked (or did not), and tell people what kind of feedback would help…',
                  ),
                  validator: validatePostBody,
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.outlineVariant),
                    borderRadius: BorderRadius.circular(14),
                    color: colors.surface,
                  ),
                  child: Theme(
                    data: theme.copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      leading: Icon(
                        Icons.add_link_rounded,
                        color: colors.primary,
                      ),
                      title: Text(
                        'Add project details',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'Repository, live demo and technologies',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                  const SizedBox(height: 18),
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
                const SizedBox(height: 22),
                Row(
                  children: [
                    Icon(
                      Icons.public_rounded,
                      size: 17,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'This will be shared on the public community feed.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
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
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      _isPublishing ? 'Publishing…' : 'Publish to community',
                    ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, required this.subtitle});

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
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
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

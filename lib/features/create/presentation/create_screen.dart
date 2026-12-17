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
        const SnackBar(content: Text('Your post is live.')),
      );
      context.go(AppRoutes.feed);
    } catch (error) {
      if (mounted) {
        _showMessage('Could not publish the post: $error');
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
          constraints: const BoxConstraints(maxWidth: 760),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 36),
              children: [
                Text(
                  'CREATE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Share what you’re building.',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'A useful update beats a loud status. Give other developers enough context to learn, respond, or collaborate.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'What are you sharing?',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in DeveloperPostType.values)
                      ChoiceChip(
                        label: Text(type.label),
                        selected: _type == type,
                        onSelected: _isPublishing
                            ? null
                            : (_) => setState(() => _type = type),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                TextFormField(
                  controller: _titleController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'Give this update a clear headline',
                    helperText: 'Optional, except for project showcases.',
                  ),
                  validator: (value) => validatePostTitle(
                    value,
                    required: _type == DeveloperPostType.projectShowcase,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bodyController,
                  minLines: 5,
                  maxLines: 9,
                  maxLength: 3000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    alignLabelWithHint: true,
                    labelText: 'What did you build, learn, or need help with?',
                    hintText:
                        'Share the context, decisions, progress, or specific question…',
                  ),
                  validator: validatePostBody,
                ),
                const SizedBox(height: 20),
                Text(
                  'Links',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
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
                const SizedBox(height: 20),
                Text(
                  'Tech stack',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _techStackController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Technologies, separated by commas',
                    hintText: 'Flutter, Dart, Supabase',
                    prefixIcon: Icon(Icons.layers_outlined),
                    helperText: 'Up to 8 unique technologies.',
                  ),
                  validator: validateTechStack,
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
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _isPublishing || !repositoryAvailable
                      ? null
                      : _publish,
                  icon: _isPublishing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.publish_rounded),
                  label: Text(_isPublishing ? 'Publishing…' : 'Publish post'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

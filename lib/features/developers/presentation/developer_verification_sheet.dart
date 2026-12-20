import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/developer_tools_providers.dart';

class DeveloperVerificationRequestSheet extends ConsumerStatefulWidget {
  const DeveloperVerificationRequestSheet({super.key});

  @override
  ConsumerState<DeveloperVerificationRequestSheet> createState() =>
      _DeveloperVerificationRequestSheetState();
}

class _DeveloperVerificationRequestSheetState
    extends ConsumerState<DeveloperVerificationRequestSheet> {
  final _evidence = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _evidence.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final repository = ref.read(developerToolsRepositoryProvider);
    if (repository == null || _saving) return;
    setState(() => _saving = true);
    try {
      await repository.submitVerificationRequest(
        evidenceUrl: _evidence.text,
        notes: _notes.text,
      );
      ref.invalidate(myDeveloperVerificationRequestProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Verification request submitted for review.')),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      final message = error is ArgumentError
          ? error.message.toString()
          : error is PostgrestException && error.code == '23505'
              ? 'You already have a request under review.'
              : 'Could not submit your verification request.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = ref.watch(myDeveloperVerificationRequestProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Developer verification',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Submit evidence that connects your profile to real work. A HelloDev reviewer must approve the request; submitting it never grants a badge automatically.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45),
            ),
            const SizedBox(height: 14),
            request.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => const Text('Could not load your request status.'),
              data: (value) {
                if (value == null) return const SizedBox.shrink();
                final label = switch (value.status) {
                  'pending' => 'Your request is under review.',
                  'approved' => 'Your request was approved.',
                  'rejected' => 'Your previous request was declined. You can submit updated evidence.',
                  _ => 'Latest request: ${value.status}.',
                };
                return Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.fact_check_outlined),
                      const SizedBox(width: 9),
                      Expanded(child: Text(label)),
                    ],
                  ),
                );
              },
            ),
            TextField(
              controller: _evidence,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Evidence URL',
                hintText: 'https://github.com/your-work',
                helperText: 'Use a public HTTPS link to a repository, portfolio or professional work.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              maxLength: 1200,
              decoration: const InputDecoration(
                labelText: 'Additional context',
                hintText: 'Explain what the evidence demonstrates.',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Submit for review'),
            ),
          ],
        ),
      ),
    );
  }
}

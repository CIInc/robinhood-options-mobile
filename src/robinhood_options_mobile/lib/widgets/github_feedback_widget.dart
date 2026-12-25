import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/github_feedback_service.dart';
import 'package:url_launcher/url_launcher.dart';

/// In-app form for submitting Bug Reports or Feature Requests to GitHub
/// (`CIInc/robinhood-options-mobile`) via the `submitGitHubIssue` Cloud
/// Function, with graceful fallback to a pre-filled GitHub issue URL.
class GithubFeedbackWidget extends StatefulWidget {
  final FeedbackType initialType;
  final GitHubFeedbackService? feedbackService;
  final FeedbackDiagnosticMetadata? initialMetadata;

  const GithubFeedbackWidget({
    super.key,
    this.initialType = FeedbackType.bug,
    this.feedbackService,
    this.initialMetadata,
  });

  @override
  State<GithubFeedbackWidget> createState() => _GithubFeedbackWidgetState();
}

class _GithubFeedbackWidgetState extends State<GithubFeedbackWidget> {
  final _formKey = GlobalKey<FormState>();
  late final GitHubFeedbackService _service;
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  late FeedbackType _selectedType;
  bool _includeMetadata = false;
  bool _isLoadingMetadata = false;
  bool _isSubmitting = false;
  bool _isOpeningExternal = false;

  FeedbackDiagnosticMetadata? _metadata;
  GitHubFeedbackResult? _submittedResult;
  GitHubFeedbackException? _lastError;

  @override
  void initState() {
    super.initState();
    _service = widget.feedbackService ?? const GitHubFeedbackService();
    _selectedType = widget.initialType;
    _metadata = widget.initialMetadata;
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _ensureMetadataLoaded() async {
    if (_metadata != null || _isLoadingMetadata) return;
    setState(() {
      _isLoadingMetadata = true;
    });
    final brightness = Theme.of(context).brightness;
    final themeMode = brightness == Brightness.dark ? 'dark' : 'light';
    final locale =
        Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? 'en';
    try {
      final collected = await _service.collectMetadata(
        themeMode: themeMode,
        locale: locale,
      );
      if (!mounted) return;
      setState(() {
        _metadata = collected;
        _isLoadingMetadata = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingMetadata = false;
      });
    }
  }

  Future<void> _onToggleMetadata(bool value) async {
    setState(() {
      _includeMetadata = value;
    });
    if (value) {
      await _ensureMetadataLoaded();
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _lastError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_includeMetadata && _metadata == null) {
      await _ensureMetadataLoaded();
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final result = await _service.submitIssue(
        type: _selectedType,
        title: _titleController.text,
        description: _descriptionController.text,
        includeMetadata: _includeMetadata,
        metadata: _metadata,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submittedResult = result;
      });
    } on GitHubFeedbackException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _lastError = e;
      });
    }
  }

  Future<void> _openDirectlyInGitHub() async {
    FocusScope.of(context).unfocus();
    if (_includeMetadata && _metadata == null) {
      await _ensureMetadataLoaded();
    }
    setState(() {
      _isOpeningExternal = true;
    });
    try {
      final launched = await _service.openInGitHub(
        type: _selectedType,
        title: _titleController.text,
        description: _descriptionController.text,
        includeMetadata: _includeMetadata,
        metadata: _metadata,
      );
      if (!mounted) return;
      if (!launched) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open GitHub in your browser.'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open GitHub in your browser.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningExternal = false;
        });
      }
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open issue link.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open issue link.')),
      );
    }
  }

  void _resetForm() {
    setState(() {
      _submittedResult = null;
      _lastError = null;
      _titleController.clear();
      _descriptionController.clear();
      _includeMetadata = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Feedback & Support'),
      ),
      body: SafeArea(
        child: _submittedResult != null
            ? _buildSuccessView(theme, _submittedResult!)
            : _buildFormView(theme),
      ),
    );
  }

  Widget _buildSuccessView(ThemeData theme, GitHubFeedbackResult result) {
    final colorScheme = theme.colorScheme;
    final issueLabel =
        result.issueNumber != null ? '#${result.issueNumber}' : 'Submitted';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    label:
                        '${result.type.displayName} $issueLabel submitted to GitHub',
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.onPrimaryContainer,
                          child: const Icon(Icons.check_rounded, size: 30),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Thank you for your feedback!',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Your ${result.type.displayName.toLowerCase()} '
                          '($issueLabel) has been created on GitHub.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            result.title,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openUrl(result.issueUrl),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('View on GitHub'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _resetForm,
                        child: const Text('Submit Another'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormView(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final isBug = _selectedType == FeedbackType.bug;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Report a bug or request a feature directly on GitHub.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  label: 'Feedback category selector',
                  child: SegmentedButton<FeedbackType>(
                    segments: const [
                      ButtonSegment<FeedbackType>(
                        value: FeedbackType.bug,
                        icon: Icon(Icons.bug_report_outlined),
                        label: Text('Bug Report'),
                      ),
                      ButtonSegment<FeedbackType>(
                        value: FeedbackType.enhancement,
                        icon: Icon(Icons.lightbulb_outline),
                        label: Text('Feature'),
                      ),
                    ],
                    selected: {_selectedType},
                    showSelectedIcon: false,
                    onSelectionChanged: _isSubmitting
                        ? null
                        : (selection) {
                            setState(() {
                              _selectedType = selection.first;
                              _lastError = null;
                            });
                          },
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('github_feedback_title_field'),
                  controller: _titleController,
                  enabled: !_isSubmitting,
                  maxLength: GitHubFeedbackService.maxTitleLength,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Title',
                    hintText: isBug
                        ? 'e.g., Chart overflows on narrow screen'
                        : 'e.g., Add CSV export for trade notes',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final len = (value ?? '').trim().length;
                    if (len < GitHubFeedbackService.minTitleLength) {
                      return 'Enter at least '
                          '${GitHubFeedbackService.minTitleLength} characters.';
                    }
                    if (len > GitHubFeedbackService.maxTitleLength) {
                      return 'Keep the title under '
                          '${GitHubFeedbackService.maxTitleLength} characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('github_feedback_description_field'),
                  controller: _descriptionController,
                  enabled: !_isSubmitting,
                  maxLength: GitHubFeedbackService.maxDescriptionLength,
                  minLines: 5,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                    hintText: isBug
                        ? 'Steps to reproduce, expected behavior, and what happened...'
                        : 'Describe the feature and how it would help your workflow...',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final len = (value ?? '').trim().length;
                    if (len < GitHubFeedbackService.minDescriptionLength) {
                      return 'Enter at least '
                          '${GitHubFeedbackService.minDescriptionLength} characters.';
                    }
                    if (len > GitHubFeedbackService.maxDescriptionLength) {
                      return 'Keep the description under '
                          '${GitHubFeedbackService.maxDescriptionLength} characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                _buildMetadataCard(theme),
                if (_lastError != null) ...[
                  const SizedBox(height: 16),
                  _buildErrorBanner(theme, _lastError!),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('github_feedback_submit_button'),
                    onPressed: _isSubmitting ? null : _submit,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      _isSubmitting
                          ? 'Submitting...'
                          : isBug
                              ? 'Submit Bug Report'
                              : 'Submit Feature Request',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('github_feedback_open_browser_button'),
                    onPressed: (_isSubmitting || _isOpeningExternal)
                        ? null
                        : _openDirectlyInGitHub,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Open directly in GitHub'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetadataCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final entries = _metadata?.toPreviewEntries() ?? const [];

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('github_feedback_metadata_toggle'),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            value: _includeMetadata,
            onChanged: _isSubmitting ? null : _onToggleMetadata,
            title: const Text('Include sanitized app & device metadata'),
            subtitle: const Text(
              'Optional: app version, build, OS, model, theme & locale.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Semantics(
              label:
                  'Privacy guarantee: zero credentials, OAuth tokens, emails, account numbers, positions, orders, or balance data are included.',
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Never includes credentials, OAuth tokens, emails, '
                        'account numbers, positions, orders, or balances.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_includeMetadata) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: _isLoadingMetadata
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : entries.isEmpty
                      ? Text(
                          'Metadata preview unavailable on this device.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        )
                      : Semantics(
                          label:
                              'Diagnostic metadata preview: ${entries.map((e) => '${e.key} ${e.value}').join(', ')}',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Preview of attached metadata',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              for (final entry in entries)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 104,
                                        child: Text(
                                          entry.key,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          entry.value,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorBanner(ThemeData theme, GitHubFeedbackException error) {
    final colorScheme = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      label: 'Submission error: ${error.message}',
      child: Container(
        key: const Key('github_feedback_error_banner'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 20,
                  color: colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    error.message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
            if (error.suggestFallbackUrl) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _openDirectlyInGitHub,
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.onErrorContainer,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open in GitHub'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

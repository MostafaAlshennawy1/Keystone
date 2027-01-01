import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../database/local_database.dart';

/// Full-screen recoverable page displayed whenever the app encounters a local
/// SQLite database created by a newer version of Keystone.
class SchemaDowngradeScreen extends StatefulWidget {
  const SchemaDowngradeScreen({
    super.key,
    required this.error,
    required this.onStartFresh,
  });

  static const String releasesUrl =
      'https://github.com/MostafaAlshennawy1/Keystone/releases';

  final DatabaseSchemaDowngradeException error;
  final Future<void> Function() onStartFresh;

  @override
  State<SchemaDowngradeScreen> createState() => _SchemaDowngradeScreenState();
}

class _SchemaDowngradeScreenState extends State<SchemaDowngradeScreen> {
  bool _busy = false;
  String? _statusMessage;

  Future<void> _openReleases() async {
    final uri = Uri.parse(SchemaDowngradeScreen.releasesUrl);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      setState(() {
        _statusMessage =
            'Could not open the releases page. Visit GitHub Releases manually to update Keystone.';
      });
    }
  }

  Future<void> _handleStartFresh() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      await widget.onStartFresh();
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Could not reset local data safely: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bodyCopy = kIsWeb
        ? 'This browser has local Keystone data from a newer version '
            '(v${widget.error.databaseVersion}, while this build supports up to '
            'v${widget.error.supportedVersion}). Refresh to load the latest version, '
            'or start fresh on this browser and pull your data back from the server.'
        : 'The Keystone data saved on this device was created by a newer version '
            'of the app (v${widget.error.databaseVersion}, while this build supports '
            'up to v${widget.error.supportedVersion}). Update Keystone to open it, '
            'or start fresh — your newer data files will be moved aside into a backup '
            'folder and never deleted.';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    size: 48,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    kIsWeb
                        ? 'A newer version of Keystone is available'
                        : 'This data needs a newer Keystone',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    bodyCopy,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _statusMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: _busy ? null : _openReleases,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text(
                      kIsWeb ? 'Open Releases Page' : 'Update Keystone',
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _busy ? null : _handleStartFresh,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: _busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            kIsWeb
                                ? 'Start fresh in this browser'
                                : 'Start fresh on this device',
                          ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    kIsWeb
                        ? 'Signed-in data will be pulled back from the server once online.'
                        : 'Your existing database files are kept safely in a backup folder. '
                            'Signed-in data pulls back from the server once online.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

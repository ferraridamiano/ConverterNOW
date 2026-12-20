import 'package:converterpro/models/appimage_updater.dart';
import 'package:converterpro/utils/utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:translations/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

class AppImageUpdateDialog extends ConsumerWidget {
  const AppImageUpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appImageUpdaterProvider);
    final notifier = ref.read(appImageUpdaterProvider.notifier);

    final String title;
    final Widget content;
    final List<Widget> actions;

    switch (state.status) {
      case AppImageUpdateStatus.idle:
      case AppImageUpdateStatus.checking:
        title = l10n.checkForUpdates;
        content = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(l10n.checkingForUpdates)),
          ],
        );
        actions = [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ];
      case AppImageUpdateStatus.upToDate:
        title = l10n.checkForUpdates;
        content = Text(l10n.appUpToDate);
        actions = [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.ok),
          ),
        ];
      case AppImageUpdateStatus.updateAvailable:
        title = l10n.updateAvailable;
        content = _UpdateAvailableContent(release: state.release);
        actions = [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => notifier.downloadAndInstall(),
            child: Text(l10n.downloadUpdate),
          ),
        ];
      case AppImageUpdateStatus.downloading:
        title = l10n.downloadingUpdate;
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(value: state.progress),
            const SizedBox(height: 8),
            if (state.progress != null)
              Text('${(state.progress! * 100).round()}%'),
          ],
        );
        actions = [
          TextButton(
            onPressed: notifier.cancelDownload,
            child: Text(l10n.cancel),
          ),
        ];
      case AppImageUpdateStatus.readyToRestart:
        title = l10n.updateAvailable;
        content = Text(l10n.updateReadyToRestart);
        actions = [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => notifier.restart(),
            child: Text(l10n.restartToUpdate),
          ),
        ];
      case AppImageUpdateStatus.error:
        title = l10n.updateFailed;
        content = Text(_failureMessage(l10n, state.failure));
        final releasePageUri =
            state.release?.releasePageUri ?? Uri.parse(latestReleasePageUrl);
        actions = [
          if (state.failure != AppImageUpdateFailure.internetDisabled)
            TextButton(
              onPressed: () => launchURL(
                releasePageUri,
                mode: LaunchMode.externalApplication,
              ),
              child: Text(l10n.openReleasePage),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.ok),
          ),
        ];
    }

    return AlertDialog(
      title: Text(title),
      content: SizedBox(width: 450, child: content),
      actions: actions,
    );
  }

  String _failureMessage(
    AppLocalizations l10n,
    AppImageUpdateFailure? failure,
  ) {
    return switch (failure) {
      AppImageUpdateFailure.internetDisabled => l10n.updateInternetDisabled,
      AppImageUpdateFailure.network => l10n.updateNetworkError,
      AppImageUpdateFailure.noAsset => l10n.updateNoAssetError,
      AppImageUpdateFailure.verification => l10n.updateVerificationError,
      AppImageUpdateFailure.notWritable => l10n.updateNotWritableError,
      AppImageUpdateFailure.install => l10n.updateInstallError,
      null => l10n.updateInstallError,
    };
  }
}

class _UpdateAvailableContent extends StatelessWidget {
  const _UpdateAvailableContent({required this.release});

  final AppImageRelease? release;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentRelease = release;
    if (currentRelease == null) return const SizedBox.shrink();

    final notes = currentRelease.releaseNotes.trim();
    final size = currentRelease.sizeBytes;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          currentRelease.tagName,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (size > 0) ...[
          const SizedBox(height: 4),
          Text(
            '${(size / (1024 * 1024)).toStringAsFixed(1)} MB',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            l10n.releaseNotes,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(child: Text(notes)),
          ),
        ],
      ],
    );
  }
}

/// The CloudStream add-on's screens (port of `ui/CloudStreamInstallSheet.kt`, docs/cloudstream-companion.md and
/// `docs/design/cloudstream-companion`): the install sheet shown when a CloudStream repository is added without the
/// add-on, the link host for places that read a link themselves, and the "add-on not installed" banner.
library;

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/theme.dart';
import '../../design/tokens.dart';
import '../../design/widgets/ios_type.dart';
import '../../design/widgets/palette_extras.dart';
import '../../design/widgets/yorin_alert.dart';
import '../../l10n/l10n.dart';
import '../servers/server_widgets.dart' show ServerPill;
import '../sources/sheet_frame.dart' show showSourcesSheet;
import 'companion_hub.dart';
import 'companion_logic.dart';

/// The CLOUDSTREAM tag's orange, as the approved boards (a darker orange on light themes, for contrast).
Color cloudStreamOrange(BuildContext context) => context.isDark ? const Color(0xFFFF9F0A) : const Color(0xFFB45309);

/// The add-on's icon: a tinted rounded square with a puzzle piece.
class CloudStreamIcon extends StatelessWidget {
  const CloudStreamIcon({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = cloudStreamOrange(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFFFF9F0A).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(size * 0.27)),
      child: Icon(CupertinoIcons.square_grid_2x2_fill, size: size * 0.5, color: tint),
    );
  }
}

/// The sheet shown when [info]'s repository is added without the add-on: what it is, the two steps, Install add-on and
/// Not now. Returns true once the add-on is installed and the repository added.
Future<bool> showCloudStreamInstallSheet(BuildContext context, CloudStreamRepoInfo info) async {
  final done = await showSourcesSheet<bool>(
    context,
    title: '',
    heightFactor: 0.8,
    doneLabel: '',
    floating: true,
    builder: (_) => CloudStreamInstallSheet(info: info),
  );
  return done ?? false;
}

class CloudStreamInstallSheet extends ConsumerStatefulWidget {
  const CloudStreamInstallSheet({super.key, required this.info});
  final CloudStreamRepoInfo info;

  @override
  ConsumerState<CloudStreamInstallSheet> createState() => _CloudStreamInstallSheetState();
}

class _CloudStreamInstallSheetState extends ConsumerState<CloudStreamInstallSheet> {
  String? _error;

  Future<void> _install() async {
    setState(() => _error = null);
    final hub = ref.read(cloudStreamCompanionProvider.notifier);
    try {
      final ok = await hub.installAndAdd(widget.info.url);
      if (ok && mounted) Navigator.of(context, rootNavigator: true).pop(true);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = ref.watch(cloudStreamCompanionProvider);
    final busy = state.install == CompanionInstall.downloading || state.install == CompanionInstall.installing;
    final problem = _error ?? (state.install == CompanionInstall.failed ? context.l10n.browseCsInstallFailed : null);
    final l10n = context.l10n;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CloudStreamIcon(size: 52),
          const SizedBox(height: 12),
          Text(l10n.browseCsSheetTitle, style: IosType.title2.semibold.copyWith(color: palette.onSurface)),
          const SizedBox(height: 12),
          Text(l10n.browseCsSheetBody, style: IosType.body.copyWith(color: palette.secondaryText)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: palette.card(dark: context.isDark), borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFFF9F0A).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    widget.info.name.isEmpty ? '' : widget.info.name.substring(0, 1).toUpperCase(),
                    style: IosType.body.semibold.copyWith(color: cloudStreamOrange(context)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.info.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: IosType.body.semibold.copyWith(color: palette.onSurface)),
                      Text(
                        l10n.browseCsExtensions(widget.info.extensions),
                        style: IosType.caption.copyWith(color: palette.secondaryText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Step(number: 1, text: l10n.browseCsStepDownload),
          const SizedBox(height: 8),
          _Step(number: 2, text: l10n.browseCsStepAdded),
          if (problem != null) ...[
            const SizedBox(height: 12),
            Text(problem, style: IosType.subheadline.copyWith(color: const Color(0xFFFF3B30))),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: CupertinoButton(
              color: palette.primary,
              borderRadius: BorderRadius.circular(14),
              onPressed: busy ? null : _install,
              child: busy
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CupertinoActivityIndicator(color: palette.onPrimary),
                        const SizedBox(width: 8),
                        Text(l10n.browseCsInstallingAddon, style: IosType.body.semibold.copyWith(color: palette.onPrimary)),
                      ],
                    )
                  : Text(l10n.browseCsInstall, style: IosType.body.semibold.copyWith(color: palette.onPrimary)),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: CupertinoButton(
              onPressed: busy ? null : () => Navigator.of(context, rootNavigator: true).pop(false),
              child: Text(l10n.browseCsNotNow, style: IosType.body.copyWith(color: palette.readableAccent(palette.background))),
            ),
          ),
          const SizedBox(height: 4),
          Center(child: Text(l10n.browseCsOpenSource, textAlign: TextAlign.center, style: IosType.caption.copyWith(color: palette.secondaryText))),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: palette.primary.withValues(alpha: 0.14)),
          child: Text('$number', style: IosType.caption.semibold.copyWith(color: palette.readableAccent(palette.background))),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: IosType.subheadline.copyWith(color: palette.onSurface))),
      ],
    );
  }
}

/// Adds a CloudStream repository link (native `CloudStreamLinkHost`): reads it, adds it at once when the add-on is
/// installed, otherwise shows the install sheet. A link that isn't a CloudStream repository, or that the add-on
/// refuses, gets an alert. Returns whether the repository was added.
Future<bool> addCloudStreamRepository(BuildContext context, WidgetRef ref, String link) async {
  final hub = ref.read(cloudStreamCompanionProvider.notifier);
  Future<void> alert(String text) => showCupertinoDialog<void>(
        context: context,
        builder: (dialog) => YorinAlertDialog(
          content: Text(text),
          actions: [CupertinoDialogAction(onPressed: () => Navigator.pop(dialog), child: Text(context.l10n.commonOk))],
        ),
      );
  final failed = context.l10n.browseCsAddFailed;
  final info = await hub.readLink(link);
  if (info == null) {
    if (context.mounted) await alert(failed);
    return false;
  }
  if (ref.read(cloudStreamCompanionProvider).installed) {
    try {
      await hub.addRepository(info.url);
      return true;
    } on Object catch (error) {
      if (context.mounted) await alert('$error'.isEmpty ? failed : '$error');
      return false;
    }
  }
  if (!context.mounted) return false;
  return showCloudStreamInstallSheet(context, info);
}

/// "CloudStream add-on not installed" with Install, over the add-ons that are paused (native `CloudStreamBanner`).
class CloudStreamBanner extends ConsumerWidget {
  const CloudStreamBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cloudStreamCompanionProvider);
    final hub = ref.read(cloudStreamCompanionProvider.notifier);
    if (!hub.supported || state.installed || state.paused == 0) return const SizedBox.shrink();
    final palette = context.palette;
    final installing = state.install == CompanionInstall.downloading || state.install == CompanionInstall.installing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.l, Spacing.s, Spacing.l, Spacing.s),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFF9F0A).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.browseCsBannerTitle, style: IosType.body.semibold.copyWith(color: palette.onSurface)),
                  Text(context.l10n.browseCsBannerPaused(state.paused), style: IosType.footnote.copyWith(color: palette.secondaryText)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (installing)
              const CupertinoActivityIndicator()
            else
              ServerPill(label: context.l10n.browseCsInstallAction, prominent: true, onPressed: () => unawaited(hub.installCompanion())),
          ],
        ),
      ),
    );
  }
}

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/providers.dart';
import 'storage_service.dart';
import 'widgets/settings_controls.dart';
import 'widgets/settings_group.dart';
import 'widgets/settings_page.dart';
import '../../l10n/l10n.dart';

/// J2K's Advanced settings: caches and database clean-up (iOS `AdvancedSettingsView`, one group) and the result. As
/// on the iPhone, there is no "Data and storage" page on any platform.
class AdvancedSettingsScreen extends ConsumerStatefulWidget {
  const AdvancedSettingsScreen({super.key});

  @override
  ConsumerState<AdvancedSettingsScreen> createState() => _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState extends ConsumerState<AdvancedSettingsScreen> {
  String? _message;

  Future<void> _clearCovers() async {
    await ref.read(storageServiceProvider).clearCoverCache();
    if (mounted) setState(() => _message = context.l10n.settingsAdvancedCoverCacheCleared);
  }

  Future<void> _clearDatabase() async {
    // `.confirmationDialog("Clear database?")`: an action sheet whose title iOS hides on the iPhone, with one
    // destructive Clear.
    final ok = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(sheet).pop(true),
            child: Text(context.l10n.settingsAdvancedClear),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.of(sheet).pop(false), child: Text(context.l10n.commonCancel)),
      ),
    );
    if (ok != true) return;
    final removed = ref.read(mangaRepositoryProvider).deleteNonLibraryManga();
    if (mounted) setState(() => _message = context.l10n.settingsAdvancedRemovedManga(removed));
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: context.l10n.settingsSectionAdvanced,
      children: [
        SettingsGroup(
          hasLeading: false,
          footer: context.l10n.settingsAdvancedFooter,
          children: [
            SettingsButtonRow(title: context.l10n.settingsAdvancedClearCoverCache, onTap: _clearCovers),
            SettingsButtonRow(title: context.l10n.settingsAdvancedClearDatabase, destructive: true, onTap: _clearDatabase),
          ],
        ),
        // The result is its own section: a `Label` with checkmark.circle.fill, in secondary.
        if (_message != null)
          SettingsGroup(
            children: [
              SettingsLabelRow(
                title: _message!,
                leading: Icon(CupertinoIcons.checkmark_circle_fill, size: 20, color: settingsSecondaryLabel(context)),
                color: settingsSecondaryLabel(context),
              ),
            ],
          ),
      ],
    );
  }
}

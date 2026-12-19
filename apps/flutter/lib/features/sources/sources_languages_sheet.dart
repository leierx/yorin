/// Which languages count as yours (iOS `SourcesLanguagesSheet`): a switch per language (the common ones, yours and
/// every language a repository offers). Get more, each repository and Browse list sources in these.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/settings/setting_keys.dart';
import '../../design/theme.dart';
import '../browse/browse_prefs.dart';
import '../browse/source_sections.dart' show languageName, sortedLanguages;
import 'sheet_frame.dart';
import 'source_widgets.dart';
import 'sources_catalog.dart';
import '../../l10n/l10n.dart';

/// iOS `ExtensionSettingsView.commonLanguages`.
const commonSourceLanguages = [
  'all', 'en', 'es', 'fr', 'de', 'it', 'pt-BR', 'ru', 'ja', 'ko', 'zh-Hans', 'zh-Hant', 'id', 'vi', 'tr', 'ar', //
  'th', 'pl',
];

/// The languages the sheet lists: the common ones, yours and those [offered] by a repository (`multi` is "all").
List<String> sourceLanguageChoices({required Set<String> enabled, required Iterable<String> offered}) => sortedLanguages({
      ...commonSourceLanguages,
      ...enabled,
      for (final lang in offered) lang.toLowerCase() == 'multi' ? 'all' : lang,
    });

Future<void> showSourcesLanguagesSheet(BuildContext context) => showSourcesSheet<void>(
      context,
      title: context.l10n.browseLanguages,
      heightFactor: 0.6,
      builder: (_) => const SourcesLanguagesSheet(),
    );

class SourcesLanguagesSheet extends ConsumerWidget {
  const SourcesLanguagesSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(enabledLanguagesProvider);
    final codes = sourceLanguageChoices(enabled: enabled, offered: [for (final e in ref.watch(catalogProvider)) e.lang]);
    final notifier = ref.read(stringsSettingProvider(SettingKeys.enabledLanguages).notifier);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SourcesCard(
          children: [
            for (final code in codes)
              SwitchRow(
                title: languageName(code),
                value: enabled.contains(code),
                onChanged: (on) {
                  final next = {...enabled};
                  on ? next.add(code) : next.remove(code);
                  notifier.set(sortedLanguages(next));
                },
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            context.l10n.browseLanguagesFooter,
            style: TextStyle(fontSize: 13, color: context.palette.secondaryText),
          ),
        ),
      ],
    );
  }
}

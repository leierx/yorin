import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yorin/app/app.dart';
import 'package:yorin/design/tokens.dart';
import 'package:yorin/features/onboarding/onboarding_state.dart' show LaunchFlags, launchFlagsProvider;
import 'package:yorin/design/widgets/yorin_nav_bar.dart';

void main() {
  testWidgets('the shell shows the five iOS tabs and switches between them', (tester) async {
    // A test launch (`YORIN_TESTING`): no welcome flow over the shell, as iOS `-uitest` launches.
    await tester.pumpWidget(ProviderScope(
      overrides: [launchFlagsProvider.overrideWithValue(const LaunchFlags(testing: true))],
      child: const YorinApp(),
    ));
    await tester.pumpAndSettle();
    for (final title in ['Library', 'Recents', 'Browse', 'Search', 'Settings']) {
      expect(find.text(title), findsWidgets);
    }
    // Test launches never see the one-time mode chip tip either (iOS `Onboarding.Launch.isTesting`).
    expect(find.text('Switch modes here'), findsNothing);
    // The glass tab bar draws the filled symbols, as iOS does.
    await tester.tap(find.byIcon(CupertinoIcons.gear_alt_fill));
    await tester.pumpAndSettle();
    expect(find.byType(YorinSliverNavigationBar), findsWidgets);
  });

  test('palettes match iOS AppTheme', () {
    expect(AppTheme.tachiyomi.palette(dark: false).primary, const Color(0xFF1C67E9));
    expect(AppTheme.tachiyomi.palette(dark: true).background, const Color(0xFF1C1C1D));
    expect(AppTheme.yotsuba.palette(dark: true), AppTheme.yotsuba.palette(dark: false));
    expect(AppTheme.lime.palette(dark: true, amoled: true).background, const Color(0xFF000000));
    expect(AppTheme.fromRaw('TOKYO_NIGHT'), AppTheme.tokyoNight);
  });
}

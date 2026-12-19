import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'l10n/app_localizations.dart';
import 'shared/utils/storage_cleanup.dart';

// Conditional import: Android gets the real sharing handler; all other
// platforms get a no-op stub so receive_sharing_intent is never compiled in.
import 'sharing_handler_stub.dart'
    if (dart.library.io) 'sharing_handler_android.dart'
    // The if-clause above matches any native platform, so we need an
    // additional Android check at runtime inside initSharingHandler itself.
    // The stub is the safe fallback for web.
    ;

void main() {
  if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  runApp(const ProviderScope(child: RecipyApp()));
}

class RecipyApp extends ConsumerStatefulWidget {
  const RecipyApp({super.key});

  @override
  ConsumerState<RecipyApp> createState() => _RecipyAppState();
}

class _RecipyAppState extends ConsumerState<RecipyApp> {
  @override
  void initState() {
    super.initState();
    // Wire up Android file-intent handler (receive_sharing_intent).
    if (defaultTargetPlatform == TargetPlatform.android) {
      initSharingHandler(ref);
    }
    // Free temporary files and old exports left in the app's private folders
    // (Android only; does nothing elsewhere). Runs in the background.
    cleanUpAndroidStorage();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'Recipy',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      // Light or dark, as chosen with the switch in the recipe list's menu.
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      // Tapping anywhere outside a text field closes the keyboard and
      // deselects the field, on every screen. Flutter only does this by itself
      // for mouse clicks on desktop, not for touches on phones.
      //
      // This works because a tap goes to the deepest widget that wants it:
      // buttons, chips, list items and other text fields still get their own
      // taps first, so this only fires on "empty" areas. Scrolling is a drag,
      // not a tap, so it doesn't close the keyboard.
      builder: (context, child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: child,
      ),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'core/router/app_router.dart';
import 'features/recipes/data/recipe_repository.dart';
import 'features/recipes/data/share_import_service.dart';
import 'features/recipes/domain/recipe.dart';
import 'features/recipes/presentation/screens/recipe_list_screen.dart';
import 'l10n/app_localizations.dart';

/// Wires up [ReceiveSharingIntent] for cold-start and warm-start file intents.
/// Called once from [_RecipyAppState.initState] on Android only.
void initSharingHandler(WidgetRef ref) {
  ReceiveSharingIntent.instance.getInitialMedia().then((files) {
    if (files.isNotEmpty) _handleSharedFiles(ref, files);
    ReceiveSharingIntent.instance.reset();
  });

  ReceiveSharingIntent.instance.getMediaStream().listen((files) {
    if (files.isNotEmpty) _handleSharedFiles(ref, files);
  });
}

Future<void> _handleSharedFiles(WidgetRef ref, List<SharedMediaFile> files) async {
  debugPrint('[Recipy] _handleSharedFiles: ${files.length} file(s)');
  final allRecipes = <Recipe>[];
  // Last problem seen, shown to the user if no file could be imported at all.
  Object? lastError;
  for (final sharedFile in files) {
    debugPrint('[Recipy] processing path: ${sharedFile.path}');
    try {
      final rawPath = sharedFile.path;
      final filePath = rawPath.startsWith('file://')
          ? Uri.parse(rawPath).toFilePath()
          : rawPath;

      final file = File(filePath);
      debugPrint('[Recipy] file exists: ${file.existsSync()} at $filePath');
      if (!file.existsSync()) {
        lastError = FileSystemException('File not found', filePath);
        continue;
      }

      final bytes = await file.readAsBytes();
      debugPrint('[Recipy] content length: ${bytes.length}');
      final service = ref.read(shareImportServiceProvider);
      final parsed = await service.parseBytesFromFile(bytes);
      debugPrint('[Recipy] parsed ${parsed.length} recipe(s)');
      allRecipes.addAll(parsed);
    } catch (e) {
      debugPrint('[Recipy] error processing file: $e');
      lastError = e;
    }
  }

  debugPrint('[Recipy] total recipes parsed: ${allRecipes.length}');
  final router = ref.read(appRouterProvider);
  if (allRecipes.isEmpty) {
    if (lastError != null) _showImportError(router, lastError);
    return;
  }

  router.go(AppRoutes.recipes);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    debugPrint('[Recipy] setting pendingImportProvider');
    ref.read(pendingImportProvider.notifier).state = allRecipes;
  });
}

/// Tells the user that the file they opened could not be imported.
///
/// This handler has no [BuildContext] of its own, so it borrows the router's
/// navigator context, which sits below MaterialApp's ScaffoldMessenger. It
/// first navigates to the recipe list so there is a Scaffold to show the
/// snackbar on (on a cold start the app would otherwise still be on the
/// loading screen).
void _showImportError(GoRouter router, Object error) {
  router.go(AppRoutes.recipes);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (context == null) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(importErrorMessage(l10n, error))),
    );
  });
}

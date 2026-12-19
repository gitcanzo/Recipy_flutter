import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/pdf_service.dart';
import '../../data/recipe_repository.dart';
import '../../data/share_import_service.dart';
import '../../data/view_mode_provider.dart';
import '../../domain/recipe.dart';
import '../../domain/recipe_search.dart';
import '../widgets/recipe_card.dart';
import '../widgets/recipe_list_tile.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/recipy_colors.dart';
import '../../../../core/theme/theme_mode_provider.dart';
import '../../../../l10n/app_localizations.dart';

/// Turns an error thrown while importing a `.recipy` file into a message the
/// user can understand.
///
/// [ShareImportService] signals known problems with [FormatException]s whose
/// message is a short code; those get a dedicated translated text. Anything
/// else falls back to the generic "Import failed" text with the raw error.
/// Shared by the file-picker import here and the Android "open with" handler
/// (`sharing_handler_android.dart`) so both show the same wording.
String importErrorMessage(AppLocalizations l10n, Object error) {
  if (error is FormatException) {
    if (error.message == 'json_not_recipe_data') return l10n.jsonNotRecipeData;
    if (error.message == 'json_unrecognised_format') {
      return l10n.jsonUnrecognisedFormat;
    }
  }
  return l10n.importFailed(error.toString());
}

/// The main screen of the app: a searchable grid of all locally-stored
/// recipes with export and import actions.
///
/// Uses [ConsumerStatefulWidget] to keep the search query as local widget
/// state while watching [recipeListProvider] for live SQLite-backed updates.
class RecipeListScreen extends ConsumerStatefulWidget {
  const RecipeListScreen({super.key});

  @override
  ConsumerState<RecipeListScreen> createState() => _RecipeListScreenState();
}

class _RecipeListScreenState extends ConsumerState<RecipeListScreen>
    with WidgetsBindingObserver {
  String _searchQuery = '';
  final _searchController = TextEditingController();

  /// What the search bar looks in; "everything" by default.
  SearchScope _searchScope = SearchScope.all;
  bool _showFavouritesOnly = false;

  /// IDs of currently selected recipes. Non-empty means selection mode is active.
  Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(recipeListProvider.notifier).refresh();
    }
  }

  void _toggleSelection(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds = Set.of(_selectedIds)..remove(id);
      } else {
        _selectedIds = Set.of(_selectedIds)..add(id);
      }
    });
  }

  void _clearSelection() => setState(() => _selectedIds = {});

  Future<void> _deleteSelected() async {
    final l10n = AppLocalizations.of(context)!;
    final count = _selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteRecipeTitle),
        content: Text(count == 1
            ? l10n.deleteRecipeContent
            : l10n.deleteMultipleRecipesContent(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    for (final id in _selectedIds.toList()) {
      await ref.read(recipeListProvider.notifier).deleteRecipe(id);
    }
    _clearSelection();
  }

  void _shareSelected(List<Recipe> allRecipes) {
    final selected = allRecipes.where((r) => _selectedIds.contains(r.id)).toList();
    if (selected.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    _showExportSheet(
      saveAction: () async {
        final service = ref.read(shareImportServiceProvider);
        String? path;
        if (selected.length == 1) {
          path = await service.saveRecipeToDevice(selected.first,
              dialogTitle: l10n.saveDialogRecipe);
        } else {
          path = await service.saveCollectionToDevice(selected,
              dialogTitle: l10n.saveDialogCollection);
        }
        if (mounted && path != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.savedToDevice(path))),
          );
        }
      },
      shareAction: () async {
        final service = ref.read(shareImportServiceProvider);
        if (selected.length == 1) {
          await service.shareRecipe(selected.first,
              shareText: l10n.shareRecipeText(selected.first.title));
        } else {
          await service.shareCollection(selected,
              subject: l10n.shareCollectionSubject,
              shareText: l10n.shareCollectionText);
        }
      },
    );
  }

  /// Filters [recipes] by the favourites toggle and by the search query
  /// within the chosen [_searchScope] (see [recipeMatches]).
  List<Recipe> _filtered(List<Recipe> recipes) {
    return recipes
        .where((r) => !_showFavouritesOnly || r.isFavourite)
        .where((r) => recipeMatches(r, _searchQuery, _searchScope))
        .toList();
  }

  /// Sets the search text to [query], both in the bar and in the filter.
  void _setSearchQuery(String query) {
    _searchController.text = query;
    setState(() => _searchQuery = query);
  }

  /// Switches what the search bar looks in. The typed text is kept, so the
  /// same word can be tried in another scope.
  void _setSearchScope(SearchScope scope) =>
      setState(() => _searchScope = scope);

  /// The search bar's hint, describing what the current scope looks in.
  String _searchHint(AppLocalizations l10n) => switch (_searchScope) {
        SearchScope.all => l10n.searchHint,
        SearchScope.name => l10n.searchHintName,
        SearchScope.ingredients => l10n.searchHintIngredients,
        SearchScope.tags => l10n.searchHintTags,
      };

  /// The short name of [scope], shown on the scope chip and in its menu.
  String _scopeLabel(AppLocalizations l10n, SearchScope scope) =>
      switch (scope) {
        SearchScope.all => l10n.searchScopeAll,
        SearchScope.name => l10n.searchScopeName,
        SearchScope.ingredients => l10n.searchScopeIngredients,
        SearchScope.tags => l10n.searchScopeTags,
      };

  /// Icon for [scope], shown on the scope chip and in its menu.
  static IconData _scopeIcon(SearchScope scope) => switch (scope) {
        SearchScope.all => Icons.manage_search,
        SearchScope.name => Icons.title,
        SearchScope.ingredients => Icons.egg_outlined,
        SearchScope.tags => Icons.sell_outlined,
      };

  /// The search bar; its hint says what the current scope looks in.
  Widget _buildSearchBar(AppLocalizations l10n) {
    return SearchBar(
      controller: _searchController,
      hintText: _searchHint(l10n),
      leading: const Icon(Icons.search),
      trailing: [
        if (_searchQuery.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.clear),
            onPressed: () => _setSearchQuery(''),
          ),
      ],
      onChanged: (value) => setState(() => _searchQuery = value),
    );
  }

  /// In the "Tags" scope: a scrollable row with every saved tag, so the user
  /// can see what tags exist and filter with one tap. Typing in the search
  /// bar narrows the row down. Tapping the active tag again clears the filter.
  ///
  /// A row of chips was chosen over a dropdown under the search bar: it is
  /// visible without opening the keyboard, and Flutter's autocomplete only
  /// refreshes its list when the text changes, so a dropdown of all tags
  /// would not reliably open on an empty search bar.
  Widget _buildTagRow(List<Recipe> recipes) {
    final q = _searchQuery.trim().toLowerCase();
    final exact = allTags(recipes).any((t) => t.toLowerCase() == q);
    // Once a tag is picked (query equals a tag), keep showing all tags so the
    // user can switch to another one directly.
    final tags = allTags(recipes)
        .where((t) => exact || t.toLowerCase().contains(q))
        .toList();
    if (tags.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: tags.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final tag = tags[i];
          final active = tag.toLowerCase() == q;
          return ChoiceChip(
            label: Text(tag),
            selected: active,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => _setSearchQuery(active ? '' : tag),
          );
        },
      ),
    );
  }

  /// Chip theme for the filter chips (Favourites, search scope, tag row).
  ///
  /// The app-wide chip theme paints every chip sage, which suits plain tag
  /// chips but made "off" filters look already on, and Material's default
  /// selected colour is a near-identical sage. Here "off" is transparent with
  /// a thin border (as in BRAND.md) and "on" is a solid accent-green fill
  /// (the same green as the + button) with light text, so the state is
  /// obvious at a glance.
  ChipThemeData _filterChipTheme(BuildContext context) {
    final base = ChipTheme.of(context);
    return base.copyWith(
      color: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? RecipyColors.accent
              : Colors.transparent),
      side: WidgetStateBorderSide.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? BorderSide.none
              : BorderSide(color: context.palette.rule)),
      labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: WidgetStateColor.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? RecipyColors.paperHi
                    : context.palette.inkSoft),
          ),
    );
  }

  /// Colour for icons inside a filter chip. Chips don't recolour their
  /// avatar by selected state, so it is set by hand to match the label.
  Color _filterIconColor(bool selected) =>
      selected ? RecipyColors.paperHi : context.palette.inkSoft;

  /// The chip that chooses the search scope, showing the current one. Tapping
  /// it opens a menu with all scopes.
  Widget _buildScopeChip(AppLocalizations l10n) {
    // True when the search is narrowed from the default "All" scope.
    final narrowed = _searchScope != SearchScope.all;
    return PopupMenuButton<SearchScope>(
      tooltip: l10n.searchScopeTooltip,
      initialValue: _searchScope,
      onSelected: _setSearchScope,
      itemBuilder: (context) => [
        for (final scope in SearchScope.values)
          PopupMenuItem(
            value: scope,
            child: Row(children: [
              Icon(_scopeIcon(scope), size: 20),
              const SizedBox(width: 12),
              Text(_scopeLabel(l10n, scope)),
            ]),
          ),
      ],
      // IgnorePointer: the chip is only a visual; the menu button handles taps.
      child: IgnorePointer(
        child: InputChip(
          avatar: Icon(_scopeIcon(_searchScope),
              size: 16, color: _filterIconColor(narrowed)),
          label: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_scopeLabel(l10n, _searchScope)),
            Icon(Icons.arrow_drop_down,
                size: 18, color: _filterIconColor(narrowed)),
          ]),
          // Highlighted whenever the search is narrowed from the default.
          selected: narrowed,
          showCheckmark: false,
          onPressed: () {},
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Share / import actions
  // ---------------------------------------------------------------------------

  /// Shows a Save / Share bottom sheet for the full recipe collection.
  void _exportAll(List<Recipe> recipes) {
    final l10n = AppLocalizations.of(context)!;
    if (recipes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.noRecipesToExport)),
      );
      return;
    }
    _showExportSheet(
      saveAction: () async {
        final path = await ref
            .read(shareImportServiceProvider)
            .saveCollectionToDevice(recipes,
                dialogTitle: l10n.saveDialogCollection);
        if (mounted && path != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.savedToDevice(path))),
          );
        }
      },
      shareAction: () => ref.read(shareImportServiceProvider).shareCollection(
        recipes,
        subject: l10n.shareCollectionSubject,
        shareText: l10n.shareCollectionText,
      ),
    );
  }

  /// Shows a bottom sheet with Save to device / Share options, running
  /// [saveAction] or [shareAction] and reporting errors via a snackbar.
  void _showExportSheet({
    required Future<void> Function() saveAction,
    required Future<void> Function() shareAction,
  }) {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.save_alt_outlined),
              title: Text(l10n.saveToDevice),
              subtitle: Text(l10n.saveToDeviceSubtitle),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  await saveAction();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.exportFailed(e.toString()))),
                    );
                  }
                }
                if (mounted) _clearSelection();
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(l10n.shareViaApp),
              subtitle: Text(l10n.shareViaAppSubtitle),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  await shareAction();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.exportFailed(e.toString()))),
                    );
                  }
                }
                if (mounted) _clearSelection();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Builds a [PdfLabels] object from the current [AppLocalizations].
  PdfLabels _pdfLabels(AppLocalizations l10n) => PdfLabels(
    sectionIngredients: l10n.pdfSectionIngredients,
    sectionSteps: l10n.pdfSectionSteps,
    sectionNotes: l10n.pdfSectionNotes,
    bookTitle: l10n.pdfBookTitle,
    generatedBy: l10n.pdfGeneratedBy,
    contents: l10n.pdfContents,
    prepTime: (m) => l10n.pdfPrepTime(m),
    serves: (c) => l10n.pdfServes(c),
    pageOf: (p, t) => l10n.pdfPageOf(p, t),
    recipeCount: (c) => l10n.pdfRecipeCount(c),
    sourceLabel: (u) => l10n.pdfSourceLabel(u),
  );

  /// Generates a PDF book for [recipes].
  ///
  /// On desktop: opens the PDF directly in the system viewer.
  /// On mobile: shows a bottom sheet so the user can choose to save or share.
  void _exportPdfBook(List<Recipe> recipes) {
    final l10n = AppLocalizations.of(context)!;
    if (recipes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.noRecipesToExport)),
      );
      return;
    }

    final pdfService = ref.read(pdfServiceProvider);

    // Desktop opens the system PDF viewer directly — no action sheet needed.
    if (pdfService.isDesktop) {
      pdfService
          .previewBook(recipes, labels: _pdfLabels(l10n))
          .catchError((Object e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.pdfFailed(e.toString()))),
          );
        }
      });
      return;
    }

    // Mobile: let the user decide between saving and sharing the PDF book.
    _showPdfBookSheet(recipes);
  }

  /// Shows a bottom sheet with "Save to device" and "Share" options for the
  /// full recipe book PDF. Only shown on mobile platforms.
  void _showPdfBookSheet(List<Recipe> recipes) {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(l10n.saveToDevice),
              subtitle: Text(l10n.savePdfToDeviceSubtitle),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  // Opens the PDF in the system viewer (e.g. Android PDF viewer),
                  // which lets the user save, print, or annotate from there.
                  await ref.read(pdfServiceProvider).previewBook(
                    recipes,
                    labels: _pdfLabels(l10n),
                  );
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.pdfFailed(e.toString()))),
                    );
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(l10n.shareViaApp),
              subtitle: Text(l10n.shareViaAppSubtitle),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  final pdfService = ref.read(pdfServiceProvider);
                  final bytes = await pdfService.buildBookPdfBytes(
                    recipes,
                    labels: _pdfLabels(l10n),
                  );
                  await ref
                      .read(shareImportServiceProvider)
                      .sharePdf('Recipy_Book', bytes);
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.pdfFailed(e.toString()))),
                    );
                  }
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Filters [incoming] against [existing], returning only recipes whose title
  /// (case-insensitive) is not already present.  [skipped] receives the count
  /// of duplicates that were removed.
  ({List<Recipe> toImport, int skipped}) _deduplicateImport(
    List<Recipe> incoming,
    List<Recipe> existing,
  ) {
    final existingTitles =
        existing.map((r) => r.title.toLowerCase()).toSet();
    final toImport =
        incoming.where((r) => !existingTitles.contains(r.title.toLowerCase())).toList();
    return (toImport: toImport, skipped: incoming.length - toImport.length);
  }

  /// Shows the import confirmation dialog for [parsed] recipes, then
  /// deduplicates and inserts on confirmation.  Used by both the in-app file
  /// picker and the intent-based import path.
  Future<void> _confirmAndImport(List<Recipe> parsed) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.importConfirmTitle),
        content: Text(
          parsed.length == 1
              ? l10n.importConfirmContentOne(parsed.first.title)
              : l10n.importConfirmContentMany(parsed.length),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.buttonImport),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final existing = ref.read(recipeListProvider).valueOrNull ?? [];
    final (:toImport, :skipped) = _deduplicateImport(parsed, existing);

    if (toImport.isNotEmpty) {
      await ref.read(recipeListProvider.notifier).importRecipes(toImport);
    }

    final String msg;
    if (toImport.isEmpty) {
      msg = l10n.importAllDuplicates;
    } else {
      final importedMsg = toImport.length == 1
          ? l10n.recipeImportedOne
          : l10n.recipesImportedMany(toImport.length);
      final skippedMsg = skipped == 1
          ? l10n.importSkippedOne
          : skipped > 1
              ? l10n.importSkippedMany(skipped)
              : null;
      msg = skippedMsg != null ? '$importedMsg $skippedMsg' : importedMsg;
    }
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Opens the file picker, parses the selected file, then shows a
  /// confirmation dialog before inserting.
  Future<void> _import() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final parsed = await ref.read(shareImportServiceProvider).pickAndImport();
      if (parsed.isEmpty) return;
      await _confirmAndImport(parsed);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(importErrorMessage(l10n, e))));
      }
    }
  }

  /// Shows a bottom sheet with two options: create a new recipe manually or
  /// import one from a URL.
  void _showAddOptions(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l10n.newRecipeOption),
              subtitle: Text(l10n.newRecipeOptionSubtitle),
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('${AppRoutes.recipes}/new');
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(l10n.importFromUrlOption),
              subtitle: Text(l10n.importFromUrlOptionSubtitle),
              onTap: () {
                Navigator.of(ctx).pop();
                context.push(AppRoutes.urlImport);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recipesAsync = ref.watch(recipeListProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // Show a confirmation dialog whenever a file intent delivers pending recipes.
    ref.listen<List<Recipe>>(pendingImportProvider, (previous, recipes) {
      if (recipes.isEmpty) return;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        ref.read(pendingImportProvider.notifier).state = const [];
        await _confirmAndImport(recipes);
      });
    });

    final isSelecting = _selectedIds.isNotEmpty;
    final l10n = AppLocalizations.of(context)!;

    return PopScope(
      // Back button exits selection mode instead of navigating away.
      canPop: !isSelecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSelection();
      },
      child: Scaffold(
        // ---- App bar ----
        appBar: isSelecting
            ? AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: _clearSelection,
                ),
                title: Text('${_selectedIds.length}'),
                actions: [
                  recipesAsync.maybeWhen(
                    data: (recipes) => IconButton(
                      icon: const Icon(Icons.share_outlined),
                      tooltip: l10n.tooltipShare,
                      onPressed: () => _shareSelected(recipes),
                    ),
                    orElse: () => const SizedBox.shrink(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: l10n.tooltipDelete,
                    onPressed: _deleteSelected,
                  ),
                ],
              )
            : AppBar(
                title: Image.asset(
                  'assets/images/wordmark.png',
                  height: 45,
                  fit: BoxFit.contain,
                ),
                actions: [
                  // Toggle between grid and list view.
                  IconButton(
                    icon: Icon(
                      ref.watch(viewModeProvider) == RecipeViewMode.grid
                          ? Icons.view_list_outlined
                          : Icons.grid_view_outlined,
                    ),
                    tooltip: ref.watch(viewModeProvider) == RecipeViewMode.grid
                        ? l10n.viewModeList
                        : l10n.viewModeGrid,
                    onPressed: () => ref.read(viewModeProvider.notifier).toggle(),
                  ),
                  recipesAsync.maybeWhen(
                    data: (recipes) => PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      tooltip: l10n.moreActions,
                      onSelected: (value) {
                        if (value == 'export') _exportAll(recipes);
                        if (value == 'import') _import();
                        if (value == 'pdf') _exportPdfBook(recipes);
                        if (value == 'theme') {
                          ref.read(themeModeProvider.notifier).toggle();
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'export',
                          child: ListTile(
                            leading: const Icon(Icons.upload_outlined),
                            title: Text(l10n.exportCollection),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        PopupMenuItem(
                          value: 'import',
                          child: ListTile(
                            leading: const Icon(Icons.download_outlined),
                            title: Text(l10n.importFromFile),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        PopupMenuItem(
                          value: 'pdf',
                          child: ListTile(
                            leading: const Icon(Icons.menu_book_outlined),
                            title: Text(l10n.printRecipeBook),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        const PopupMenuDivider(),
                        // Dark theme on/off. Tapping anywhere on the row
                        // switches it; the Switch only shows the state.
                        PopupMenuItem(
                          value: 'theme',
                          child: ListTile(
                            leading: const Icon(Icons.dark_mode_outlined),
                            title: Text(l10n.darkTheme),
                            trailing: IgnorePointer(
                              child: Switch(
                                value: ref.read(themeModeProvider) ==
                                    ThemeMode.dark,
                                // Non-null so it is drawn as enabled; the
                                // menu item handles the actual tap.
                                onChanged: (_) {},
                              ),
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                    orElse: () => const SizedBox.shrink(),
                  ),
                ],
              ),

        // ---- Body ----
        body: Column(
          children: [
            // Search bar + filter chips — hidden during selection mode
            if (!isSelecting) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: _buildSearchBar(l10n),
              ),
              ChipTheme(
                data: _filterChipTheme(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text(l10n.filterFavourites),
                        avatar: Icon(
                          _showFavouritesOnly
                              ? Icons.favorite
                              : Icons.favorite_border,
                          size: 16,
                          // Red heart when on, as the user prefers it to
                          // the light icon colour of the other filter chips.
                          color: _showFavouritesOnly
                              ? Colors.red
                              : _filterIconColor(false),
                        ),
                        selected: _showFavouritesOnly,
                        showCheckmark: false,
                        onSelected: (value) =>
                            setState(() => _showFavouritesOnly = value),
                      ),
                      const SizedBox(width: 8),
                      _buildScopeChip(l10n),
                    ],
                  ),
                ),
              ),
              if (_searchScope == SearchScope.tags)
                ChipTheme(
                  data: _filterChipTheme(context),
                  child: _buildTagRow(recipesAsync.valueOrNull ?? const []),
                ),
            ],

            // Recipe count sub-header
            recipesAsync.maybeWhen(
              data: (recipes) {
                if (recipes.isEmpty) return const SizedBox.shrink();
                final filtered = _filtered(recipes);
                final isFiltered = _searchQuery.isNotEmpty || _showFavouritesOnly;
                final label = isFiltered
                    ? l10n.recipeCountFiltered(filtered.length, recipes.length)
                    : l10n.recipeCountAll(recipes.length);
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      label,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
              orElse: () => const SizedBox.shrink(),
            ),

            // Recipe grid
            Expanded(
              child: recipesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                    child: Text(l10n.couldNotLoadRecipes(e.toString()))),
                data: (recipes) {
                  final filtered = _filtered(recipes);

                  if (recipes.isEmpty) {
                    return EmptyState(
                      icon: Icons.menu_book_outlined,
                      message: l10n.noRecipesYet,
                      subMessage: l10n.noRecipesYetSub,
                    );
                  }

                  if (filtered.isEmpty) {
                    if (_showFavouritesOnly && _searchQuery.isEmpty) {
                      return EmptyState(
                        icon: Icons.favorite_border,
                        message: l10n.noFavouritesYet,
                        subMessage: l10n.noFavouritesYetSub,
                      );
                    }
                    return EmptyState(
                      icon: Icons.search_off,
                      message: l10n.noResultsFor(_searchQuery),
                      subMessage: l10n.noResultsForSub,
                    );
                  }

                  final viewMode = ref.watch(viewModeProvider);

                  if (viewMode == RecipeViewMode.list) {
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final recipe = filtered[index];
                        final isSelected = _selectedIds.contains(recipe.id);
                        return RecipeListTile(
                          recipe: recipe,
                          isSelected: isSelected,
                          onTap: isSelecting
                              ? () => _toggleSelection(recipe.id)
                              : () => context.push(
                                  '${AppRoutes.recipes}/${recipe.id}'),
                          onLongPress: isSelecting
                              ? null
                              : () => _toggleSelection(recipe.id),
                        );
                      },
                    );
                  }

                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 220,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final recipe = filtered[index];
                      final isSelected = _selectedIds.contains(recipe.id);
                      return RecipeCard(
                        recipe: recipe,
                        isSelected: isSelected,
                        onTap: isSelecting
                            ? () => _toggleSelection(recipe.id)
                            : () => context.push(
                                '${AppRoutes.recipes}/${recipe.id}'),
                        onLongPress: isSelecting
                            ? null
                            : () => _toggleSelection(recipe.id),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),

        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: isSelecting
            ? null
            : FloatingActionButton(
                onPressed: () => _showAddOptions(context),
                tooltip: l10n.addRecipeTooltip,
                child: const Icon(Icons.add),
              ),
      ),
    );
  }
}

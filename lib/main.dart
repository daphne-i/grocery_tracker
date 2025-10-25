import 'dart:io' show Platform, File;
import 'dart:convert' show utf8;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:window_manager/window_manager.dart';
import 'package:flutter/services.dart';
import 'package:csv/csv.dart'; // Add this
import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_styled_toast/flutter_styled_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:animated_list_plus/animated_list_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:math'; // We'll use this for chart colors
import 'data/db/di.dart';
import 'data/db/app_db.dart';

// Replace the old displayToast function with this one
void displayToast(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  final theme = FluentTheme.of(context);

  // Use high-contrast, theme-aware colors
  final backgroundColor = isError
      ? const Color(0xFFCf2020) // A strong but not overly bright red
      : (theme.brightness == Brightness.light
            ? const Color(0xFFE0E0E0) // A light grey
            : const Color(0xFF424242)); // A dark grey

  final textColor = isError
      ? Colors.white
      : (theme.brightness == Brightness.light
            ? Colors.black.withOpacity(0.87) // A strong dark grey
            : Colors.white);

  showToast(
    message,
    context: context,
    animation: StyledToastAnimation.slideFromBottom,
    position: StyledToastPosition.bottom,
    duration: const Duration(seconds: 4),
    backgroundColor: backgroundColor,
    borderRadius: BorderRadius.circular(8.0),
    textStyle: theme.typography.body?.copyWith(color: textColor),
  );
}

/// -------------------- THEMES --------------------
class AppTheme {
  final String name;
  final Color bg1;
  final Color bg2;
  final Color acrylicTint;
  final AccentColor accentColor;
  final Brightness brightness;
  const AppTheme({
    required this.name,
    required this.bg1,
    required this.bg2,
    required this.acrylicTint,
    required this.accentColor,
    this.brightness = Brightness.light,
  });
}

final List<AppTheme> kThemes = [
  AppTheme(
    name: 'Subtle Gray',
    bg1: Color(0xFF333E4D),
    bg2: Color(0xFF4C5B6F),
    acrylicTint: Color(0xAA333E4D),
    brightness: Brightness.dark,
    accentColor: Colors.blue,
  ),
  AppTheme(
    name: 'Rose Serenity',
    bg1: Color(0xFFB8D9F6),
    bg2: Color(0xFFF9D2E2),
    acrylicTint: Color(0xAAEEF5FD),
    accentColor: Colors.magenta,
  ),
  AppTheme(
    name: 'Deep Emerald',
    bg1: Color(0xFF0F6E53),
    bg2: Color(0xFF0F4E6E),
    acrylicTint: Color(0xAA0F6E53),
    brightness: Brightness.dark,
    accentColor: Colors.teal,
  ),
  AppTheme(
    name: 'Spiced Cinnamon',
    bg1: Color(0xFF5D2E14),
    bg2: Color(0xFFB85637),
    acrylicTint: Color(0xAA5D2E14),
    brightness: Brightness.dark,
    accentColor: Colors.orange,
  ),
  AppTheme(
    name: 'Cool Twilight',
    bg1: Color(0xFF332152),
    bg2: Color(0xFF1D2852),
    acrylicTint: Color(0xAA332152),
    brightness: Brightness.dark,
    accentColor: Colors.purple,
  ),
  AppTheme(
    name: 'Classic Slate',
    bg1: Color(0xFF282828),
    bg2: Color(0xFF424242),
    acrylicTint: Color(0xAA282828),
    brightness: Brightness.dark,
    accentColor: Colors.yellow,
  ),
];

const double kCardRadius = 14;
const Duration kAnim = Duration(milliseconds: 260);
const double kPaneOpenWidth = 296.0;
const List<String> kUnits = ['pcs', 'g', 'kg', 'ml', 'L', 'pack', 'dozen'];
const List<String> kCategories = [
  'Other',
  'Bakery',
  'Beverages',
  'Dairy',
  'Fruits',
  'Vegetables',
  'Meat & Egg',
  'Seafood',
  'Spices',
  'Snacks',
  'Household',
  'Personal Care',
  'Staples',
];

// Add these classes near the top of main.dart
/// Data model for spending per category.

/// -------------------- BOOT --------------------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final String? themeName = prefs.getString('selectedTheme');
  // Find the AppTheme object that matches the saved name
  final AppTheme initialTheme = kThemes.firstWhere(
    (t) => t.name == themeName,
    orElse: () => kThemes.first,
  );

  await initDb();
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await acrylic.Window.initialize();
    const options = WindowOptions(
      size: Size(1100, 720),
      center: true,
      title: 'Grocery Tracker',
      backgroundColor: Colors.transparent,
    );
    windowManager.waitUntilReadyToShow(options, () async {
      final t = kThemes[0];
      await acrylic.Window.setEffect(
        effect: acrylic.WindowEffect.acrylic,
        color: t.acrylicTint,
        dark: t.brightness == Brightness.dark,
      );
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(GroceryApp(initialTheme: initialTheme));
}

/// -------------------- APP ROOT --------------------
class GroceryApp extends StatefulWidget {
  final AppTheme initialTheme;
  const GroceryApp({required this.initialTheme, super.key});

  @override
  State<GroceryApp> createState() => _GroceryAppState();
}

class _GroceryAppState extends State<GroceryApp> {
  late AppTheme currentTheme;

  @override
  void initState() {
    super.initState();
    currentTheme = widget.initialTheme;
  }

  void onThemeChanged(AppTheme newTheme) async {
    setState(() => currentTheme = newTheme);
    // Save the new theme name to storage
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selectedTheme', newTheme.name);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = currentTheme.brightness == Brightness.dark;
    final themeData = FluentThemeData(
      brightness: currentTheme.brightness,
      accentColor: currentTheme.accentColor,
      fontFamily: GoogleFonts.nunitoSans().fontFamily,
      scaffoldBackgroundColor: Colors.transparent,
      micaBackgroundColor: Colors.transparent,
      menuColor: isDark
          ? Colors.black.withAlpha(204)
          : Colors.white.withAlpha(204),
      cardColor: isDark ? const Color(0x66FFFFFF) : Colors.white.withAlpha(102),
      navigationPaneTheme: const NavigationPaneThemeData(
        backgroundColor: Colors.transparent,
      ),
    );

    return FluentApp(
      title: 'Grocery Tracker',
      theme: themeData,
      debugShowCheckedModeBanner: false,
      home: AppShell(
        currentTheme: currentTheme,
        onThemeChanged: onThemeChanged,
      ),
    );
  }
}

/// -------------------- SHELL --------------------
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.currentTheme,
    required this.onThemeChanged,
  });
  final AppTheme currentTheme;
  final Function(AppTheme) onThemeChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;

  Future<void> _applyAcrylic() async {
    if (!Platform.isWindows) return;
    try {
      await acrylic.Window.setEffect(
        effect: acrylic.WindowEffect.acrylic,
        color: widget.currentTheme.acrylicTint,
        dark: widget.currentTheme.brightness == Brightness.dark,
      );
    } catch (_) {
      // Handle potential errors, e.g., if acrylic is not supported.
    }
  }

  @override
  void initState() {
    super.initState();
    _applyAcrylic();
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentTheme != widget.currentTheme) _applyAcrylic();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.currentTheme.brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedContainer(
            duration: kAnim,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [widget.currentTheme.bg1, widget.currentTheme.bg2],
              ),
            ),
          ),
        ),
        Container(
          color: Colors.transparent,
          child: NavigationView(
            appBar: NavigationAppBar(
              leading: const SizedBox.shrink(),
              title: const Text(
                'Monthly Groceries Tracker',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.0),
              ),
              actions: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  DropDownButton(
                    title: Row(
                      children: [
                        const Icon(FluentIcons.color),
                        const SizedBox(width: 8),
                        Text(widget.currentTheme.name),
                      ],
                    ),
                    items: [
                      for (final t in kThemes)
                        MenuFlyoutItem(
                          text: Text(t.name),
                          onPressed: () => widget.onThemeChanged(t),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
            pane: NavigationPane(
              size: const NavigationPaneSize(
                openWidth: kPaneOpenWidth,
                compactWidth: 56,
              ),
              selected: index,
              onChanged: (i) => setState(() => index = i),
              displayMode: PaneDisplayMode.open,
              // Replace the items list in your NavigationPane
              items: [
                PaneItem(
                  icon: const Text('📊', style: TextStyle(fontSize: 22)),
                  title: const Text('Dashboard'),
                  body: const _FadeIn(child: DashboardPage()),
                ),
                PaneItem(
                  icon: const Text('🛒', style: TextStyle(fontSize: 22)),
                  title: const Text('Purchases'),
                  body: const _FadeIn(child: PurchasesPage()),
                ),
                PaneItem(
                  icon: const Text('📈', style: TextStyle(fontSize: 22)),
                  title: const Text('Reports'),
                  body: const _FadeIn(child: ReportsPage()),
                ),
                PaneItem(
                  icon: const Text('📤', style: TextStyle(fontSize: 22)),
                  title: const Text('Import/Export'),
                  body: const _FadeIn(child: ImportExportPage()),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: kPaneOpenWidth - 0.75,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: kAnim,
              width: 1.5,
              color: (isDark ? Colors.white : Colors.black).withAlpha(
                isDark ? 30 : 45,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// -------------------- PAGES --------------------
// This is the new StatefulWidget
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  // State variables to manage the filter
  final TextEditingController _monthCtrl = TextEditingController();
  DateTime? _filterDate;

  @override
  void dispose() {
    _monthCtrl.dispose();
    super.dispose();
  }

  Row _buildMonthFilter() {
    return Row(
      children: [
        const Text('Month (YYYY-MM)'),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: TextBox(controller: _monthCtrl, placeholder: 'e.g. 2024-05'),
        ),
        const SizedBox(width: 8),
        Button(
          onPressed: () {
            final text = _monthCtrl.text;
            final regex = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');
            if (regex.hasMatch(text)) {
              final parts = text.split('-');
              final year = int.parse(parts[0]);
              final month = int.parse(parts[1]);
              setState(() {
                _filterDate = DateTime(year, month);
              });
            } else {
              showDialog(
                context: context,
                builder: (context) => ContentDialog(
                  title: const Text('Invalid Date Format'),
                  content: const Text(
                    'Please enter a valid date in YYYY-MM format.',
                  ),
                  actions: [
                    Button(
                      child: const Text('OK'),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              );
            }
          },
          child: const Text('APPLY'),
        ),
        const SizedBox(width: 8),
        Button(
          onPressed: () {
            setState(() {
              _monthCtrl.clear();
              _filterDate = null;
            });
          },
          child: const Text('CLEAR'),
        ),
      ],
    );
  }

  // Replace the entire build method in _DashboardPageState
  @override
  Widget build(BuildContext context) {
    // 1. Change to the base ScaffoldPage
    return ScaffoldPage(
      header: const PageHeader(title: Text('Dashboard')),
      // 2. Use the 'content' property and build our own ListView
      content: ListView(
        // Add some padding around the entire page content
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildMonthFilter(),
          const SizedBox(height: 16),
          // KPI Cards Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StreamBuilder<double>(
                  stream: db.watchTotalSpentForMonth(_filterDate),
                  builder: (context, snapshot) {
                    final total = snapshot.data ?? 0.0;
                    return _KpiCard(
                      title: 'Total Spent This Month',
                      value: '₹${total.toStringAsFixed(2)}',
                      emoji: '💰',
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: StreamBuilder<int>(
                  stream: db.watchTotalItemsForMonth(_filterDate),
                  builder: (context, snapshot) {
                    final count = snapshot.data ?? 0;
                    return _KpiCard(
                      title: 'Total Items Purchased This Month',
                      value: count.toString(),
                      emoji: '🛒',
                    );
                  },
                ),
              ),
            ],
          ),
          // The vertical spacer that will now work correctly inside the ListView.
          const SizedBox(height: 16),
          // Chart Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: GlassCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Spending by Category',
                          style: FluentTheme.of(context).typography.subtitle,
                        ),
                        const SizedBox(height: 12),
                        StreamBuilder<List<CategorySpend>>(
                          stream: db.watchCategorySpendingForMonth(_filterDate),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(child: ProgressRing());
                            }
                            final data = snapshot.data ?? [];
                            return _CategoryPieChart(data: data);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: GlassCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Spending by Store',
                          style: FluentTheme.of(context).typography.subtitle,
                        ),
                        const SizedBox(height: 12),
                        StreamBuilder<List<StoreSpend>>(
                          stream: db.watchStoreSpendingForMonth(_filterDate),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(child: ProgressRing());
                            }
                            final data = snapshot.data ?? [];
                            return _StoreBarChart(data: data);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});

  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  final Set<int> _selectedPurchases = {};
  final TextEditingController _monthCtrl = TextEditingController();
  DateTime? _filterDate;

  @override
  void dispose() {
    _monthCtrl.dispose();
    super.dispose();
  }

  // Add this new method inside _PurchasesPageState
  Future<void> _deleteSelectedPurchases() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => ContentDialog(
        title: const Text('Confirm Deletion'),
        content: Text(
          'Are you sure you want to delete the selected ${_selectedPurchases.length} purchase(s)? This action cannot be undone.',
        ),
        actions: [
          Button(
            child: const Text('Cancel'),
            onPressed: () => Navigator.pop(context, false),
          ),
          FilledButton(
            // Make the button red to indicate a destructive action
            style: ButtonStyle(backgroundColor: ButtonState.all(Colors.red)),
            child: const Text('Delete'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );

    // Check if the user confirmed and the widget is still mounted
    if (result == true && mounted) {
      // Loop through all selected IDs and delete them
      for (final id in _selectedPurchases) {
        await db.deletePurchase(id);
      }
      // Clear the selection set
      setState(() {
        _selectedPurchases.clear();
      });
    }
  }

  // Add this new method
  Future<void> _exportToCsv() async {
    // 1. Get the current list of purchases being displayed
    final purchases = await db.watchPurchasesFiltered(_filterDate).first;
    if (purchases.isEmpty) {
      // Show a dialog if there's nothing to export
      showDialog(
        context: context,
        builder: (context) => ContentDialog(
          title: const Text('No Data to Export'),
          content: const Text(
            'There are no purchases in the current view to export.',
          ),
          actions: [
            FilledButton(
              child: const Text('OK'),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      );
      return;
    }

    // 2. Fetch all items for these purchases in a single query
    final purchaseIds = purchases.map((p) => p.id).toList();
    final allItems = await db.getItemsForPurchases(purchaseIds);

    // 3. Generate the CSV data
    final List<List<dynamic>> csvData = [
      // CSV Header Row
      [
        'Purchase Date',
        'Store',
        'Item Name',
        'Quantity',
        'Unit',
        'Category',
        'Item Price',
      ],
    ];

    // Create a map for quick lookup
    final itemsByPurchaseId = <int, List<PurchaseItem>>{};
    for (final item in allItems) {
      (itemsByPurchaseId[item.purchaseId] ??= []).add(item);
    }

    for (final purchase in purchases) {
      final items = itemsByPurchaseId[purchase.id] ?? [];
      if (items.isEmpty) {
        // Add a row for purchases with no items
        csvData.add([
          purchase.date.toLocal().toIso8601String().substring(0, 10),
          purchase.store,
          'N/A',
          0,
          '',
          '',
          0.0,
        ]);
      } else {
        for (final item in items) {
          csvData.add([
            purchase.date.toLocal().toIso8601String().substring(0, 10),
            purchase.store,
            item.name,
            item.qty,
            item.unit ?? '',
            item.category ?? 'Other',
            item.finalPrice ?? 0.0,
          ]);
        }
      }
    }

    final String csv = const ListToCsvConverter().convert(csvData);

    // 4. Prompt the user to save the file
    try {
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Purchases Export',
        fileName:
            'purchases-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (outputFile != null) {
        // Make sure the path ends with .csv
        if (!outputFile.endsWith('.csv')) {
          outputFile += '.csv';
        }
        final file = File(outputFile);
        await file.writeAsString(csv, encoding: utf8);
      }
    } catch (e) {
      // Handle potential errors, e.g., permission denied
      print('Error saving file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.transparent,
      child: ScaffoldPage.scrollable(
        header: const PageHeader(title: Text('Purchases')),
        children: [
          GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildActionButtons(),
                  const SizedBox(height: 16),
                  _buildMonthFilter(),
                  const SizedBox(height: 16),
                  _buildPurchasesTable(),
                  const SizedBox(height: 16),
                  _buildExportButton(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Row _buildActionButtons() {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Define distinct color palettes for dark and light themes
    final Color addColor, editColor, deleteColor;
    if (isDark) {
      // Dark theme colors (more saturated)
      addColor = Colors.green.dark;
      editColor = Colors.blue.dark;
      deleteColor = Colors.red.dark;
    } else {
      // Light theme colors (soft pastels)
      addColor = const Color(0xFFA9DFBF); // Soft Green
      editColor = const Color(0xFFAED6F1); // Soft Blue
      deleteColor = const Color(0xFFF5B7B1); // Soft Red
    }

    return Row(
      children: [
        // Add Purchase Button
        StyledButton(
          onPressed: () => _showAddDialog(context),
          color: addColor,
          child: const Row(
            children: [
              Icon(FluentIcons.add),
              SizedBox(width: 8),
              Text('Add Purchase'),
            ],
          ),
        ),
        const SizedBox(width: 8),

        // Edit Selected Button
        StyledButton(
          onPressed: _selectedPurchases.length == 1
              ? () async {
                  final id = _selectedPurchases.first;
                  final purchase = await db.getPurchase(id);
                  if (purchase != null && mounted) {
                    showDialog(
                      context: context,
                      builder: (_) => ManageItemsDialog(purchase: purchase),
                    );
                  }
                }
              : null,
          color: editColor,
          child: const Row(
            children: [
              Icon(FluentIcons.edit),
              SizedBox(width: 8),
              Text('Edit Selected'),
            ],
          ),
        ),
        const SizedBox(width: 8),

        // Delete Selected Button
        StyledButton(
          onPressed: _selectedPurchases.isNotEmpty
              ? _deleteSelectedPurchases
              : null,
          color: deleteColor,
          child: const Row(
            children: [
              Icon(FluentIcons.delete),
              SizedBox(width: 8),
              Text('Delete Selected'),
            ],
          ),
        ),
      ],
    );
  }

  Row _buildMonthFilter() {
    return Row(
      children: [
        const Text('Month (YYYY-MM)'),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: TextBox(controller: _monthCtrl, placeholder: 'e.g. 2024-05'),
        ),
        const SizedBox(width: 8),
        Button(
          onPressed: () {
            final text = _monthCtrl.text;
            final regex = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');
            if (regex.hasMatch(text)) {
              final parts = text.split('-');
              final year = int.parse(parts[0]);
              final month = int.parse(parts[1]);
              setState(() {
                _filterDate = DateTime(year, month);
              });
            } else {
              showDialog(
                context: context,
                builder: (context) => ContentDialog(
                  title: const Text('Invalid Date Format'),
                  content: const Text(
                    'Please enter a valid date in YYYY-MM format.',
                  ),
                  actions: [
                    Button(
                      child: const Text('OK'),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              );
            }
          },
          child: const Text('APPLY'),
        ),
        const SizedBox(width: 8),
        Button(
          onPressed: () {
            setState(() {
              _monthCtrl.text =
                  '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
              _filterDate = DateTime.now();
            });
          },
          child: const Text('THIS MONTH'),
        ),
        const SizedBox(width: 8),
        Button(
          onPressed: () {
            setState(() {
              _monthCtrl.clear();
              _filterDate = null;
            });
          },
          child: const Text('CLEAR'),
        ),
      ],
    );
  }

  // Replace this method in _PurchasesPageState
  Widget _buildPurchasesTable() {
    return StreamBuilder<List<Purchase>>(
      stream: db.watchPurchasesFiltered(_filterDate),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: ProgressRing());
        }
        final rows = snap.data ?? const [];
        if (rows.isEmpty) {
          return const EmptyState(
            emoji: '🛒',
            title: 'No Purchases Yet',
            message:
                'Click the "+ Add Purchase" button to record your first shopping trip.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTableHeader(),
            const Divider(),
            // Replace ListView.separated with ImplicitlyAnimatedList
            ImplicitlyAnimatedList<Purchase>(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              items: rows,
              areItemsTheSame: (a, b) => a.id == b.id,
              itemBuilder: (context, animation, item, index) {
                // Wrap the row in a standard fade/size animation
                return FadeTransition(
                  opacity: animation,
                  child: SizeTransition(
                    sizeFactor: animation,
                    child: _PurchaseRow(
                      purchase: item,
                      isSelected: _selectedPurchases.contains(item.id),
                      onSelected: (isSelected) {
                        setState(() {
                          if (isSelected ?? false) {
                            _selectedPurchases.add(item.id);
                          } else {
                            _selectedPurchases.remove(item.id);
                          }
                        });
                      },
                    ),
                  ),
                );
              },
              removeItemBuilder: (context, animation, oldItem) {
                // This builder is used for the item's "exit" animation
                return FadeTransition(
                  opacity: animation,
                  child: SizeTransition(
                    sizeFactor: animation,
                    child: _PurchaseRow(
                      purchase: oldItem,
                      isSelected: false,
                      onSelected: (_) {}, // No action on a removed item
                    ),
                  ),
                );
              },
              separatorBuilder: (_, __) => const Divider(size: 1),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTableHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      child: const Row(
        children: [
          SizedBox(width: 40),
          Expanded(
            flex: 2,
            child: Text('Date', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            flex: 3,
            child: Text('Store', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Total Bill',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Number of Items',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          SizedBox(width: 80),
        ],
      ),
    );
  }

  Align _buildExportButton() {
    return Align(
      alignment: Alignment.bottomRight,
      child: Button(
        onPressed: _exportToCsv,
        child: const Text('Export to CSV'),
      ),
    );
  }

  Future<void> _showAddDialog(BuildContext context) async {
    final storeCtrl = TextEditingController();
    final totalCtrl = TextEditingController();
    final date = ValueNotifier(DateTime.now());

    await showDialog(
      context: context,
      builder: (_) => ContentDialog(
        title: const Text('Add purchase'),
        // Inside _showAddDialog...
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Replace the original InfoLabel with this ValueListenableBuilder
            InfoLabel(
              label: 'Date',
              child: ValueListenableBuilder<DateTime>(
                valueListenable: date,
                builder: (context, value, child) {
                  return DatePicker(
                    selected: value,
                    onChanged: (d) => date.value = d,
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            // ... rest of the dialog is unchanged
            InfoLabel(
              label: 'Store',
              child: TextBox(controller: storeCtrl, placeholder: 'e.g. Costco'),
            ),
            const SizedBox(height: 10),
            InfoLabel(
              label: 'Total (overwritten by items sum)',
              child: TextBox(
                controller: totalCtrl,
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        actions: [
          Button(
            child: const Text('Cancel'),
            onPressed: () => Navigator.pop(context),
          ),
          FilledButton(
            child: const Text('Save'),
            onPressed: () async {
              final store = storeCtrl.text.trim();
              final total = double.tryParse(totalCtrl.text) ?? 0;
              if (store.isEmpty) return;
              await db.addPurchase(
                date: date.value,
                store: store,
                total: total,
              );
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

// Add this new page after the PurchasesPage
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  // Report names
  static const List<String> _reportNames = [
    'Monthly Spending Trend',
    'Yearly Summary',
    'Smart Shopping List Helper',
    'Item Price Trend',
  ];
  // Time frame options
  static const List<String> _timeFrames = ['Last 6 Months', 'Last 12 Months'];
  // Year options
  final List<int> _years = List.generate(5, (i) => DateTime.now().year - i);

  // State
  String _selectedReport = _reportNames.first;
  String _selectedTimeFrame = _timeFrames.first;
  late int _selectedYear;
  final TextEditingController _itemSearchCtrl = TextEditingController();
  List<String> _itemSuggestions = [];
  Widget _reportContent = const Center(
    child: Text('Select a report and click "Generate"'),
  );

  @override
  void initState() {
    super.initState();
    _selectedYear = _years.first;
    // Pre-load item names for the search box
    db.getUniqueItemNames().then((names) {
      if (mounted) {
        setState(() {
          _itemSuggestions = names;
        });
      }
    });
  }

  @override
  void dispose() {
    _itemSearchCtrl.dispose();
    super.dispose();
  }

  // Inside _ReportsPageState
  // Replace this method in _ReportsPageState
  Future<void> _generateReport() async {
    final stopwatch = Stopwatch()..start();

    setState(() {
      _reportContent = const Center(child: ProgressRing());
    });

    try {
      if (_selectedReport == 'Monthly Spending Trend') {
        final now = DateTime.now();
        final months = _selectedTimeFrame == _timeFrames.first ? 6 : 12;
        final startDate = DateTime(now.year, now.month - months + 1, 1);
        final endDate = DateTime(now.year, now.month + 1, 1);

        final data = await db.getMonthlyTotals(startDate, endDate);
        setState(() {
          _reportContent = _MonthlyTrendChart(data: data);
        });
      } else if (_selectedReport == 'Yearly Summary') {
        final data = await db.getYearlySummary(_selectedYear);
        setState(() {
          _reportContent = _YearlySummaryReport(data: data);
        });
      } else if (_selectedReport == 'Item Price Trend') {
        final itemName = _itemSearchCtrl.text.trim();
        if (itemName.isEmpty) {
          setState(() {
            _reportContent = const Center(
              child: Text('Please select an item to track.'),
            );
          });
          return;
        }
        final data = await db.getItemPriceTrend(itemName);
        setState(() {
          _reportContent = _ItemPriceTrendChart(itemName: itemName, data: data);
        });
      } else if (_selectedReport == 'Smart Shopping List Helper') {
        final data = await db.getShoppingListItems();

        setState(() {
          _reportContent = _SmartShoppingListReport(data: data);
        });
      }
    } catch (e) {
      setState(() {
        _reportContent = Center(child: Text('An error occurred: $e'));
      });
    } finally {}
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage.scrollable(
      header: const PageHeader(title: Text('Reports')),
      children: [
        Row(
          children: [
            SizedBox(
              width: 250,
              child: DropDownButton(
                title: Text(_selectedReport),
                items: _reportNames
                    .map(
                      (name) => MenuFlyoutItem(
                        text: Text(name),
                        onPressed: () => setState(() => _selectedReport = name),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(width: 16),
            // Show controls based on selected report
            if (_selectedReport == 'Monthly Spending Trend')
              SizedBox(
                width: 180,
                child: DropDownButton(
                  title: Text(_selectedTimeFrame),
                  items: _timeFrames
                      .map(
                        (name) => MenuFlyoutItem(
                          text: Text(name),
                          onPressed: () =>
                              setState(() => _selectedTimeFrame = name),
                        ),
                      )
                      .toList(),
                ),
              ),
            if (_selectedReport == 'Yearly Summary')
              SizedBox(
                width: 120,
                child: DropDownButton(
                  title: Text(_selectedYear.toString()),
                  items: _years
                      .map(
                        (year) => MenuFlyoutItem(
                          text: Text(year.toString()),
                          onPressed: () => setState(() => _selectedYear = year),
                        ),
                      )
                      .toList(),
                ),
              ),

            // Inside the build method of _ReportsPageState...
            if (_selectedReport == 'Item Price Trend')
              SizedBox(
                width: 250,
                // This is the widget to replace
                child: AutoSuggestBox<String>(
                  controller: _itemSearchCtrl,
                  placeholder: 'Search for an item...',
                  // We need to map the list of strings to a list of AutoSuggestBoxItem widgets
                  items: _itemSuggestions.map((item) {
                    return AutoSuggestBoxItem<String>(value: item, label: item);
                  }).toList(),
                  onSelected: (value) {
                    _itemSearchCtrl.text = value.value ?? '';
                  },
                ),
              ),
            const SizedBox(width: 16),
            FilledButton(
              onPressed: _generateReport,
              child: const Text('Generate'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 400),
              child: AnimatedSwitcher(duration: kAnim, child: _reportContent),
            ),
          ),
        ),
      ],
    );
  }
}

// Add this new page
class ImportExportPage extends StatefulWidget {
  const ImportExportPage({super.key});

  @override
  State<ImportExportPage> createState() => _ImportExportPageState();
}

class _ImportExportPageState extends State<ImportExportPage> {
  String? _importFilePath;
  bool _isLoading = false;

  // --- NEW METHOD ---
  Future<void> _restoreDatabase() async {
    // 1. Show a strong confirmation dialog first
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ContentDialog(
        title: const Text('Confirm Restore'),
        content: const Text(
          'Are you sure you want to restore from a backup? This will completely replace all current data with the data from the backup file. This action cannot be undone.',
        ),
        actions: [
          Button(
            child: const Text('Cancel'),
            onPressed: () => Navigator.pop(context, false),
          ),
          FilledButton(
            style: ButtonStyle(backgroundColor: ButtonState.all(Colors.red)),
            child: const Text('Restore'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // 2. Let the user pick a backup file
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Select Backup File',
        type: FileType.any, // .sqlite is not a standard type
      );

      if (result != null && result.files.single.path != null) {
        final backupFile = File(result.files.single.path!);

        // Double-check if it's a sqlite file
        if (!backupFile.path.endsWith('.sqlite')) {
          _showResultDialog(
            'Invalid File',
            'The selected file is not a valid .sqlite database backup.',
          );
          return;
        }

        setState(() => _isLoading = true);

        // 3. Close, replace, and re-initialize the database
        await db.close();
        final dbFolder = await getApplicationDocumentsDirectory();
        final appDbFile = File('${dbFolder.path}/db.sqlite');

        await backupFile.copy(appDbFile.path);

        await initDb();

        displayToast(context, 'The database has been restored.');
      }
    } catch (e) {
      displayToast(context, 'Restore Failed : $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // --- (All other methods like _pickFile, _importCsv, etc., remain unchanged) ---
  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (result != null && result.files.single.path != null) {
        setState(() {
          _importFilePath = result.files.single.path;
        });
      }
    } catch (e) {
      print('Error picking file: $e');
    }
  }

  Future<void> _importCsv() async {
    if (_importFilePath == null) return;
    setState(() {
      _isLoading = true;
    });
    try {
      final file = File(_importFilePath!);
      final content = await file.readAsString(encoding: utf8);
      final List<List<dynamic>> csvTable = const CsvToListConverter(
        shouldParseNumbers: false,
      ).convert(content);
      int itemsImported = 0;
      if (csvTable.length > 1) {
        for (int i = 1; i < csvTable.length; i++) {
          final row = csvTable[i];
          if (row.length < 7) continue;
          DateTime? date;
          final dateString = row[0].toString();
          if (dateString.contains('/')) {
            final parts = dateString.split('/');
            if (parts.length == 3) {
              date = DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
            }
          } else {
            date = DateTime.tryParse(dateString);
          }
          final store = row[1].toString().trim();
          final itemName = row[2].toString().trim();
          final qty = double.tryParse(row[3].toString()) ?? 0.0;
          final unit = row[4].toString().trim();
          final category = row[5].toString().trim();
          final price = double.tryParse(row[6].toString()) ?? 0.0;
          if (date == null ||
              store.isEmpty ||
              itemName.isEmpty ||
              qty <= 0 ||
              price <= 0) {
            continue;
          }
          final purchaseId = await db.findOrCreatePurchase(date, store);
          await db.addItem(
            purchaseId: purchaseId,
            name: itemName,
            qty: qty,
            unit: unit,
            category: category,
            finalPrice: price,
          );
          itemsImported++;
        }
      }
      final allPurchases = await db.watchPurchases().first;
      for (final p in allPurchases) {
        await db.recalculateAndUpdateTotal(p.id);
      }
      displayToast(
        context,
        '$itemsImported item(s) were imported successfully.',
      );
    } catch (e) {
      displayToast(context, 'Import Failed ${e.toString()}', isError: true);
    } finally {
      setState(() {
        _isLoading = false;
        _importFilePath = null;
      });
    }
  }

  void _showResultDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          FilledButton(
            child: const Text('OK'),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadTemplate() async {
    final List<List<dynamic>> mainData = [
      [
        'Purchase Date (YYYY-MM-DD)',
        'Store',
        'Item Name',
        'Quantity',
        'Unit',
        'Category',
        'Item Price',
      ],
      ['2025-08-27', 'Local Mart', 'Milk', 1, 'L', 'Dairy', 5.50],
      ['2025-08-27', 'Local Mart', 'Bread', 1, 'pack', 'Bakery', 3.20],
      ['2025-08-28', 'Super Store', 'Chicken', 0.5, 'kg', 'Meat', 12.00],
    ];
    final List<List<dynamic>> csvData = [];
    final int maxRows = kCategories.length > mainData.length
        ? kCategories.length
        : mainData.length;
    for (int i = 0; i < maxRows; i++) {
      List<dynamic> row = List.filled(12, '');
      if (i < mainData.length) {
        row.setRange(0, mainData[i].length, mainData[i]);
      }
      row[8] = '';
      if (i == 0) row[10] = 'Category';
      if (i > 0 && (i - 1) < kCategories.length) {
        row[10] = kCategories[i - 1];
      }
      if (i == 0) row[11] = 'Unit';
      if (i > 0 && (i - 1) < kUnits.length) {
        row[11] = kUnits[i - 1];
      }
      csvData.add(row);
    }
    final String csv = const ListToCsvConverter().convert(csvData);
    try {
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Import Template',
        fileName: 'import_template.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (outputFile != null) {
        if (!outputFile.endsWith('.csv')) {
          outputFile += '.csv';
        }
        final file = File(outputFile);
        await file.writeAsString(csv, encoding: utf8);
      }
    } catch (e) {
      print('Error saving template file: $e');
    }
  }

  Future<void> _exportAllToCsv() async {
    setState(() => _isLoading = true);
    try {
      final purchases = await db.watchPurchases().first;
      if (purchases.isEmpty) {
        _showResultDialog('No Data', 'There is no data to export.');
        return;
      }
      final purchaseIds = purchases.map((p) => p.id).toList();
      final allItems = await db.getItemsForPurchases(purchaseIds);
      final List<List<dynamic>> csvData = [
        [
          'Purchase Date',
          'Store',
          'Item Name',
          'Quantity',
          'Unit',
          'Category',
          'Item Price',
        ],
      ];
      final itemsByPurchaseId = <int, List<PurchaseItem>>{};
      for (final item in allItems) {
        (itemsByPurchaseId[item.purchaseId] ??= []).add(item);
      }
      for (final purchase in purchases) {
        final items = itemsByPurchaseId[purchase.id] ?? [];
        for (final item in items) {
          csvData.add([
            purchase.date.toLocal().toIso8601String().substring(0, 10),
            purchase.store,
            item.name,
            item.qty,
            item.unit ?? '',
            item.category ?? 'Uncategorized',
            item.finalPrice ?? 0.0,
          ]);
        }
      }
      final String csv = const ListToCsvConverter().convert(csvData);
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Full Export',
        fileName:
            'full_export_${DateTime.now().toIso8601String().substring(0, 10)}.csv',
      );
      if (outputFile != null) {
        if (!outputFile.endsWith('.csv')) outputFile += '.csv';
        final file = File(outputFile);
        await file.writeAsString(csv, encoding: utf8);
        displayToast(context, 'All data has been exported successfully.');
      }
    } catch (e) {
      displayToast(context, 'An error occurred during export: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _backupDatabase() async {
    setState(() => _isLoading = true);
    try {
      await db.close();
      final dbFolder = await getApplicationDocumentsDirectory();
      final dbFile = File('${dbFolder.path}/db.sqlite');
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Database Backup',
        fileName:
            'backup-${DateTime.now().toIso8601String().substring(0, 10)}.sqlite',
      );
      if (outputFile != null) {
        await dbFile.copy(outputFile);
        displayToast(
          context,
          'The database has been backed up successfully to:\n$outputFile',
        );
      }
    } catch (e) {
      displayToast(context, 'Backup Failed: An error occurred: $e');
    } finally {
      await initDb();
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return ScaffoldPage.scrollable(
      header: const PageHeader(title: Text('Import / Export Data')),
      children: [
        // --- IMPORT SECTION ---
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Import', style: theme.typography.subtitle),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: InfoLabel(
                        label: 'Choose .csv file to import',
                        child: TextBox(
                          controller: TextEditingController(
                            text: _importFilePath ?? '',
                          ),
                          placeholder: 'No file selected',
                          readOnly: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Button(
                      onPressed: _isLoading ? null : _pickFile,
                      child: const Text('Browse...'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_isLoading) const Center(child: ProgressRing()),
                if (!_isLoading)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Button(
                        onPressed: _downloadTemplate,
                        child: const Text('Download Template'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _importFilePath == null ? null : _importCsv,
                        child: const Text('Import'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // --- EXPORT SECTION ---
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Export', style: theme.typography.subtitle),
                const SizedBox(height: 16),
                const Text(
                  'Create a backup of your data. You can either download a detailed CSV file of all purchases and items, or create a full database backup for restoration.',
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Button(
                      onPressed: _isLoading ? null : _exportAllToCsv,
                      child: const Text('Download .csv file'),
                    ),
                    const SizedBox(width: 8),
                    Button(
                      onPressed: _isLoading
                          ? null
                          : _restoreDatabase, // New Restore Button
                      child: const Text('Restore from Backup'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isLoading ? null : _backupDatabase,
                      child: const Text('Database Backup'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PurchaseRow extends StatelessWidget {
  final Purchase purchase;
  final bool isSelected;
  final ValueChanged<bool?> onSelected;
  const _PurchaseRow({
    required this.purchase,
    required this.isSelected,
    required this.onSelected,
  });
  @override
  Widget build(BuildContext context) {
    // Wrap the ListTile with a GestureDetector
    return GestureDetector(
      // Move the onDoubleTap logic here
      onDoubleTap: () => showDialog(
        context: context,
        builder: (_) => ViewItemsDialog(purchase: purchase),
      ),
      // To make the full row tappable, not just the content
      behavior: HitTestBehavior.opaque,
      child: ListTile(
        // The onDoubleTap property is removed from here
        leading: Checkbox(checked: isSelected, onChanged: onSelected),
        title: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                purchase.date.toLocal().toIso8601String().substring(0, 10),
              ),
            ),
            Expanded(flex: 3, child: Text(purchase.store)),
            Expanded(
              flex: 2,
              child: Text('₹${purchase.total.toStringAsFixed(2)}'),
            ),
            Expanded(
              flex: 2,
              child: StreamBuilder<int>(
                stream: db.watchPurchaseItemCountStream(purchase.id),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const ProgressRing(strokeWidth: 2);
                  }
                  final count = snapshot.data ?? 0;
                  return Text(count.toString());
                },
              ),
            ),
          ],
        ),
        // --- THIS IS THE CORRECTED SECTION ---
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(FluentIcons.edit),
              onPressed: () => showDialog(
                context: context,
                builder: (_) => EditPurchaseDialog(purchase: purchase),
              ),
            ),
            IconButton(
              icon: const Icon(FluentIcons.bulleted_list),
              onPressed: () => showDialog(
                context: context,
                builder: (_) => ViewItemsDialog(purchase: purchase),
              ),
            ),
            IconButton(
              icon: Icon(FluentIcons.delete, color: Colors.red),
              onPressed: () async {
                final result = await showDialog<bool>(
                  context: context,
                  builder: (context) => ContentDialog(
                    title: const Text('Confirm Deletion'),
                    content: Text(
                      'Are you sure you want to delete the purchase from "${purchase.store}" on ${purchase.date.toLocal().toIso8601String().substring(0, 10)}? This cannot be undone.',
                    ),
                    actions: [
                      Button(
                        child: const Text('Cancel'),
                        onPressed: () => Navigator.pop(context, false),
                      ),
                      FilledButton(
                        style: ButtonStyle(
                          backgroundColor: ButtonState.all(Colors.red),
                        ),
                        child: const Text('Delete'),
                        onPressed: () => Navigator.pop(context, true),
                      ),
                    ],
                  ),
                );
                if (result == true) {
                  await db.deletePurchase(purchase.id);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A dialog to edit an existing purchase.
class EditPurchaseDialog extends StatefulWidget {
  final Purchase purchase;
  const EditPurchaseDialog({required this.purchase, super.key});

  @override
  State<EditPurchaseDialog> createState() => _EditPurchaseDialogState();
}

class _EditPurchaseDialogState extends State<EditPurchaseDialog> {
  late final TextEditingController _storeCtrl;
  late final TextEditingController _totalCtrl;
  late final ValueNotifier<DateTime> _date;

  @override
  void initState() {
    super.initState();
    _storeCtrl = TextEditingController(text: widget.purchase.store);
    _totalCtrl = TextEditingController(
      text: widget.purchase.total.toStringAsFixed(2),
    );
    _date = ValueNotifier(widget.purchase.date);
  }

  @override
  void dispose() {
    _storeCtrl.dispose();
    _totalCtrl.dispose();
    _date.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: const Text('Edit Purchase'),
      // Inside EditPurchaseDialog's build method...
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Replace the original InfoLabel with this ValueListenableBuilder
          InfoLabel(
            label: 'Date',
            child: ValueListenableBuilder<DateTime>(
              valueListenable: _date,
              builder: (context, value, child) {
                return DatePicker(
                  selected: value,
                  onChanged: (d) => _date.value = d,
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          // ... rest of the dialog is unchanged
          InfoLabel(
            label: 'Store',
            child: TextBox(controller: _storeCtrl, placeholder: 'e.g. Costco'),
          ),
          const SizedBox(height: 10),
          InfoLabel(
            label: 'Total (overwritten by items sum)',
            child: TextBox(
              controller: _totalCtrl,
              keyboardType: TextInputType.number,
            ),
          ),
        ],
      ),
      actions: [
        Button(
          child: const Text('Cancel'),
          onPressed: () => Navigator.pop(context),
        ),
        FilledButton(
          child: const Text('Save'),
          onPressed: () async {
            final store = _storeCtrl.text.trim();
            final total = double.tryParse(_totalCtrl.text) ?? 0;
            if (store.isEmpty) return;

            await db.updatePurchase(
              id: widget.purchase.id,
              date: _date.value,
              store: store,
              total: total,
            );
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    );
  }
}

/// Items popup
class ManageItemsDialog extends StatefulWidget {
  final Purchase purchase;
  const ManageItemsDialog({required this.purchase, super.key});
  @override
  State<ManageItemsDialog> createState() => _ManageItemsDialogState();
}

class _ManageItemsDialogState extends State<ManageItemsDialog> {
  final nameCtrl = TextEditingController();
  final qtyCtrl = TextEditingController();
  final priceCtrl = TextEditingController();
  String selectedUnit = kUnits.first;
  String selectedCategory = kCategories.first;
  final FocusNode _qtyFocusNode = FocusNode();

  // State for auto-suggestion
  List<String> _itemSuggestions = [];

  @override
  void initState() {
    super.initState();
    // Pre-load unique item names for the suggestion box
    db.getUniqueItemNames().then((names) {
      if (mounted) {
        setState(() {
          _itemSuggestions = names;
        });
      }
    });

    // (The existing onKeyEvent logic for qtyCtrl remains the same)
    _qtyFocusNode.onKeyEvent = (FocusNode node, KeyEvent event) {
      if (event is KeyDownEvent) {
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          final currentQty = double.tryParse(qtyCtrl.text) ?? 0;
          qtyCtrl.text = (currentQty + 1).toStringAsFixed(0);
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          final currentQty = double.tryParse(qtyCtrl.text) ?? 0;
          if (currentQty > 0) {
            qtyCtrl.text = (currentQty - 1).toStringAsFixed(0);
          }
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    };
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
    _qtyFocusNode.dispose();
    super.dispose();
  }

  Future<void> add() async {
    final name = nameCtrl.text.trim();
    final qty = double.tryParse(qtyCtrl.text) ?? 0;
    final finalPrice = double.tryParse(priceCtrl.text) ?? 0;

    if (name.isEmpty || qty <= 0 || finalPrice <= 0) return;
    await db.addItem(
      purchaseId: widget.purchase.id,
      name: name,
      qty: qty,
      unit: selectedUnit,
      category: selectedCategory,
      finalPrice: finalPrice,
    );
    await db.recalculateAndUpdateTotal(widget.purchase.id);
    displayToast(context, '"$name" added successfully.');

    // Clear fields after adding
    nameCtrl.clear();
    qtyCtrl.clear();
    priceCtrl.clear();
    setState(() {
      selectedUnit = kUnits.first;
      selectedCategory = kCategories.first;
    });
  }

  // Replace the build method in _ManageItemsDialogState
  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: StreamBuilder<Purchase>(
        stream: db.watchPurchase(widget.purchase.id),
        builder: (context, snapshot) {
          final currentPurchase = snapshot.data ?? widget.purchase;
          return Text(
            'Items • ${currentPurchase.store} • ₹${currentPurchase.total.toStringAsFixed(2)}',
          );
        },
      ),
      constraints: const BoxConstraints(maxWidth: 1200),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: StreamBuilder<List<PurchaseItem>>(
                stream: db.watchItems(widget.purchase.id),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: ProgressRing());
                  }
                  final items = snap.data ?? const [];
                  // Inside ManageItemsDialog's StreamBuilder
                  if (items.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32.0),
                      child: EmptyState(
                        emoji: '🧾',
                        title: 'No Items Added',
                        message:
                            'Use the form below to add the first item to this purchase.',
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: items.map((it) {
                      final price = it.finalPrice ?? (it.qty * it.unitPrice);
                      // Wrap the ListTile with a GestureDetector
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: () {
                          // Show the EditItemDialog on double-tap
                          showDialog(
                            context: context,
                            builder: (_) => EditItemDialog(item: it),
                          );
                        },
                        child: ListTile(
                          title: Text(it.name),
                          subtitle: Text(
                            '${it.category ?? "Uncategorized"} • ${it.qty} ${it.unit ?? ""} → ₹${price.toStringAsFixed(2)}',
                          ),
                          trailing: IconButton(
                            icon: Icon(FluentIcons.delete, color: Colors.red),
                            onPressed: () async {
                              await db.deleteItem(it.id);
                              await db.recalculateAndUpdateTotal(
                                widget.purchase.id,
                              );
                              displayToast(context, '"${it.name}" deleted.');
                            },
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          // The input row for adding new items remains unchanged
          Row(
            children: [
              Expanded(
                flex: 5,
                child: AutoSuggestBox<String>(
                  controller: nameCtrl,
                  placeholder: 'Name',
                  items: _itemSuggestions.map((name) {
                    return AutoSuggestBoxItem<String>(value: name, label: name);
                  }).toList(),
                  onSelected: (item) async {
                    final details = await db.getLatestItemDetails(item.value!);
                    if (details != null) {
                      setState(() {
                        nameCtrl.text = details.name;
                        priceCtrl.text = details.finalPrice?.toString() ?? '';
                        qtyCtrl.text = details.qty.toString();
                        selectedUnit = details.unit ?? kUnits.first;
                        selectedCategory =
                            details.category ?? kCategories.first;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextBox(
                  controller: qtyCtrl,
                  placeholder: 'Qty',
                  keyboardType: TextInputType.number,
                  focusNode: _qtyFocusNode,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 150,
                child: DropDownButton(
                  title: Text(selectedUnit),
                  items: kUnits
                      .map(
                        (e) => MenuFlyoutItem(
                          text: Text(e),
                          onPressed: () => setState(() => selectedUnit = e),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 180,
                child: DropDownButton(
                  title: Text(selectedCategory),
                  items: kCategories
                      .map(
                        (e) => MenuFlyoutItem(
                          text: Text(e),
                          onPressed: () => setState(() => selectedCategory = e),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextBox(
                  controller: priceCtrl,
                  placeholder: 'Total ₹',
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: add, child: const Text('Add')),
            ],
          ),
        ],
      ),
      actions: [
        Button(
          child: const Text('Close'),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

/// A read-only dialog to view items of a purchase.
class ViewItemsDialog extends StatelessWidget {
  final Purchase purchase;
  const ViewItemsDialog({required this.purchase, super.key});

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: Text('Items for ${purchase.store}'),
      constraints: const BoxConstraints(maxWidth: 600),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: StreamBuilder<List<PurchaseItem>>(
                stream: db.watchItems(purchase.id),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: ProgressRing());
                  }
                  final items = snap.data ?? const [];
                  // Inside ViewItemsDialog's StreamBuilder
                  if (items.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32.0),
                      child: EmptyState(
                        emoji: '🧾',
                        title: 'No Items Added',
                        message: 'This purchase has no items recorded.',
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: items.map((it) {
                      final price = it.finalPrice ?? (it.qty * it.unitPrice);
                      // Wrap the ListTile with a GestureDetector
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: () {
                          // Show the new EditItemDialog on top
                          showDialog(
                            context: context,
                            builder: (_) => EditItemDialog(item: it),
                          );
                        },
                        child: ListTile(
                          title: Text(it.name),
                          subtitle: Text(
                            '${it.category ?? "Other"} • ${it.qty} ${it.unit ?? ""} → ₹${price.toStringAsFixed(2)}',
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Add summary section at the bottom
          StreamBuilder<Purchase>(
            stream: db.watchPurchase(purchase.id),
            builder: (context, purchaseSnapshot) {
              if (purchaseSnapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox.shrink();
              }
              final currentPurchase = purchaseSnapshot.data ?? purchase;
              return StreamBuilder<int>(
                stream: db.watchPurchaseItemCountStream(purchase.id),
                builder: (context, countSnapshot) {
                  if (countSnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return const SizedBox.shrink();
                  }
                  final itemCount = countSnapshot.data ?? 0;
                  // Define a standout color based on the current theme
                  final summaryCardColor = FluentTheme.of(
                    context,
                  ).accentColor.withOpacity(0.1);

                  return Padding(
                    padding: const EdgeInsets.only(top: 16.0),
                    child: Row(
                      children: [
                        // Card for Total Items
                        Expanded(
                          child: GlassCard(
                            color: summaryCardColor, // Apply the new color here
                            child: Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Column(
                                children: [
                                  Text(
                                    'Total Items',
                                    style: FluentTheme.of(
                                      context,
                                    ).typography.caption,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    itemCount.toString(),
                                    style: FluentTheme.of(
                                      context,
                                    ).typography.title,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Card for Total Price
                        Expanded(
                          child: GlassCard(
                            color: summaryCardColor, // And also here
                            child: Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Column(
                                children: [
                                  Text(
                                    'Total Price',
                                    style: FluentTheme.of(
                                      context,
                                    ).typography.caption,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '₹${currentPurchase.total.toStringAsFixed(2)}',
                                    style: FluentTheme.of(
                                      context,
                                    ).typography.title,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      actions: [
        Button(
          child: const Text('Close'),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

/// A dialog to edit an existing purchase item.
/// A dialog to edit an existing purchase item.
class EditItemDialog extends StatefulWidget {
  final PurchaseItem item;
  const EditItemDialog({required this.item, super.key});

  @override
  State<EditItemDialog> createState() => _EditItemDialogState();
}

class _EditItemDialogState extends State<EditItemDialog> {
  late final TextEditingController nameCtrl;
  late final TextEditingController qtyCtrl;
  late final TextEditingController priceCtrl;
  late String selectedUnit;
  late String selectedCategory;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    nameCtrl = TextEditingController(text: item.name);
    qtyCtrl = TextEditingController(text: item.qty.toString());
    priceCtrl = TextEditingController(text: item.finalPrice?.toString() ?? '');
    selectedUnit = item.unit ?? kUnits.first;
    selectedCategory = item.category ?? kCategories.first;
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    final name = nameCtrl.text.trim();
    final qty = double.tryParse(qtyCtrl.text) ?? 0;
    final finalPrice = double.tryParse(priceCtrl.text) ?? 0;

    if (name.isEmpty || qty <= 0 || finalPrice <= 0) return;

    await db.updateItem(
      itemId: widget.item.id,
      name: name,
      qty: qty,
      unit: selectedUnit,
      category: selectedCategory,
      finalPrice: finalPrice,
    );

    await db.recalculateAndUpdateTotal(widget.item.purchaseId);

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: const Text('Edit Item'),
      constraints: const BoxConstraints(maxWidth: 1200),
      // We need to wrap the Row in a Column to constrain its height
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                flex: 5,
                child: TextBox(controller: nameCtrl, placeholder: 'Name'),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextBox(
                  controller: qtyCtrl,
                  placeholder: 'Qty',
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 150,
                child: DropDownButton(
                  title: Text(selectedUnit),
                  items: kUnits
                      .map(
                        (e) => MenuFlyoutItem(
                          text: Text(e),
                          onPressed: () => setState(() => selectedUnit = e),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 180,
                child: DropDownButton(
                  title: Text(selectedCategory),
                  items: kCategories
                      .map(
                        (e) => MenuFlyoutItem(
                          text: Text(e),
                          onPressed: () => setState(() => selectedCategory = e),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextBox(
                  controller: priceCtrl,
                  placeholder: 'Total ₹',
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        Button(
          child: const Text('Cancel'),
          onPressed: () => Navigator.pop(context),
        ),
        FilledButton(
          onPressed: _saveChanges,
          child: const Text('Save Changes'),
        ),
      ],
    );
  }
}

/// Helper widget for fade-in transitions.
class _FadeIn extends StatefulWidget {
  const _FadeIn({required this.child});
  final Widget child;

  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: kAnim);
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _FadeIn oldWidget) {
    if (oldWidget.child.key != widget.child.key) {
      _controller.forward(from: 0);
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _controller, child: widget.child);
  }
}

/// A Glass-like card widget.
// Replace the old StatelessWidget with this new StatefulWidget
class GlassCard extends StatefulWidget {
  const GlassCard({required this.child, this.padding, this.color, super.key});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Define the shadow styles
    final baseShadow = BoxShadow(
      color: isDark
          ? Colors.black.withOpacity(0.10)
          : Colors.black.withOpacity(0.08),
      blurRadius: 12,
      offset: const Offset(0, 5),
    );

    final hoverShadow = BoxShadow(
      color: theme.accentColor.withOpacity(isDark ? 0.4 : 0.3),
      blurRadius: 16,
      spreadRadius: 2,
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: kAnim, // The animation duration we defined
        transform: Matrix4.translationValues(0, _isHovered ? -5 : 0, 0),
        transformAlignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kCardRadius),
          color: widget.color ?? theme.cardColor,
          boxShadow: [
            baseShadow,
            // Add the accent color glow only when hovered
            if (_isHovered) hoverShadow,
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(kCardRadius),
          child: Padding(
            padding: widget.padding ?? EdgeInsets.zero,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A custom styled button that handles enabled/disabled colors.
class StyledButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Color color;

  const StyledButton({
    required this.onPressed,
    required this.child,
    required this.color,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDisabled = onPressed == null;
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Define colors for light and dark themes
    final disabledColor = isDark ? Colors.grey[150] : Colors.grey[40];
    // Use a softer dark grey for text in light mode for better aesthetics
    final disabledTextColor = isDark ? Colors.grey[80] : Colors.grey[110];
    final lightThemeTextColor = Colors.grey[170];

    return FilledButton(
      onPressed: onPressed,
      style: ButtonStyle(
        backgroundColor: ButtonState.resolveWith((states) {
          if (states.isDisabled) return disabledColor;
          return color;
        }),
        foregroundColor: ButtonState.resolveWith((states) {
          if (states.isDisabled) return disabledTextColor;
          // Use white text for dark mode, and a dark grey for light mode
          return isDark ? Colors.white : lightThemeTextColor;
        }),
      ),
      child: child,
    );
  }
}

/// A styled card for displaying a Key Performance Indicator (KPI).
class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String emoji; // Changed from IconData to String

  const _KpiCard({
    required this.title,
    required this.value,
    required this.emoji, // Updated constructor
  });

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            // Replaced Icon with a Text widget for the emoji
            Text(emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.typography.caption),
                const SizedBox(height: 2),
                Text(value, style: theme.typography.title),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Add these two new widgets at the end of main.dart
// Add this helper function before the chart widgets
List<Color> _getChartColors(BuildContext context) {
  final isDark = FluentTheme.of(context).brightness == Brightness.dark;
  if (isDark) {
    // Muted, sophisticated colors for dark themes
    return [
      const Color(0xFF6A8EAE), // Muted Blue
      const Color(0xFF82B3A6), // Sage Green
      const Color(0xFFB39D82), // Sandy Brown
      const Color(0xFFB3829B), // Dusty Rose
      const Color(0xFF828AB3), // Lavender Gray
    ];
  } else {
    // Soft, harmonious pastels for light themes
    return [
      const Color(0xFFA8D8EA), // Pastel Blue
      const Color(0xFFA8EAD8), // Pastel Mint
      const Color(0xFFEACCA8), // Pastel Peach
      const Color(0xFFEAA8C3), // Pastel Pink
      const Color(0xFFC3A8EA), // Pastel Lavender
    ];
  }
}

/// A pie chart widget to display spending by category.
class _CategoryPieChart extends StatelessWidget {
  final List<CategorySpend> data;
  const _CategoryPieChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    // Use our new theme-aware color function
    final colors = _getChartColors(context);

    // Inside _CategoryPieChart
    if (data.isEmpty) {
      return const EmptyState(
        emoji: '🍰',
        title: 'No Category Data',
        message:
            'Spend data will appear here once you add items with categories.',
      );
    }
    return AspectRatio(
      aspectRatio: 1.5,
      child: PieChart(
        PieChartData(
          sections: List.generate(min(5, data.length), (i) {
            final item = data[i];
            return PieChartSectionData(
              color: colors[i % colors.length], // Use modulo for safety
              value: item.total,
              title: '${item.category}\n₹${item.total.toStringAsFixed(0)}',
              radius: 80, // Slightly smaller radius
              // Adjust text style for better readability
              titleStyle: theme.typography.caption?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              titlePositionPercentageOffset: 0.6,
            );
          }),
          centerSpaceRadius: 45, // Slightly larger center space
          sectionsSpace: 2,
        ),
      ),
    );
  }
}

/// A bar chart widget to display spending by store.
class _StoreBarChart extends StatelessWidget {
  final List<StoreSpend> data;
  const _StoreBarChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    // Use the first color from our new palette for consistency
    final barColor = _getChartColors(context).first;

    // Inside _StoreBarChart
    if (data.isEmpty) {
      return const EmptyState(
        emoji: '🏪',
        title: 'No Store Data',
        message: 'Spend data for your stores will appear here.',
      );
    }
    return AspectRatio(
      aspectRatio: 1.5,
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: data.map((d) => d.total).reduce(max) * 1.2,
          barGroups: List.generate(min(5, data.length), (i) {
            final item = data[i];
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: item.total,
                  color: barColor, // Apply the new theme-aware color
                  width: 20,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            );
          }),
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index >= 0 && index < min(5, data.length)) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      // Inside _StoreBarChart's getTitlesWidget
                      child: Text(
                        data[index].store,
                        style: theme.typography.caption,
                      ),
                    );
                  }
                  return const Text('');
                },
                reservedSize: 38,
              ),
            ),
            leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
          ),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
        ),
      ),
    );
  }
}

// Add this new widget at the end of main.dart
/// A line chart to display the monthly spending trend.
class _MonthlyTrendChart extends StatelessWidget {
  final List<MonthlyTotal> data;
  const _MonthlyTrendChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final colors = _getChartColors(context);

    // Inside _MonthlyTrendChart
    if (data.isEmpty) {
      return const EmptyState(
        emoji: '📈',
        title: 'Not Enough Data',
        message:
            'A trend chart will appear here once you have purchases in multiple months.',
      );
    }
    // Create a list of month abbreviations for the X-axis labels
    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return AspectRatio(
      aspectRatio: 2.5, // Make the chart wider
      child: LineChart(
        LineChartData(
          minY: 0,
          lineBarsData: [
            LineChartBarData(
              spots: data
                  .asMap()
                  .entries
                  .map((e) => FlSpot(e.key.toDouble(), e.value.total))
                  .toList(),
              isCurved: true,
              color: colors.first,
              barWidth: 4,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: colors.first.withOpacity(0.3),
              ),
            ),
          ],
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: 1,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index >= 0 && index < data.length) {
                    final month = data[index].month;
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      space: 8.0,
                      child: Text(
                        '${monthNames[month.month - 1]}\n${month.year}',
                        style: theme.typography.caption,
                        textAlign: TextAlign.center,
                      ),
                    );
                  }
                  return const Text('');
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 60,
                getTitlesWidget: (value, meta) =>
                    Text('₹${value.toInt()}', style: theme.typography.caption),
              ),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (value) => FlLine(
              color: theme.resources.dividerStrokeColorDefault,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(
            show: true,
            border: Border.all(
              color: theme.resources.dividerStrokeColorDefault,
            ),
          ),
        ),
      ),
    );
  }
}

// Add this new widget at the end of main.dart
/// A widget to display the yearly summary KPIs.
// Replace the old _YearlySummaryReport with this new version
/// A widget to display the yearly summary KPIs in a grid.
class _YearlySummaryReport extends StatelessWidget {
  final YearlySummary data;
  const _YearlySummaryReport({required this.data});

  @override
  Widget build(BuildContext context) {
    // We'll build a 2x2 grid using a Column of two Rows
    return Column(
      children: [
        // First row of KPIs
        Row(
          children: [
            Expanded(
              child: _KpiCard(
                emoji: '💰',
                title: 'Total Annual Spend',
                value: '₹${data.totalSpend.toStringAsFixed(2)}',
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _KpiCard(
                emoji: '📊',
                title: 'Average Monthly Spend',
                value: '₹${data.averageMonthlySpend.toStringAsFixed(2)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16), // Vertical space between rows
        // Second row of KPIs
        Row(
          children: [
            Expanded(
              child: _KpiCard(
                emoji: '🗓️',
                title: 'Busiest Month',
                value: data.busiestMonth,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _KpiCard(
                emoji: '🛒',
                title: 'Most Frequented Store',
                value: data.mostFrequentedStore,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// Add this new widget at the end of main.dart
/// A line chart to display the price trend of a single item.
class _ItemPriceTrendChart extends StatelessWidget {
  final String itemName;
  final List<ItemPricePoint> data;
  const _ItemPriceTrendChart({required this.itemName, required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final colors = _getChartColors(context);

    if (data.isEmpty) {
      return Center(child: Text('No price data found for "$itemName".'));
    }
    if (data.length == 1) {
      return Center(
        child: Text(
          'Only one purchase recorded for "$itemName" on ${data.first.date.toLocal().toIso8601String().substring(0, 10)} at ₹${data.first.unitPrice.toStringAsFixed(2)}.',
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 2.5,
      child: LineChart(
        LineChartData(
          minY: 0,
          lineBarsData: [
            LineChartBarData(
              spots: data
                  .asMap()
                  .entries
                  .map((e) => FlSpot(e.key.toDouble(), e.value.unitPrice))
                  .toList(),
              isCurved: true,
              color: colors.first,
              barWidth: 4,
              dotData: const FlDotData(show: true),
            ),
          ],
          // Inside _ItemPriceTrendChart's build method...
          // ...
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: 1,
                // Replace the getTitlesWidget function with this one
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index >= 0 && index < data.length) {
                    final date = data[index].date;
                    // Create a list of month abbreviations
                    const monthNames = [
                      'Jan',
                      'Feb',
                      'Mar',
                      'Apr',
                      'May',
                      'Jun',
                      'Jul',
                      'Aug',
                      'Sep',
                      'Oct',
                      'Nov',
                      'Dec',
                    ];
                    // Format the date string as DD-MMM on the first line and YYYY on the second
                    final formattedDate =
                        '${date.day.toString().padLeft(2, '0')}-${monthNames[date.month - 1]}\n${date.year}';
                    return SideTitleWidget(
                      axisSide: meta.axisSide,
                      space: 8.0,
                      child: Text(
                        formattedDate,
                        style: theme.typography.caption,
                        textAlign: TextAlign.center,
                      ),
                    );
                  }
                  return const Text('');
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 60,
                getTitlesWidget: (value, meta) => Text(
                  '₹${value.toStringAsFixed(2)}',
                  style: theme.typography.caption,
                ),
              ),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (value) => FlLine(
              color: theme.resources.dividerStrokeColorDefault,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(
            show: true,
            border: Border.all(
              color: theme.resources.dividerStrokeColorDefault,
            ),
          ),
        ),
      ),
    );
  }
}

// Replace the old widget with this new table-based version
/// A widget to display the smart shopping list report in a table format.
class _SmartShoppingListReport extends StatelessWidget {
  final List<ShoppingListItem> data;
  const _SmartShoppingListReport({required this.data});

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const Center(child: Text('No purchase history found.'));
    }

    // Use a Column to stack the header and the list
    return Column(
      children: [
        // 1. The Header Row
        _buildHeader(context),
        const Divider(),

        // 2. The Data Rows
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: data.length,
          itemBuilder: (context, index) {
            final item = data[index];
            return Row(
              children: [
                Expanded(
                  flex: 3, // Corresponds to 'Item Name'
                  child: Text(item.name),
                ),
                Expanded(
                  flex: 2, // Corresponds to 'Quantity'
                  child: Text('${item.lastQty} ${item.unit ?? ''}'),
                ),
                Expanded(
                  flex: 2, // Corresponds to 'Last Bought'
                  child: Text(
                    item.lastBought.toLocal().toIso8601String().substring(
                      0,
                      10,
                    ),
                  ),
                ),
              ],
            );
          },
          separatorBuilder: (_, __) => const Divider(),
        ),
      ],
    );
  }

  // Helper method to build the styled header
  Widget _buildHeader(BuildContext context) {
    final style = FluentTheme.of(
      context,
    ).typography.bodyStrong?.copyWith(fontWeight: FontWeight.bold);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text('Item Name', style: style)),
          Expanded(flex: 2, child: Text('Quantity', style: style)),
          Expanded(flex: 2, child: Text('Last Bought', style: style)),
        ],
      ),
    );
  }
}

// Add this new widget at the end of main.dart
/// A widget to display when a list or chart has no data.
// Replace the existing EmptyState widget with this one
/// A widget to display when a list or chart has no data.
class EmptyState extends StatelessWidget {
  final String emoji;
  final String title;
  final String message;

  const EmptyState({
    super.key,
    required this.emoji,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          // Make the column only as tall as its content
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.typography.subtitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.typography.body,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

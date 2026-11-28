import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/storage/local_cache_store.dart';

/// Offline-first non-blocking bootstrap (`< 300 ms`).
/// Loads SharedPreferences first so cached catalogs & active itineraries render immediately
/// even in Airplane Mode without any login screen.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const TerraViaApp(),
    ),
  );
}

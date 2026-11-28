import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/app_strings.dart';
import '../storage/local_cache_store.dart';

class AppSettingsState {
  const AppSettingsState({
    this.language = AppLanguage.es,
    this.selectedCityId = 'tarija',
    this.activeTabIndex = 0,
    this.isOffline = false,
    this.builderPrefillIntent,
  });

  final AppLanguage language;
  final String selectedCityId;
  final int activeTabIndex;
  final bool isOffline;
  final String? builderPrefillIntent;

  AppStrings get strings => AppStrings(language);

  AppSettingsState copyWith({
    AppLanguage? language,
    String? selectedCityId,
    int? activeTabIndex,
    bool? isOffline,
    String? builderPrefillIntent,
    bool clearPrefillIntent = false,
  }) =>
      AppSettingsState(
        language: language ?? this.language,
        selectedCityId: selectedCityId ?? this.selectedCityId,
        activeTabIndex: activeTabIndex ?? this.activeTabIndex,
        isOffline: isOffline ?? this.isOffline,
        builderPrefillIntent: clearPrefillIntent
            ? null
            : (builderPrefillIntent ?? this.builderPrefillIntent),
      );
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettingsState>(
  AppSettingsController.new,
);

class AppSettingsController extends Notifier<AppSettingsState> {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  AppSettingsState build() {
    final store = ref.watch(localCacheStoreProvider);
    final savedLang = store.getLanguageCode();
    final savedCity = store.getSelectedCityId();

    _initConnectivityListener();
    ref.onDispose(() {
      _connectivitySub?.cancel();
    });

    return AppSettingsState(
      language: savedLang == 'en' ? AppLanguage.en : AppLanguage.es,
      selectedCityId:
          (savedCity != null && savedCity.isNotEmpty) ? savedCity : 'tarija',
    );
  }

  void _initConnectivityListener() {
    try {
      final connectivity = Connectivity();
      connectivity.checkConnectivity().then(_applyConnectivityResults).catchError((_) {});
      _connectivitySub = connectivity.onConnectivityChanged.listen(
        _applyConnectivityResults,
        onError: (_) {},
      );
    } catch (_) {
      // Safe fallback in test / unsupported environments.
    }
  }

  void _applyConnectivityResults(List<ConnectivityResult> results) {
    final offline = results.isEmpty ||
        results.every((r) => r == ConnectivityResult.none);
    if (state.isOffline != offline) {
      state = state.copyWith(isOffline: offline);
    }
  }

  void setOfflineOverride(bool offline) {
    if (state.isOffline != offline) {
      state = state.copyWith(isOffline: offline);
    }
  }

  void toggleLanguage() {
    setLanguage(state.language.toggled);
  }

  void setLanguage(AppLanguage lang) {
    if (state.language == lang) return;
    state = state.copyWith(language: lang);
    ref.read(localCacheStoreProvider).saveLanguageCode(lang.code);
  }

  void selectCity(String cityId) {
    if (state.selectedCityId == cityId) return;
    state = state.copyWith(selectedCityId: cityId);
    ref.read(localCacheStoreProvider).saveSelectedCityId(cityId);
  }

  void setTab(int index) {
    if (state.activeTabIndex == index) return;
    state = state.copyWith(activeTabIndex: index);
  }

  void openBuilderWithPlaceIntent(String intentText) {
    state = state.copyWith(
      activeTabIndex: 1,
      builderPrefillIntent: intentText,
    );
  }

  void consumeBuilderPrefillIntent() {
    if (state.builderPrefillIntent != null) {
      state = state.copyWith(clearPrefillIntent: true);
    }
  }
}

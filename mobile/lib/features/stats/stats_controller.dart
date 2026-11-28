import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/state/app_settings_controller.dart';
import '../../models/stats_models.dart';

class StatsState {
  const StatsState({
    this.stats,
    this.isLoading = false,
    this.errorMessage,
  });

  final InstitutionalStatsDto? stats;
  final bool isLoading;
  final String? errorMessage;

  StatsState copyWith({
    InstitutionalStatsDto? stats,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) =>
      StatsState(
        stats: stats ?? this.stats,
        isLoading: isLoading ?? this.isLoading,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      );
}

final statsProvider = NotifierProvider<StatsController, StatsState>(
  StatsController.new,
);

class StatsController extends Notifier<StatsState> {
  String? _activeCityId;

  @override
  StatsState build() {
    final cityId = ref.watch(
      appSettingsProvider.select((s) => s.selectedCityId),
    );
    _activeCityId = cityId;
    Future.microtask(() => loadStats(cityId));
    return const StatsState(isLoading: true);
  }

  Future<void> refresh() async {
    final cityId = ref.read(appSettingsProvider).selectedCityId;
    await loadStats(cityId);
  }

  Future<void> loadStats(String cityId) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final api = ref.read(terraViaApiClientProvider);
      final data = await api.getCityStats(cityId);
      if (_activeCityId != cityId) return;
      state = StatsState(stats: data, isLoading: false);
    } on TerraViaApiException catch (e) {
      if (_activeCityId != cityId) return;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (e) {
      if (_activeCityId != cityId) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }
}

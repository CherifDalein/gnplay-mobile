import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/repositories.dart';
import '../../../earnings/data/wallet_repository.dart';
import '../../domain/wallet_ledger_entry.dart';

/// Historique paginé du portefeuille : les pages s'ajoutent à la suite, du plus
/// récent au plus ancien.
class WalletLedgerState {
  const WalletLedgerState({
    this.entries = const [],
    this.hasMore = false,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<WalletLedgerEntry> entries;
  final bool hasMore;
  final bool loadingMore;

  /// Échec du dernier « charger plus » : la liste déjà affichée reste intacte.
  final Object? loadMoreError;

  WalletLedgerState copyWith({
    List<WalletLedgerEntry>? entries,
    bool? hasMore,
    bool? loadingMore,
    Object? loadMoreError,
    bool clearError = false,
  }) => WalletLedgerState(
    entries: entries ?? this.entries,
    hasMore: hasMore ?? this.hasMore,
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreError: clearError ? null : loadMoreError ?? this.loadMoreError,
  );
}

/// La première page se charge à la construction (état `AsyncValue` : chargement
/// plein écran ou erreur avec « Réessayer ») ; [loadMore] ajoute la suivante.
class WalletLedgerController
    extends AutoDisposeAsyncNotifier<WalletLedgerState> {
  /// Décalage côté serveur : nombre de lignes déjà reçues (avant tri/dédoublonnage).
  int _offset = 0;

  @override
  Future<WalletLedgerState> build() async {
    _offset = 0;
    final page = await ref.watch(walletRepositoryProvider).loadLedger();
    _offset = page.length;
    return WalletLedgerState(
      entries: page,
      hasMore: page.length >= ledgerPageSize,
    );
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(current.copyWith(loadingMore: true, clearError: true));
    try {
      final page = await ref
          .read(walletRepositoryProvider)
          .loadLedger(offset: _offset);
      _offset += page.length;
      final seen = {
        for (final e in current.entries)
          if (e.id != null) e.id!,
      };
      final fresh = [
        for (final e in page)
          if (e.id == null || !seen.contains(e.id)) e,
      ];
      state = AsyncData(
        WalletLedgerState(
          entries: sortLedger([...current.entries, ...fresh]),
          hasMore: page.length >= ledgerPageSize,
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(loadingMore: false, loadMoreError: error),
      );
    }
  }
}

final creatorWalletLedgerProvider =
    AsyncNotifierProvider.autoDispose<
      WalletLedgerController,
      WalletLedgerState
    >(WalletLedgerController.new);

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef Query = ({String account, String term});

abstract interface class SearchSource {
  Future<String> fetch(Query query, void Function(VoidCallback) registerCancel);
}

final sourceProvider = Provider<SearchSource>((ref) {
  throw StateError('Override the source at the application boundary');
});

final resultProvider = FutureProvider.autoDispose.family<String, Query>(
  (ref, query) {
    final source = ref.watch(sourceProvider);
    return source.fetch(query, (cancel) => ref.onDispose(cancel));
  },
);

class Results extends ConsumerWidget {
  const Results({required this.query, super.key});
  final Query query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(resultProvider(query));
    return Material(
      child: Column(
        children: [
          result.when(
            skipLoadingOnRefresh: false,
            data: (value) => Text(value),
            error: (_, __) => const Text('Search failed'),
            loading: () => const Text('Search is ongoing'),
          ),
          TextButton(
            onPressed: () => ref.invalidate(resultProvider(query)),
            child: const Text('Refresh'),
          ),
        ],
      ),
    );
  }
}

/// Only the active account's term is restorable. Responses are always fetched
/// from the new provider container after restoration.
class SearchPage extends StatelessWidget {
  const SearchPage({required this.account, super.key});
  final String account;

  @override
  Widget build(BuildContext context) =>
      _AccountSearch(account, key: ValueKey(account));
}

class _AccountSearch extends StatefulWidget {
  const _AccountSearch(this.account, {required super.key});
  final String account;
  @override
  State<_AccountSearch> createState() => _SearchPageState();
}

class _SearchPageState extends State<_AccountSearch> with RestorationMixin {
  final term = RestorableTextEditingController();
  @override
  String get restorationId => 'search-${widget.account}';
  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(term, 'term');
  }

  @override
  void dispose() {
    term.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: Column(children: [
        TextField(controller: term.value, onChanged: (_) => setState(() {})),
        if (term.value.text.isNotEmpty)
          Results(query: (account: widget.account, term: term.value.text)),
      ]));
}

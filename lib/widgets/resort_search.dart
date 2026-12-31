import 'package:material_ui/material_ui.dart';

import '../services/resort_index.dart';
import '../ui/liquid_glass.dart';

class ResortSearch extends StatelessWidget {
  const ResortSearch({
    super.key,
    required this.index,
    required this.onSelected,
    this.error,
  });

  final ResortIndex? index;
  final ValueChanged<Resort> onSelected;
  final String? error;

  @override
  Widget build(BuildContext context) => KrvrGlassPressEffect(
    enabled: index != null,
    pressedScale: 1.025,
    builder: (context, pressed) => KrvrLiquidGlassSurface.clear(
      pressed: pressed,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: index == null
              ? null
              : () async {
                  final selected = await showSearch<Resort?>(
                    context: context,
                    delegate: _ResortSearchDelegate(index!),
                  );
                  if (context.mounted && selected != null) onSelected(selected);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.search,
                  size: 20,
                  color: krvrGlassForeground,
                  shadows: krvrTabLabelShadows,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    error ??
                        (index == null
                            ? 'Loading resorts…'
                            : 'Search resort or country'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: krvrGlassForeground,
                      shadows: krvrTabLabelShadows,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ResortSearchDelegate extends SearchDelegate<Resort?> {
  _ResortSearchDelegate(this.index)
    : super(searchFieldLabel: 'Resort or country');
  final ResortIndex index;

  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear)),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    icon: const Icon(Icons.arrow_back),
  );

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final results = index.search(query);
    if (query.trim().isEmpty) {
      return const Center(child: Text('Search by resort name or country'));
    }
    if (results.isEmpty) return const Center(child: Text('No resorts found'));
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final resort = results[index];
        return ListTile(
          leading: const Icon(Icons.terrain),
          title: Text(resort.name),
          subtitle: Text(resort.country),
          onTap: () => close(context, resort),
        );
      },
    );
  }
}

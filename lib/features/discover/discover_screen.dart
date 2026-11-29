import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/aura_theme.dart';
import '../../shared/widgets/section_heading.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _selectedMood;
  String? _selectedGenre;

  static const _genres = [
    ('Ambient', 'Open space, slow pulse', Color(0xFF6B58A8), Icons.blur_on_rounded),
    ('Jazz', 'After hours, in motion', Color(0xFF986443), Icons.waves_rounded),
    ('Electronic', 'New shapes of sound', Color(0xFF425C9D), Icons.graphic_eq_rounded),
    ('Soul', 'Warmth in every note', Color(0xFF9A4D72), Icons.favorite_border_rounded),
    ('Classical', 'A moment to breathe', Color(0xFF486F69), Icons.piano_rounded),
    ('Indie', 'A little off the map', Color(0xFF766746), Icons.nights_stay_outlined),
  ];

  static const _moods = ['Focus', 'Unwind', 'Move', 'Dream'];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final genres = _genres.where((genre) => genre.$1.toLowerCase().contains(query) || genre.$2.toLowerCase().contains(query)).toList();
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Padding(
              padding: EdgeInsets.fromLTRB(wide ? 40 : 24, 34, wide ? 40 : 24, 42),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('FIND YOUR NEXT\nFREQUENCY', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: wide ? 44 : 36, height: 1.06)),
                const SizedBox(height: 12),
                Text('A little curiosity can change the whole mood.', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AuraColors.muted)),
                const SizedBox(height: 26),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search genres',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty ? null : IconButton(tooltip: 'Clear search', onPressed: () { _searchController.clear(); setState(() => _query = ''); }, icon: const Icon(Icons.close_rounded)),
                  ),
                ),
                const SizedBox(height: 29),
                const SectionHeading('Set the mood'),
                const SizedBox(height: 13),
                Wrap(spacing: 9, runSpacing: 9, children: [
                  for (final mood in _moods)
                    ChoiceChip(label: Text(mood), selected: mood == _selectedMood, onSelected: (selected) => setState(() { _selectedMood = selected ? mood : null; _selectedGenre = null; })),
                ]),
                if (_selectedMood case final mood?) ...[
                  const SizedBox(height: 13),
                  _MoodNote(label: '$mood selected. Find a track for this moment in your collection.', onBrowse: () => context.go('/library')),
                ] else if (_selectedGenre case final genre?) ...[
                  const SizedBox(height: 13),
                  _MoodNote(label: '$genre selected. Explore your collection for music in this style.', onBrowse: () => context.go('/library')),
                ],
                const SizedBox(height: 31),
                SectionHeading(query.isEmpty ? 'Browse by sound' : 'Matching genres'),
                const SizedBox(height: 13),
                if (genres.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Text('No genres match that search.', style: TextStyle(color: AuraColors.muted)))
                else
                  LayoutBuilder(builder: (context, constraints) {
                    final columns = constraints.maxWidth > 720 ? 3 : 2;
                    final spacing = 12.0;
                    final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
                    return Wrap(spacing: spacing, runSpacing: spacing, children: [
                      for (final genre in genres)
                        SizedBox(width: width, child: _GenreTile(name: genre.$1, note: genre.$2, color: genre.$3, icon: genre.$4, selected: _selectedGenre == genre.$1, onTap: () => setState(() { _selectedGenre = genre.$1; _selectedMood = null; }))),
                    ]);
                  }),
                const SizedBox(height: 31),
                _DiscoverFooter(onBrowse: () => context.go('/library')),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _GenreTile extends StatelessWidget {
  const _GenreTile({required this.name, required this.note, required this.color, required this.icon, required this.selected, required this.onTap});
  final String name;
  final String note;
  final Color color;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(21),
          onTap: onTap,
          child: Ink(
            height: 112,
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: selected ? 0.56 : 0.38), AuraColors.surface.withValues(alpha: 0.85)]), borderRadius: BorderRadius.circular(21), border: Border.all(color: selected ? AuraColors.highlight.withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.065))),
            child: Stack(children: [
              Positioned(right: 11, top: 11, child: Icon(icon, size: 42, color: Colors.white.withValues(alpha: 0.2))),
              Positioned(left: 15, right: 12, bottom: 14, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AuraColors.muted)),
              ])),
            ]),
          ),
        ),
      );
}

class _MoodNote extends StatelessWidget {
  const _MoodNote({required this.label, required this.onBrowse});
  final String label;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AuraColors.accent.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          const Icon(Icons.auto_awesome_rounded, color: AuraColors.highlight, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
          IconButton(tooltip: 'Open library', onPressed: onBrowse, icon: const Icon(Icons.arrow_forward_rounded, size: 20)),
        ]),
      );
}

class _DiscoverFooter extends StatelessWidget {
  const _DiscoverFooter({required this.onBrowse});
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(23), gradient: const LinearGradient(colors: [Color(0xFF1E1C30), Color(0xFF141622)])),
        child: Row(children: [
          const Icon(Icons.headphones_rounded, color: AuraColors.highlight, size: 25),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Start with what you love', style: Theme.of(context).textTheme.titleSmall), const SizedBox(height: 4), Text('Your local music is always the best place to begin.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AuraColors.muted))])),
          IconButton(tooltip: 'Go to library', onPressed: onBrowse, icon: const Icon(Icons.arrow_forward_rounded)),
        ]),
      );
}
